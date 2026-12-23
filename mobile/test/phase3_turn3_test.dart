import 'dart:convert';
import 'dart:io';

import 'package:earnwell/app.dart';
import 'package:earnwell/core/services/app_lock_service.dart';
import 'package:earnwell/core/services/notification_service.dart';
import 'package:earnwell/data/backup/local_backup_service.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/engine/insights_calculator.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _ScheduledRecord {
  const _ScheduledRecord({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.repeat,
  });

  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final NotificationRepeat repeat;
}

class _ImmediateRecord {
  const _ImmediateRecord({
    required this.id,
    required this.title,
    required this.body,
  });

  final int id;
  final String title;
  final String body;
}

class _RecordingNotificationGateway implements NotificationGateway {
  final Map<int, _ScheduledRecord> scheduled = <int, _ScheduledRecord>{};
  final List<_ImmediateRecord> immediate = <_ImmediateRecord>[];
  final List<int> cancelled = <int>[];

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissionIfNeeded() async => true;

  @override
  Future<void> showImmediate({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
  }) async {
    immediate.add(_ImmediateRecord(id: id, title: title, body: body));
  }

  @override
  Future<void> scheduleInexact({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required DateTime scheduledAtManila,
    NotificationRepeat repeat = NotificationRepeat.none,
  }) async {
    scheduled[id] = _ScheduledRecord(
      id: id,
      title: title,
      body: body,
      scheduledAt: scheduledAtManila,
      repeat: repeat,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
  }
}

class _FakeAppLockGateway implements AppLockGateway {
  _FakeAppLockGateway({
    this.supported = true,
    this.shouldAuthenticate = true,
  });

  final bool supported;
  final bool shouldAuthenticate;
  int authCalls = 0;

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<bool> authenticate({required String reason}) async {
    authCalls++;
    return shouldAuthenticate;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('InsightsCalculator', () {
    test('computes actual vs plan, top categories, savings rate, and flexible debt', () {
      const now = '2026-12-15T08:00:00.000+08:00';
      const active = PaydayCycleModel(
        id: 'c2',
        userId: 'local_owner',
        cycleLabel: 'Dec 15 Cutoff',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        billsReservedCentavos: 800000,
        needsBudgetCentavos: 600000,
        funBudgetCentavos: 180000,
        bucketBudgetCentavos: 180000,
        savingsBudgetCentavos: 240000,
        status: 'active',
        updatedAt: now,
      );
      const past = PaydayCycleModel(
        id: 'c1',
        userId: 'local_owner',
        cycleLabel: 'Nov 30 Cutoff',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-11-30',
        nextPaydayDate: '2026-12-15',
        netIncomeCentavos: 2000000,
        billsReservedCentavos: 600000,
        needsBudgetCentavos: 700000,
        funBudgetCentavos: 210000,
        bucketBudgetCentavos: 210000,
        savingsBudgetCentavos: 280000,
        status: 'closed',
        updatedAt: now,
      );

      final snapshot = InsightsCalculator.build(
        cycles: const <PaydayCycleModel>[past, active],
        expensesByCycleId: <String, List<ExpenseModel>>{
          'c2': const <ExpenseModel>[
            ExpenseModel(
              id: 'e1',
              userId: 'local_owner',
              cycleId: 'c2',
              bucket: ExpenseBucket.needs,
              category: 'Food',
              amountCentavos: 30000,
              spentAt: now,
              updatedAt: now,
            ),
            ExpenseModel(
              id: 'e2',
              userId: 'local_owner',
              cycleId: 'c2',
              bucket: ExpenseBucket.needs,
              category: 'Food',
              amountCentavos: 20000,
              spentAt: now,
              updatedAt: now,
            ),
            ExpenseModel(
              id: 'e3',
              userId: 'local_owner',
              cycleId: 'c2',
              bucket: ExpenseBucket.funMoney,
              category: 'Treats',
              amountCentavos: 50000,
              spentAt: now,
              updatedAt: now,
            ),
          ],
          'c1': const <ExpenseModel>[],
        },
        savingsGoals: const <SavingsGoalModel>[
          SavingsGoalModel(
            id: 'g1',
            userId: 'local_owner',
            name: 'Emergency Fund',
            goalType: SavingsGoalType.emergency,
            currentCentavos: 400000,
            updatedAt: now,
          ),
        ],
        flexibleLoans: const <RecurringItemModel>[
          RecurringItemModel(
            id: 'fl1',
            userId: 'local_owner',
            name: 'Mom',
            itemType: RecurringItemType.flexibleLoan,
            amountCentavos: 0,
            principalCentavos: 1000000,
            paidCentavos: 250000,
            updatedAt: now,
          ),
        ],
      );

      expect(snapshot.cycleHistory.length, 2);
      expect(snapshot.selectedCycle!.cycleId, 'c2');
      expect(snapshot.selectedCycle!.needsSpentCentavos, 50000);
      expect(snapshot.selectedCycle!.funSpentCentavos, 50000);
      expect(snapshot.selectedCycle!.totalSpentCentavos, 100000);
      expect(snapshot.selectedCycle!.savingsRatePct, 12); // 240k / 2000k = 12%
      expect(snapshot.totalSavedCentavos, 400000);
      expect(snapshot.totalFlexibleDebtRemainingCentavos, 750000);
      expect(snapshot.topCategories.length, 2);
      expect(snapshot.topCategories.first.category, 'Food');
      expect(snapshot.topCategories.first.txCount, 2);
      expect(snapshot.topCategories.first.sharePct, 50);
    });
  });

  group('LocalBackupService', () {
    late EarnWellDatabase db;
    late BudgetRepository repo;
    late Directory tempDir;
    late LocalBackupService backup;

    setUp(() async {
      db = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
      repo = BudgetRepository(db);
      tempDir = Directory.systemTemp.createTempSync('earnwell_backup_test_');
      backup = LocalBackupService(
        db,
        backupDirProvider: () async => tempDir,
      );
      await db.open();
    });

    tearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } on FileSystemException {
          // Windows can transiently hold backup temp file handles.
        }
      }
    });

