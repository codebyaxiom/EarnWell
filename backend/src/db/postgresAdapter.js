const { performance } = require('node:perf_hooks');
const { Pool } = require('pg');

const {
  SYNCED_TABLE_NAMES,
  TABLE_COLUMNS,
  PARENT_FK_RULES,
} = require('./schema');
const {
  BadRequestError,
  ConflictError,
  ForbiddenError,
} = require('../utils/errors');
const { nowManilaIso } = require('../utils/timeManila');

/**
 * Normalizes a PostgreSQL row for 1:1 parity with SQLite/Dart JSON contracts:
 * - Converts TIMESTAMPTZ `Date` objects to explicit `+08:00` Manila ISO strings
 *   so midnight expenses never drift across UTC calendar dates.
 * - Converts `BIGINT` `*_centavos` string values back to JSON integers.
 */
function normalizePgRow(row) {
  if (!row || typeof row !== 'object') {
    return row;
  }
  const normalized = {};
  for (const [key, val] of Object.entries(row)) {
    if (val instanceof Date) {
      normalized[key] = nowManilaIso(val);
    } else if (key.endsWith('_centavos') && typeof val === 'string') {
      normalized[key] = Number(val);
    } else {
      normalized[key] = val;
    }
  }
  return normalized;
}

/**
 * Strips `sslmode` / `uselibpqcompat` query parameters so node-postgres honors
 * the explicit `ssl: { rejectUnauthorized: false }` option required by
 * Supabase Supavisor transaction pooler certificates on Vercel.
 */
function sanitizePgConnectionString(rawUrl) {
  const requiresSsl =
    rawUrl.includes('supabase.co') ||
    rawUrl.includes('supabase.com') ||
    rawUrl.includes('sslmode=require') ||
    rawUrl.includes('sslmode=verify');
  try {
    const parsed = new URL(rawUrl);
    parsed.searchParams.delete('sslmode');
    parsed.searchParams.delete('uselibpqcompat');
    return { connectionString: parsed.toString(), requiresSsl };
  } catch {
    return { connectionString: rawUrl, requiresSsl };
  }
}

/**
 * Production PostgreSQL adapter for Supabase (Supavisor transaction pooler port 6543).
 * Uses `max: 5` pool connections to stay serverless-safe on Vercel Hobby.
 */
class PostgresAdapter {
  constructor({ databaseUrl }) {
    this.databaseUrl = databaseUrl;
    this.pool = null;
  }

  async init() {
    if (this.pool) {
      return;
    }
    const { connectionString, requiresSsl } = sanitizePgConnectionString(
      this.databaseUrl,
    );

    this.pool = new Pool({
      connectionString,
      max: 5,
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 10000,
      ssl: requiresSsl ? { rejectUnauthorized: false } : undefined,
    });
  }

  async close() {
    if (this.pool) {
      await this.pool.end();
      this.pool = null;
    }
  }

  async measureHealth() {
    const t0 = performance.now();
    await this.pool.query('SELECT 1 AS ok');
    const dbReadMs = Number((performance.now() - t0).toFixed(2));

    const client = await this.pool.connect();
    let dbWriteMs = 0;
    try {
      const t1 = performance.now();
      await client.query('BEGIN');
      await client.query(
        'CREATE TEMP TABLE _health_probe (id INTEGER PRIMARY KEY, ts BIGINT) ON COMMIT DROP;',
      );
      await client.query(
        'INSERT INTO _health_probe (id, ts) VALUES (1, $1) ON CONFLICT (id) DO UPDATE SET ts = EXCLUDED.ts;',
        [Date.now()],
      );
      await client.query('COMMIT');
      dbWriteMs = Number((performance.now() - t1).toFixed(2));
    } catch (err) {
      try {
        await client.query('ROLLBACK');
      } catch {
        // Ignore rollback errors if transaction was already aborted.
      }
      throw err;
    } finally {
      client.release();
    }

    return { db_read_ms: dbReadMs, db_write_ms: dbWriteMs };
  }

  async findUserByEmail(email) {
    const { rows } = await this.pool.query(
      'SELECT id, email, display_name, password_hash, token_version, currency_code, created_at, updated_at FROM users WHERE email = $1 LIMIT 1',
      [email.toLowerCase()],
    );
    return rows[0] ? normalizePgRow(rows[0]) : null;
  }

