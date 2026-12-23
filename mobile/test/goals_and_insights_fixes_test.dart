import 'package:earnwell/app.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  late EarnWellDatabase db;
  late BudgetRepository repo;
  late EarnWellController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    db = EarnWellDatabase(
      databaseFactory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
    );
    repo = BudgetRepository(db);
    controller = EarnWellController(
      database: db,
      repository: repo,
      todayYmdProvider: () => '2026-12-15',
    );
    await controller.initialize();
    await controller.completeFastOnboarding(
      currencyCode: 'PHP',
      cadence: PayCadence.semiMonthly,
      cycleLabel: 'Cycle 2026-12-15',
      startDate: '2026-12-15',
      nextPaydayDate: '2026-12-30',
      netIncomeCentavos: 2000000,
      bills: const <OnboardingBillDraft>[
        OnboardingBillDraft(
          name: 'Rent',
          amountCentavos: 800000,
        ),
      ],
    );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('Emergency Fund Set 3-mo target explains itself and can be cleared via Edit',
      (WidgetTester tester) async {
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('nav-goals')));

    final efGoal = controller.savingsGoals
        .firstWhere((g) => g.goalType == SavingsGoalType.emergency);
    expect(efGoal.targetCentavos, isNull);

    // Clicking Set 3-mo target opens an explanation dialog first.
    await tapVisible(tester, find.byKey(Key('goal-suggest-ef-${efGoal.id}')));
    expect(find.text('Set 3-month emergency target?'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('goal-suggest-ef-confirm')));

    final withTarget =
        controller.savingsGoals.firstWhere((g) => g.id == efGoal.id);
    // (600,000 needs + 800,000 bills) * 3 = 4,200,000 centavos.
    expect(withTarget.targetCentavos, 4200000);

    // Edit sheet exposes Clear target to revert back to null.
    await tapVisible(tester, find.byKey(Key('goal-edit-${efGoal.id}')));
    await tapVisible(tester, find.byKey(const Key('edit-goal-clear-target')));

    final cleared =
        controller.savingsGoals.firstWhere((g) => g.id == efGoal.id);
    expect(cleared.targetCentavos, isNull);
    expect(find.byKey(Key('goal-suggest-ef-${efGoal.id}')), findsOneWidget);
  });

  testWidgets('Manual-first savings pool deposit & full withdrawal drop Insights back to 0 (including legacy null cycle_id rows)',
      (WidgetTester tester) async {
    // Starter goals seed OFF and savings goes into unassigned pool.
    expect(controller.savingsGoals.every((g) => !g.isActive), isTrue);
    expect(controller.activeCycle!.unassignedSavingsCentavos, 240000);
    expect(controller.totalSavedCentavos, 0);
    expect(controller.insightsSnapshot.selectedCycle!.actualSavedCentavos, 0);
    expect(controller.insightsSnapshot.selectedCycle!.savingsRatePct, 0);

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    // Deposit PHP 2,000 from Unassigned savings pool into Emergency Fund.
    final efGoal = controller.savingsGoals
        .firstWhere((g) => g.goalType == SavingsGoalType.emergency);
    await tapVisible(tester, find.byKey(const Key('nav-goals')));
    await tapVisible(tester, find.byKey(Key('goal-deposit-${efGoal.id}')));
    await tester.enterText(
      find.byKey(const Key('savings-move-amount')),
      '2000',
    );
    await tapVisible(tester, find.byKey(const Key('savings-move-confirm')));

    expect(controller.totalSavedCentavos, 200000);
    expect(controller.activeCycle!.unassignedSavingsCentavos, 40000);
    expect(
      controller.insightsSnapshot.selectedCycle!.actualSavedCentavos,
      200000,
    );
    expect(controller.insightsSnapshot.selectedCycle!.savingsRatePct, 10);

    // Simulate a legacy withdrawal row with cycle_id = NULL via repository default.
    await repo.recordManualSavingsTransaction(
      goalId: efGoal.id,
      amountCentavos: 200000,
      isDeposit: false,
      nowIso: '2026-12-16T09:00:00.000+08:00',
    );
    await controller.refreshAll();

    expect(controller.totalSavedCentavos, 0);
    expect(controller.insightsSnapshot.selectedCycle!.actualSavedCentavos, 0);
    expect(controller.insightsSnapshot.selectedCycle!.savingsRatePct, 0);

    await tapVisible(tester, find.byKey(const Key('nav-insights')));
    expect(find.text('₱0.00'), findsWidgets);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('₱0.00 / ₱2,400.00'), findsOneWidget);
    expect(find.text('Spent: ₱0.00 · Saved: ₱0.00'), findsOneWidget);
  });

  testWidgets('Bucket list supports manual Add funds (Fun money ON/OFF), Withdraw, and Edit',
      (WidgetTester tester) async {
    // Onboarding defaults to 100% Fun Money (3,600) and 0% Bucket List.
    expect(controller.activeCycle!.funBudgetCentavos, 360000);
    expect(controller.activeCycle!.bucketBudgetCentavos, 0);

    final item = await controller.createBucketListItem(
      title: 'Mechanical Keyboard',
      itemType: BucketItemType.item,
      targetCentavos: 300000,
    );

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('nav-goals')));
    await tapVisible(tester, find.byKey(const Key('goals-segment-bucket')));

    // Add PHP 1,000 deducting from Fun Money (default ON).
    await tapVisible(tester, find.byKey(Key('bucket-fund-${item.id}')));
    await tester.enterText(
      find.byKey(const Key('bucket-move-amount')),
      '1000',
    );
    await tapVisible(tester, find.byKey(const Key('bucket-move-confirm')));

    expect(controller.bucketListItems.single.fundedCentavos, 100000);
    expect(controller.activeCycle!.funBudgetCentavos, 260000);
    expect(controller.activeCycle!.bucketBudgetCentavos, 100000);

    // Add PHP 500 externally (turn off Deduct from Fun money).
    await tapVisible(tester, find.byKey(Key('bucket-fund-${item.id}')));
    await tester.enterText(
      find.byKey(const Key('bucket-move-amount')),
      '500',
    );
    await tapVisible(
      tester,
      find.byKey(const Key('bucket-deduct-fun-switch')),
    );
    await tapVisible(tester, find.byKey(const Key('bucket-move-confirm')));

    expect(controller.bucketListItems.single.fundedCentavos, 150000);
    expect(controller.activeCycle!.funBudgetCentavos, 260000);

    // Withdraw PHP 400 returning to Fun Money.
    await tapVisible(tester, find.byKey(Key('bucket-withdraw-${item.id}')));
    await tester.enterText(
      find.byKey(const Key('bucket-move-amount')),
      '400',
    );
    await tapVisible(tester, find.byKey(const Key('bucket-move-confirm')));

    expect(controller.bucketListItems.single.fundedCentavos, 110000);
    expect(controller.activeCycle!.funBudgetCentavos, 300000);
    expect(controller.activeCycle!.bucketBudgetCentavos, 60000);

    // Edit bucket item title & target to 1,000 -> becomes Ready!
    await tapVisible(tester, find.byKey(Key('bucket-edit-${item.id}')));
    await tester.enterText(
      find.byKey(const Key('bucket-title-input')),
      'Keychron Keyboard',
    );
    await tester.enterText(
      find.byKey(const Key('bucket-target-input')),
      '1000',
    );
    await tapVisible(tester, find.byKey(const Key('bucket-save-btn')));

    final updated = controller.bucketListItems.single;
    expect(updated.title, 'Keychron Keyboard');
    expect(updated.targetCentavos, 100000);
    expect(updated.fundedCentavos, 110000);
    expect(updated.status, BucketItemStatus.ready);
  });
}
