import 'dart:math';

import '../../core/utils/time_manila.dart';
import '../models/budget_models.dart';
import 'bucket_list_allocator.dart';
import 'savings_rebalancer.dart';

/// Determines which priority recurring bills and loans belong in a given payday
/// cycle window `[startDate, nextPaydayDate)`.
abstract final class RecurringScheduleHelper {
  static bool isDueInCycle(
    RecurringItemModel item, {
    required String startDate,
    required String nextPaydayDate,
  }) {
    if (!item.isActive || item.deletedAt != null || item.isFlexibleLoan) {
      return false;
    }
    if (item.billingFrequency == BillingFrequency.perPayday) {
      return true;
    }
    final dueDay = item.dueDay;
    if (dueDay == null) {
      return true;
    }
    return TimeManila.isDueDayInCycleWindow(
      dueDay: dueDay,
      startYmd: startDate,
      nextPaydayYmd: nextPaydayDate,
    );
  }
}

class PaydayAllocationRequest {
  const PaydayAllocationRequest({
    required this.netIncomeCentavos,
    this.manualBillsAndLoans = const <RecurringItemModel>[],
    this.payslipDeductions = const <RecurringItemModel>[],
    this.savingsGoals = const <SavingsGoalModel>[],
    this.bucketListItems = const <BucketListItemModel>[],
    this.needsPct = 50,
    this.wantsPct = 30,
    this.savingsPct = 20,
    this.funWantsPct = 50,
    this.leftoverStrategy = LeftoverStrategy.none,
    this.previousLeftoverNeedsCentavos = 0,
    this.previousLeftoverFunCentavos = 0,
    this.leftoverFlexibleLoanRemainingCentavos = 0,
    this.deficitCoverFromSavingsCentavos = 0,
    this.customNeedsCentavos,
    this.customFunCentavos,
    this.customSavingsCentavos,
  });

  final int netIncomeCentavos;
  final List<RecurringItemModel> manualBillsAndLoans;
  final List<RecurringItemModel> payslipDeductions;
  final List<SavingsGoalModel> savingsGoals;
  final List<BucketListItemModel> bucketListItems;
  final int needsPct;
  final int wantsPct;
  final int savingsPct;
  final int funWantsPct;
  final LeftoverStrategy leftoverStrategy;
  final int previousLeftoverNeedsCentavos;
  final int previousLeftoverFunCentavos;
  final int leftoverFlexibleLoanRemainingCentavos;
  final int deficitCoverFromSavingsCentavos;
  final int? customNeedsCentavos;
  final int? customFunCentavos;
  final int? customSavingsCentavos;
}

class PaydayAllocationPlan {
  const PaydayAllocationPlan({
    required this.netIncomeCentavos,
    required this.billsReservedCentavos,
    required this.allocatableRemainderCentavos,
    required this.hadDeficit,
    required this.rawShortfallCentavos,
    required this.deficitCoveredFromSavingsCentavos,
    required this.uncoveredShortfallCentavos,
    required this.needsPct,
    required this.wantsPct,
    required this.savingsPct,
    required this.funWantsPct,
    required this.needsBudgetCentavos,
    required this.funBudgetCentavos,
    required this.bucketBudgetCentavos,
    required this.savingsBudgetCentavos,
    required this.sweepToSavingsCentavos,
    required this.flexibleLoanPaydownCentavos,
    required this.rolloverCentavos,
    required this.unassignedSavingsCentavos,
    required this.confirmedManualBillsAndLoans,
    required this.confirmedPayslipDeductions,
    required this.bucketAllocation,
    required this.paydaySavingsAllocation,
    required this.sweepSavingsAllocation,
  });

  final int netIncomeCentavos;
  final int billsReservedCentavos;
  final int allocatableRemainderCentavos;
  final bool hadDeficit;
  final int rawShortfallCentavos;
  final int deficitCoveredFromSavingsCentavos;
  final int uncoveredShortfallCentavos;
  final int needsPct;
  final int wantsPct;
  final int savingsPct;
  final int funWantsPct;
  final int needsBudgetCentavos;
  final int funBudgetCentavos;
  final int bucketBudgetCentavos;
  final int savingsBudgetCentavos;
  final int sweepToSavingsCentavos;
  final int flexibleLoanPaydownCentavos;
  final int rolloverCentavos;
  final int unassignedSavingsCentavos;
  final List<RecurringItemModel> confirmedManualBillsAndLoans;
  final List<RecurringItemModel> confirmedPayslipDeductions;
  final BucketListAllocationResult bucketAllocation;
  final SavingsAllocationResult paydaySavingsAllocation;
  final SavingsAllocationResult sweepSavingsAllocation;
}

