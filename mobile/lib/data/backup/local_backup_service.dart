import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/time_manila.dart';
import '../db/earnwell_database.dart';
import '../db/earnwell_schema.dart';

/// Summary returned after exporting or restoring a local JSON backup.
class BackupRestoreSummary {
  const BackupRestoreSummary({
    required this.exportedAt,
    required this.currencyCode,
    required this.rowCountsByTable,
    required this.totalRows,
  });

  final String exportedAt;
  final String currencyCode;
  final Map<String, int> rowCountsByTable;
  final int totalRows;
}

/// Metadata for a backup file stored inside the app's local backups folder.
class LocalBackupFileInfo {
  const LocalBackupFileInfo({
    required this.path,
    required this.fileName,
    required this.modifiedAt,
    required this.sizeBytes,
  });

  final String path;
  final String fileName;
  final DateTime modifiedAt;
  final int sizeBytes;
}

/// Local offline JSON export/restore across all 9 synced EarnWell tables.
class LocalBackupService {
  LocalBackupService(
    this._db, {
    Future<Directory> Function()? backupDirProvider,
  }) : _backupDirProvider = backupDirProvider ?? _defaultBackupDirectory;

  static const String backupFormat = 'earnwell_backup';

  final EarnWellDatabase _db;
  final Future<Directory> Function() _backupDirProvider;

  static Future<Directory> _defaultBackupDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(docsDir.path, 'backups'));
    if (!backupDir.existsSync()) {
      await backupDir.create(recursive: true);
    }
    return backupDir;
  }

  /// Exports all 9 user-owned tables as pretty-printed JSON.
  Future<String> exportJsonString({
    required String currencyCode,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final tablesPayload = <String, List<Map<String, Object?>>>{};

    for (final table in syncedTableNames) {
      final rows = await db.query(table);
      tablesPayload[table] = rows
          .map((row) => Map<String, Object?>.from(row))
          .toList(growable: false);
    }

    final payload = <String, Object?>{
      'format': backupFormat,
      'schema_version': earnWellSchemaVersion,
      'exported_at': nowIso ?? TimeManila.nowManilaIso(),
      'currency_code': currencyCode.trim().toUpperCase(),
      'tables': tablesPayload,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Writes a timestamped JSON backup into `<appDocs>/backups/`.
  Future<File> exportToDeviceFile({
    required String currencyCode,
    String? nowIso,
  }) async {
    final dir = await _backupDirProvider();
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    final resolvedIso = nowIso ?? TimeManila.nowManilaIso();
    final stamp = resolvedIso
        .substring(0, 19)
        .replaceAll('-', '')
        .replaceAll(':', '')
        .replaceAll('T', '_');
    final file = File(p.join(dir.path, 'earnwell_backup_$stamp.json'));
    final jsonContent = await exportJsonString(
      currencyCode: currencyCode,
      nowIso: resolvedIso,
    );
    await file.writeAsString(jsonContent, flush: true);
    return file;
  }

  /// Lists `.json` backups stored on-device sorted newest first.
  Future<List<LocalBackupFileInfo>> listDeviceBackups() async {
    final dir = await _backupDirProvider();
    if (!dir.existsSync()) {
      return const <LocalBackupFileInfo>[];
    }

    final items = <LocalBackupFileInfo>[];
    for (final entity in dir.listSync()) {
      if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
        final stat = entity.statSync();
        items.add(
          LocalBackupFileInfo(
            path: entity.path,
            fileName: p.basename(entity.path),
            modifiedAt: stat.modified,
            sizeBytes: stat.size,
          ),
        );
      }
    }
    items.sort((a, b) => b.modifiedAt.compareTo(a.modifiedAt));
    return items;
  }

  /// Validates [rawJson] and atomically restores all 9 synced tables in
  /// topological order, supporting both schema v1 and v2 backups cleanly.
  Future<BackupRestoreSummary> restoreFromJsonString(String rawJson) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (err) {
      throw FormatException('Invalid JSON backup: ${err.message}');
    }

    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Backup root must be a JSON object.');
    }

    if (decoded['format'] != backupFormat) {
      throw const FormatException(
        'Unrecognized backup format. Expected "earnwell_backup".',
      );
    }

    final schemaVersion = decoded['schema_version'];
    if (schemaVersion is! int ||
        schemaVersion < 1 ||
        schemaVersion > earnWellSchemaVersion) {
      throw FormatException(
        'Unsupported backup schema version: $schemaVersion.',
      );
    }

    final rawTables = decoded['tables'];
    if (rawTables is! Map<String, Object?>) {
      throw const FormatException('Backup "tables" field must be an object.');
    }

    final exportedAt =
        (decoded['exported_at'] as String?) ?? TimeManila.nowManilaIso();
    final currencyCode =
        ((decoded['currency_code'] as String?) ?? 'PHP').trim().toUpperCase();

    final validatedRows = <String, List<Map<String, Object?>>>{};
    for (final table in syncedTableNames) {
      final rawList = rawTables[table];
      if (rawList == null) {
        validatedRows[table] = <Map<String, Object?>>[];
        continue;
      }
      if (rawList is! List) {
        throw FormatException('Backup table "$table" must be a JSON array.');
      }
      final rows = <Map<String, Object?>>[];
      for (final item in rawList) {
        if (item is! Map<String, Object?>) {
          throw FormatException(
            'Every row inside backup table "$table" must be a JSON object.',
          );
        }
        rows.add(_normalizeRowForCurrentSchema(table, item));
      }
      validatedRows[table] = rows;
    }

    final db = await _db.open();
    final rowCounts = <String, int>{};
    var totalRows = 0;

    await db.transaction((txn) async {
      // Delete children before parents to honor foreign keys.
      for (final table in syncedTableNames.reversed) {
        await txn.delete(table);
      }

      // Insert parents before children in canonical topological order.
      for (final table in syncedTableNames) {
        final rows = validatedRows[table]!;
        for (final row in rows) {
          await txn.insert(table, row);
        }
        rowCounts[table] = rows.length;
        totalRows += rows.length;
      }
    });

    return BackupRestoreSummary(
      exportedAt: exportedAt,
      currencyCode: currencyCode,
      rowCountsByTable: rowCounts,
      totalRows: totalRows,
    );
  }

  Map<String, Object?> _normalizeRowForCurrentSchema(
    String table,
    Map<String, Object?> source,
  ) {
    final row = Map<String, Object?>.from(source);
    row['sync_status'] = 'dirty';

    if (table == 'recurring_items') {
      final isFlex = row['item_type'] == 'flexible_loan';
      row.putIfAbsent(
        'billing_frequency',
        () => isFlex ? 'flexible' : 'monthly',
      );
      row.putIfAbsent('principal_centavos', () => null);
      row.putIfAbsent('paid_centavos', () => 0);
      row.putIfAbsent('priority', () => 1);
    } else if (table == 'recurring_payments') {
      row.putIfAbsent('note', () => null);
    }

    return row;
  }
}
