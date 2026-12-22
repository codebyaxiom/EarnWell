const fs = require('node:fs');
const path = require('node:path');
const { performance } = require('node:perf_hooks');
const { DatabaseSync } = require('node:sqlite');

const {
  SYNCED_TABLE_NAMES,
  TABLE_COLUMNS,
  PARENT_FK_RULES,
  SQLITE_SCHEMA_STATEMENTS,
} = require('./schema');
const {
  BadRequestError,
  ConflictError,
  ForbiddenError,
} = require('../utils/errors');

/**
 * Zero-native-build SQLite WAL adapter powered by Node 24's built-in `node:sqlite`.
 * Used for local dev (port 3011) and isolated E2E security tests (port 3111).
 */
class SqliteAdapter {
  constructor({ sqlitePath }) {
    this.sqlitePath = sqlitePath;
    this.db = null;
  }

  async init() {
    if (this.db) {
      return;
    }
    const isMemory = this.sqlitePath === ':memory:';
    if (!isMemory) {
      const dir = path.dirname(this.sqlitePath);
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
      }
    }

    const db = new DatabaseSync(this.sqlitePath);
    if (!isMemory) {
      db.exec('PRAGMA journal_mode = WAL;');
    }
    db.exec('PRAGMA foreign_keys = ON;');
    for (const ddl of SQLITE_SCHEMA_STATEMENTS) {
      db.exec(ddl);
    }
    this.db = db;
  }

  async close() {
    if (this.db) {
      this.db.close();
      this.db = null;
    }
  }

  async measureHealth() {
    const t0 = performance.now();
    this.db.prepare('SELECT 1 AS ok').get();
    const dbReadMs = Number((performance.now() - t0).toFixed(2));

    const t1 = performance.now();
    this.db.exec(
      'CREATE TEMP TABLE IF NOT EXISTS _health_probe (id INTEGER PRIMARY KEY, ts INTEGER);',
    );
    this.db
      .prepare(
        'INSERT INTO _health_probe (id, ts) VALUES (1, ?) ON CONFLICT(id) DO UPDATE SET ts = excluded.ts;',
      )
      .run(Date.now());
    const dbWriteMs = Number((performance.now() - t1).toFixed(2));

    return { db_read_ms: dbReadMs, db_write_ms: dbWriteMs };
  }

  async findUserByEmail(email) {
    const row = this.db
      .prepare(
        'SELECT id, email, display_name, password_hash, token_version, currency_code, created_at, updated_at FROM users WHERE email = ? LIMIT 1',
      )
      .get(email.toLowerCase());
    return row ? { ...row } : null;
  }

  async findUserById(id) {
    const row = this.db
      .prepare(
        'SELECT id, email, display_name, token_version, currency_code, created_at, updated_at FROM users WHERE id = ? LIMIT 1',
      )
      .get(id);
    return row ? { ...row } : null;
  }

  async createUser({
    id,
    email,
    displayName,
    passwordHash,
    currencyCode,
    nowIso,
  }) {
    const normalizedEmail = email.toLowerCase();
    try {
      this.db
        .prepare(
          `INSERT INTO users (id, email, display_name, password_hash, token_version, currency_code, created_at, updated_at)
           VALUES (?, ?, ?, ?, 1, ?, ?, ?)`,
        )
        .run(
          id,
          normalizedEmail,
          displayName || null,
          passwordHash,
          currencyCode || 'PHP',
          nowIso,
          nowIso,
        );
    } catch (err) {
      if (String(err.message || '').includes('UNIQUE')) {
        throw new ConflictError('An account with that email already exists.');
      }
      throw err;
    }

    return {
      id,
      email: normalizedEmail,
      display_name: displayName || null,
      token_version: 1,
      currency_code: currencyCode || 'PHP',
      created_at: nowIso,
      updated_at: nowIso,
    };
  }

  async bumpUserTokenVersion(userId, nowIso) {
    this.db
      .prepare(
        'UPDATE users SET token_version = token_version + 1, updated_at = ? WHERE id = ?',
      )
      .run(nowIso, userId);
  }

  async insertTelemetryLog(entry) {
    this.db
      .prepare(
        `INSERT INTO telemetry_logs (id, user_id, source, level, code, message, metadata_json, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        entry.id,
        entry.userId || null,
        entry.source,
        entry.level,
        entry.code,
        entry.message,
        entry.metadata ? JSON.stringify(entry.metadata) : null,
        entry.createdAt,
      );
  }

  /**
   * Executes a single-transaction topological upsert (parents before children)
   * with strict BOLA ownership enforcement, parent FK ownership checks, LWW
   * conflict resolution, and batch delta pulls.
   */
  async syncUserData({ userId, since, changes, serverNowIso }) {
    const acceptedCounts = {};
    const deltas = {};

    this.db.exec('BEGIN IMMEDIATE;');
    try {
      for (const table of SYNCED_TABLE_NAMES) {
        const incomingRows = changes[table] || [];
        let accepted = 0;

        for (const rawRow of incomingRows) {
          const didApply = this._upsertRow(table, rawRow, userId, serverNowIso);
          if (didApply) {
            accepted++;
          }
        }
        acceptedCounts[table] = accepted;
      }

      // Single batch SELECT per table (zero N+1 queries) hitting (user_id, server_updated_at) index.
      for (const table of SYNCED_TABLE_NAMES) {
        const cols = TABLE_COLUMNS[table].join(', ');
        let rows;
        if (since) {
          rows = this.db
            .prepare(
              `SELECT ${cols} FROM ${table} WHERE user_id = ? AND server_updated_at >= ? ORDER BY server_updated_at ASC`,
            )
            .all(userId, since);
        } else {
          rows = this.db
            .prepare(
              `SELECT ${cols} FROM ${table} WHERE user_id = ? ORDER BY server_updated_at ASC`,
            )
            .all(userId);
        }
        deltas[table] = rows.map((r) => ({ ...r }));
      }

      this.db.exec('COMMIT;');
      return {
        server_time: serverNowIso,
        accepted_counts: acceptedCounts,
        deltas,
      };
    } catch (err) {
      this.db.exec('ROLLBACK;');
      throw err;
    }
  }

  _upsertRow(table, rawRow, userId, serverNowIso) {
    // 1. Check row ID ownership to block BOLA/IDOR cross-user overwrites.
    const existingById = this.db
      .prepare(`SELECT id, user_id, updated_at FROM ${table} WHERE id = ? LIMIT 1`)
      .get(rawRow.id);

    if (existingById && existingById.user_id !== userId) {
      throw new ForbiddenError(
        `Row ownership violation on table "${table}".`,
      );
    }

    // 2. Enforce parent FK ownership for child rows so users cannot attach records to another user's parent.
    const fkRules = PARENT_FK_RULES[table] || [];
    for (const rule of fkRules) {
      const fkVal = rawRow[rule.column];
      if (fkVal == null) {
        if (!rule.nullable) {
          throw new BadRequestError(
            `Missing required foreign key "${rule.column}" on "${table}".`,
          );
        }
        continue;
      }
      const parent = this.db
        .prepare(`SELECT id, user_id FROM ${rule.parentTable} WHERE id = ? LIMIT 1`)
        .get(fkVal);
      if (!parent) {
        throw new BadRequestError(
          `Referenced parent "${rule.parentTable}" (${fkVal}) does not exist.`,
        );
      }
      if (parent.user_id !== userId) {
        throw new ForbiddenError(
          `Cross-user parent reference blocked on "${table}.${rule.column}".`,
        );
      }
    }

    // 3. Handle keyword_rules unique (user_id, keyword) collision cleanly for same user.
    if (table === 'keyword_rules') {
      const existingByKeyword = this.db
        .prepare(
          'SELECT id, user_id, updated_at FROM keyword_rules WHERE user_id = ? AND keyword = ? LIMIT 1',
        )
        .get(userId, rawRow.keyword);

      if (existingByKeyword && existingByKeyword.id !== rawRow.id) {
        if (rawRow.updated_at < existingByKeyword.updated_at) {
          return false;
        }
        this.db
          .prepare(
            `UPDATE keyword_rules
             SET bucket = ?, category = ?, hit_count = ?, updated_at = ?, server_updated_at = ?, deleted_at = ?
             WHERE id = ? AND user_id = ?`,
          )
          .run(
            rawRow.bucket,
            rawRow.category,
            rawRow.hit_count ?? 1,
            rawRow.updated_at,
            serverNowIso,
            rawRow.deleted_at ?? null,
            existingByKeyword.id,
            userId,
          );
        return true;
      }
    }

    // 4. Last-Write-Wins timestamp check (keep newer existing server record).
    if (existingById && rawRow.updated_at < existingById.updated_at) {
      return false;
    }

    const columns = TABLE_COLUMNS[table];
    const values = columns.map((col) => {
      if (col === 'user_id') return userId; // Always force authoritative session owner
      if (col === 'server_updated_at') return serverNowIso;
      const val = rawRow[col];
      return val === undefined ? null : val;
    });

    if (!existingById) {
      const placeholders = columns.map(() => '?').join(', ');
      this.db
        .prepare(`INSERT INTO ${table} (${columns.join(', ')}) VALUES (${placeholders})`)
        .run(...values);
      return true;
    }

    const updateCols = columns.filter((col) => col !== 'id' && col !== 'user_id');
    const setClause = updateCols.map((col) => `${col} = ?`).join(', ');
    const updateValues = updateCols.map((col) => {
      if (col === 'server_updated_at') return serverNowIso;
      const val = rawRow[col];
      return val === undefined ? null : val;
    });
    this.db
      .prepare(`UPDATE ${table} SET ${setClause} WHERE id = ? AND user_id = ?`)
      .run(...updateValues, rawRow.id, userId);
    return true;
  }
}

module.exports = { SqliteAdapter };
