/// SQLite v1 schema definitions and sync table ordering for EarnWell.
library;

const int earnWellSchemaVersion = 1;
const String localOwnerUserId = 'local_owner';

/// Topological parent-before-child ordering for delta sync and local claim.
const List<String> syncedTableNames = <String>[
  'recurring_items',
  'payday_cycles',
  'savings_goals',
  'bucket_list_items',
  'keyword_rules',
  'income_entries',
  'recurring_payments',
  'savings_transactions',
  'expenses',
];

/// Returns all DDL statements required to initialize SQLite schema v1.
List<String> get createTableStatements => <String>[
      '''
CREATE TABLE users (
  id TEXT PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  display_name TEXT,
  password_hash TEXT NOT NULL,
  token_version INTEGER NOT NULL DEFAULT 1,
  currency_code TEXT NOT NULL DEFAULT 'PHP',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)
''',
      '''
CREATE TABLE recurring_items (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  name TEXT NOT NULL,
  item_type TEXT NOT NULL CHECK (item_type IN ('salary_deduction', 'manual_bill', 'manual_loan')),
  amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
  due_day INTEGER CHECK (due_day IS NULL OR (due_day >= 1 AND due_day <= 31)),
  total_installments INTEGER CHECK (total_installments IS NULL OR total_installments > 0),
  paid_installments INTEGER NOT NULL DEFAULT 0 CHECK (paid_installments >= 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean'))
)
''',
      '''
CREATE TABLE payday_cycles (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  cycle_label TEXT NOT NULL,
  cadence TEXT NOT NULL CHECK (cadence IN ('semi_monthly', 'monthly', 'biweekly', 'weekly')),
  start_date TEXT NOT NULL,
  next_payday_date TEXT NOT NULL,
  net_income_centavos INTEGER NOT NULL CHECK (net_income_centavos >= 0),
  bills_reserved_centavos INTEGER NOT NULL DEFAULT 0 CHECK (bills_reserved_centavos >= 0),
  needs_pct INTEGER NOT NULL DEFAULT 50 CHECK (needs_pct >= 0 AND needs_pct <= 100),
  wants_pct INTEGER NOT NULL DEFAULT 30 CHECK (wants_pct >= 0 AND wants_pct <= 100),
  savings_pct INTEGER NOT NULL DEFAULT 20 CHECK (savings_pct >= 0 AND savings_pct <= 100),
  fun_wants_pct INTEGER NOT NULL DEFAULT 50 CHECK (fun_wants_pct >= 0 AND fun_wants_pct <= 100),
  needs_budget_centavos INTEGER NOT NULL DEFAULT 0 CHECK (needs_budget_centavos >= 0),
  fun_budget_centavos INTEGER NOT NULL DEFAULT 0 CHECK (fun_budget_centavos >= 0),
  bucket_budget_centavos INTEGER NOT NULL DEFAULT 0 CHECK (bucket_budget_centavos >= 0),
  savings_budget_centavos INTEGER NOT NULL DEFAULT 0 CHECK (savings_budget_centavos >= 0),
  unassigned_savings_centavos INTEGER NOT NULL DEFAULT 0 CHECK (unassigned_savings_centavos >= 0),
  rollover_centavos INTEGER NOT NULL DEFAULT 0 CHECK (rollover_centavos >= 0),
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'closed')),
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean'))
)
''',
      '''
CREATE TABLE income_entries (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  cycle_id TEXT NOT NULL,
  title TEXT NOT NULL,
  source_type TEXT NOT NULL CHECK (source_type IN ('salary', 'extra')),
  amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
  allocation_mode TEXT NOT NULL CHECK (allocation_mode IN ('standard', 'savings_only', 'custom')),
  received_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
  FOREIGN KEY (cycle_id) REFERENCES payday_cycles (id) ON DELETE CASCADE
)
''',
      '''
CREATE TABLE recurring_payments (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  cycle_id TEXT NOT NULL,
  recurring_item_id TEXT NOT NULL,
  amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
  status TEXT NOT NULL CHECK (status IN ('paid', 'deferred')),
  paid_at TEXT,
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
  FOREIGN KEY (cycle_id) REFERENCES payday_cycles (id) ON DELETE CASCADE,
  FOREIGN KEY (recurring_item_id) REFERENCES recurring_items (id) ON DELETE CASCADE
)
''',
      '''
CREATE TABLE savings_goals (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  name TEXT NOT NULL,
  goal_type TEXT NOT NULL CHECK (goal_type IN ('emergency', 'sinking', 'investment', 'custom')),
  target_centavos INTEGER CHECK (target_centavos IS NULL OR target_centavos > 0),
  current_centavos INTEGER NOT NULL DEFAULT 0 CHECK (current_centavos >= 0),
  target_date TEXT,
  allocation_weight INTEGER NOT NULL DEFAULT 100 CHECK (allocation_weight >= 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  sort_order INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean'))
)
''',
      '''
CREATE TABLE savings_transactions (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  goal_id TEXT,
  cycle_id TEXT,
  tx_type TEXT NOT NULL CHECK (tx_type IN ('payday_split', 'sweep', 'manual_deposit', 'withdrawal', 'deficit_cover')),
  amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
  note TEXT,
  tx_date TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
  FOREIGN KEY (goal_id) REFERENCES savings_goals (id) ON DELETE SET NULL,
  FOREIGN KEY (cycle_id) REFERENCES payday_cycles (id) ON DELETE SET NULL
)
''',
      '''
CREATE TABLE bucket_list_items (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  title TEXT NOT NULL,
  item_type TEXT NOT NULL CHECK (item_type IN ('item', 'travel')),
  target_centavos INTEGER NOT NULL CHECK (target_centavos > 0),
  funded_centavos INTEGER NOT NULL DEFAULT 0 CHECK (funded_centavos >= 0),
  priority INTEGER NOT NULL DEFAULT 1,
  target_date TEXT,
  reference_url TEXT,
  local_image_path TEXT,
  cooling_off_until TEXT,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'ready', 'purchased', 'archived')),
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean'))
)
''',
      '''
CREATE TABLE expenses (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  cycle_id TEXT NOT NULL,
  bucket_list_item_id TEXT,
  bucket TEXT NOT NULL CHECK (bucket IN ('needs', 'fun_money', 'bucket_list')),
  category TEXT NOT NULL,
  note TEXT,
  amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
  spent_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
  FOREIGN KEY (cycle_id) REFERENCES payday_cycles (id) ON DELETE CASCADE,
  FOREIGN KEY (bucket_list_item_id) REFERENCES bucket_list_items (id) ON DELETE SET NULL
)
''',
      '''
CREATE TABLE keyword_rules (
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL,
  keyword TEXT NOT NULL,
  bucket TEXT NOT NULL CHECK (bucket IN ('needs', 'fun_money')),
  category TEXT NOT NULL,
  hit_count INTEGER NOT NULL DEFAULT 1 CHECK (hit_count >= 0),
  updated_at TEXT NOT NULL,
  server_updated_at TEXT,
  deleted_at TEXT,
  sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
  UNIQUE (user_id, keyword)
)
''',
    ];

/// Covering indexes for daily spendable queries, goal ledgers, and sync queues.
List<String> get createIndexStatements => <String>[
      'CREATE INDEX idx_expenses_cycle_bucket_date ON expenses (cycle_id, bucket, spent_at)',
      'CREATE INDEX idx_savings_tx_goal ON savings_transactions (goal_id, tx_date)',
      'CREATE INDEX idx_keyword_rules_user_kw ON keyword_rules (user_id, keyword)',
      for (final table in syncedTableNames)
        'CREATE INDEX idx_${table}_user_sync ON $table (user_id, sync_status)',
    ];