    test('exports and restores full v2 data cleanly and rejects invalid JSON', () async {
      final mom = await repo.upsertRecurringItem(
        name: 'Mom',
        itemType: RecurringItemType.flexibleLoan,
        amountCentavos: 0,
        principalCentavos: 500000,
        paidCentavos: 100000,
      );
      final cycle = await repo.startPaydayCycle(
        cycleLabel: 'Dec 15 Cutoff',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        nowIso: '2026-12-15T08:00:00.000+08:00',
      );
      await repo.logExpense(
        cycleId: cycle.cycle.id,
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: 18000,
        note: 'Jollibee',
        learnKeyword: 'taho',
        nowIso: '2026-12-15T12:00:00.000+08:00',
      );

      final file = await backup.exportToDeviceFile(
        currencyCode: 'PHP',
        nowIso: '2026-12-15T18:00:00.000+08:00',
      );
      final rawJson = await file.readAsString();
      final decoded = jsonDecode(rawJson) as Map<String, Object?>;
      expect(decoded['format'], 'earnwell_backup');
      expect(decoded['schema_version'], 2);

      // Mutate DB: delete Mom & add bogus expense.
      await repo.softDeleteRecurringItem(mom.id);
      await expectLater(
        () => backup.restoreFromJsonString('{"format":"wrong"}'),
        throwsFormatException,
      );

      final restored = await backup.restoreFromJsonString(rawJson);
      expect(restored.currencyCode, 'PHP');
      expect(restored.totalRows, greaterThan(0));

      final itemsAfter = await repo.listRecurringItems(activeOnly: false);
      final momAfter = itemsAfter.firstWhere((i) => i.id == mom.id);
      expect(momAfter.deletedAt, isNull);
      expect(momAfter.paidCentavos, 100000);
      expect(momAfter.principalCentavos, 500000);

      final savedFiles = await backup.listDeviceBackups();
      expect(savedFiles.length, 1);
    });
  });

  group('NotificationCoordinator & App Lock UI', () {
    late EarnWellDatabase db;
    late BudgetRepository repo;
    late _RecordingNotificationGateway notifGateway;
    late _FakeAppLockGateway lockGateway;
    late Directory tempDir;
    late EarnWellController controller;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      db = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
      repo = BudgetRepository(db);
      notifGateway = _RecordingNotificationGateway();
      lockGateway = _FakeAppLockGateway(supported: true, shouldAuthenticate: true);
      tempDir = Directory.systemTemp.createTempSync('earnwell_turn3_ui_');
      controller = EarnWellController(
        database: db,
        repository: repo,
        todayYmdProvider: () => '2026-12-15',
        notificationGateway: notifGateway,
        appLockGateway: lockGateway,
        backupService: LocalBackupService(
          db,
          backupDirProvider: () async => tempDir,
        ),
      );
      await controller.initialize();
      await controller.completeFastOnboarding(
        currencyCode: 'PHP',
        cadence: PayCadence.semiMonthly,
        cycleLabel: 'Dec 15 Cutoff',
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        bills: const <OnboardingBillDraft>[
          OnboardingBillDraft(
            name: 'Internet',
            amountCentavos: 150000,
            dueDay: 20,
          ),
        ],
      );
    });

    tearDown(() async {
      await db.close();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } on FileSystemException {
          // Windows can transiently hold backup temp file handles.
        }
      }
    });

    test('schedules all 4 recurring reminders, excludes flexible loans, debounces overspend, and alerts goal reached', () async {
      await controller.saveRecurringItem(
        name: 'Ate Maria',
        itemType: RecurringItemType.flexibleLoan,
        amountCentavos: 0,
        principalCentavos: 500000,
      );

      final internet = controller.manualBillsAndLoans.single;
      final ate = controller.flexibleLoans.single;

      // Bill reminders scheduled for Internet (3 days before + due day), not Ate Maria.
      expect(
        notifGateway.scheduled
            .containsKey(NotificationCoordinator.billReminder3DaysId(internet.id)),
        isTrue,
      );
      expect(
        notifGateway.scheduled
            .containsKey(NotificationCoordinator.billReminderDueDayId(internet.id)),
        isTrue,
      );
      expect(
        notifGateway.scheduled
            .containsKey(NotificationCoordinator.billReminderDueDayId(ate.id)),
        isFalse,
      );
      // Payday, Daily check-in, and Weekly Sunday summary scheduled.
      expect(
        notifGateway.scheduled.containsKey(NotificationCoordinator.paydayId),
        isTrue,
      );
      expect(
        notifGateway.scheduled
            .containsKey(NotificationCoordinator.dailyCheckInId),
        isTrue,
      );
      expect(
        notifGateway.scheduled
            .containsKey(NotificationCoordinator.weeklySummaryId),
        isTrue,
      );

      // Marking bill paid cancels its reminders immediately.
      await controller.markBillPaidInActiveCycle(internet);
      expect(
        notifGateway.cancelled,
        contains(NotificationCoordinator.billReminderDueDayId(internet.id)),
      );

      // Daily overspend alert fires strictly once per day.
      await controller.logQuickExpense(
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: 90000, // Over PHP ~616 daily limit
        note: 'Big dinner',
      );
      await controller.logQuickExpense(
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: 10000,
        note: 'Late snack',
      );
      final overspendAlerts = notifGateway.immediate
          .where((a) => a.id == NotificationCoordinator.overspendId)
          .toList();
      expect(overspendAlerts.length, 1);

      // Manual deposit crossing 100% triggers goal reached celebration.
      final goal = await controller.createCustomSavingsGoal(
        name: 'Phone Fund',
        targetCentavos: 100000,
      );
      await controller.recordManualSavingsMove(
        goalId: goal.id,
        amountCentavos: 100000,
        isDeposit: true,
      );
      final goalAlerts = notifGateway.immediate
          .where((a) => a.id == NotificationCoordinator.goalReachedId)
          .toList();
      expect(goalAlerts.length, 1);
      expect(goalAlerts.single.title, 'Goal reached: Phone Fund');
    });

    testWidgets('Insights tab, Settings screen, Keyword rule, Backup export, and App Lock flow work end to end',
        (WidgetTester tester) async {
      await controller.logQuickExpense(
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: 18000,
        note: 'Jollibee',
      );

      var fakeNow = DateTime(2026, 4, 15, 10, 0);
      await tester.pumpWidget(
        EarnWellApp(
          controller: controller,
          clockProvider: () => fakeNow,
        ),
      );
      await tester.pumpAndSettle();

      // Verify Insights tab displays actual vs plan and top category.
      await tester.tap(find.byKey(const Key('nav-insights')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('insights-plan-card')), findsOneWidget);
      expect(find.byKey(const Key('insights-categories-card')), findsOneWidget);
      expect(find.text('Food (1)'), findsOneWidget);
      expect(find.byKey(const Key('insights-history-card')), findsOneWidget);

      // Open Settings via header Gear icon.
      await tester.tap(find.byKey(const Key('open-settings-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);

      // Toggle currency to USD.
      await tester.tap(find.byKey(const Key('settings-currency-USD')));
      await tester.pumpAndSettle();
      expect(controller.currencyCode, 'USD');

      // Enable Biometric / PIN app lock.
      await tester.ensureVisible(find.byKey(const Key('settings-app-lock-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-app-lock-switch')));
      await tester.pumpAndSettle();
      expect(controller.appLockEnabled, isTrue);
      expect(lockGateway.authCalls, 1);

      // Toggle notification off and fire test alert.
      await tester.ensureVisible(find.byKey(const Key('notif-toggle-weekly')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notif-toggle-weekly')));
      await tester.pumpAndSettle();
      expect(controller.notificationPrefs.weeklySummaryEnabled, isFalse);

      await tester.ensureVisible(find.byKey(const Key('settings-test-notif-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-test-notif-btn')));
      await tester.pumpAndSettle();
      expect(
        notifGateway.immediate
            .any((a) => a.id == NotificationCoordinator.testAlertId),
        isTrue,
      );

      // Add a Quick-Add keyword rule.
      await tester.ensureVisible(find.byKey(const Key('settings-add-keyword-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-add-keyword-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('keyword-rule-input')),
        'taho',
      );
      await tester.tap(find.byKey(const Key('keyword-save-btn')));
      await tester.pumpAndSettle();
      expect(controller.keywordRules.any((r) => r.keyword == 'taho'), isTrue);

      // Save local backup file.
      await tester.ensureVisible(find.byKey(const Key('settings-backup-export-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-backup-export-btn')));
      await tester.pumpAndSettle();
      expect((await controller.listBackupFiles()).length, 1);

      // Default 5-minute grace period: quick return stays unlocked.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      fakeNow = fakeNow.add(const Duration(minutes: 2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-lock-screen')), findsNothing);
      expect(lockGateway.authCalls, 1);

      // Returning after 5 minutes locks and preserves Settings underneath.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      fakeNow = fakeNow.add(const Duration(minutes: 5));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-lock-screen')), findsOneWidget);

      await tester.tap(find.byKey(const Key('app-lock-unlock-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-lock-screen')), findsNothing);
      expect(find.text('Settings'), findsOneWidget);
      expect(lockGateway.authCalls, 2);

      // Switching auto-lock delay to Immediately (0) locks right away on pause/resume.
      final immediateChip = find.byKey(const Key('settings-lock-timeout-0'));
      await tester.scrollUntilVisible(
        immediateChip,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(immediateChip);
      await tester.pumpAndSettle();
      expect(controller.appLockTimeoutMinutes, 0);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-lock-screen')), findsOneWidget);

      await tester.tap(find.byKey(const Key('app-lock-unlock-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('app-lock-screen')), findsNothing);
      expect(lockGateway.authCalls, 3);
    });
  });
}
