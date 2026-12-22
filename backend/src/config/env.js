const path = require('node:path');
const { z } = require('zod');

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().min(1).max(65535).default(3011),
  TZ: z.string().default('Asia/Manila'),
  DB_DRIVER: z.enum(['sqlite', 'postgres']).optional(),
  SQLITE_PATH: z.string().optional(),
  DATABASE_URL: z.string().optional().default(''),
  POSTGRES_PRISMA_URL: z.string().optional().default(''),
  POSTGRES_URL: z.string().optional().default(''),
  JWT_SECRET: z.string().optional().default(''),
  TOKEN_VERSION: z.coerce.number().int().min(1).default(1),
  INVITE_CODE: z.string().optional().default(''),
  CORS_ORIGIN: z.string().optional().default(''),
  BCRYPT_ROUNDS: z.coerce.number().int().min(8).max(14).optional(),
});

const DEV_FALLBACK_JWT_SECRET =
  'earnwell-local-dev-only-secret-change-in-production-32chars';

/**
 * Loads and validates backend configuration using strict Zod parsing.
 * Fails fast in production if JWT_SECRET or DATABASE_URL is missing/weak.
 */
function loadEnv(overrides = {}) {
  const merged = { ...process.env, ...overrides };
  const parsed = envSchema.parse(merged);

  const databaseUrl =
    parsed.DATABASE_URL.trim() ||
    parsed.POSTGRES_PRISMA_URL.trim() ||
    parsed.POSTGRES_URL.trim();

  const dbDriver =
    parsed.DB_DRIVER || (databaseUrl ? 'postgres' : 'sqlite');

  const jwtSecret = parsed.JWT_SECRET.trim() ||
    (parsed.NODE_ENV === 'production' ? '' : DEV_FALLBACK_JWT_SECRET);

  if (jwtSecret.length < 32) {
    throw new Error(
      'JWT_SECRET must be set to at least 32 characters in production.',
    );
  }

  if (dbDriver === 'postgres' && !databaseUrl) {
    throw new Error(
      'DATABASE_URL (or POSTGRES_PRISMA_URL / POSTGRES_URL) is required when DB_DRIVER=postgres.',
    );
  }

  const sqlitePath = parsed.SQLITE_PATH
    ? path.resolve(parsed.SQLITE_PATH)
    : path.resolve(process.cwd(), 'backend', 'data', 'earnwell.db');

  const corsOrigins = parsed.CORS_ORIGIN
    ? parsed.CORS_ORIGIN.split(',')
        .map((s) => s.trim())
        .filter(Boolean)
    : [];

  const bcryptRounds =
    parsed.BCRYPT_ROUNDS ?? (parsed.NODE_ENV === 'test' ? 10 : 12);

  return Object.freeze({
    nodeEnv: parsed.NODE_ENV,
    isProduction: parsed.NODE_ENV === 'production',
    port: parsed.PORT,
    tz: parsed.TZ || 'Asia/Manila',
    dbDriver,
    sqlitePath,
    databaseUrl,
    jwtSecret,
    tokenVersion: parsed.TOKEN_VERSION,
    inviteCode: parsed.INVITE_CODE.trim(),
    corsOrigins,
    bcryptRounds,
  });
}

module.exports = { loadEnv };