  async findUserById(id) {
    const { rows } = await this.pool.query(
      'SELECT id, email, display_name, token_version, currency_code, created_at, updated_at FROM users WHERE id = $1 LIMIT 1',
      [id],
    );
    return rows[0] ? normalizePgRow(rows[0]) : null;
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
      const { rows } = await this.pool.query(
        `INSERT INTO users (id, email, display_name, password_hash, token_version, currency_code, created_at, updated_at)
         VALUES ($1, $2, $3, $4, 1, $5, $6, $7)
         RETURNING id, email, display_name, token_version, currency_code, created_at, updated_at`,
        [
          id,
          normalizedEmail,
          displayName || null,
          passwordHash,
          currencyCode || 'PHP',
          nowIso,
          nowIso,
        ],
      );
      return normalizePgRow(rows[0]);
    } catch (err) {
      if (err.code === '23505') {
        throw new ConflictError('An account with that email already exists.');
      }
      throw err;
    }
  }

  async bumpUserTokenVersion(userId, nowIso) {
    await this.pool.query(
      'UPDATE users SET token_version = token_version + 1, updated_at = $1 WHERE id = $2',
      [nowIso, userId],
    );
  }

  async insertTelemetryLog(entry) {
    await this.pool.query(
      `INSERT INTO telemetry_logs (id, user_id, source, level, code, message, metadata_json, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [
        entry.id,
        entry.userId || null,
        entry.source,
        entry.level,
        entry.code,
        entry.message,
        entry.metadata ? JSON.stringify(entry.metadata) : null,
        entry.createdAt,
      ],
    );
  }

  async syncUserData({ userId, since, changes, serverNowIso }) {
    const client = await this.pool.connect();
    const acceptedCounts = {};
    const deltas = {};

    try {
      await client.query('BEGIN');

      for (const table of SYNCED_TABLE_NAMES) {
        const incomingRows = changes[table] || [];
        let accepted = 0;

        for (const rawRow of incomingRows) {
          const didApply = await this._upsertRow(
            client,
            table,
            rawRow,
            userId,
            serverNowIso,
          );
          if (didApply) {
            accepted++;
          }
        }
        acceptedCounts[table] = accepted;
      }

      for (const table of SYNCED_TABLE_NAMES) {
        const cols = TABLE_COLUMNS[table].join(', ');
        if (since) {
          const { rows } = await client.query(
            `SELECT ${cols} FROM ${table} WHERE user_id = $1 AND server_updated_at >= $2 ORDER BY server_updated_at ASC`,
            [userId, since],
          );
          deltas[table] = rows.map(normalizePgRow);
        } else {
          const { rows } = await client.query(
            `SELECT ${cols} FROM ${table} WHERE user_id = $1 ORDER BY server_updated_at ASC`,
            [userId],
          );
          deltas[table] = rows.map(normalizePgRow);
        }
      }

      await client.query('COMMIT');
      return {
        server_time: serverNowIso,
        accepted_counts: acceptedCounts,
        deltas,
      };
    } catch (err) {
      await client.query('ROLLBACK');
      throw err;
    } finally {
      client.release();
    }
  }

  async _upsertRow(client, table, rawRow, userId, serverNowIso) {
    const existingRes = await client.query(
      `SELECT id, user_id, updated_at FROM ${table} WHERE id = $1 LIMIT 1`,
      [rawRow.id],
    );
    const existing = existingRes.rows[0];
    if (existing && existing.user_id !== userId) {
      throw new ForbiddenError(
        `Row ownership violation on table "${table}".`,
      );
    }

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
      const parentRes = await client.query(
        `SELECT id, user_id FROM ${rule.parentTable} WHERE id = $1 LIMIT 1`,
        [fkVal],
      );
      const parent = parentRes.rows[0];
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

    if (table === 'keyword_rules') {
      const kwRes = await client.query(
        'SELECT id, user_id, updated_at FROM keyword_rules WHERE user_id = $1 AND keyword = $2 LIMIT 1',
        [userId, rawRow.keyword],
      );
      const existingByKeyword = kwRes.rows[0];
      if (existingByKeyword && existingByKeyword.id !== rawRow.id) {
        const incomingMs = Date.parse(rawRow.updated_at);
        const existingMs = new Date(existingByKeyword.updated_at).getTime();
        if (incomingMs < existingMs) {
          return false;
        }
        await client.query(
          `UPDATE keyword_rules
           SET bucket = $1, category = $2, hit_count = $3, updated_at = $4, server_updated_at = $5, deleted_at = $6
           WHERE id = $7 AND user_id = $8`,
          [
            rawRow.bucket,
            rawRow.category,
            rawRow.hit_count ?? 1,
            rawRow.updated_at,
            serverNowIso,
            rawRow.deleted_at ?? null,
            existingByKeyword.id,
            userId,
          ],
        );
        return true;
      }
    }

    if (existing) {
      const incomingMs = Date.parse(rawRow.updated_at);
      const existingMs = new Date(existing.updated_at).getTime();
      if (incomingMs < existingMs) {
        return false;
      }
    }

    const columns = TABLE_COLUMNS[table];
    const placeholders = columns.map((_, idx) => `$${idx + 1}`).join(', ');
    const updateCols = columns.filter((c) => c !== 'id' && c !== 'user_id');
    const setClause = updateCols
      .map((col) => `${col} = EXCLUDED.${col}`)
      .join(', ');
    const values = columns.map((col) => {
      if (col === 'user_id') return userId;
      if (col === 'server_updated_at') return serverNowIso;
      const val = rawRow[col];
      return val === undefined ? null : val;
    });

    const result = await client.query(
      `INSERT INTO ${table} (${columns.join(', ')}) VALUES (${placeholders})
       ON CONFLICT (id) DO UPDATE SET ${setClause}
       WHERE ${table}.user_id = EXCLUDED.user_id`,
      values,
    );

    if (result.rowCount === 0) {
      throw new ForbiddenError(
        `Row ownership violation on table "${table}".`,
      );
    }
    return true;
  }
}

module.exports = { PostgresAdapter, normalizePgRow, sanitizePgConnectionString };
