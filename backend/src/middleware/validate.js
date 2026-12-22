const { z } = require('zod');
const { BadRequestError } = require('../utils/errors');

const idString = z.string().trim().min(1).max(80);
const nonNegInt = z.number().int().min(0).max(9_000_000_000_000);
const posInt = z.number().int().min(1).max(9_000_000_000_000);
const boolInt = z.union([z.literal(0), z.literal(1), z.boolean()]).transform((v) => (v === true || v === 1 ? 1 : 0));
const isoString = z.string().trim().min(10).max(64);
const ymdString = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
const nullableIso = isoString.nullable().optional().transform((v) => v ?? null);
const nullableStr = (max = 500) =>
  z.string().max(max).nullable().optional().transform((v) => v ?? null);

const registerSchema = z
  .object({
    email: z.string().trim().toLowerCase().email().max(254),
    password: z.string().min(8).max(128),
    display_name: z.string().trim().min(1).max(80).optional(),
    currency_code: z
      .string()
      .trim()
      .toUpperCase()
      .regex(/^[A-Z]{3}$/)
      .optional()
      .default('PHP'),
    invite_code: z.string().trim().max(128).optional(),
  })
  .strip();

const loginSchema = z
  .object({
    email: z.string().trim().toLowerCase().email().max(254),
    password: z.string().min(1).max(128),
  })
  .strip();

const telemetrySchema = z
  .object({
    source: z.enum(['mobile', 'backend']).default('mobile'),
    level: z.enum(['debug', 'info', 'warn', 'error']).default('info'),
    code: z.string().trim().min(1).max(80),
    message: z.string().trim().min(1).max(1000),
    metadata: z.record(z.unknown()).optional(),
  })
  .strip();

