import '../models/budget_models.dart';
import 'daily_spendable_calculator.dart';

/// Bucket eligible for manual cash-on-hand reconciliation.
enum ReconcileBucket {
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
}

/// Pure Dart calculator for manual cash-on-hand reconciliation.
///
/// Missed spending reduces Needs start-of-day balance via a backdated expense
/// so today's Daily Spendable recalibrates smoothly across remaining days.
/// Surplus cash raises only the chosen bucket budget without distorting net pay.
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

    if (bucket == ReconcileBucket.needs) {
      final rawRemaining = cycle.needsBudgetCentavos -
          needsSpentBeforeTodayCentavos -
          needsSpentTodayCentavos;

      if (actualCashOnHandCentavos == rawRemaining) {
        return BalanceReconciliationPreview(
          bucket: bucket,
          direction: ReconciliationDirection.alreadyBalanced,
          currentRemainingCentavos: rawRemaining,
          actualCashOnHandCentavos: actualCashOnHandCentavos,
          deltaCentavos: 0,
          previousDailyLimitCentavos: baseline.dailyLimitCentavos,
          newDailyLimitCentavos: baseline.dailyLimitCentavos,
          previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newTomorrowProjectedLimitCentavos:
              baseline.tomorrowProjectedLimitCentavos,
          newFunRemainingCentavos: baseline.funRemainingCentavos,
        );
      }

      if (actualCashOnHandCentavos < rawRemaining) {
        final delta = rawRemaining - actualCashOnHandCentavos;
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
          currentRemainingCentavos: rawRemaining,
          actualCashOnHandCentavos: actualCashOnHandCentavos,
          deltaCentavos: delta,
          previousDailyLimitCentavos: baseline.dailyLimitCentavos,
          newDailyLimitCentavos: simulated.dailyLimitCentavos,
          previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
          newRemainingTodayCentavos: simulated.remainingTodayCentavos,
          newTomorrowProjectedLimitCentavos:
              simulated.tomorrowProjectedLimitCentavos,
          newFunRemainingCentavos: baseline.funRemainingCentavos,
        );
      }

      final delta = actualCashOnHandCentavos - rawRemaining;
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
        currentRemainingCentavos: rawRemaining,
        actualCashOnHandCentavos: actualCashOnHandCentavos,
        deltaCentavos: delta,
        previousDailyLimitCentavos: baseline.dailyLimitCentavos,
        newDailyLimitCentavos: simulated.dailyLimitCentavos,
        previousRemainingTodayCentavos: baseline.remainingTodayCentavos,
        newRemainingTodayCentavos: simulated.remainingTodayCentavos,
        newTomorrowProjectedLimitCentavos:
            simulated.tomorrowProjectedLimitCentavos,
        newFunRemainingCentavos: baseline.funRemainingCentavos,
      );
    }

    final rawFunRemaining = cycle.funBudgetCentavos - funSpentInCycleCentavos;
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
    );
  }
}
