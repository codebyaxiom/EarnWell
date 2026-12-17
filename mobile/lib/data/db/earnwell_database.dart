import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/time_manila.dart';
import 'earnwell_schema.dart';

class _StarterKeywordRule {
  const _StarterKeywordRule(this.keyword, this.bucket, this.category);

  final String keyword;
  final String bucket;
  final String category;
}

const List<_StarterKeywordRule> _starterKeywordRules = <_StarterKeywordRule>[
  _StarterKeywordRule('jollibee', 'needs', 'Food'),
  _StarterKeywordRule('mcdo', 'needs', 'Food'),
  _StarterKeywordRule('chowking', 'needs', 'Food'),
  _StarterKeywordRule('mang inasal', 'needs', 'Food'),
  _StarterKeywordRule('lunch', 'needs', 'Food'),
  _StarterKeywordRule('dinner', 'needs', 'Food'),
  _StarterKeywordRule('breakfast', 'needs', 'Food'),
  _StarterKeywordRule('carinderia', 'needs', 'Food'),
  _StarterKeywordRule('grocery', 'needs', 'Groceries'),
  _StarterKeywordRule('groceries', 'needs', 'Groceries'),
  _StarterKeywordRule('palengke', 'needs', 'Groceries'),
  _StarterKeywordRule('grab', 'needs', 'Transport'),
  _StarterKeywordRule('angkas', 'needs', 'Transport'),
  _StarterKeywordRule('moveit', 'needs', 'Transport'),
  _StarterKeywordRule('jeep', 'needs', 'Transport'),
  _StarterKeywordRule('tricycle', 'needs', 'Transport'),
  _StarterKeywordRule('commute', 'needs', 'Transport'),
  _StarterKeywordRule('gas', 'needs', 'Transport'),
  _StarterKeywordRule('pharmacy', 'needs', 'Health'),
  _StarterKeywordRule('mercury', 'needs', 'Health'),
  _StarterKeywordRule('load', 'needs', 'Utilities'),
  _StarterKeywordRule('coffee', 'fun_money', 'Treats'),
  _StarterKeywordRule('milktea', 'fun_money', 'Treats'),
  _StarterKeywordRule('sb', 'fun_money', 'Treats'),
  _StarterKeywordRule('starbucks', 'fun_money', 'Treats'),
  _StarterKeywordRule('netflix', 'fun_money', 'Entertainment'),
  _StarterKeywordRule('spotify', 'fun_money', 'Entertainment'),
  _StarterKeywordRule('cinema', 'fun_money', 'Entertainment'),
  _StarterKeywordRule('shopee', 'fun_money', 'Shopping'),
  _StarterKeywordRule('lazada', 'fun_money', 'Shopping'),
];

/// Offline-first SQLite database handle for EarnWell.
///
/// Accepts injectable [databaseFactory] and [dbPath] so unit and widget tests can
/// run against `databaseFactoryFfiNoIsolate` and `inMemoryDatabasePath`.
class EarnWellDatabase {
  EarnWellDatabase({
    DatabaseFactory? databaseFactory,
    String? dbPath,
    Uuid? uuid,
  })  : _databaseFactory = databaseFactory,
        _dbPath = dbPath,
        _uuid = uuid ?? const Uuid();

  final DatabaseFactory? _databaseFactory;
  final String? _dbPath;
  final Uuid _uuid;
  Database? _db;

  bool get isOpen => _db != null && _db!.isOpen;