const recurringItemRowSchema = z
  .object({
    id: idString,
    name: z.string().trim().min(1).max(120),
    item_type: z.enum([
      'salary_deduction',
      'manual_bill',
      'manual_loan',
      'flexible_loan',
    ]),
    amount_centavos: nonNegInt,
    due_day: z.number().int().min(1).max(31).nullable().optional().transform((v) => v ?? null),
    total_installments: posInt.nullable().optional().transform((v) => v ?? null),
    paid_installments: nonNegInt.optional().default(0),
    is_active: boolInt.optional().default(1),
    billing_frequency: z
      .enum(['monthly', 'per_payday', 'flexible'])
      .optional()
      .default('monthly'),
    principal_centavos: posInt.nullable().optional().transform((v) => v ?? null),
    paid_centavos: nonNegInt.optional().default(0),
    priority: z.number().int().min(0).max(10000).optional().default(1),
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const paydayCycleRowSchema = z
  .object({
    id: idString,
    cycle_label: z.string().trim().min(1).max(120),
    cadence: z.enum(['semi_monthly', 'monthly', 'biweekly', 'weekly']),
    start_date: ymdString,
    next_payday_date: ymdString,
    net_income_centavos: nonNegInt,
    bills_reserved_centavos: nonNegInt.optional().default(0),
    needs_pct: z.number().int().min(0).max(100).optional().default(50),
    wants_pct: z.number().int().min(0).max(100).optional().default(30),
    savings_pct: z.number().int().min(0).max(100).optional().default(20),
    fun_wants_pct: z.number().int().min(0).max(100).optional().default(50),
    needs_budget_centavos: nonNegInt.optional().default(0),
    fun_budget_centavos: nonNegInt.optional().default(0),
    bucket_budget_centavos: nonNegInt.optional().default(0),
    savings_budget_centavos: nonNegInt.optional().default(0),
    unassigned_savings_centavos: nonNegInt.optional().default(0),
    rollover_centavos: nonNegInt.optional().default(0),
    status: z.enum(['active', 'closed']).optional().default('active'),
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const savingsGoalRowSchema = z
  .object({
    id: idString,
    name: z.string().trim().min(1).max(120),
    goal_type: z.enum(['emergency', 'sinking', 'investment', 'custom']),
    target_centavos: posInt.nullable().optional().transform((v) => v ?? null),
    current_centavos: nonNegInt.optional().default(0),
    target_date: ymdString.nullable().optional().transform((v) => v ?? null),
    allocation_weight: z.number().int().min(0).max(10000).optional().default(100),
    is_active: boolInt.optional().default(1),
    sort_order: z.number().int().min(0).max(10000).optional().default(0),
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

// Note: `local_image_path` is intentionally absent so Zod `.strip()` drops it automatically.
const bucketListItemRowSchema = z
  .object({
    id: idString,
    title: z.string().trim().min(1).max(160),
    item_type: z.enum(['item', 'travel']),
    target_centavos: posInt,
    funded_centavos: nonNegInt.optional().default(0),
    priority: z.number().int().min(0).max(10000).optional().default(1),
    target_date: ymdString.nullable().optional().transform((v) => v ?? null),
    reference_url: nullableStr(500),
    cooling_off_until: ymdString.nullable().optional().transform((v) => v ?? null),
    status: z
      .enum(['active', 'ready', 'purchased', 'archived'])
      .optional()
      .default('active'),
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const keywordRuleRowSchema = z
  .object({
    id: idString,
    keyword: z.string().trim().toLowerCase().min(1).max(80),
    bucket: z.enum(['needs', 'fun_money']),
    category: z.string().trim().min(1).max(80),
    hit_count: nonNegInt.optional().default(1),
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const incomeEntryRowSchema = z
  .object({
    id: idString,
    cycle_id: idString,
    title: z.string().trim().min(1).max(160),
    source_type: z.enum(['salary', 'extra']),
    amount_centavos: nonNegInt,
    allocation_mode: z.enum([
      'standard',
      'savings_only',
      'custom',
      'flexible_loan',
    ]),
    received_at: isoString,
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const recurringPaymentRowSchema = z
  .object({
    id: idString,
    cycle_id: idString,
    recurring_item_id: idString,
    amount_centavos: nonNegInt,
    status: z.enum(['paid', 'deferred']),
    paid_at: nullableIso,
    note: nullableStr(300),
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const savingsTransactionRowSchema = z
  .object({
    id: idString,
    goal_id: idString.nullable().optional().transform((v) => v ?? null),
    cycle_id: idString.nullable().optional().transform((v) => v ?? null),
    tx_type: z.enum([
      'payday_split',
      'sweep',
      'manual_deposit',
      'withdrawal',
      'deficit_cover',
    ]),
    amount_centavos: nonNegInt,
    note: nullableStr(300),
    tx_date: isoString,
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const expenseRowSchema = z
  .object({
    id: idString,
    cycle_id: idString,
    bucket_list_item_id: idString.nullable().optional().transform((v) => v ?? null),
    bucket: z.enum(['needs', 'fun_money', 'bucket_list']),
    category: z.string().trim().min(1).max(80),
    note: nullableStr(300),
    amount_centavos: nonNegInt,
    spent_at: isoString,
    updated_at: isoString,
    deleted_at: nullableIso,
  })
  .strip();

const syncSchema = z
  .object({
    since: isoString.nullable().optional().default(null),
    changes: z
      .object({
        recurring_items: z.array(recurringItemRowSchema).max(500).optional().default([]),
        payday_cycles: z.array(paydayCycleRowSchema).max(500).optional().default([]),
        savings_goals: z.array(savingsGoalRowSchema).max(500).optional().default([]),
        bucket_list_items: z.array(bucketListItemRowSchema).max(500).optional().default([]),
        keyword_rules: z.array(keywordRuleRowSchema).max(500).optional().default([]),
        income_entries: z.array(incomeEntryRowSchema).max(500).optional().default([]),
        recurring_payments: z.array(recurringPaymentRowSchema).max(500).optional().default([]),
        savings_transactions: z.array(savingsTransactionRowSchema).max(1000).optional().default([]),
        expenses: z.array(expenseRowSchema).max(2000).optional().default([]),
      })
      .strip()
      .optional()
      .default({}),
  })
  .strip();

function validateBody(schema) {
  return function validationMiddleware(req, _res, next) {
    const result = schema.safeParse(req.body ?? {});
    if (!result.success) {
      return next(
        new BadRequestError(
          'Request validation failed.',
          result.error.issues.map((issue) => ({
            path: issue.path.join('.'),
            message: issue.message,
          })),
        ),
      );
    }
    req.validatedBody = result.data;
    return next();
  };
}

module.exports = {
  registerSchema,
  loginSchema,
  telemetrySchema,
  syncSchema,
  validateBody,
};