class ExtraIncomeAllocationPlan {
  const ExtraIncomeAllocationPlan({
    required this.amountCentavos,
    required this.mode,
    required this.needsDeltaCentavos,
    required this.funDeltaCentavos,
    required this.bucketDeltaCentavos,
    required this.savingsDeltaCentavos,
    required this.flexibleLoanDeltaCentavos,
    required this.unassignedSavingsDeltaCentavos,
    required this.bucketAllocation,
    required this.savingsAllocation,
  });

  final int amountCentavos;
  final ExtraIncomeMode mode;
  final int needsDeltaCentavos;
  final int funDeltaCentavos;
  final int bucketDeltaCentavos;
  final int savingsDeltaCentavos;
  final int flexibleLoanDeltaCentavos;
  final int unassignedSavingsDeltaCentavos;
  final BucketListAllocationResult bucketAllocation;
  final SavingsAllocationResult savingsAllocation;
}

/// Shared remainder-absorbing 3-way split for integer centavo amounts.
({int needs, int wants, int savings}) _splitThreeWay(
  int totalCentavos,
  int needsPct,
  int wantsPct,
  int savingsPct,
) {
  if (totalCentavos <= 0) {
    return (needs: 0, wants: 0, savings: 0);
  }
  var needs = (totalCentavos * needsPct) ~/ 100;
  var wants = (totalCentavos * wantsPct) ~/ 100;
  var savings = (totalCentavos * savingsPct) ~/ 100;
  var rem = totalCentavos - (needs + wants + savings);

  // Assign leftover 0..2 centavos to the first non-zero weight bucket(s).
  while (rem > 0) {
    if (needsPct > 0) {
      needs++;
      rem--;
      if (rem == 0) break;
    }
    if (wantsPct > 0) {
      wants++;
      rem--;
      if (rem == 0) break;
    }
    if (savingsPct > 0) {
      savings++;
      rem--;
    }
  }
  return (needs: needs, wants: wants, savings: savings);
}

void _validatePercentages(
  int needsPct,
  int wantsPct,
  int savingsPct,
  int funWantsPct,
) {
  if (needsPct < 0 || wantsPct < 0 || savingsPct < 0) {
    throw ArgumentError('Split percentages cannot be negative.');
  }
  if (needsPct + wantsPct + savingsPct != 100) {
    throw ArgumentError(
      'Needs ($needsPct) + Wants ($wantsPct) + Savings ($savingsPct) must sum to 100.',
    );
  }
  if (funWantsPct < 0 || funWantsPct > 100) {
    throw ArgumentError.value(
      funWantsPct,
      'funWantsPct',
      'Fun/Bucket split percentage must be between 0 and 100.',
    );
  }
}

