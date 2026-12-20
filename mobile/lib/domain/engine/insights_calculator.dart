import '../models/budget_models.dart';

/// Aggregated spending totals for a single expense category.
class CategorySpendItem {
  const CategorySpendItem({
    required this.category,
    required this.amountCentavos,
    required this.sharePct,
    required this.txCount,
  });

  final String category;
  final int amountCentavos;
  final int sharePct;
  final int txCount;
}

/// Actual vs. planned metrics for a single payday cycle.
class CycleComparisonSummary {
  const CycleComparisonSummary({
    required this.cycleId,
    required this.cycleLabel,
    required this.startDate,
    required this.nextPaydayDate,
    required this.status,
    required this.netIncomeCentavos,
    required this.billsReservedCentavos,
    required this.needsBudgetCentavos,
    required this.needsSpentCentavos,
    required this.funBudgetCentavos,
    required this.funSpentCentavos,
    required this.bucketBudgetCentavos,
    required this.bucketSpentCentavos,
    required this.savingsBudgetCentavos,
    required this.totalSpentCentavos,
    required this.savingsRatePct,
  });

  final String cycleId;
  final String cycleLabel;
  final String startDate;
  final String nextPaydayDate;
  final String status;
  final int netIncomeCentavos;
  final int billsReservedCentavos;
  final int needsBudgetCentavos;
  final int needsSpentCentavos;
  final int funBudgetCentavos;
  final int funSpentCentavos;
  final int bucketBudgetCentavos;
  final int bucketSpentCentavos;
  final int savingsBudgetCentavos;
  final int totalSpentCentavos;
  final int savingsRatePct;

  bool get isActive => status == 'active';
}

/// Complete analytics snapshot driving the Insights tab.
class InsightsSnapshot {
  const InsightsSnapshot({
    required this.selectedCycle,
    required this.topCategories,
    required this.cycleHistory,
    required this.totalSavedCentavos,
    required this.totalFlexibleDebtRemainingCentavos,
  });

  final CycleComparisonSummary? selectedCycle;
  final List<CategorySpendItem> topCategories;
  final List<CycleComparisonSummary> cycleHistory;
  final int totalSavedCentavos;
  final int totalFlexibleDebtRemainingCentavos;
}

/// Pure Dart calculator for cycle comparisons, category breakdowns, and wealth/debt pulse.
abstract final class InsightsCalculator {
  static InsightsSnapshot build({
    required List<PaydayCycleModel> cycles,
    required Map<String, List<ExpenseModel>> expensesByCycleId,
    String? selectedCycleId,
    required List<SavingsGoalModel> savingsGoals,
    required List<RecurringItemModel> flexibleLoans,
  }) {
    final activeCycles = cycles
        .where((c) => c.deletedAt == null)
        .toList()
      ..sort((a, b) {
        final byStart = b.startDate.compareTo(a.startDate);
        if (byStart != 0) return byStart;
        return b.updatedAt.compareTo(a.updatedAt);
      });

    final summaries = activeCycles.map((cycle) {
      final cycleExpenses = (expensesByCycleId[cycle.id] ?? const <ExpenseModel>[])
          .where((e) => e.deletedAt == null)
          .toList(growable: false);

      var needsSpent = 0;
      var funSpent = 0;
      var bucketSpent = 0;
      for (final e in cycleExpenses) {
        switch (e.bucket) {
          case ExpenseBucket.needs:
            needsSpent += e.amountCentavos;
          case ExpenseBucket.funMoney:
            funSpent += e.amountCentavos;
          case ExpenseBucket.bucketList:
            bucketSpent += e.amountCentavos;
        }
      }

      final totalSpent = needsSpent + funSpent + bucketSpent;
      final savingsRate = cycle.netIncomeCentavos > 0
          ? ((cycle.savingsBudgetCentavos * 100) ~/ cycle.netIncomeCentavos)
              .clamp(0, 100)
          : 0;

      return CycleComparisonSummary(
        cycleId: cycle.id,
        cycleLabel: cycle.cycleLabel,
        startDate: cycle.startDate,
        nextPaydayDate: cycle.nextPaydayDate,
        status: cycle.status,
        netIncomeCentavos: cycle.netIncomeCentavos,
        billsReservedCentavos: cycle.billsReservedCentavos,
        needsBudgetCentavos: cycle.needsBudgetCentavos,
        needsSpentCentavos: needsSpent,
        funBudgetCentavos: cycle.funBudgetCentavos,
        funSpentCentavos: funSpent,
        bucketBudgetCentavos: cycle.bucketBudgetCentavos,
        bucketSpentCentavos: bucketSpent,
        savingsBudgetCentavos: cycle.savingsBudgetCentavos,
        totalSpentCentavos: totalSpent,
        savingsRatePct: savingsRate,
      );
    }).toList(growable: false);

    CycleComparisonSummary? selectedSummary;
    if (summaries.isNotEmpty) {
      if (selectedCycleId != null) {
        for (final s in summaries) {
          if (s.cycleId == selectedCycleId) {
            selectedSummary = s;
            break;
          }
        }
      }
      selectedSummary ??= summaries.firstWhere(
        (s) => s.isActive,
        orElse: () => summaries.first,
      );
    }

    final topCategories = <CategorySpendItem>[];
    if (selectedSummary != null) {
      final selectedExpenses =
          (expensesByCycleId[selectedSummary.cycleId] ?? const <ExpenseModel>[])
              .where((e) => e.deletedAt == null)
              .toList(growable: false);

      final totals = <String, int>{};
      final counts = <String, int>{};
      var grandTotal = 0;

      for (final e in selectedExpenses) {
        final key = e.category.trim().isEmpty ? 'Other' : e.category.trim();
        totals[key] = (totals[key] ?? 0) + e.amountCentavos;
        counts[key] = (counts[key] ?? 0) + 1;
        grandTotal += e.amountCentavos;
      }

      final entries = totals.entries.toList()
        ..sort((a, b) {
          final byAmount = b.value.compareTo(a.value);
          if (byAmount != 0) return byAmount;
          return a.key.toLowerCase().compareTo(b.key.toLowerCase());
        });

      for (final entry in entries) {
        final share = grandTotal > 0
            ? ((entry.value * 100) ~/ grandTotal).clamp(0, 100)
            : 0;
        topCategories.add(
          CategorySpendItem(
            category: entry.key,
            amountCentavos: entry.value,
            sharePct: share,
            txCount: counts[entry.key] ?? 0,
          ),
        );
      }
    }

    final totalSaved = savingsGoals
        .where((g) => g.deletedAt == null)
        .fold<int>(0, (sum, g) => sum + g.currentCentavos);
    final totalFlexibleDebt = flexibleLoans
        .where((l) => l.deletedAt == null && l.isFlexibleLoan && l.isActive)
        .fold<int>(0, (sum, l) => sum + l.remainingBalanceCentavos);

    return InsightsSnapshot(
      selectedCycle: selectedSummary,
      topCategories: topCategories,
      cycleHistory: summaries,
      totalSavedCentavos: totalSaved,
      totalFlexibleDebtRemainingCentavos: totalFlexibleDebt,
    );
  }
}
