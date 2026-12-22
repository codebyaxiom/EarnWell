const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { describe, it, before, after } = require('node:test');

const { loadEnv } = require('../src/config/env');
const { createRepository } = require('../src/db/repository');
const { createApp } = require('../src/app');

const TEST_PORT = 3111;
const INVITE_CODE = 'EARNWELL-SOLO-2026';
const TEST_JWT_SECRET = 'test-only-jwt-secret-with-more-than-32-chars-ok';
const BASE_URL = `http://127.0.0.1:${TEST_PORT}`;

async function apiRequest(route, { method = 'GET', body, token, headers = {} } = {}) {
  const reqHeaders = { ...headers };
  if (body !== undefined) {
    reqHeaders['Content-Type'] = 'application/json';
  }
  if (token) {
    reqHeaders.Authorization = `Bearer ${token}`;
  }
  const res = await fetch(`${BASE_URL}${route}`, {
    method,
    headers: reqHeaders,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const json = await res.json();
  return { status: res.status, headers: res.headers, body: json };
}

describe('EarnWell Phase 4 Backend E2E & 7 Doors Security (port 3111)', () => {
  let tempDir;
  let repo;
  let server;
  let config;

  let userAToken;
  let userAId;
  let userBToken;
  let userBId;

  before(async () => {
    tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'earnwell-api-e2e-'));
    const sqlitePath = path.join(tempDir, 'earnwell_test.db');

    config = loadEnv({
      NODE_ENV: 'test',
      PORT: String(TEST_PORT),
      DB_DRIVER: 'sqlite',
      SQLITE_PATH: sqlitePath,
      JWT_SECRET: TEST_JWT_SECRET,
      TOKEN_VERSION: '1',
      INVITE_CODE,
      BCRYPT_ROUNDS: '10',
    });

    repo = createRepository(config);
    await repo.init();

    const app = createApp({ config, repo });
    await new Promise((resolve) => {
      server = app.listen(TEST_PORT, '127.0.0.1', resolve);
    });
  });

  after(async () => {
    if (server) {
      await new Promise((resolve) => server.close(resolve));
    }
    if (repo) {
      await repo.close();
    }
    if (tempDir && fs.existsSync(tempDir)) {
      try {
        fs.rmSync(tempDir, { recursive: true, force: true });
      } catch {
        // Ignore transient Windows file handle release timing on WAL files.
      }
    }
  });

  it('GET /api/system/health returns healthy metrics anchored to Asia/Manila', async () => {
    const res = await apiRequest('/api/system/health');
    assert.equal(res.status, 200);
    assert.equal(res.body.status, 'healthy');
    assert.equal(typeof res.body.uptime, 'number');
    assert.equal(typeof res.body.db_read_ms, 'number');
    assert.equal(typeof res.body.db_write_ms, 'number');
    assert.equal(typeof res.body.memory.rss_mb, 'number');
    assert.match(res.body.timestamp_manila, /\+08:00$/);
  });

  it('GET /api/auth/config advertises invite gate without leaking secret', async () => {
    const res = await apiRequest('/api/auth/config');
    assert.equal(res.status, 200);
    assert.equal(res.body.invite_code_required, true);
    assert.equal(res.body.timezone, 'Asia/Manila');
    assert.equal(JSON.stringify(res.body).includes(INVITE_CODE), false);
  });

  it('POST /api/auth/register enforces INVITE_CODE, strips mass assignment, hashes password, and blocks duplicates', async () => {
    // Missing invite code -> 403
    const noInvite = await apiRequest('/api/auth/register', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.1' },
      body: { email: 'alice@example.com', password: 'StrongPassword123!' },
    });
    assert.equal(noInvite.status, 403);

    // Wrong invite code -> 403
    const badInvite = await apiRequest('/api/auth/register', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.1' },
      body: {
        email: 'alice@example.com',
        password: 'StrongPassword123!',
        invite_code: 'WRONG-CODE',
      },
    });
    assert.equal(badInvite.status, 403);

    // Valid register with attempted mass assignment fields (`token_version`, `role`, `id`).
    const okA = await apiRequest('/api/auth/register', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.1' },
      body: {
        id: 'spoofed-id',
        role: 'admin',
        token_version: 99,
        email: 'Alice@Example.com',
        password: 'StrongPassword123!',
        display_name: 'Alice',
        currency_code: 'PHP',
        invite_code: INVITE_CODE,
      },
    });
    assert.equal(okA.status, 201);
    assert.ok(okA.body.token);
    assert.equal(okA.body.user.email, 'alice@example.com');
    assert.notEqual(okA.body.user.id, 'spoofed-id');
    assert.equal('password_hash' in okA.body.user, false);
    assert.equal('role' in okA.body.user, false);
    userAToken = okA.body.token;
    userAId = okA.body.user.id;

    // Confirm bcrypt hash stored in DB (never plaintext) and token_version stayed 1.
    const storedUser = await repo.findUserByEmail('alice@example.com');
    assert.match(storedUser.password_hash, /^\$2[aby]\$/);
    assert.notEqual(storedUser.password_hash, 'StrongPassword123!');
    assert.equal(storedUser.token_version, 1);

    // Duplicate email -> 409
    const dup = await apiRequest('/api/auth/register', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.1' },
      body: {
        email: 'alice@example.com',
        password: 'AnotherPassword123!',
        invite_code: INVITE_CODE,
      },
    });
    assert.equal(dup.status, 409);

    // Register User B on separate client IP.
    const okB = await apiRequest('/api/auth/register', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.2' },
      body: {
        email: 'bob@example.com',
        password: 'BobPassword123!',
        display_name: 'Bob',
        invite_code: INVITE_CODE,
      },
    });
    assert.equal(okB.status, 201);
    userBToken = okB.body.token;
    userBId = okB.body.user.id;
  });

  it('POST /api/auth/login & GET /api/auth/me reject invalid credentials and revoked token_version', async () => {
    const badLogin = await apiRequest('/api/auth/login', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.3' },
      body: { email: 'alice@example.com', password: 'WrongPassword' },
    });
    assert.equal(badLogin.status, 401);

    const okLogin = await apiRequest('/api/auth/login', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.3' },
      body: { email: 'alice@example.com', password: 'StrongPassword123!' },
    });
    assert.equal(okLogin.status, 200);
    assert.equal(okLogin.body.user.id, userAId);

    const me = await apiRequest('/api/auth/me', { token: userAToken });
    assert.equal(me.status, 200);
    assert.equal(me.body.user.email, 'alice@example.com');

    const badJwt = await apiRequest('/api/auth/me', { token: `${userAToken}x` });
    assert.equal(badJwt.status, 401);

    // Register User C, bump token_version, confirm token instantly rejected.
    const userC = await apiRequest('/api/auth/register', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '10.0.0.4' },
      body: {
        email: 'charlie@example.com',
        password: 'CharliePassword123!',
        invite_code: INVITE_CODE,
      },
    });
    assert.equal(userC.status, 201);
    await repo.bumpUserTokenVersion(userC.body.user.id, '2026-12-22T21:00:00.000+08:00');
    const revoked = await apiRequest('/api/auth/me', { token: userC.body.token });
    assert.equal(revoked.status, 401);
  });

  it('POST /api/sync performs topological v2 upsert, strips local_image_path, enforces LWW, and returns soft-delete deltas', async () => {
    const sync1 = await apiRequest('/api/sync', {
      method: 'POST',
      token: userAToken,
      body: {
        since: null,
        changes: {
          recurring_items: [
            {
              id: 'rec-gloan-a',
              user_id: 'spoofed-user',
              name: 'GLoan',
              item_type: 'manual_loan',
              amount_centavos: 250000,
              due_day: 20,
              total_installments: 6,
              paid_installments: 1,
              is_active: 1,
              billing_frequency: 'monthly',
              updated_at: '2026-12-22T08:00:00.000+08:00',
              sync_status: 'dirty',
            },
            {
              id: 'rec-mom-a',
              name: 'Mom',
              item_type: 'flexible_loan',
              amount_centavos: 0,
              billing_frequency: 'flexible',
              principal_centavos: 1000000,
              paid_centavos: 250000,
              priority: 1,
              updated_at: '2026-12-22T08:00:00.000+08:00',
            },
          ],
          payday_cycles: [
            {
              id: 'cycle-a-1',
              cycle_label: 'Dec 15 Cutoff',
              cadence: 'semi_monthly',
              start_date: '2026-12-15',
              next_payday_date: '2026-12-30',
              net_income_centavos: 2000000,
              bills_reserved_centavos: 250000,
              needs_budget_centavos: 875000,
              fun_budget_centavos: 262500,
              bucket_budget_centavos: 262500,
              savings_budget_centavos: 350000,
              status: 'active',
              updated_at: '2026-12-22T08:00:00.000+08:00',
            },
          ],
          savings_goals: [
            {
              id: 'goal-a-1',
              name: 'Emergency Fund',
              goal_type: 'emergency',
              current_centavos: 350000,
              allocation_weight: 100,
              is_active: 1,
              sort_order: 1,
              updated_at: '2026-12-22T08:00:00.000+08:00',
            },
          ],
          bucket_list_items: [
            {
              id: 'bucket-a-1',
              title: 'Japan Trip',
              item_type: 'travel',
              target_centavos: 5000000,
              funded_centavos: 262500,
              priority: 1,
              local_image_path: '/data/user/0/com.axiom.earnwell/files/japan.webp',
              status: 'active',
              updated_at: '2026-12-22T08:00:00.000+08:00',
            },
          ],
          keyword_rules: [
            {
              id: 'kw-a-1',
              keyword: 'jollibee',
              bucket: 'needs',
              category: 'Food',
              hit_count: 3,
              updated_at: '2026-12-22T08:00:00.000+08:00',
            },
          ],
          income_entries: [
            {
              id: 'inc-a-1',
              cycle_id: 'cycle-a-1',
              title: 'Side gig to Mom',
              source_type: 'extra',
              amount_centavos: 250000,
              allocation_mode: 'flexible_loan',
              received_at: '2026-12-22T08:05:00.000+08:00',
              updated_at: '2026-12-22T08:05:00.000+08:00',
            },
          ],
          recurring_payments: [
            {
              id: 'rp-a-1',
              cycle_id: 'cycle-a-1',
              recurring_item_id: 'rec-mom-a',
              amount_centavos: 250000,
              status: 'paid',
              paid_at: '2026-12-22T08:05:00.000+08:00',
              note: 'Extra income chunk',
              updated_at: '2026-12-22T08:05:00.000+08:00',
            },
          ],
          savings_transactions: [
            {
              id: 'st-a-1',
              goal_id: 'goal-a-1',
              cycle_id: 'cycle-a-1',
              tx_type: 'payday_split',
              amount_centavos: 350000,
              note: 'Dec 15 split',
              tx_date: '2026-12-22T08:00:00.000+08:00',
              updated_at: '2026-12-22T08:00:00.000+08:00',
            },
          ],
          expenses: [
            {
              id: 'exp-a-1',
              cycle_id: 'cycle-a-1',
              bucket_list_item_id: null,
              bucket: 'needs',
              category: 'Food',
              note: 'Jollibee',
              amount_centavos: 18000,
              spent_at: '2026-12-22T12:00:00.000+08:00',
              updated_at: '2026-12-22T12:00:00.000+08:00',
            },
          ],
        },
      },
    });

    assert.equal(sync1.status, 200);
    assert.equal(sync1.body.accepted_counts.recurring_items, 2);
    assert.equal(sync1.body.accepted_counts.expenses, 1);

    // Server forced user_id to authenticated Alice and stripped client-only fields.
    const bucketRow = sync1.body.deltas.bucket_list_items[0];
    assert.equal('local_image_path' in bucketRow, false);
    assert.equal('sync_status' in bucketRow, false);
    assert.equal(bucketRow.user_id, userAId);

    // Verify v2 flexible loan & note persisted verbatim.
    const momRow = sync1.body.deltas.recurring_items.find((r) => r.id === 'rec-mom-a');
    assert.equal(momRow.item_type, 'flexible_loan');
    assert.equal(momRow.principal_centavos, 1000000);
    assert.equal(momRow.paid_centavos, 250000);
    assert.equal(sync1.body.deltas.recurring_payments[0].note, 'Extra income chunk');
    assert.equal(sync1.body.deltas.income_entries[0].allocation_mode, 'flexible_loan');

    // Soft-delete expense and confirm delta pull returns deleted_at when `since` is supplied.
    const sync2 = await apiRequest('/api/sync', {
      method: 'POST',
      token: userAToken,
      body: {
        since: sync1.body.server_time,
        changes: {
          expenses: [
            {
              id: 'exp-a-1',
              cycle_id: 'cycle-a-1',
              bucket: 'needs',
              category: 'Food',
              amount_centavos: 18000,
              spent_at: '2026-12-22T12:00:00.000+08:00',
              updated_at: '2026-12-22T13:00:00.000+08:00',
              deleted_at: '2026-12-22T13:00:00.000+08:00',
            },
          ],
        },
      },
    });
    assert.equal(sync2.status, 200);
    assert.equal(sync2.body.deltas.expenses.length, 1);
    assert.equal(sync2.body.deltas.expenses[0].deleted_at, '2026-12-22T13:00:00.000+08:00');
  });

  it('POST /api/sync blocks BOLA cross-user row overwrite and cross-user parent FK with atomic HTTP 403 rollback', async () => {
    // 1. User B tries to overwrite User A's cycle-a-1 AND insert a new row in the same batch.
    const overwriteAttempt = await apiRequest('/api/sync', {
      method: 'POST',
      token: userBToken,
      body: {
        since: null,
        changes: {
          recurring_items: [
            {
              id: 'rec-b-rollback-check',
              name: 'Should Not Persist',
              item_type: 'manual_bill',
              amount_centavos: 50000,
              updated_at: '2026-12-22T14:00:00.000+08:00',
            },
          ],
          payday_cycles: [
            {
              id: 'cycle-a-1',
              cycle_label: 'HIJACKED',
              cadence: 'monthly',
              start_date: '2026-12-01',
              next_payday_date: '2027-01-01',
              net_income_centavos: 100,
              updated_at: '2026-12-22T14:00:00.000+08:00',
            },
          ],
        },
      },
    });
    assert.equal(overwriteAttempt.status, 403);

    // Confirm atomic rollback: Bob's row was NOT persisted and Alice's row is intact.
    const bobSync = await apiRequest('/api/sync', {
      method: 'POST',
      token: userBToken,
      body: { since: null, changes: {} },
    });
    assert.equal(bobSync.status, 200);
    assert.equal(bobSync.body.deltas.recurring_items.length, 0);

    // 2. User B tries to attach an expense to User A's cycle_id -> 403.
    const fkSpoof = await apiRequest('/api/sync', {
      method: 'POST',
      token: userBToken,
      body: {
        since: null,
        changes: {
          expenses: [
            {
              id: 'exp-b-spoof',
              cycle_id: 'cycle-a-1',
              bucket: 'needs',
              category: 'Food',
              amount_centavos: 1000,
              spent_at: '2026-12-22T15:00:00.000+08:00',
              updated_at: '2026-12-22T15:00:00.000+08:00',
            },
          ],
        },
      },
    });
    assert.equal(fkSpoof.status, 403);
    assert.notEqual(userAId, userBId);
  });

  it('POST /api/telemetry/report accepts valid client error logs and rejects bad payloads', async () => {
    const ok = await apiRequest('/api/telemetry/report', {
      method: 'POST',
      token: userAToken,
      body: {
        source: 'mobile',
        level: 'error',
        code: 'SYNC_TIMEOUT',
        message: 'Timed out after 10s',
        metadata: { retryCount: 2 },
      },
    });
    assert.equal(ok.status, 201);
    assert.equal(ok.body.ok, true);
    assert.ok(ok.body.id);

    const bad = await apiRequest('/api/telemetry/report', {
      method: 'POST',
      body: { source: 'unknown', code: '' },
    });
    assert.equal(bad.status, 400);
  });

  it('Door 6 rate limiter returns HTTP 429 per client IP without blocking distinct clients', async () => {
    let lastStatus = 0;
    let sawRetryAfter = false;
    for (let i = 0; i < 11; i++) {
      const res = await apiRequest('/api/auth/login', {
        method: 'POST',
        headers: { 'X-Forwarded-For': '198.51.100.55' },
        body: { email: 'nobody@example.com', password: 'WrongPassword!' },
      });
      lastStatus = res.status;
      if (res.status === 429 && res.headers.get('retry-after')) {
        sawRetryAfter = true;
      }
    }
    assert.equal(lastStatus, 429);
    assert.equal(sawRetryAfter, true);

    // Distinct client IP must NOT be blocked by client A's exhausted bucket.
    const otherClient = await apiRequest('/api/auth/login', {
      method: 'POST',
      headers: { 'X-Forwarded-For': '203.0.113.77' },
      body: { email: 'alice@example.com', password: 'StrongPassword123!' },
    });
    assert.equal(otherClient.status, 200);
  });

  it('normalizePgRow converts BIGINT centavo strings to numbers and UTC Dates to +08:00 Manila ISO', () => {
    const {
      normalizePgRow,
      sanitizePgConnectionString,
    } = require('../src/db/postgresAdapter');
    const row = normalizePgRow({
      id: 'exp-1',
      amount_centavos: '2000000',
      target_centavos: null,
      spent_at: new Date('2026-12-22T16:30:00.000Z'),
      note: 'Midnight snack',
    });

    assert.strictEqual(row.amount_centavos, 2000000);
    assert.strictEqual(row.target_centavos, null);
    assert.strictEqual(row.spent_at, '2026-12-23T00:30:00.000+08:00');
    assert.strictEqual(row.note, 'Midnight snack');

    const cleaned = sanitizePgConnectionString(
      'postgres://user:pass@aws-0-ap-southeast-1.pooler.supabase.com:6543/postgres?sslmode=require&pgbouncer=true',
    );
    assert.strictEqual(cleaned.requiresSsl, true);
    assert.strictEqual(cleaned.connectionString.includes('sslmode='), false);
    assert.strictEqual(cleaned.connectionString.includes('pgbouncer=true'), true);
  });
});
