-- EarnWell Production Schema v2 (Supabase PostgreSQL)
-- Exact 1:1 parity with mobile/lib/data/db/earnwell_schema.dart (schema v2)
-- Door 3 AppSec: Row Level Security (RLS) enabled on ALL 11 tables with zero open anon policies.

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  display_name TEXT,
  password_hash TEXT NOT NULL,
  token_version INTEGER NOT NULL DEFAULT 1,
  currency_code TEXT NOT NULL DEFAULT 'PHP',
  created_at TIMESTAMPTZ NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE IF NOT EXISTS recurring_items (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  item_type TEXT NOT NULL CHECK (item_type IN ('salary_deduction', 'manual_bill', 'manual_loan', 'flexible_loan')),
  amount_centavos BIGINT NOT NULL CHECK (amount_centavos >= 0),
  due_day INTEGER CHECK (due_day IS NULL OR (due_day >= 1 AND due_day <= 31)),
  total_installments INTEGER CHECK (total_installments IS NULL OR total_installments > 0),
  paid_installments INTEGER NOT NULL DEFAULT 0 CHECK (paid_installments >= 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  billing_frequency TEXT NOT NULL DEFAULT 'monthly' CHECK (billing_frequency IN ('monthly', 'per_payday', 'flexible')),
  principal_centavos BIGINT CHECK (principal_centavos IS NULL OR principal_centavos > 0),
  paid_centavos BIGINT NOT NULL DEFAULT 0 CHECK (paid_centavos >= 0),
  priority INTEGER NOT NULL DEFAULT 1,
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS payday_cycles (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  cycle_label TEXT NOT NULL,
  cadence TEXT NOT NULL CHECK (cadence IN ('semi_monthly', 'monthly', 'biweekly', 'weekly')),
  start_date TEXT NOT NULL,
  next_payday_date TEXT NOT NULL,
  net_income_centavos BIGINT NOT NULL CHECK (net_income_centavos >= 0),
  bills_reserved_centavos BIGINT NOT NULL DEFAULT 0 CHECK (bills_reserved_centavos >= 0),
  needs_pct INTEGER NOT NULL DEFAULT 50 CHECK (needs_pct >= 0 AND needs_pct <= 100),
  wants_pct INTEGER NOT NULL DEFAULT 30 CHECK (wants_pct >= 0 AND wants_pct <= 100),
  savings_pct INTEGER NOT NULL DEFAULT 20 CHECK (savings_pct >= 0 AND savings_pct <= 100),
  fun_wants_pct INTEGER NOT NULL DEFAULT 50 CHECK (fun_wants_pct >= 0 AND fun_wants_pct <= 100),
  needs_budget_centavos BIGINT NOT NULL DEFAULT 0 CHECK (needs_budget_centavos >= 0),
  fun_budget_centavos BIGINT NOT NULL DEFAULT 0 CHECK (fun_budget_centavos >= 0),
  bucket_budget_centavos BIGINT NOT NULL DEFAULT 0 CHECK (bucket_budget_centavos >= 0),
  savings_budget_centavos BIGINT NOT NULL DEFAULT 0 CHECK (savings_budget_centavos >= 0),
  unassigned_savings_centavos BIGINT NOT NULL DEFAULT 0 CHECK (unassigned_savings_centavos >= 0),
  rollover_centavos BIGINT NOT NULL DEFAULT 0 CHECK (rollover_centavos >= 0),
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'closed')),
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS savings_goals (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  goal_type TEXT NOT NULL CHECK (goal_type IN ('emergency', 'sinking', 'investment', 'custom')),
  target_centavos BIGINT CHECK (target_centavos IS NULL OR target_centavos > 0),
  current_centavos BIGINT NOT NULL DEFAULT 0 CHECK (current_centavos >= 0),
  target_date TEXT,
  allocation_weight INTEGER NOT NULL DEFAULT 100 CHECK (allocation_weight >= 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  sort_order INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS bucket_list_items (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  item_type TEXT NOT NULL CHECK (item_type IN ('item', 'travel')),
  target_centavos BIGINT NOT NULL CHECK (target_centavos > 0),
  funded_centavos BIGINT NOT NULL DEFAULT 0 CHECK (funded_centavos >= 0),
  priority INTEGER NOT NULL DEFAULT 1,
  target_date TEXT,
  reference_url TEXT,
  cooling_off_until TEXT,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'ready', 'purchased', 'archived')),
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS keyword_rules (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  keyword TEXT NOT NULL,
  bucket TEXT NOT NULL CHECK (bucket IN ('needs', 'fun_money')),
  category TEXT NOT NULL,
  hit_count INTEGER NOT NULL DEFAULT 1 CHECK (hit_count >= 0),
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ,
  UNIQUE (user_id, keyword)
);

CREATE TABLE IF NOT EXISTS income_entries (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  cycle_id TEXT NOT NULL REFERENCES payday_cycles (id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  source_type TEXT NOT NULL CHECK (source_type IN ('salary', 'extra')),
  amount_centavos BIGINT NOT NULL CHECK (amount_centavos >= 0),
  allocation_mode TEXT NOT NULL CHECK (allocation_mode IN ('standard', 'savings_only', 'custom', 'flexible_loan')),
  received_at TIMESTAMPTZ NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS recurring_payments (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  cycle_id TEXT NOT NULL REFERENCES payday_cycles (id) ON DELETE CASCADE,
  recurring_item_id TEXT NOT NULL REFERENCES recurring_items (id) ON DELETE CASCADE,
  amount_centavos BIGINT NOT NULL CHECK (amount_centavos >= 0),
  status TEXT NOT NULL CHECK (status IN ('paid', 'deferred')),
  paid_at TIMESTAMPTZ,
  note TEXT,
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS savings_transactions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  goal_id TEXT REFERENCES savings_goals (id) ON DELETE SET NULL,
  cycle_id TEXT REFERENCES payday_cycles (id) ON DELETE SET NULL,
  tx_type TEXT NOT NULL CHECK (tx_type IN ('payday_split', 'sweep', 'manual_deposit', 'withdrawal', 'deficit_cover')),
  amount_centavos BIGINT NOT NULL CHECK (amount_centavos >= 0),
  note TEXT,
  tx_date TIMESTAMPTZ NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS expenses (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  cycle_id TEXT NOT NULL REFERENCES payday_cycles (id) ON DELETE CASCADE,
  bucket_list_item_id TEXT REFERENCES bucket_list_items (id) ON DELETE SET NULL,
  bucket TEXT NOT NULL CHECK (bucket IN ('needs', 'fun_money', 'bucket_list')),
  category TEXT NOT NULL,
  note TEXT,
  amount_centavos BIGINT NOT NULL CHECK (amount_centavos >= 0),
  spent_at TIMESTAMPTZ NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL,
  server_updated_at TIMESTAMPTZ NOT NULL,
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS telemetry_logs (
  id TEXT PRIMARY KEY,
  user_id TEXT,
  source TEXT NOT NULL CHECK (source IN ('mobile', 'backend')),
  level TEXT NOT NULL CHECK (level IN ('debug', 'info', 'warn', 'error')),
  code TEXT NOT NULL,
  message TEXT NOT NULL,
  metadata_json JSONB,
  created_at TIMESTAMPTZ NOT NULL
);

-- Composite B-tree indexes for delta sync and analytics
CREATE INDEX IF NOT EXISTS idx_recurring_items_user_server_updated ON recurring_items (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_payday_cycles_user_server_updated ON payday_cycles (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_savings_goals_user_server_updated ON savings_goals (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_bucket_list_items_user_server_updated ON bucket_list_items (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_keyword_rules_user_server_updated ON keyword_rules (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_keyword_rules_user_kw ON keyword_rules (user_id, keyword);
CREATE INDEX IF NOT EXISTS idx_income_entries_user_server_updated ON income_entries (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_recurring_payments_user_server_updated ON recurring_payments (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_savings_transactions_user_server_updated ON savings_transactions (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_expenses_user_server_updated ON expenses (user_id, server_updated_at);
CREATE INDEX IF NOT EXISTS idx_expenses_cycle_bucket_date ON expenses (cycle_id, bucket, spent_at);
CREATE INDEX IF NOT EXISTS idx_telemetry_logs_created ON telemetry_logs (created_at);

-- Enable Row Level Security (RLS) on ALL 11 tables (Door 3 AppSec).
-- Public `anon` key gets ZERO access. Server Express API connects via privileged DATABASE_URL pooler.
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE recurring_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE payday_cycles ENABLE ROW LEVEL SECURITY;
ALTER TABLE savings_goals ENABLE ROW LEVEL SECURITY;
ALTER TABLE bucket_list_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE keyword_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE income_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE recurring_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE savings_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE telemetry_logs ENABLE ROW LEVEL SECURITY;

-- Strict owner policies (defense in depth if Supabase Auth JWT is ever used directly)
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'recurring_items',
    'payday_cycles',
    'savings_goals',
    'bucket_list_items',
    'keyword_rules',
    'income_entries',
    'recurring_payments',
    'savings_transactions',
    'expenses'
  ]
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS earnwell_owner_isolation ON %I', tbl);
    EXECUTE format(
      'CREATE POLICY earnwell_owner_isolation ON %I FOR ALL USING (auth.uid()::text = user_id) WITH CHECK (auth.uid()::text = user_id)',
      tbl
    );
  END LOOP;
END $$;

DROP POLICY IF EXISTS earnwell_users_self ON users;
CREATE POLICY earnwell_users_self ON users
  FOR ALL USING (auth.uid()::text = id) WITH CHECK (auth.uid()::text = id);
