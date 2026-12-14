import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/db/earnwell_schema.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('EarnWellDatabase Schema v1', () {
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
  });
}
