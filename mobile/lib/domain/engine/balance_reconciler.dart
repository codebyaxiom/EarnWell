import 'dart:math';

import '../models/budget_models.dart';
import 'daily_spendable_calculator.dart';

/// Bucket eligible for manual cash-on-hand reconciliation.
enum ReconcileBucket {
  totalWallet,
  needs,
  funMoney,
}

/// Direction of adjustment required to align EarnWell with actual cash on hand.
enum ReconciliationDirection {
  alreadyBalanced,
  missedExpenses,
  surplusBudget,
}

/// Deterministic preview describing the impact of reconciling a bucket balance.
class BalanceReconciliationPreview {
  const BalanceReconciliationPreview({
    required this.bucket,
    required this.direction,
    required this.currentRemainingCentavos,
    required this.actualCashOnHandCentavos,
    required this.deltaCentavos,
    required this.previousDailyLimitCentavos,
    required this.newDailyLimitCentavos,
    required this.previousRemainingTodayCentavos,
    required this.newRemainingTodayCentavos,
    required this.newTomorrowProjectedLimitCentavos,
    required this.newFunRemainingCentavos,
    this.needsDeltaCentavos = 0,
    this.funDeltaCentavos = 0,
    this.newNeedsRemainingCentavos = 0,
  });

  final ReconcileBucket bucket;
  final ReconciliationDirection direction;
  final int currentRemainingCentavos;
  final int actualCashOnHandCentavos;
  final int deltaCentavos;
  final int previousDailyLimitCentavos;
  final int newDailyLimitCentavos;
  final int previousRemainingTodayCentavos;
  final int newRemainingTodayCentavos;
  final int newTomorrowProjectedLimitCentavos;
  final int newFunRemainingCentavos;
  final int needsDeltaCentavos;
  final int funDeltaCentavos;
  final int newNeedsRemainingCentavos;
}

