import 'dart:math';

import '../../core/utils/time_manila.dart';
import '../models/budget_models.dart';

class DailySpendableSnapshot {
  const DailySpendableSnapshot({
    required this.daysRemainingInclusive,
    required this.isPaydayDue,
    required this.needsBudgetCentavos,
    required this.needsSpentBeforeTodayCentavos,
    required this.needsSpentTodayCentavos,
    required this.needsAvailableStartOfDayCentavos,
    required this.dailyLimitCentavos,
    required this.remainingTodayCentavos,
    required this.isOverspentToday,
    required this.overspentByCentavos,
    required this.tomorrowProjectedLimitCentavos,
    required this.funBudgetCentavos,
    required this.funSpentInCycleCentavos,
    required this.funRemainingCentavos,
    required this.unspentNeedsCycleCentavos,
    required this.unspentFunCycleCentavos,
  });

  final int daysRemainingInclusive;
  final bool isPaydayDue;
  final int needsBudgetCentavos;
  final int needsSpentBeforeTodayCentavos;
  final int needsSpentTodayCentavos;
  final int needsAvailableStartOfDayCentavos;
  final int dailyLimitCentavos;
  final int remainingTodayCentavos;
  final bool isOverspentToday;
  final int overspentByCentavos;
  final int tomorrowProjectedLimitCentavos;
  final int funBudgetCentavos;
  final int funSpentInCycleCentavos;
  final int funRemainingCentavos;
  final int unspentNeedsCycleCentavos;
  final int unspentFunCycleCentavos;
}

/// Start-of-Day Daily Spendable calculator isolated strictly to the Needs bucket.
///
/// Prevents double-counting today's expenses, carries unspent daily limits
/// forward automatically, and recalibrates tomorrow's limit after overspending.
abstract final class DailySpendableCalculator {
  static DailySpendableSnapshot calculate({
    required PaydayCycleModel cycle,
    required String todayYmd,
    required int needsSpentBeforeTodayCentavos,
    required int needsSpentTodayCentavos,
    required int funSpentInCycleCentavos,
  }) {
    if (needsSpentBeforeTodayCentavos < 0 ||
        needsSpentTodayCentavos < 0 ||
        funSpentInCycleCentavos < 0) {
      throw ArgumentError('Spent centavo totals cannot be negative.');
    }

    final rawDays = TimeManila.daysBetweenYmd(todayYmd, cycle.nextPaydayDate);
    final daysRemainingInclusive = rawDays < 1 ? 1 : rawDays;
    final isPaydayDue = rawDays <= 0;

    final needsAvailableStartOfDay = max(
      0,
      cycle.needsBudgetCentavos - needsSpentBeforeTodayCentavos,
    );
    final dailyLimit = needsAvailableStartOfDay ~/ daysRemainingInclusive;
    final remainingToday = dailyLimit - needsSpentTodayCentavos;
    final isOverspentToday = remainingToday < 0;
    final overspentBy = isOverspentToday ? -remainingToday : 0;

    final totalNeedsSpent =
        needsSpentBeforeTodayCentavos + needsSpentTodayCentavos;
    final unspentNeedsCycle = max(0, cycle.needsBudgetCentavos - totalNeedsSpent);
    final tomorrowProjectedLimit = daysRemainingInclusive > 1
        ? unspentNeedsCycle ~/ (daysRemainingInclusive - 1)
        : unspentNeedsCycle;

    final funRemaining = cycle.funBudgetCentavos - funSpentInCycleCentavos;
    final unspentFunCycle = max(0, funRemaining);

    return DailySpendableSnapshot(
      daysRemainingInclusive: daysRemainingInclusive,
      isPaydayDue: isPaydayDue,
      needsBudgetCentavos: cycle.needsBudgetCentavos,
      needsSpentBeforeTodayCentavos: needsSpentBeforeTodayCentavos,
      needsSpentTodayCentavos: needsSpentTodayCentavos,
      needsAvailableStartOfDayCentavos: needsAvailableStartOfDay,
      dailyLimitCentavos: dailyLimit,
      remainingTodayCentavos: remainingToday,
      isOverspentToday: isOverspentToday,
      overspentByCentavos: overspentBy,
      tomorrowProjectedLimitCentavos: tomorrowProjectedLimit,
      funBudgetCentavos: cycle.funBudgetCentavos,
      funSpentInCycleCentavos: funSpentInCycleCentavos,
      funRemainingCentavos: funRemaining,
      unspentNeedsCycleCentavos: unspentNeedsCycle,
      unspentFunCycleCentavos: unspentFunCycle,
    );
  }
}
