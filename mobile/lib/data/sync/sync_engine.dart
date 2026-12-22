import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../db/earnwell_database.dart';
import '../db/earnwell_schema.dart';
import '../remote/earnwell_api_client.dart';

class SyncRunResult {
  const SyncRunResult({
    required this.serverTime,
    required this.pushedCount,
    required this.pulledCount,
    required this.attempts,
  });

  final String serverTime;
  final int pushedCount;
  final int pulledCount;
  final int attempts;
}

/// Topological delta sync engine with bounded exponential backoff + jitter.
///
/// Guarantees:
/// - Outbound rows strip `sync_status` and `bucket_list_items.local_image_path`.
/// - Inbound rows preserve local-only `local_image_path` and never clobber a
///   newer local dirty edit made while the sync request was in flight.
/// - `keyword_rules` collisions on `(user_id, keyword)` resolve cleanly to the
///   server canonical row ID.
class SyncEngine {
  SyncEngine({
    required this.database,
    required this.apiClient,
    Future<void> Function(Duration)? delayFn,
    this.maxAttempts = 3,
    Random? random,
  })  : _delayFn = delayFn ?? Future<void>.delayed,
        _random = random ?? Random();

  static const List<int> _baseBackoffMs = <int>[500, 1500, 3500];

  final EarnWellDatabase database;
  final EarnWellApiClient apiClient;
  final Future<void> Function(Duration) _delayFn;
  final int maxAttempts;
  final Random _random;

  Future<SyncRunResult> syncNow({
    required String token,
    required String userId,
    required String? since,
  }) async {
    final db = await database.open();

    final outboundChanges = <String, List<Map<String, Object?>>>{};
    final pushedSnapshot = <String, Map<String, String>>{};
    var totalPushed = 0;

    for (final table in syncedTableNames) {
      final dirtyRows = await db.query(
        table,
        where: "user_id = ? AND sync_status = 'dirty'",
        whereArgs: <Object?>[userId],
        orderBy: 'updated_at ASC',
      );

      final sanitized = <Map<String, Object?>>[];
      final snap = <String, String>{};
      for (final row in dirtyRows) {
        final copy = Map<String, Object?>.from(row);
        final id = copy['id'] as String?;
        final updatedAt = copy['updated_at'] as String?;
        if (id != null && updatedAt != null) {
          snap[id] = updatedAt;
        }
        copy.remove('sync_status');
        copy.remove('server_updated_at');
        copy.remove('user_id');
        if (table == 'bucket_list_items') {
          copy.remove('local_image_path');
        }
        sanitized.add(copy);
      }

      outboundChanges[table] = sanitized;
      pushedSnapshot[table] = snap;
      totalPushed += sanitized.length;
    }

    late SyncResponse response;
    var attempts = 0;
    while (true) {
      attempts++;
      try {
        response = await apiClient.sync(
          token: token,
          since: since,
          changes: outboundChanges,
        );
        break;
      } on ApiException catch (err) {
        if (!err.isRetryable || attempts >= maxAttempts) {
          rethrow;
        }
        await _delayFn(_computeRetryDelay(attempts, err.retryAfterSeconds));
      }
    }

    var totalPulled = 0;
    await db.transaction((txn) async {
      // 1. Mark pushed rows clean ONLY if they were not edited again in-flight.
      for (final table in syncedTableNames) {
        final snap = pushedSnapshot[table]!;
        for (final entry in snap.entries) {
          await txn.rawUpdate(
            '''
            UPDATE $table
            SET sync_status = 'clean', server_updated_at = ?
            WHERE id = ? AND user_id = ? AND updated_at = ?
            ''',
            <Object?>[response.serverTime, entry.key, userId, entry.value],
          );
        }
      }

      // 2. Apply server deltas in topological parent-before-child order.
      for (final table in syncedTableNames) {
        final deltaRows = response.deltas[table] ?? const <Map<String, Object?>>[];
        for (final rawDelta in deltaRows) {
          final id = rawDelta['id'] as String?;
          if (id == null || id.isEmpty) {
            continue;
          }

          final existingRows = await txn.query(
            table,
            where: 'id = ?',
            whereArgs: <Object?>[id],
            limit: 1,
          );

          final deltaUpdatedAt = (rawDelta['updated_at'] as String?) ?? '';
          if (existingRows.isNotEmpty) {
            final existing = existingRows.first;
            final existingStatus = existing['sync_status'] as String?;
            final existingUpdatedAt = (existing['updated_at'] as String?) ?? '';
            if (existingStatus == 'dirty' &&
                existingUpdatedAt.compareTo(deltaUpdatedAt) > 0) {
              // Keep newer local dirty edit made while sync was in flight.
              continue;
            }
          }

          final merged = Map<String, Object?>.from(rawDelta);
          merged['user_id'] = userId;
          merged['sync_status'] = 'clean';

          if (table == 'bucket_list_items') {
            final existingLocalPath = existingRows.isNotEmpty
                ? existingRows.first['local_image_path']
                : null;
            merged['local_image_path'] = existingLocalPath;
          }

          if (table == 'keyword_rules') {
            final keyword = (merged['keyword'] as String?)?.trim().toLowerCase();
            if (keyword != null && keyword.isNotEmpty) {
              merged['keyword'] = keyword;
              // Remove any colliding local rule with same (user_id, keyword) and different id.
              await txn.rawDelete(
                '''
                DELETE FROM keyword_rules
                WHERE user_id = ? AND keyword = ? AND id != ?
                ''',
                <Object?>[userId, keyword, id],
              );
            }
          }

          await txn.insert(
            table,
            merged,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          totalPulled++;
        }
      }
    });

    return SyncRunResult(
      serverTime: response.serverTime,
      pushedCount: totalPushed,
      pulledCount: totalPulled,
      attempts: attempts,
    );
  }

  /// Best-effort client telemetry reporter that never throws back to callers.
  Future<void> reportClientError({
    required String code,
    required String message,
    String level = 'error',
    Map<String, Object?>? metadata,
    String? token,
  }) async {
    try {
      await apiClient.reportTelemetry(
        level: level,
        code: code,
        message: message,
        metadata: metadata,
        token: token,
      );
    } catch (_) {
      // Telemetry must never interrupt offline budgeting or sync UX.
    }
  }

  Duration _computeRetryDelay(int attemptNumber, int? retryAfterSeconds) {
    if (retryAfterSeconds != null && retryAfterSeconds > 0) {
      final cappedSeconds = retryAfterSeconds > 10 ? 10 : retryAfterSeconds;
      return Duration(seconds: cappedSeconds);
    }
    final idx = (attemptNumber - 1).clamp(0, _baseBackoffMs.length - 1);
    final baseMs = _baseBackoffMs[idx];
    final jitterMs = _random.nextInt((baseMs * 0.25).round() + 1);
    return Duration(milliseconds: baseMs + jitterMs);
  }
}
