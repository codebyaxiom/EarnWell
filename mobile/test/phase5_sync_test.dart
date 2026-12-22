import 'dart:convert';
import 'dart:math';

import 'package:earnwell/core/services/secure_storage_service.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/db/earnwell_schema.dart';
import 'package:earnwell/data/remote/earnwell_api_client.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/data/sync/sync_engine.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/features/settings/settings_screen.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<(EarnWellDatabase, BudgetRepository)> createDb() async {
    final db = EarnWellDatabase(
      databaseFactory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
    );
    await db.open();
    return (db, BudgetRepository(db));
  }

  test(
    'SyncEngine claims local_owner, strips sync_status/local_image_path outbound, preserves local_image_path inbound, and keeps in-flight dirty edits',
    () async {
      final (db, repo) = await createDb();
      addTearDown(db.close);

      final bill = await repo.upsertRecurringItem(
        name: 'Internet',
        itemType: RecurringItemType.manualBill,
        amountCentavos: 150000,
        dueDay: 15,
        nowIso: '2026-12-20T09:00:00.000+08:00',
      );
      final cycleResult = await repo.startPaydayCycle(
        cycleLabel: 'Dec 15',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        nowIso: '2026-12-20T09:01:00.000+08:00',
      );
      final bucket = await repo.addBucketListItem(
        title: 'Baguio Trip',
        itemType: BucketItemType.travel,
        targetCentavos: 800000,
        localImagePath: '/storage/emulated/0/baguio.jpg',
        nowIso: '2026-12-20T09:02:00.000+08:00',
      );
      await repo.logExpense(
        cycleId: cycleResult.cycle.id,
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: 15000,
        note: 'Lunch',
        nowIso: '2026-12-20T09:03:00.000+08:00',
      );

      final cloudUserId = 'user-cloud-1';
      final claimedCount = await db.claimLocalOwnerRecords(cloudUserId);
      expect(claimedCount, greaterThan(0));
      repo.defaultUserId = cloudUserId;

      final dirtyBefore = await repo.countDirtyRows();
      expect(dirtyBefore, greaterThan(0));

      Map<String, Object?>? capturedSyncBody;
      final client = EarnWellApiClient(
        baseUrl: 'http://127.0.0.1:3011',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/sync');
          expect(request.headers['authorization'], 'Bearer jwt-test-token');
          capturedSyncBody =
              jsonDecode(request.body) as Map<String, Object?>;

          // Simulate an in-flight local edit to `bill` while the sync HTTP call runs.
          await repo.upsertRecurringItem(
            id: bill.id,
            name: 'Internet Fiber',
            itemType: RecurringItemType.manualBill,
            amountCentavos: 170000,
            dueDay: 15,
            userId: cloudUserId,
            nowIso: '2026-12-20T10:00:00.000+08:00',
          );

          final changes =
              capturedSyncBody!['changes'] as Map<String, Object?>;
          final pushedBuckets =
              changes['bucket_list_items'] as List<Object?>;
          final pushedBucket =
              pushedBuckets.first as Map<String, Object?>;

          // Echo back server delta for bucket WITHOUT local_image_path and older bill.
          return http.Response(
            jsonEncode(<String, Object?>{
              'server_time': '2026-12-20T09:05:00.000+08:00',
              'accepted_counts': <String, int>{'bucket_list_items': 1},
              'deltas': <String, Object?>{
                for (final t in syncedTableNames) t: <Object?>[],
                'bucket_list_items': <Object?>[
                  <String, Object?>{
                    ...pushedBucket,
                    'user_id': cloudUserId,
                    'server_updated_at': '2026-12-20T09:05:00.000+08:00',
                  },
                ],
                'recurring_items': <Object?>[
                  <String, Object?>{
                    'id': bill.id,
                    'user_id': cloudUserId,
                    'name': 'Internet',
                    'item_type': 'manual_bill',
                    'amount_centavos': 150000,
                    'due_day': 15,
                    'total_installments': null,
                    'paid_installments': 1,
                    'is_active': 1,
                    'billing_frequency': 'monthly',
                    'principal_centavos': null,
                    'paid_centavos': 0,
                    'priority': 1,
                    'updated_at': '2026-12-20T09:00:00.000+08:00',
                    'server_updated_at': '2026-12-20T09:05:00.000+08:00',
                    'deleted_at': null,
                  },
                ],
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      final engine = SyncEngine(
        database: db,
        apiClient: client,
        delayFn: (_) async {},
        random: Random(42),
      );
      final result = await engine.syncNow(
        token: 'jwt-test-token',
        userId: cloudUserId,
        since: null,
      );

      expect(result.attempts, 1);
      expect(result.pushedCount, dirtyBefore);

      // Verify outbound rows stripped sync_status, user_id, server_updated_at, and local_image_path.
      final changes = capturedSyncBody!['changes'] as Map<String, Object?>;
      for (final table in syncedTableNames) {
        final rows = changes[table] as List<Object?>;
        for (final row in rows) {
          final map = row as Map<String, Object?>;
          expect(map.containsKey('sync_status'), isFalse);
          expect(map.containsKey('server_updated_at'), isFalse);
          expect(map.containsKey('user_id'), isFalse);
          if (table == 'bucket_list_items') {
            expect(map.containsKey('local_image_path'), isFalse);
          }
        }
      }

      // Verify inbound delta preserved local_image_path.
      final bucketsAfter = await repo.listBucketListItems();
      final baguioAfter = bucketsAfter.firstWhere((b) => b.id == bucket.id);
      expect(baguioAfter.localImagePath, '/storage/emulated/0/baguio.jpg');

      // Verify only the in-flight edited bill stayed dirty!
      final itemsAfter = await repo.listRecurringItems(activeOnly: false);
      final billAfter = itemsAfter.firstWhere((i) => i.id == bill.id);
      expect(billAfter.name, 'Internet Fiber');
      expect(billAfter.syncStatus, 'dirty');
      expect(await repo.countDirtyRows(), 1);
    },
  );

  test(
    'SyncEngine retries 503 -> 429 -> 200 with backoff and enforces includeAuth 401 guard',
    () async {
      final (db, _) = await createDb();
      addTearDown(db.close);

      var revokedCount = 0;
      final recordedDelays = <Duration>[];
      var syncAttempt = 0;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'error': 'UNAUTHORIZED',
              'message': 'Invalid email or password.',
            }),
            401,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/sync') {
          syncAttempt++;
          if (syncAttempt == 1) {
            return http.Response(
              jsonEncode(<String, Object?>{'error': 'Temporary outage'}),
              503,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          if (syncAttempt == 2) {
            return http.Response(
              jsonEncode(<String, Object?>{'error': 'Rate limited'}),
              429,
              headers: <String, String>{
                'content-type': 'application/json',
                'retry-after': '1',
              },
            );
          }
          if (request.headers['authorization'] == 'Bearer expired-jwt') {
            return http.Response(
              jsonEncode(<String, Object?>{'error': 'Session expired'}),
              401,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode(<String, Object?>{
              'server_time': '2026-12-20T12:00:00.000+08:00',
              'accepted_counts': <String, int>{},
              'deltas': <String, Object?>{
                for (final t in syncedTableNames) t: <Object?>[],
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      });

      final apiClient = EarnWellApiClient(
        baseUrl: 'http://127.0.0.1:3011',
        httpClient: mockClient,
        onSessionRevoked: (_) {
          revokedCount++;
        },
      );

      // Failed login (includeAuth == false) must NOT trigger session revocation
      // and must surface human-readable `message` instead of raw error code.
      await expectLater(
        () => apiClient.login(email: 'user@test.com', password: 'wrong'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Invalid email or password.',
          ),
        ),
      );
      expect(revokedCount, 0);

      final engine = SyncEngine(
        database: db,
        apiClient: apiClient,
        delayFn: (d) async => recordedDelays.add(d),
        random: Random(0),
      );
      final syncResult = await engine.syncNow(
        token: 'good-jwt',
        userId: 'user-1',
        since: null,
      );
      expect(syncResult.attempts, 3);
      expect(recordedDelays.length, 2);
      expect(recordedDelays[0].inMilliseconds, greaterThanOrEqualTo(500));
      expect(recordedDelays[1], const Duration(seconds: 1));

      // Authenticated sync returning 401 MUST trigger session revocation.
      await expectLater(
        () => engine.syncNow(
          token: 'expired-jwt',
          userId: 'user-1',
          since: null,
        ),
        throwsA(isA<ApiException>()),
      );
      expect(revokedCount, 1);
    },
  );

  test(
    'SyncEngine applies soft-delete deltas, resolves keyword_rules collision, and swallows telemetry errors',
    () async {
      final (db, repo) = await createDb();
      addTearDown(db.close);

      const uid = 'user-multi-1';
      await db.claimLocalOwnerRecords(uid);
      repo.defaultUserId = uid;

      final cycle = (await repo.startPaydayCycle(
        cycleLabel: 'Dec 15',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 1500000,
        nowIso: '2026-12-20T08:00:00.000+08:00',
      ))
          .cycle;
      final expense = await repo.logExpense(
        cycleId: cycle.id,
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: 12000,
        note: 'To delete on device B',
        nowIso: '2026-12-20T08:05:00.000+08:00',
      );
      await repo.learnKeywordRule(
        keyword: 'taho',
        bucket: ExpenseBucket.needs,
        category: 'Food',
        nowIso: '2026-12-20T08:05:00.000+08:00',
      );

      final apiClient = EarnWellApiClient(
        baseUrl: 'http://127.0.0.1:3011',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/telemetry/report') {
            return http.Response('Internal error', 500);
          }
          return http.Response(
            jsonEncode(<String, Object?>{
              'server_time': '2026-12-20T08:10:00.000+08:00',
              'accepted_counts': <String, int>{},
              'deltas': <String, Object?>{
                for (final t in syncedTableNames) t: <Object?>[],
                'expenses': <Object?>[
                  <String, Object?>{
                    'id': expense.id,
                    'user_id': uid,
                    'cycle_id': cycle.id,
                    'bucket_list_item_id': null,
                    'bucket': 'needs',
                    'category': 'Food',
                    'note': 'To delete on device B',
                    'amount_centavos': 12000,
                    'spent_at': expense.spentAt,
                    'updated_at': '2026-12-20T08:09:00.000+08:00',
                    'server_updated_at': '2026-12-20T08:10:00.000+08:00',
                    'deleted_at': '2026-12-20T08:09:00.000+08:00',
                  },
                ],
                'keyword_rules': <Object?>[
                  <String, Object?>{
                    'id': 'canonical-taho-server-id',
                    'user_id': uid,
                    'keyword': 'taho',
                    'bucket': 'fun_money',
                    'category': 'Treats',
                    'hit_count': 4,
                    'updated_at': '2026-12-20T08:09:00.000+08:00',
                    'server_updated_at': '2026-12-20T08:10:00.000+08:00',
                    'deleted_at': null,
                  },
                ],
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      final engine = SyncEngine(database: db, apiClient: apiClient);
      await engine.syncNow(token: 'jwt', userId: uid, since: null);

      final expensesAfter = await repo.listExpensesForCycle(cycle.id);
      expect(expensesAfter, isEmpty);

      final rulesAfter = await repo.listKeywordRules();
      final tahoRules = rulesAfter.where((r) => r.keyword == 'taho').toList();
      expect(tahoRules.length, 1);
      expect(tahoRules.first.id, 'canonical-taho-server-id');
      expect(tahoRules.first.bucket, ExpenseBucket.funMoney);

      // Best-effort telemetry must never throw even on HTTP 500.
      await engine.reportClientError(
        code: 'TEST_ERR',
        message: 'Simulated failure',
        token: 'jwt',
      );
    },
  );

  testWidgets(
    'SettingsScreen registers with invite code, claims local data, syncs, and keeps data visible after sign out',
    (tester) async {
      final (db, repo) = await createDb();
      addTearDown(db.close);

      await repo.startPaydayCycle(
        cycleLabel: 'Dec 15',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        nowIso: '2026-12-20T09:00:00.000+08:00',
      );

      Map<String, Object?>? capturedRegisterBody;
      final storage = MemorySecureStorageGateway();
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/config') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'invite_code_required': true,
              'timezone': 'Asia/Manila',
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/auth/register') {
          capturedRegisterBody =
              jsonDecode(request.body) as Map<String, Object?>;
          return http.Response(
            jsonEncode(<String, Object?>{
              'token': 'jwt-new-user',
              'user': <String, Object?>{
                'id': 'user-registered-1',
                'email': 'jerald@earnwell.app',
                'display_name': 'Jerald',
                'currency_code': 'PHP',
              },
            }),
            201,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/sync') {
          return http.Response(
            jsonEncode(<String, Object?>{
              'server_time': '2026-12-20T09:10:00.000+08:00',
              'accepted_counts': <String, int>{},
              'deltas': <String, Object?>{
                for (final t in syncedTableNames) t: <Object?>[],
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      });

      final controller = EarnWellController(
        database: db,
        repository: repo,
        secureStorage: storage,
        httpClient: mockClient,
        syncDelayFn: (_) async {},
        todayYmdProvider: () => '2026-12-20',
      );
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: SettingsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      final authBtn = find.byKey(const Key('settings-cloud-auth-btn'));
      await tester.scrollUntilVisible(authBtn, 300);
      await tester.tap(authBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cloud-auth-mode-register')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('cloud-auth-name-input')),
        'Jerald',
      );
      await tester.enterText(
        find.byKey(const Key('cloud-auth-email-input')),
        'jerald@earnwell.app',
      );
      await tester.enterText(
        find.byKey(const Key('cloud-auth-password-input')),
        'supersecret99',
      );
      await tester.enterText(
        find.byKey(const Key('cloud-auth-invite-input')),
        'BETA-2026',
      );
      await tester.tap(find.byKey(const Key('cloud-auth-submit-btn')));
      await tester.pumpAndSettle();

      expect(capturedRegisterBody?['invite_code'], 'BETA-2026');
      expect(controller.isCloudSignedIn, isTrue);
      expect(controller.activeOwnerId, 'user-registered-1');
      expect(controller.activeCycle, isNotNull);
      expect(controller.pendingDirtyCount, 0);
      expect(await storage.read('earnwell_jwt_token'), 'jwt-new-user');
      expect(find.text('jerald@earnwell.app'), findsOneWidget);
      expect(find.text('All synced'), findsOneWidget);

      final signOutBtn = find.byKey(const Key('settings-sign-out-btn'));
      await tester.ensureVisible(signOutBtn);
      await tester.tap(signOutBtn);
      await tester.pumpAndSettle();

      expect(controller.isCloudSignedIn, isFalse);
      expect(await storage.read('earnwell_jwt_token'), isNull);
      // Claimed local data remains intact and visible offline.
      expect(controller.activeOwnerId, 'user-registered-1');
      await controller.refreshAll();
      expect(controller.activeCycle, isNotNull);
    },
  );
}