/// Core Payday 3-Layer Allocator:
/// 1) Off-the-top Manual Bills & Loans (with Deficit Guard; zero payslip double-cut)
/// 2) Adjustable 50/30/20 split on remainder + 3-Way Leftover Engine
/// 3) Bucket List priority waterfall & auto-rebalanced Savings allocation
abstract final class PaydayAllocator {
  static PaydayAllocationPlan allocate(PaydayAllocationRequest req) {
    if (req.netIncomeCentavos < 0) {
      throw ArgumentError.value(
        req.netIncomeCentavos,
        'netIncomeCentavos',
        'Net income cannot be negative.',
      );
    }
    if (req.previousLeftoverNeedsCentavos < 0 ||
        req.previousLeftoverFunCentavos < 0 ||
        req.deficitCoverFromSavingsCentavos < 0) {
      throw ArgumentError('Leftover and deficit cover amounts cannot be negative.');
    }
    if ((req.customNeedsCentavos ?? 0) < 0 ||
        (req.customFunCentavos ?? 0) < 0 ||
        (req.customSavingsCentavos ?? 0) < 0) {
      throw ArgumentError('Custom budget amounts cannot be negative.');
    }
    _validatePercentages(
      req.needsPct,
      req.wantsPct,
      req.savingsPct,
      req.funWantsPct,
    );

    for (final item in req.manualBillsAndLoans) {
      if (item.itemType == RecurringItemType.salaryDeduction) {
        throw ArgumentError(
          'Salary deduction "${item.name}" must be passed in payslipDeductions '
          'so it is never double-deducted from net pay.',
        );
      }
      if (item.itemType == RecurringItemType.flexibleLoan) {
        throw ArgumentError(
          'Flexible loan "${item.name}" must not be deducted off the top from payday income.',
        );
      }
    }
    for (final item in req.payslipDeductions) {
      if (item.itemType != RecurringItemType.salaryDeduction) {
        throw ArgumentError(
          'Non-payroll item "${item.name}" cannot be placed in payslipDeductions.',
        );
      }
    }

    final manualBills = req.manualBillsAndLoans
        .where((i) => i.deletedAt == null && i.isActive)
        .toList();
    final payslipItems = req.payslipDeductions
        .where((i) => i.deletedAt == null && i.isActive)
        .toList();

    final billsReserved = manualBills.fold<int>(
      0,
      (sum, item) => sum + item.amountCentavos,
    );

    final rawShortfall = max(0, billsReserved - req.netIncomeCentavos);
    final deficitCover = min(req.deficitCoverFromSavingsCentavos, rawShortfall);
    final uncoveredShortfall = max(0, rawShortfall - deficitCover);
    final hadDeficit = rawShortfall > 0;
    final allocatableRemainder = max(0, req.netIncomeCentavos - billsReserved);

    final hasCustomAmounts = req.customNeedsCentavos != null ||
        req.customFunCentavos != null ||
        req.customSavingsCentavos != null;
    final split = hasCustomAmounts
        ? (
            needs: req.customNeedsCentavos ?? 0,
            wants: req.customFunCentavos ?? 0,
            savings: req.customSavingsCentavos ?? 0,
          )
        : _splitThreeWay(
            allocatableRemainder,
            req.needsPct,
            req.wantsPct,
            req.savingsPct,
          );

    var sweepToSavings = 0;
    var flexibleLoanPaydown = 0;
    var rolloverNeeds = 0;
    var rolloverFun = 0;
    switch (req.leftoverStrategy) {
      case LeftoverStrategy.sweepToSavings:
        sweepToSavings =
            req.previousLeftoverNeedsCentavos + req.previousLeftoverFunCentavos;
      case LeftoverStrategy.payFlexibleLoan:
        final totalLeftover =
            req.previousLeftoverNeedsCentavos + req.previousLeftoverFunCentavos;
        flexibleLoanPaydown = min(
          totalLeftover,
          max(0, req.leftoverFlexibleLoanRemainingCentavos),
        );
        sweepToSavings = totalLeftover - flexibleLoanPaydown;
      case LeftoverStrategy.rollover:
        rolloverNeeds = req.previousLeftoverNeedsCentavos;
        rolloverFun = req.previousLeftoverFunCentavos;
      case LeftoverStrategy.fresh:
      case LeftoverStrategy.none:
        break;
    }

    final rawFun = (split.wants * req.funWantsPct) ~/ 100;
    final rawBucket = split.wants - rawFun;
    final bucketAlloc = BucketListAllocator.allocate(
      amountCentavos: rawBucket,
      items: req.bucketListItems,
    );

    final needsBudget = split.needs + rolloverNeeds;
    final funBudget = rawFun + rolloverFun + bucketAlloc.overflowCentavos;
    final bucketBudget = bucketAlloc.totalAllocatedCentavos;

    final paydaySavingsAlloc = SavingsRebalancer.allocate(
      amountCentavos: split.savings,
      goals: req.savingsGoals,
    );

    // Apply payday grants to an in-memory goal snapshot before allocating sweep
    // so finite goal caps are respected across both allocations.
    final updatedBalanceByGoalId = <String, int>{
      for (final g in paydaySavingsAlloc.grants) g.goalId: g.newCentavos,
    };
    final goalsAfterPayday = req.savingsGoals
        .map(
          (g) => updatedBalanceByGoalId.containsKey(g.id)
              ? g.copyWith(currentCentavos: updatedBalanceByGoalId[g.id])
              : g,
        )
        .toList();

    final sweepSavingsAlloc = SavingsRebalancer.allocate(
      amountCentavos: sweepToSavings,
      goals: goalsAfterPayday,
    );

    final savingsBudget = split.savings + sweepToSavings;
    final unassignedSavings = paydaySavingsAlloc.unassignedSavingsCentavos +
        sweepSavingsAlloc.unassignedSavingsCentavos;

    return PaydayAllocationPlan(
      netIncomeCentavos: req.netIncomeCentavos,
      billsReservedCentavos: billsReserved,
      allocatableRemainderCentavos: allocatableRemainder,
      hadDeficit: hadDeficit,
      rawShortfallCentavos: rawShortfall,
      deficitCoveredFromSavingsCentavos: deficitCover,
      uncoveredShortfallCentavos: uncoveredShortfall,
      needsPct: req.needsPct,
      wantsPct: req.wantsPct,
      savingsPct: req.savingsPct,
      funWantsPct: req.funWantsPct,
      needsBudgetCentavos: needsBudget,
      funBudgetCentavos: funBudget,
      bucketBudgetCentavos: bucketBudget,
      savingsBudgetCentavos: savingsBudget,
      sweepToSavingsCentavos: sweepToSavings,
      flexibleLoanPaydownCentavos: flexibleLoanPaydown,
      rolloverCentavos: rolloverNeeds + rolloverFun,
      unassignedSavingsCentavos: unassignedSavings,
      confirmedManualBillsAndLoans: manualBills,
      confirmedPayslipDeductions: payslipItems,
      bucketAllocation: bucketAlloc,
      paydaySavingsAllocation: paydaySavingsAlloc,
      sweepSavingsAllocation: sweepSavingsAlloc,
    );
  }
}

