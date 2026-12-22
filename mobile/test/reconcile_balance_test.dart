import 'package:earnwell/core/theme/earnwell_theme.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/engine/balance_reconciler.dart';
import 'package:earnwell/domain/engine/insights_calculator.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/features/today/today_screen.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PaydayCycleModel _sampleCycle({
  int needsBudgetCentavos = 1000000, // PHP 10,000
  int funBudgetCentavos = 300000, // PHP 3,000
}) {
  return PaydayCycleModel(
    id: 'cycle-1',
    userId: 'local_owner',
    cycleLabel: 'Dec 15',
    cadence: PayCadence.semiMonthly,
    startDate: '2026-12-15',
    nextPaydayDate: '2026-12-25', // 10 days remaining from 2026-12-15
    netIncomeCentavos: 2000000,
    billsReservedCentavos: 0,
    needsPct: 50,
    wantsPct: 30,
    savingsPct: 20,
    funWantsPct: 50,
    needsBudgetCentavos: needsBudgetCentavos,
    funBudgetCentavos: funBudgetCentavos,
    bucketBudgetCentavos: 300000,
    savingsBudgetCentavos: 400000,
    unassignedSavingsCentavos: 0,
    rolloverCentavos: 0,
    status: 'active',
    updatedAt: '2026-12-15T08:00:00.000+08:00',
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('BalanceReconciler (pure Dart)', () {
    test('missed expenses recalibrate daily limit without causing today overspend', () {
      final cycle = _sampleCycle();
      // 10 days left from 2026-12-15 -> 2026-12-25. Needs left = 1,000,000 -> P1,000/day.
      // User actually holds P6,000 (missing P4,000 across forgotten days).
      final p = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 0,
        bucket: ReconcileBucket.needs,
        actualCashOnHandCentavos: 600000,
      );

      expect(p.direction, ReconciliationDirection.missedExpenses);
      expect(p.deltaCentavos, 400000);
      expect(p.previousDailyLimitCentavos, 100000);
      expect(p.newDailyLimitCentavos, 60000);
      expect(p.newRemainingTodayCentavos, 60000);
    });

    test('missed expenses respect spending already logged today and zero cash on hand', () {
      final cycle = _sampleCycle();
      // Needs left = 1,000,000 - 100,000 (before) - 50,000 (today) = 850,000.
      // User actually holds P0 -> missed 850,000 before today.
      final p = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 100000,
        needsSpentTodayCentavos: 50000,
        funSpentInCycleCentavos: 0,
        bucket: ReconcileBucket.needs,
        actualCashOnHandCentavos: 0,
      );

      expect(p.direction, ReconciliationDirection.missedExpenses);
      expect(p.deltaCentavos, 850000);
      // Start-of-day balance becomes 1,000,000 - 950,000 = 50,000 -> P50/day limit.
      expect(p.newDailyLimitCentavos, 5000);
      expect(p.newRemainingTodayCentavos, -45000);
    });

    test('surplus cash recovers cleanly from negative overspent balance', () {
      final cycle = _sampleCycle(needsBudgetCentavos: 500000);
      // Over-logged by P1,000 (raw remaining = -100,000). User actually holds P2,000.
      final p = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 600000,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 0,
        bucket: ReconcileBucket.needs,
        actualCashOnHandCentavos: 200000,
      );

      expect(p.direction, ReconciliationDirection.surplusBudget);
      expect(p.currentRemainingCentavos, -100000);
      expect(p.deltaCentavos, 300000);
      expect(p.newDailyLimitCentavos, 20000);
    });

    test('handles Fun money both directions and no-op when equal', () {
      final cycle = _sampleCycle();
      final balanced = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 50000,
        bucket: ReconcileBucket.funMoney,
        actualCashOnHandCentavos: 250000,
      );
      expect(balanced.direction, ReconciliationDirection.alreadyBalanced);
      expect(balanced.deltaCentavos, 0);

      final down = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 50000,
        bucket: ReconcileBucket.funMoney,
        actualCashOnHandCentavos: 100000,
      );
      expect(down.direction, ReconciliationDirection.missedExpenses);
      expect(down.deltaCentavos, 150000);
      expect(down.newFunRemainingCentavos, 100000);

      final up = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 50000,
        bucket: ReconcileBucket.funMoney,
        actualCashOnHandCentavos: 400000,
      );
      expect(up.direction, ReconciliationDirection.surplusBudget);
      expect(up.deltaCentavos, 150000);
      expect(up.newFunRemainingCentavos, 400000);
    });
  });

  group('BudgetRepository reconcile + undo', () {
    test('backdates missed expenses, updates Insights, marks dirty, and undoes cleanly', () async {
      final db = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
      await db.open();
      addTearDown(db.close);
      final repo = BudgetRepository(db);

      final start = await repo.startPaydayCycle(
        cycleLabel: 'Dec 15',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-25', // 10 days from Dec 15
        netIncomeCentavos: 2000000,
        nowIso: '2026-12-15T08:00:00.000+08:00',
      );
      // Needs budget = 1,000,000 -> P1,000/day. Reconcile down to P7,000 (delta P3,000).
      final downRes = await repo.reconcileBucketBalance(
        cycleId: start.cycle.id,
        bucket: ReconcileBucket.needs,
        actualCashOnHandCentavos: 700000,
        todayYmd: '2026-12-15',
        note: 'Missed 3 days',
        nowIso: '2026-12-15T12:00:00.000+08:00',
      );

      expect(downRes.didChange, isTrue);
      expect(downRes.createdExpenseId, isNotNull);

      final expenses = await repo.listExpensesForCycle(start.cycle.id);
      expect(expenses.length, 1);
      expect(expenses.first.category, 'Balance Adjustment');
      expect(expenses.first.note, 'Missed 3 days');
      expect(expenses.first.spentAt, '2026-12-14T23:59:00.000+08:00');
      expect(expenses.first.syncStatus, 'dirty');

      final snap = await repo.getDailySpendableSnapshot(todayYmd: '2026-12-15');
      expect(snap!.needsSpentTodayCentavos, 0);
      expect(snap.isOverspentToday, isFalse);
      expect(snap.dailyLimitCentavos, 70000);

      final insights = InsightsCalculator.build(
        cycles: <PaydayCycleModel>[start.cycle],
        expensesByCycleId: <String, List<ExpenseModel>>{
          start.cycle.id: expenses,
        },
        savingsGoals: await repo.listSavingsGoals(),
        flexibleLoans: const <RecurringItemModel>[],
      );
      expect(insights.selectedCycle!.needsSpentCentavos, 300000);
      expect(insights.topCategories.first.category, 'Balance Adjustment');

      // Undo downward adjustment.
      await repo.undoBalanceReconciliation(downRes);
      expect(await repo.listExpensesForCycle(start.cycle.id), isEmpty);
      final afterUndoDown =
          await repo.getDailySpendableSnapshot(todayYmd: '2026-12-15');
      expect(afterUndoDown!.dailyLimitCentavos, 100000);

      // Reconcile upward (+P2,000 surplus) and undo.
      final upRes = await repo.reconcileBucketBalance(
        cycleId: start.cycle.id,
        bucket: ReconcileBucket.needs,
        actualCashOnHandCentavos: 1200000,
        todayYmd: '2026-12-15',
        nowIso: '2026-12-15T13:00:00.000+08:00',
      );
      expect(upRes.didChange, isTrue);
      expect(upRes.previousBucketBudgetCentavos, 1000000);
      final afterUp =
          await repo.getDailySpendableSnapshot(todayYmd: '2026-12-15');
      expect(afterUp!.dailyLimitCentavos, 120000);
      expect((await repo.getActiveCycle())!.netIncomeCentavos, 2000000);

      await repo.undoBalanceReconciliation(upRes);
      final afterUndoUp =
          await repo.getDailySpendableSnapshot(todayYmd: '2026-12-15');
      expect(afterUndoUp!.dailyLimitCentavos, 100000);
    });
  });

  testWidgets(
    'TodayScreen opens Reconcile sheet, previews live impact, applies, undoes, and reconciles Fun money upward',
    (tester) async {
      final db = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
      await db.open();
      addTearDown(db.close);
      final repo = BudgetRepository(db);
      final controller = EarnWellController(
        database: db,
        repository: repo,
        todayYmdProvider: () => '2026-12-15',
      );
      await controller.initialize();
      await controller.completeFastOnboarding(
        currencyCode: 'PHP',
        cadence: PayCadence.semiMonthly,
        cycleLabel: 'Dec 15',
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-25', // 10 days
        netIncomeCentavos: 2000000, // Needs = 10k (P1,000/day), Fun = 3k
        bills: const <OnboardingBillDraft>[],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: EarnWellTheme.dark(),
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, __) => TodayScreen(
                controller: controller,
                onOpenQuickAdd: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      String heroAmount() =>
          tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data!;
      String funAmount() => tester
          .widget<Text>(find.byKey(const Key('today-fun-money-amount')))
          .data!;

      expect(heroAmount(), '₱1,000.00');

      await tester.tap(find.byKey(const Key('today-reconcile-needs-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('reconcile-amount-input')),
        '6000',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reconcile-preview-card')), findsOneWidget);
      expect(find.textContaining('₱4,000.00'), findsWidgets);
      expect(find.textContaining('₱600.00'), findsWidgets);

      await tester.tap(find.byKey(const Key('reconcile-submit-btn')));
      await tester.pumpAndSettle();

      expect(heroAmount(), '₱600.00');

      // Tap SnackBar Undo to restore P1,000.00.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(heroAmount(), '₱1,000.00');

      // With no Bucket List items, 100% of Wants (P6,000) goes to Fun money.
      // Reconcile Fun money upward from P6,000 -> P7,500.
      expect(funAmount(), '₱6,000.00');
      await tester.tap(find.byKey(const Key('today-reconcile-fun-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('reconcile-amount-input')),
        '7500',
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Add ₱1,500.00 to Fun money budget'), findsOneWidget);
      await tester.tap(find.byKey(const Key('reconcile-submit-btn')));
      await tester.pumpAndSettle();

      expect(funAmount(), '₱7,500.00');
    },
  );
}