  /// Opens (or returns the already open) SQLite database, ensures schema v2 and
  /// foreign keys are active, and seeds idempotent defaults.
  Future<Database> open() async {
    if (_db != null && _db!.isOpen) {
      return _db!;
    }

    final factory = _databaseFactory ?? databaseFactory;
    final resolvedPath =
        _dbPath ?? p.join(await factory.getDatabasesPath(), 'earnwell.db');

    final db = await factory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: earnWellSchemaVersion,
        onCreate: (database, version) async {
          for (final ddl in createTableStatements) {
            await database.execute(ddl);
          }
          for (final indexSql in createIndexStatements) {
            await database.execute(indexSql);
          }
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await migrateV1ToV2(database);
          }
        },
        onOpen: (database) async {
          await database.execute('PRAGMA foreign_keys = ON;');
        },
      ),
    );

    if (resolvedPath != inMemoryDatabasePath) {
      await db.rawQuery('PRAGMA journal_mode = WAL');
    }

    await seedDefaults(db);
    _db = db;
    return db;
  }

  /// Seeds default savings goals and starter quick-entry rules when empty.
  Future<void> seedDefaults(Database db, {String userId = localOwnerUserId}) async {
    await db.transaction((txn) async {
      await seedDefaultSavingsGoalsIfEmpty(txn, userId: userId);
      await seedDefaultKeywordRulesIfEmpty(txn, userId: userId);
    });
  }

  /// Idempotently inserts the 3 default savings goals if none exist yet.
  Future<void> seedDefaultSavingsGoalsIfEmpty(
    DatabaseExecutor db, {
    String userId = localOwnerUserId,
  }) async {
    final existing = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM savings_goals WHERE deleted_at IS NULL',
          ),
        ) ??
        0;
    if (existing > 0) {
      return;
    }

    final now = TimeManila.nowManilaIso();
    final defaults = <Map<String, Object?>>[
      <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'name': 'Emergency Fund',
        'goal_type': 'emergency',
        'target_centavos': null,
        'current_centavos': 0,
        'target_date': null,
        'allocation_weight': 50,
        'is_active': 1,
        'sort_order': 1,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      },
      <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'name': 'Sinking Fund',
        'goal_type': 'sinking',
        'target_centavos': null,
        'current_centavos': 0,
        'target_date': null,
        'allocation_weight': 30,
        'is_active': 1,
        'sort_order': 2,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      },
      <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'name': 'Long-Term Savings',
        'goal_type': 'investment',
        'target_centavos': null,
        'current_centavos': 0,
        'target_date': null,
        'allocation_weight': 20,
        'is_active': 1,
        'sort_order': 3,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      },
    ];

    for (final row in defaults) {
      await db.insert('savings_goals', row);
    }
  }

  /// Idempotently inserts starter offline quick-entry keyword rules if empty.
  Future<void> seedDefaultKeywordRulesIfEmpty(
    DatabaseExecutor db, {
    String userId = localOwnerUserId,
  }) async {
    final existing = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM keyword_rules WHERE deleted_at IS NULL',
          ),
        ) ??
        0;
    if (existing > 0) {
      return;
    }

    final now = TimeManila.nowManilaIso();
    for (final rule in _starterKeywordRules) {
      await db.insert('keyword_rules', <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'keyword': rule.keyword,
        'bucket': rule.bucket,
        'category': rule.category,
        'hit_count': 1,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      });
    }
  }

  /// Atomically reassigns all offline `local_owner` rows to [authenticatedUserId]
  /// and marks them `dirty` so they upload cleanly on first cloud sync.
  Future<int> claimLocalOwnerRecords(String authenticatedUserId) async {
    final targetUserId = authenticatedUserId.trim();
    if (targetUserId.isEmpty || targetUserId == localOwnerUserId) {
      throw ArgumentError.value(
        authenticatedUserId,
        'authenticatedUserId',
        'Must be a non-empty authenticated user ID.',
      );
    }

    final db = await open();
    final now = TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      var totalClaimed = 0;

      // Remove colliding local_owner keywords if the account already synced rules.
      await txn.rawDelete(
        '''
        DELETE FROM keyword_rules
        WHERE user_id = ?
          AND EXISTS (
            SELECT 1 FROM keyword_rules existing
            WHERE existing.user_id = ? AND existing.keyword = keyword_rules.keyword
          )
        ''',
        <Object?>[localOwnerUserId, targetUserId],
      );

      for (final table in syncedTableNames) {
        final updated = await txn.rawUpdate(
          '''
          UPDATE $table
          SET user_id = ?, sync_status = 'dirty', updated_at = ?
          WHERE user_id = ?
          ''',
          <Object?>[targetUserId, now, localOwnerUserId],
        );
        totalClaimed += updated;
      }

      return totalClaimed;
    });
  }

  /// Closes the database handle cleanly.
  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