/// Allocates mid-cycle extra income (side hustles/bonuses) onto the active cycle.
abstract final class ExtraIncomeAllocator {
  static ExtraIncomeAllocationPlan allocateExtra({
    required int amountCentavos,
    required ExtraIncomeMode mode,
    required PaydayCycleModel activeCycle,
    required List<SavingsGoalModel> savingsGoals,
    required List<BucketListItemModel> bucketListItems,
    int? customNeedsPct,
    int? customWantsPct,
    int? customSavingsPct,
    int? targetFlexibleLoanRemainingCentavos,
  }) {
    if (amountCentavos < 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Extra income cannot be negative.',
      );
    }

    if (mode == ExtraIncomeMode.flexibleLoan) {
      final loanPaydown = targetFlexibleLoanRemainingCentavos != null
          ? min(amountCentavos, max(0, targetFlexibleLoanRemainingCentavos))
          : amountCentavos;
      final overflowToSavings = amountCentavos - loanPaydown;
      final savingsAlloc = SavingsRebalancer.allocate(
        amountCentavos: overflowToSavings,
        goals: savingsGoals,
      );
      return ExtraIncomeAllocationPlan(
        amountCentavos: amountCentavos,
        mode: mode,
        needsDeltaCentavos: 0,
        funDeltaCentavos: 0,
        bucketDeltaCentavos: 0,
        savingsDeltaCentavos: overflowToSavings,
        flexibleLoanDeltaCentavos: loanPaydown,
        unassignedSavingsDeltaCentavos: savingsAlloc.unassignedSavingsCentavos,
        bucketAllocation: const BucketListAllocationResult(
          totalRequestedCentavos: 0,
          grants: <BucketListGrant>[],
          overflowCentavos: 0,
          totalAllocatedCentavos: 0,
        ),
        savingsAllocation: savingsAlloc,
      );
    }

    late final int needsPct;
    late final int wantsPct;
    late final int savingsPct;

    switch (mode) {
      case ExtraIncomeMode.savingsOnly:
        needsPct = 0;
        wantsPct = 0;
        savingsPct = 100;
      case ExtraIncomeMode.standard:
        needsPct = activeCycle.needsPct;
        wantsPct = activeCycle.wantsPct;
        savingsPct = activeCycle.savingsPct;
      case ExtraIncomeMode.custom:
        needsPct = customNeedsPct ?? activeCycle.needsPct;
        wantsPct = customWantsPct ?? activeCycle.wantsPct;
        savingsPct = customSavingsPct ?? activeCycle.savingsPct;
      case ExtraIncomeMode.flexibleLoan:
        needsPct = 0;
        wantsPct = 0;
        savingsPct = 100;
    }

    _validatePercentages(
      needsPct,
      wantsPct,
      savingsPct,
      activeCycle.funWantsPct,
    );

    final split = _splitThreeWay(
      amountCentavos,
      needsPct,
      wantsPct,
      savingsPct,
    );

    final rawFun = (split.wants * activeCycle.funWantsPct) ~/ 100;
    final rawBucket = split.wants - rawFun;
    final bucketAlloc = BucketListAllocator.allocate(
      amountCentavos: rawBucket,
      items: bucketListItems,
    );

    final savingsAlloc = SavingsRebalancer.allocate(
      amountCentavos: split.savings,
      goals: savingsGoals,
    );

    return ExtraIncomeAllocationPlan(
      amountCentavos: amountCentavos,
      mode: mode,
      needsDeltaCentavos: split.needs,
      funDeltaCentavos: rawFun + bucketAlloc.overflowCentavos,
      bucketDeltaCentavos: bucketAlloc.totalAllocatedCentavos,
      savingsDeltaCentavos: split.savings,
      flexibleLoanDeltaCentavos: 0,
      unassignedSavingsDeltaCentavos: savingsAlloc.unassignedSavingsCentavos,
      bucketAllocation: bucketAlloc,
      savingsAllocation: savingsAlloc,
    );
  }
}
