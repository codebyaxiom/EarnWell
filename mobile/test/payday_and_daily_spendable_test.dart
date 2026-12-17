import 'package:earnwell/domain/engine/daily_spendable_calculator.dart';
import 'package:earnwell/domain/engine/payday_allocator.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const now = '2026-12-15T08:00:00.000+08:00';

  List<SavingsGoalModel> defaultGoals() => <SavingsGoalModel>[
        const SavingsGoalModel(
          id: 'g-ef',
          userId: 'local_owner',
          name: 'Emergency Fund',
          goalType: SavingsGoalType.emergency,
          allocationWeight: 50,
          sortOrder: 1,
          updatedAt: now,
        ),
        const SavingsGoalModel(
          id: 'g-sink',
          userId: 'local_owner',
          name: 'Sinking Fund',
          goalType: SavingsGoalType.sinking,
          allocationWeight: 30,
          sortOrder: 2,
          updatedAt: now,
        ),
        const SavingsGoalModel(
          id: 'g-lt',
          userId: 'local_owner',
          name: 'Long-Term Savings',
          goalType: SavingsGoalType.investment,
          allocationWeight: 20,
          sortOrder: 3,
          updatedAt: now,
        ),
      ];

  group('PaydayAllocator & ExtraIncomeAllocator', () {
    test('matches exact combined 3-layer example (20k -> 8k bills -> 12k 50/30/20)', () {
      const rent = RecurringItemModel(
        id: 'bill-rent',
        userId: 'local_owner',
        name: 'Rent + Utilities',
        itemType: RecurringItemType.manualBill,
        amountCentavos: 800000, // PHP 8,000
        updatedAt: now,
      );
      const sssLoan = RecurringItemModel(
        id: 'ded-sss',
        userId: 'local_owner',
        name: 'SSS Salary Loan',
        itemType: RecurringItemType.salaryDeduction,
        amountCentavos: 150000, // Auto-cut on payslip; NEVER double-subtract
        totalInstallments: 12,
        paidInstallments: 4,
        updatedAt: now,
      );
      const bucketItem = BucketListItemModel(
        id: 'b-phone',
        userId: 'local_owner',
        title: 'Earbuds',
        itemType: BucketItemType.item,
        targetCentavos: 250000,
        priority: 1,
        updatedAt: now,
      );

      final plan = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 2000000, // PHP 20,000
          manualBillsAndLoans: const <RecurringItemModel>[rent],
          payslipDeductions: const <RecurringItemModel>[sssLoan],
          savingsGoals: defaultGoals(),
          bucketListItems: const <BucketListItemModel>[bucketItem],
        ),
      );

      expect(plan.hadDeficit, isFalse);
      expect(plan.billsReservedCentavos, 800000);
      expect(plan.allocatableRemainderCentavos, 1200000);
      expect(plan.needsBudgetCentavos, 600000); // PHP 6,000
      expect(plan.funBudgetCentavos, 180000); // PHP 1,800
      expect(plan.bucketBudgetCentavos, 180000); // PHP 1,800
      expect(plan.savingsBudgetCentavos, 240000); // PHP 2,400
      expect(plan.unassignedSavingsCentavos, 0);
      expect(plan.confirmedPayslipDeductions.length, 1);

      // Total conservation check: 8,000 + 6,000 + 1,800 + 1,800 + 2,400 == 20,000.
      final totalDistributed = plan.billsReservedCentavos +
          plan.needsBudgetCentavos +
          plan.funBudgetCentavos +
          plan.bucketBudgetCentavos +
          plan.paydaySavingsAllocation.totalAllocatedCentavos +
          plan.unassignedSavingsCentavos;
      expect(totalDistributed, 2000000);
    });

    test('conserves odd centavos with zero remainder loss and guards salary deductions', () {
      final plan = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 1001,
          savingsGoals: defaultGoals(),
          funWantsPct: 50,
          needsPct: 50,
          wantsPct: 30,
          savingsPct: 20,
        ),
      );

      // 50% = 500 (+1 remainder = 501), 30% = 300, 20% = 200 -> 1001.
      // Because bucket list is empty, all 300 Wants overflows cleanly into Fun Money.
      expect(plan.needsBudgetCentavos, 501);
      expect(plan.funBudgetCentavos, 300);
      expect(plan.savingsBudgetCentavos, 200);

      expect(
        () => PaydayAllocator.allocate(
          const PaydayAllocationRequest(
            netIncomeCentavos: 100000,
            manualBillsAndLoans: <RecurringItemModel>[
              RecurringItemModel(
                id: 'ded-1',
                userId: 'local_owner',
                name: 'Pag-IBIG Loan',
                itemType: RecurringItemType.salaryDeduction,
                amountCentavos: 50000,
                updatedAt: now,
              ),
            ],
          ),
        ),
        throwsArgumentError,
      );
    });

    test('activates Deficit Guard when bills exceed net income', () {
      const rent = RecurringItemModel(
        id: 'b1',
        userId: 'local_owner',
        name: 'Rent',
        itemType: RecurringItemType.manualBill,
        amountCentavos: 1200000,
        updatedAt: now,
      );

      final plan = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 900000, // Short by PHP 3,000
          manualBillsAndLoans: const <RecurringItemModel>[rent],
          savingsGoals: defaultGoals(),
          deficitCoverFromSavingsCentavos: 200000, // Cover PHP 2,000
        ),
      );

      expect(plan.hadDeficit, isTrue);
      expect(plan.rawShortfallCentavos, 300000);
      expect(plan.deficitCoveredFromSavingsCentavos, 200000);
      expect(plan.uncoveredShortfallCentavos, 100000);
      expect(plan.allocatableRemainderCentavos, 0);
      expect(plan.needsBudgetCentavos, 0);
      expect(plan.funBudgetCentavos, 0);
      expect(plan.savingsBudgetCentavos, 0);
    });

    test('applies 3-Way Leftover Engine (sweepToSavings, rollover, fresh) cleanly', () {
      final cappedGoals = <SavingsGoalModel>[
        const SavingsGoalModel(
          id: 'g-cap',
          userId: 'local_owner',
          name: 'Phone Repair',
          goalType: SavingsGoalType.sinking,
          targetCentavos: 300000,
          currentCentavos: 200000, // Needs only 100,000
          allocationWeight: 100,
          sortOrder: 1,
          updatedAt: now,
        ),
      ];

      // 20% of 1,000,000 = 200,000 -> g-cap takes 100,000 (full), 100,000 unassigned.
      // Sweep of 50,000 leftover must also see g-cap is full -> 50,000 unassigned.
      final swept = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 1000000,
          savingsGoals: cappedGoals,
          leftoverStrategy: LeftoverStrategy.sweepToSavings,
          previousLeftoverNeedsCentavos: 30000,
          previousLeftoverFunCentavos: 20000,
        ),
      );
      expect(swept.sweepToSavingsCentavos, 50000);
      expect(swept.savingsBudgetCentavos, 250000);
      expect(swept.paydaySavingsAllocation.totalAllocatedCentavos, 100000);
      expect(swept.sweepSavingsAllocation.totalAllocatedCentavos, 0);
      expect(swept.unassignedSavingsCentavos, 150000);

      final rolled = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 1000000,
          savingsGoals: defaultGoals(),
          leftoverStrategy: LeftoverStrategy.rollover,
          previousLeftoverNeedsCentavos: 30000,
          previousLeftoverFunCentavos: 20000,
        ),
      );
      expect(rolled.needsBudgetCentavos, 530000);
      expect(rolled.funBudgetCentavos, 320000);
      expect(rolled.rolloverCentavos, 50000);

      final fresh = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 1000000,
          savingsGoals: defaultGoals(),
          leftoverStrategy: LeftoverStrategy.fresh,
          previousLeftoverNeedsCentavos: 30000,
          previousLeftoverFunCentavos: 20000,
        ),
      );
      expect(fresh.needsBudgetCentavos, 500000);
      expect(fresh.funBudgetCentavos, 300000);
      expect(fresh.savingsBudgetCentavos, 200000);
    });

    test('ExtraIncomeAllocator distributes mid-cycle bonuses cleanly', () {
      const cycle = PaydayCycleModel(
        id: 'c1',
        userId: 'local_owner',
        cycleLabel: 'Dec 15',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        needsBudgetCentavos: 600000,
        funBudgetCentavos: 180000,
        bucketBudgetCentavos: 180000,
        savingsBudgetCentavos: 240000,
        updatedAt: now,
      );

      final savingsOnly = ExtraIncomeAllocator.allocateExtra(
        amountCentavos: 300000,
        mode: ExtraIncomeMode.savingsOnly,
        activeCycle: cycle,
        savingsGoals: defaultGoals(),
        bucketListItems: const <BucketListItemModel>[],
      );
      expect(savingsOnly.needsDeltaCentavos, 0);
      expect(savingsOnly.funDeltaCentavos, 0);
      expect(savingsOnly.savingsDeltaCentavos, 300000);
      expect(savingsOnly.savingsAllocation.totalAllocatedCentavos, 300000);

      final custom = ExtraIncomeAllocator.allocateExtra(
        amountCentavos: 100000,
        mode: ExtraIncomeMode.custom,
        activeCycle: cycle,
        savingsGoals: defaultGoals(),
        bucketListItems: const <BucketListItemModel>[],
        customNeedsPct: 60,
        customWantsPct: 10,
        customSavingsPct: 30,
      );
      expect(custom.needsDeltaCentavos, 60000);
      expect(custom.funDeltaCentavos, 10000);
      expect(custom.savingsDeltaCentavos, 30000);
    });
  });

  group('DailySpendableCalculator', () {
    const cycle = PaydayCycleModel(
      id: 'c1',
      userId: 'local_owner',
      cycleLabel: 'Dec 15',
      cadence: PayCadence.semiMonthly,
      startDate: '2026-12-15',
      nextPaydayDate: '2026-12-30',
      netIncomeCentavos: 2000000,
      billsReservedCentavos: 800000,
      needsBudgetCentavos: 600000, // PHP 6,000 across 15 days = PHP 400/day
      funBudgetCentavos: 180000,
      bucketBudgetCentavos: 180000,
      savingsBudgetCentavos: 240000,
      updatedAt: now,
    );

    test('rolls unspent daily needs forward and isolates Fun Money', () {
      // Day 1 (15 days): spent 260 Needs + 500 Fun Money.
      final day1 = DailySpendableCalculator.calculate(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 26000,
        funSpentInCycleCentavos: 50000,
      );
      expect(day1.daysRemainingInclusive, 15);
      expect(day1.dailyLimitCentavos, 40000); // PHP 400.00
      expect(day1.remainingTodayCentavos, 14000); // PHP 140.00 left today
      expect(day1.isOverspentToday, isFalse);
      expect(day1.tomorrowProjectedLimitCentavos, 41000); // (6000-260)/14 = 410
      expect(day1.funRemainingCentavos, 130000); // 1800 - 500 = 1300

      // Day 2 (14 days): spentBeforeToday = 26000 -> Start-of-day limit = 410.00.
      final day2 = DailySpendableCalculator.calculate(
        cycle: cycle,
        todayYmd: '2026-12-16',
        needsSpentBeforeTodayCentavos: 26000,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 50000,
      );
      expect(day2.daysRemainingInclusive, 14);
      expect(day2.dailyLimitCentavos, 41000);
      expect(day2.remainingTodayCentavos, 41000);
    });

    test('flags overspend honestly and recalibrates tomorrow downward', () {
      // Day 1: overspend PHP 540 vs PHP 400 limit.
      final day1 = DailySpendableCalculator.calculate(
        cycle: cycle,
        todayYmd: '2026-12-15',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 54000,
        funSpentInCycleCentavos: 0,
      );
      expect(day1.isOverspentToday, isTrue);
      expect(day1.overspentByCentavos, 14000);
      expect(day1.remainingTodayCentavos, -14000);
      expect(day1.tomorrowProjectedLimitCentavos, 39000); // (6000-540)/14 = 390

      // Day 2 confirms start-of-day limit recalibrated to PHP 390.00.
      final day2 = DailySpendableCalculator.calculate(
        cycle: cycle,
        todayYmd: '2026-12-16',
        needsSpentBeforeTodayCentavos: 54000,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 0,
      );
      expect(day2.dailyLimitCentavos, 39000);
    });
  });

  group('RecurringScheduleHelper & Flexible Loans', () {
    test('filters monthly bills by cycle cutoff window while including perPayday and excluding flexibleLoan', () {
      const due20 = RecurringItemModel(
        id: 'b20',
        userId: 'local_owner',
        name: 'GLoan',
        itemType: RecurringItemType.manualLoan,
        amountCentavos: 250000,
        dueDay: 20,
        billingFrequency: BillingFrequency.monthly,
        updatedAt: now,
      );
      const due5 = RecurringItemModel(
        id: 'b5',
        userId: 'local_owner',
        name: 'Water',
        itemType: RecurringItemType.manualBill,
        amountCentavos: 60000,
        dueDay: 5,
        billingFrequency: BillingFrequency.monthly,
        updatedAt: now,
      );
      const everyPayday = RecurringItemModel(
        id: 'bp',
        userId: 'local_owner',
        name: 'Allowance Support',
        itemType: RecurringItemType.manualBill,
        amountCentavos: 100000,
        billingFrequency: BillingFrequency.perPayday,
        updatedAt: now,
      );
      const familyLoan = RecurringItemModel(
        id: 'fl',
        userId: 'local_owner',
        name: 'Mom',
        itemType: RecurringItemType.flexibleLoan,
        amountCentavos: 0,
        principalCentavos: 1000000,
        updatedAt: now,
      );

      expect(
        RecurringScheduleHelper.isDueInCycle(
          due20,
          startDate: '2026-12-15',
          nextPaydayDate: '2026-12-30',
        ),
        isTrue,
      );
      expect(
        RecurringScheduleHelper.isDueInCycle(
          due5,
          startDate: '2026-12-15',
          nextPaydayDate: '2026-12-30',
        ),
        isFalse,
      );
      expect(
        RecurringScheduleHelper.isDueInCycle(
          everyPayday,
          startDate: '2026-12-15',
          nextPaydayDate: '2026-12-30',
        ),
        isTrue,
      );
      expect(
        RecurringScheduleHelper.isDueInCycle(
          familyLoan,
          startDate: '2026-12-15',
          nextPaydayDate: '2026-12-30',
        ),
        isFalse,
      );
    });

    test('PaydayAllocator rejects flexible_loan and caps LeftoverStrategy.payFlexibleLoan with savings overflow', () {
      const familyLoan = RecurringItemModel(
        id: 'fl',
        userId: 'local_owner',
        name: 'Mom',
        itemType: RecurringItemType.flexibleLoan,
        amountCentavos: 0,
        principalCentavos: 1000000,
        updatedAt: now,
      );

      expect(
        () => PaydayAllocator.allocate(
          const PaydayAllocationRequest(
            netIncomeCentavos: 1000000,
            manualBillsAndLoans: <RecurringItemModel>[familyLoan],
          ),
        ),
        throwsArgumentError,
      );

      final plan = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: 1000000,
          savingsGoals: defaultGoals(),
          leftoverStrategy: LeftoverStrategy.payFlexibleLoan,
          previousLeftoverNeedsCentavos: 80000,
          previousLeftoverFunCentavos: 40000, // PHP 1,200 total leftover
          leftoverFlexibleLoanRemainingCentavos: 50000, // Only PHP 500 left
        ),
      );
      expect(plan.flexibleLoanPaydownCentavos, 50000);
      expect(plan.sweepToSavingsCentavos, 70000);
      expect(plan.savingsBudgetCentavos, 270000); // 200,000 + 70,000 overflow
    });

    test('ExtraIncomeAllocator routes flexibleLoan chunk and sends overflow to savings', () {
      const cycle = PaydayCycleModel(
        id: 'c1',
        userId: 'local_owner',
        cycleLabel: 'Dec 15',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        needsBudgetCentavos: 600000,
        funBudgetCentavos: 180000,
        bucketBudgetCentavos: 180000,
        savingsBudgetCentavos: 240000,
        updatedAt: now,
      );

      final plan = ExtraIncomeAllocator.allocateExtra(
        amountCentavos: 500000,
        mode: ExtraIncomeMode.flexibleLoan,
        activeCycle: cycle,
        savingsGoals: defaultGoals(),
        bucketListItems: const <BucketListItemModel>[],
        targetFlexibleLoanRemainingCentavos: 300000,
      );
      expect(plan.needsDeltaCentavos, 0);
      expect(plan.funDeltaCentavos, 0);
      expect(plan.flexibleLoanDeltaCentavos, 300000);
      expect(plan.savingsDeltaCentavos, 200000);
      expect(plan.savingsAllocation.totalAllocatedCentavos, 200000);
    });
  });
}
