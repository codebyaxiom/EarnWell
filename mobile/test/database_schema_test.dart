import 'dart:io';

import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/db/earnwell_schema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('EarnWellDatabase Schema v2', () {
    late EarnWellDatabase earnWellDb;

    setUp(() {
      earnWellDb = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
    });

    tearDown(() async {
      await earnWellDb.close();
    });

    test('creates all 10 expected tables and enforces foreign keys', () async {
      final db = await earnWellDb.open();

      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
      );
      final tableNames = tables.map((row) => row['name'] as String).toSet();

      expect(
        tableNames,
        containsAll(<String>[
          'users',
          'recurring_items',
          'payday_cycles',
          'income_entries',
          'recurring_payments',
          'savings_goals',
          'savings_transactions',
          'bucket_list_items',
          'expenses',
          'keyword_rules',
        ]),
      );
      expect(tableNames.length, 10);

      final fkPragma = await db.rawQuery('PRAGMA foreign_keys');
      expect(fkPragma.first['foreign_keys'], 1);

      // Inserting an expense pointing to a missing payday_cycle must fail FK check.
      await expectLater(
        () => db.insert('expenses', <String, Object?>{
          'id': 'exp-invalid-fk',
          'user_id': localOwnerUserId,
          'cycle_id': 'nonexistent-cycle',
          'bucket': 'needs',
          'category': 'Food',
          'amount_centavos': 15000,
          'spent_at': '2026-12-14T12:00:00.000+08:00',
          'updated_at': '2026-12-14T12:00:00.000+08:00',
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('seeds default 3 savings goals and starter keyword rules idempotently', () async {
      final db = await earnWellDb.open();

      final initialGoals = await db.query('savings_goals', orderBy: 'sort_order ASC');
      final initialRules = await db.query('keyword_rules');
      expect(initialGoals.length, 3);
      expect(
        initialGoals.map((g) => g['name']).toList(),
        <String>['Emergency Fund', 'Sinking Fund', 'Long-Term Savings'],
      );
      expect(initialRules.length, greaterThanOrEqualTo(25));

      // Re-seeding must not duplicate rows.
      await earnWellDb.seedDefaults(db);
      final afterGoals = await db.query('savings_goals');
      final afterRules = await db.query('keyword_rules');
      expect(afterGoals.length, 3);
      expect(afterRules.length, initialRules.length);
    });

    test('claimLocalOwnerRecords atomically migrates local_owner rows and marks dirty', () async {
      final db = await earnWellDb.open();
      const now = '2026-12-14T20:00:00.000+08:00';

      // Mark seeded records clean first to verify claim flips them back to dirty.
      await db.update('savings_goals', <String, Object?>{'sync_status': 'clean'});
      await db.update('keyword_rules', <String, Object?>{'sync_status': 'clean'});

      await db.insert('payday_cycles', <String, Object?>{
        'id': 'cycle-1',
        'user_id': localOwnerUserId,
        'cycle_label': 'Dec 15 Cutoff',
        'cadence': 'semi_monthly',
        'start_date': '2026-12-15',
        'next_payday_date': '2026-12-30',
        'net_income_centavos': 2000000,
        'bills_reserved_centavos': 800000,
        'needs_budget_centavos': 600000,
        'fun_budget_centavos': 180000,
        'bucket_budget_centavos': 180000,
        'savings_budget_centavos': 240000,
        'updated_at': now,
        'sync_status': 'clean',
      });

      await db.insert('expenses', <String, Object?>{
        'id': 'exp-1',
        'user_id': localOwnerUserId,
        'cycle_id': 'cycle-1',
        'bucket': 'needs',
        'category': 'Food',
        'amount_centavos': 18000,
        'spent_at': now,
        'updated_at': now,
        'sync_status': 'clean',
      });

      final claimedCount = await earnWellDb.claimLocalOwnerRecords('user-123');
      expect(claimedCount, greaterThanOrEqualTo(5));

      for (final table in syncedTableNames) {
        final remainingLocal = await db.query(
          table,
          where: 'user_id = ?',
          whereArgs: <Object?>[localOwnerUserId],
        );
        expect(
          remainingLocal,
          isEmpty,
          reason: '$table still has unclaimed local_owner rows',
        );
      }

      final claimedCycle = await db.query(
        'payday_cycles',
        where: 'id = ?',
        whereArgs: <Object?>['cycle-1'],
      );
      expect(claimedCycle.single['user_id'], 'user-123');
      expect(claimedCycle.single['sync_status'], 'dirty');

      final claimedExpense = await db.query(
        'expenses',
        where: 'id = ?',
        whereArgs: <Object?>['exp-1'],
      );
      expect(claimedExpense.single['user_id'], 'user-123');
      expect(claimedExpense.single['sync_status'], 'dirty');
    });

    test('migrates existing SQLite v1 database to v2 preserving rows and FK integrity', () async {
      final tempDir = Directory.systemTemp.createTempSync('earnwell_v1_v2_');
      final dbPath = p.join(tempDir.path, 'earnwell_upgrade.db');
      EarnWellDatabase? upgradedDb;

      addTearDown(() async {
        await upgradedDb?.close();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      const now = '2026-12-15T08:00:00.000+08:00';
      final rawV1 = await databaseFactoryFfiNoIsolate.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE users (
                id TEXT PRIMARY KEY, email TEXT NOT NULL UNIQUE, display_name TEXT,
                password_hash TEXT NOT NULL, token_version INTEGER NOT NULL DEFAULT 1,
                currency_code TEXT NOT NULL DEFAULT 'PHP', created_at TEXT NOT NULL, updated_at TEXT NOT NULL
              )
            ''');
            await db.execute('''
              CREATE TABLE recurring_items (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, name TEXT NOT NULL,
                item_type TEXT NOT NULL CHECK (item_type IN ('salary_deduction', 'manual_bill', 'manual_loan')),
                amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
                due_day INTEGER CHECK (due_day IS NULL OR (due_day >= 1 AND due_day <= 31)),
                total_installments INTEGER CHECK (total_installments IS NULL OR total_installments > 0),
                paid_installments INTEGER NOT NULL DEFAULT 0 CHECK (paid_installments >= 0),
                is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
                updated_at TEXT NOT NULL, server_updated_at TEXT, deleted_at TEXT,
                sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean'))
              )
            ''');
            await db.execute('''
              CREATE TABLE payday_cycles (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, cycle_label TEXT NOT NULL,
                cadence TEXT NOT NULL CHECK (cadence IN ('semi_monthly', 'monthly', 'biweekly', 'weekly')),
                start_date TEXT NOT NULL, next_payday_date TEXT NOT NULL,
                net_income_centavos INTEGER NOT NULL CHECK (net_income_centavos >= 0),
                bills_reserved_centavos INTEGER NOT NULL DEFAULT 0, needs_pct INTEGER NOT NULL DEFAULT 50,
                wants_pct INTEGER NOT NULL DEFAULT 30, savings_pct INTEGER NOT NULL DEFAULT 20,
                fun_wants_pct INTEGER NOT NULL DEFAULT 50, needs_budget_centavos INTEGER NOT NULL DEFAULT 0,
                fun_budget_centavos INTEGER NOT NULL DEFAULT 0, bucket_budget_centavos INTEGER NOT NULL DEFAULT 0,
                savings_budget_centavos INTEGER NOT NULL DEFAULT 0, unassigned_savings_centavos INTEGER NOT NULL DEFAULT 0,
                rollover_centavos INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'active',
                updated_at TEXT NOT NULL, server_updated_at TEXT, deleted_at TEXT,
                sync_status TEXT NOT NULL DEFAULT 'dirty'
              )
            ''');
            await db.execute('''
              CREATE TABLE income_entries (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, cycle_id TEXT NOT NULL,
                title TEXT NOT NULL, source_type TEXT NOT NULL CHECK (source_type IN ('salary', 'extra')),
                amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
                allocation_mode TEXT NOT NULL CHECK (allocation_mode IN ('standard', 'savings_only', 'custom')),
                received_at TEXT NOT NULL, updated_at TEXT NOT NULL, server_updated_at TEXT, deleted_at TEXT,
                sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
                FOREIGN KEY (cycle_id) REFERENCES payday_cycles (id) ON DELETE CASCADE
              )
            ''');
            await db.execute('''
              CREATE TABLE recurring_payments (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, cycle_id TEXT NOT NULL,
                recurring_item_id TEXT NOT NULL, amount_centavos INTEGER NOT NULL CHECK (amount_centavos >= 0),
                status TEXT NOT NULL CHECK (status IN ('paid', 'deferred')), paid_at TEXT,
                updated_at TEXT NOT NULL, server_updated_at TEXT, deleted_at TEXT,
                sync_status TEXT NOT NULL DEFAULT 'dirty' CHECK (sync_status IN ('dirty', 'clean')),
                FOREIGN KEY (cycle_id) REFERENCES payday_cycles (id) ON DELETE CASCADE,
                FOREIGN KEY (recurring_item_id) REFERENCES recurring_items (id) ON DELETE CASCADE
              )
            ''');
            await db.execute('''
              CREATE TABLE savings_goals (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, name TEXT NOT NULL, goal_type TEXT NOT NULL,
                target_centavos INTEGER, current_centavos INTEGER NOT NULL DEFAULT 0, target_date TEXT,
                allocation_weight INTEGER NOT NULL DEFAULT 100, is_active INTEGER NOT NULL DEFAULT 1,
                sort_order INTEGER NOT NULL DEFAULT 0, updated_at TEXT NOT NULL, server_updated_at TEXT,
                deleted_at TEXT, sync_status TEXT NOT NULL DEFAULT 'dirty'
              )
            ''');
            await db.execute('''
              CREATE TABLE savings_transactions (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, goal_id TEXT, cycle_id TEXT,
                tx_type TEXT NOT NULL, amount_centavos INTEGER NOT NULL, note TEXT, tx_date TEXT NOT NULL,
                updated_at TEXT NOT NULL, server_updated_at TEXT, deleted_at TEXT, sync_status TEXT NOT NULL DEFAULT 'dirty'
              )
            ''');
            await db.execute('''
              CREATE TABLE bucket_list_items (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, title TEXT NOT NULL, item_type TEXT NOT NULL,
                target_centavos INTEGER NOT NULL, funded_centavos INTEGER NOT NULL DEFAULT 0, priority INTEGER NOT NULL DEFAULT 1,
                target_date TEXT, reference_url TEXT, local_image_path TEXT, cooling_off_until TEXT,
                status TEXT NOT NULL DEFAULT 'active', updated_at TEXT NOT NULL, server_updated_at TEXT,
                deleted_at TEXT, sync_status TEXT NOT NULL DEFAULT 'dirty'
              )
            ''');
            await db.execute('''
              CREATE TABLE expenses (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, cycle_id TEXT NOT NULL, bucket_list_item_id TEXT,
                bucket TEXT NOT NULL, category TEXT NOT NULL, note TEXT, amount_centavos INTEGER NOT NULL,
                spent_at TEXT NOT NULL, updated_at TEXT NOT NULL, server_updated_at TEXT, deleted_at TEXT,
                sync_status TEXT NOT NULL DEFAULT 'dirty'
              )
            ''');
            await db.execute('''
              CREATE TABLE keyword_rules (
                id TEXT PRIMARY KEY, user_id TEXT NOT NULL, keyword TEXT NOT NULL, bucket TEXT NOT NULL,
                category TEXT NOT NULL, hit_count INTEGER NOT NULL DEFAULT 1, updated_at TEXT NOT NULL,
                server_updated_at TEXT, deleted_at TEXT, sync_status TEXT NOT NULL DEFAULT 'dirty',
                UNIQUE (user_id, keyword)
              )
            ''');
          },
        ),
      );

      await rawV1.insert('payday_cycles', <String, Object?>{
        'id': 'c1',
        'user_id': localOwnerUserId,
        'cycle_label': 'Dec 15 Cutoff',
        'cadence': 'semi_monthly',
        'start_date': '2026-12-15',
        'next_payday_date': '2026-12-30',
        'net_income_centavos': 2000000,
        'updated_at': now,
      });
      await rawV1.insert('recurring_items', <String, Object?>{
        'id': 'r1',
        'user_id': localOwnerUserId,
        'name': 'Home Credit',
        'item_type': 'manual_loan',
        'amount_centavos': 250000,
        'due_day': 20,
        'total_installments': 6,
        'paid_installments': 1,
        'is_active': 1,
        'updated_at': now,
      });
      await rawV1.insert('recurring_payments', <String, Object?>{
        'id': 'rp1',
        'user_id': localOwnerUserId,
        'cycle_id': 'c1',
        'recurring_item_id': 'r1',
        'amount_centavos': 250000,
        'status': 'paid',
        'paid_at': now,
        'updated_at': now,
      });
      await rawV1.insert('income_entries', <String, Object?>{
        'id': 'inc1',
        'user_id': localOwnerUserId,
        'cycle_id': 'c1',
        'title': 'Dec 15 Salary',
        'source_type': 'salary',
        'amount_centavos': 2000000,
        'allocation_mode': 'standard',
        'received_at': now,
        'updated_at': now,
      });
      await rawV1.close();

      upgradedDb = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: dbPath,
      );
      final db = await upgradedDb.open();

      final fkPragma = await db.rawQuery('PRAGMA foreign_keys');
      expect(fkPragma.first['foreign_keys'], 1);
      final fkViolations = await db.rawQuery('PRAGMA foreign_key_check');
      expect(fkViolations, isEmpty);

      final items = await db.query('recurring_items');
      expect(items.single['name'], 'Home Credit');
      expect(items.single['billing_frequency'], 'monthly');
      expect(items.single['paid_centavos'], 0);

      // Verify v2 CHECK constraints accept flexible_loan and flexible_loan mode.
      await db.insert('recurring_items', <String, Object?>{
        'id': 'flex-1',
        'user_id': localOwnerUserId,
        'name': 'Mom',
        'item_type': 'flexible_loan',
        'amount_centavos': 0,
        'billing_frequency': 'flexible',
        'principal_centavos': 1000000,
        'paid_centavos': 0,
        'priority': 1,
        'updated_at': now,
      });
      await db.insert('income_entries', <String, Object?>{
        'id': 'inc2',
        'user_id': localOwnerUserId,
        'cycle_id': 'c1',
        'title': 'Freelance',
        'source_type': 'extra',
        'amount_centavos': 200000,
        'allocation_mode': 'flexible_loan',
        'received_at': now,
        'updated_at': now,
      });
    });
  });
}