/// Pure Dart calculator for manual cash-on-hand reconciliation.
///
/// Supports reconciling total wallet cash (Needs + Fun combined proportionally)
/// or an individual bucket. Missed spending backdates adjustments to yesterday
/// so today's Daily Spendable recalibrates smoothly across remaining days.
/// Surplus cash raises only spendable budget(s) without distorting net pay.
abstract final class BalanceReconciler {
  static BalanceReconciliationPreview preview({
    required PaydayCycleModel cycle,
    required String todayYmd,
    required int needsSpentBeforeTodayCentavos,
    required int needsSpentTodayCentavos,
    required int funSpentInCycleCentavos,
    required ReconcileBucket bucket,
    required int actualCashOnHandCentavos,
  }) {
    if (actualCashOnHandCentavos < 0) {
      throw ArgumentError.value(
        actualCashOnHandCentavos,
        'actualCashOnHandCentavos',
        'Actual cash on hand cannot be negative.',
      );
    }

    final baseline = DailySpendableCalculator.calculate(
      cycle: cycle,
      todayYmd: todayYmd,
      needsSpentBeforeTodayCentavos: needsSpentBeforeTodayCentavos,
      needsSpentTodayCentavos: needsSpentTodayCentavos,
      funSpentInCycleCentavos: funSpentInCycleCentavos,
    );

    final rawNeedsRemaining = cycle.needsBudgetCentavos -
        needsSpentBeforeTodayCentavos -
        needsSpentTodayCentavos;
    final rawFunRemaining = cycle.funBudgetCentavos - funSpentInCycleCentavos;

    if (bucket == ReconcileBucket.totalWallet) {
      final rawTotalRemaining = rawNeedsRemaining + rawFunRemaining;
      if (actualCashOnHandCentavos == rawTotalRemaining) {
        return BalanceReconciliationPreview(
          bucket: bucket,
          direction: ReconciliationDirection.alreadyBalanced,
          currentRemainingCentavos: rawTotalRemaining,
          actualCashOnHandCentavos: actualCashOnHandCentavos,
          deltaCentavos: 0,
          previousDailyLimitCentavos: baseline.dailyLimitCentavos,
          newDailyLimitCentavos: baseline.dailyLimitCentavos,
          previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newTomorrowProjectedLimitCentavos:
              baseline.tomorrowProjectedLimitCentavos,
          newFunRemainingCentavos: rawFunRemaining,
          needsDeltaCentavos: 0,
          funDeltaCentavos: 0,
          newNeedsRemainingCentavos: rawNeedsRemaining,
        );
      }

      if (actualCashOnHandCentavos < rawTotalRemaining) {
        final gap = rawTotalRemaining - actualCashOnHandCentavos;
        final posNeeds = max(0, rawNeedsRemaining);
        final posFun = max(0, rawFunRemaining);
        final posSum = posNeeds + posFun;

        int needsMissed;
        int funMissed;
        if (posSum > 0 && gap <= posSum) {
          needsMissed = min(posNeeds, (gap * posNeeds) ~/ posSum);
          funMissed = min(posFun, gap - needsMissed);
          final rem = gap - needsMissed - funMissed;
          if (rem > 0) {
            if (posNeeds - needsMissed >= rem) {
              needsMissed += rem;
            } else {
              funMissed += rem;
            }
          }
        } else {
          needsMissed = posNeeds + (gap - posSum);
          funMissed = posFun;
        }

        final simulated = DailySpendableCalculator.calculate(
          cycle: cycle,
          todayYmd: todayYmd,
          needsSpentBeforeTodayCentavos:
              needsSpentBeforeTodayCentavos + needsMissed,
          needsSpentTodayCentavos: needsSpentTodayCentavos,
          funSpentInCycleCentavos: funSpentInCycleCentavos + funMissed,
        );
        return BalanceReconciliationPreview(
          bucket: bucket,
          direction: ReconciliationDirection.missedExpenses,
          currentRemainingCentavos: rawTotalRemaining,
          actualCashOnHandCentavos: actualCashOnHandCentavos,
          deltaCentavos: gap,
          previousDailyLimitCentavos: baseline.dailyLimitCentavos,
          newDailyLimitCentavos: simulated.dailyLimitCentavos,
          previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newRemainingTodayCentavos: simulated.remainingTodayCentavos,
          newTomorrowProjectedLimitCentavos:
              simulated.tomorrowProjectedLimitCentavos,
          newFunRemainingCentavos: rawFunRemaining - funMissed,
          needsDeltaCentavos: needsMissed,
          funDeltaCentavos: funMissed,
          newNeedsRemainingCentavos: rawNeedsRemaining - needsMissed,
        );
      }

      final surplus = actualCashOnHandCentavos - rawTotalRemaining;
      final wNeeds = cycle.needsPct;
      final wFun = cycle.wantsPct;
      final wSum = wNeeds + wFun;
      final needsAdd =
          wSum <= 0 ? (surplus * 5) ~/ 8 : (surplus * wNeeds) ~/ wSum;
      final funAdd = surplus - needsAdd;

      final simulated = DailySpendableCalculator.calculate(
        cycle: cycle.copyWith(
          needsBudgetCentavos: cycle.needsBudgetCentavos + needsAdd,
          funBudgetCentavos: cycle.funBudgetCentavos + funAdd,
        ),
        todayYmd: todayYmd,
        needsSpentBeforeTodayCentavos: needsSpentBeforeTodayCentavos,
        needsSpentTodayCentavos: needsSpentTodayCentavos,
        funSpentInCycleCentavos: funSpentInCycleCentavos,
      );
      return BalanceReconciliationPreview(
        bucket: bucket,
        direction: ReconciliationDirection.surplusBudget,
        currentRemainingCentavos: rawTotalRemaining,
        actualCashOnHandCentavos: actualCashOnHandCentavos,
        deltaCentavos: surplus,
        previousDailyLimitCentavos: baseline.dailyLimitCentavos,
        newDailyLimitCentavos: simulated.dailyLimitCentavos,
        previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
        newRemainingTodayCentavos: simulated.remainingTodayCentavos,
        newTomorrowProjectedLimitCentavos:
            simulated.tomorrowProjectedLimitCentavos,
        newFunRemainingCentavos: rawFunRemaining + funAdd,
        needsDeltaCentavos: needsAdd,
        funDeltaCentavos: funAdd,
        newNeedsRemainingCentavos: rawNeedsRemaining + needsAdd,
      );
    }

    if (bucket == ReconcileBucket.needs) {
      if (actualCashOnHandCentavos == rawNeedsRemaining) {
        return BalanceReconciliationPreview(
          bucket: bucket,
          direction: ReconciliationDirection.alreadyBalanced,
          currentRemainingCentavos: rawNeedsRemaining,
          actualCashOnHandCentavos: actualCashOnHandCentavos,
          deltaCentavos: 0,
          previousDailyLimitCentavos: baseline.dailyLimitCentavos,
          newDailyLimitCentavos: baseline.dailyLimitCentavos,
          previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newTomorrowProjectedLimitCentavos:
              baseline.tomorrowProjectedLimitCentavos,
          newFunRemainingCentavos: baseline.funRemainingCentavos,
          needsDeltaCentavos: 0,
          funDeltaCentavos: 0,
          newNeedsRemainingCentavos: rawNeedsRemaining,
        );
      }

      if (actualCashOnHandCentavos < rawNeedsRemaining) {
        final delta = rawNeedsRemaining - actualCashOnHandCentavos;
        final simulated = DailySpendableCalculator.calculate(
          cycle: cycle,
          todayYmd: todayYmd,
          needsSpentBeforeTodayCentavos:
              needsSpentBeforeTodayCentavos + delta,
          needsSpentTodayCentavos: needsSpentTodayCentavos,
          funSpentInCycleCentavos: funSpentInCycleCentavos,
        );
        return BalanceReconciliationPreview(
          bucket: bucket,
          direction: ReconciliationDirection.missedExpenses,
          currentRemainingCentavos: rawNeedsRemaining,
          actualCashOnHandCentavos: actualCashOnHandCentavos,
          deltaCentavos: delta,
          previousDailyLimitCentavos: baseline.dailyLimitCentavos,
          newDailyLimitCentavos: simulated.dailyLimitCentavos,
          previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newRemainingTodayCentavos: simulated.remainingTodayCentavos,
          newTomorrowProjectedLimitCentavos:
              simulated.tomorrowProjectedLimitCentavos,
          newFunRemainingCentavos: baseline.funRemainingCentavos,
          needsDeltaCentavos: delta,
          funDeltaCentavos: 0,
          newNeedsRemainingCentavos: actualCashOnHandCentavos,
        );
      }

      final delta = actualCashOnHandCentavos - rawNeedsRemaining;
      final simulated = DailySpendableCalculator.calculate(
        cycle: cycle.copyWith(
          needsBudgetCentavos: cycle.needsBudgetCentavos + delta,
        ),
        todayYmd: todayYmd,
        needsSpentBeforeTodayCentavos: needsSpentBeforeTodayCentavos,
        needsSpentTodayCentavos: needsSpentTodayCentavos,
        funSpentInCycleCentavos: funSpentInCycleCentavos,
      );
      return BalanceReconciliationPreview(
        bucket: bucket,
        direction: ReconciliationDirection.surplusBudget,
        currentRemainingCentavos: rawNeedsRemaining,
        actualCashOnHandCentavos: actualCashOnHandCentavos,
        deltaCentavos: delta,
        previousDailyLimitCentavos: baseline.dailyLimitCentavos,
        newDailyLimitCentavos: simulated.dailyLimitCentavos,
        previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
        newRemainingTodayCentavos: simulated.remainingTodayCentavos,
        newTomorrowProjectedLimitCentavos:
            simulated.tomorrowProjectedLimitCentavos,
        newFunRemainingCentavos: baseline.funRemainingCentavos,
        needsDeltaCentavos: delta,
        funDeltaCentavos: 0,
        newNeedsRemainingCentavos: actualCashOnHandCentavos,
      );
    }

    final ReconciliationDirection direction;
    final int delta;
    if (actualCashOnHandCentavos == rawFunRemaining) {
      direction = ReconciliationDirection.alreadyBalanced;
      delta = 0;
    } else if (actualCashOnHandCentavos < rawFunRemaining) {
      direction = ReconciliationDirection.missedExpenses;
      delta = rawFunRemaining - actualCashOnHandCentavos;
    } else {
      direction = ReconciliationDirection.surplusBudget;
      delta = actualCashOnHandCentavos - rawFunRemaining;
    }

    return BalanceReconciliationPreview(
      bucket: bucket,
      direction: direction,
      currentRemainingCentavos: rawFunRemaining,
      actualCashOnHandCentavos: actualCashOnHandCentavos,
      deltaCentavos: delta,
      previousDailyLimitCentavos: baseline.dailyLimitCentavos,
      newDailyLimitCentavos: baseline.dailyLimitCentavos,
      previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
      newRemainingTodayCentavos: baseline.remainingTodayCentavos,
      newTomorrowProjectedLimitCentavos:
          baseline.tomorrowProjectedLimitCentavos,
      newFunRemainingCentavos: actualCashOnHandCentavos,
      needsDeltaCentavos: 0,
      funDeltaCentavos: delta,
      newNeedsRemainingCentavos: rawNeedsRemaining,
    );
  }
}
