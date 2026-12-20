import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/engine/insights_calculator.dart';
import '../../state/earnwell_controller.dart';

/// Live Tab 4 (Insights): Actual vs. plan bars, top categories, wealth & debt
/// pulse, and cycle-by-cycle history.
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({
    super.key,
    required this.controller,
  });

  final EarnWellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = controller.currencyCode;
    final hide = controller.hideAmounts;
    final snapshot = controller.insightsSnapshot;
    final selected = snapshot.selectedCycle;

    if (selected == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Complete a payday split to unlock spending insights and cycle comparisons.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (snapshot.cycleHistory.length > 1) ...<Widget>[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final cycle in snapshot.cycleHistory)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: Key('insights-cycle-chip-${cycle.cycleId}'),
                        label: Text(cycle.cycleLabel),
                        selected: cycle.cycleId == selected.cycleId,
                        onSelected: (_) =>
                            controller.selectInsightsCycle(cycle.cycleId),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: _PulseCard(
                  label: 'Total saved',
                  value: CurrencyFormatter.formatCentavos(
                    snapshot.totalSavedCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                  ),
                  accent: EarnWellColors.emerald,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PulseCard(
                  label: 'Savings rate',
                  value: hide ? '••••' : '${selected.savingsRatePct}%',
                  accent: EarnWellColors.indigo,
                ),
              ),
            ],
          ),
          if (snapshot.totalFlexibleDebtRemainingCentavos > 0) ...<Widget>[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      'Family & flexible loans left',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      CurrencyFormatter.formatCentavos(
                        snapshot.totalFlexibleDebtRemainingCentavos,
                        currencyCode: currency,
                        hideAmounts: hide,
                      ),
                      style: EarnWellTheme.tabularStyle(
                        theme.textTheme.bodyMedium!.copyWith(
                          color: EarnWellColors.amber,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            key: const Key('insights-plan-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Actual vs. plan (${selected.cycleLabel})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Net pay: ${CurrencyFormatter.formatCentavos(selected.netIncomeCentavos, currencyCode: currency, hideAmounts: hide)} · Bills: ${CurrencyFormatter.formatCentavos(selected.billsReservedCentavos, currencyCode: currency, hideAmounts: hide)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _BudgetProgressBar(
                    label: 'Needs',
                    actualCentavos: selected.needsSpentCentavos,
                    budgetCentavos: selected.needsBudgetCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                    baseColor: EarnWellColors.emerald,
                  ),
                  const SizedBox(height: 12),
                  _BudgetProgressBar(
                    label: 'Fun money',
                    actualCentavos: selected.funSpentCentavos,
                    budgetCentavos: selected.funBudgetCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                    baseColor: EarnWellColors.indigo,
                  ),
                  const SizedBox(height: 12),
                  _BudgetProgressBar(
                    label: 'Bucket list',
                    actualCentavos: selected.bucketSpentCentavos,
                    budgetCentavos: selected.bucketBudgetCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                    baseColor: EarnWellColors.amber,
                  ),
                  const SizedBox(height: 12),
                  _BudgetProgressBar(
                    label: 'Savings set aside',
                    actualCentavos: selected.savingsBudgetCentavos,
                    budgetCentavos: selected.savingsBudgetCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                    baseColor: EarnWellColors.emerald,
                    isAllocationOnly: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('insights-categories-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Top spending categories',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.topCategories.isEmpty)
                    Text(
                      'No expenses logged in this cycle yet. Tap (+) to record your first spend.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final item in snapshot.topCategories)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _CategorySpendRow(
                          item: item,
                          currencyCode: currency,
                          hideAmounts: hide,
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('insights-history-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Cycle history',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final item in snapshot.cycleHistory)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: item.cycleId == selected.cycleId
                                ? theme.colorScheme.primary
                                : theme.colorScheme.outline,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.cycleLabel,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Spent: ${CurrencyFormatter.formatCentavos(item.totalSpentCentavos, currencyCode: currency, hideAmounts: hide)} · Saved: ${CurrencyFormatter.formatCentavos(item.savingsBudgetCentavos, currencyCode: currency, hideAmounts: hide)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: (item.isActive
                                        ? EarnWellColors.emerald
                                        : theme.colorScheme.outline)
                                    .withAlpha(32),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                item.isActive ? 'Active' : 'Closed',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: item.isActive
                                      ? EarnWellColors.emerald
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseCard extends StatelessWidget {
  const _PulseCard({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetProgressBar extends StatelessWidget {
  const _BudgetProgressBar({
    required this.label,
    required this.actualCentavos,
    required this.budgetCentavos,
    required this.currencyCode,
    required this.hideAmounts,
    required this.baseColor,
    this.isAllocationOnly = false,
  });

  final String label;
  final int actualCentavos;
  final int budgetCentavos;
  final String currencyCode;
  final bool hideAmounts;
  final Color baseColor;
  final bool isAllocationOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOver = !isAllocationOnly && actualCentavos > budgetCentavos;
    final progress = budgetCentavos > 0
        ? (actualCentavos / budgetCentavos).clamp(0.0, 1.0)
        : (actualCentavos > 0 ? 1.0 : 0.0);
    final barColor = isOver ? EarnWellColors.rose : baseColor;

    final valueText = isAllocationOnly
        ? CurrencyFormatter.formatCentavos(
            actualCentavos,
            currencyCode: currencyCode,
            hideAmounts: hideAmounts,
          )
        : '${CurrencyFormatter.formatCentavos(actualCentavos, currencyCode: currencyCode, hideAmounts: hideAmounts)} / ${CurrencyFormatter.formatCentavos(budgetCentavos, currencyCode: currencyCode, hideAmounts: hideAmounts)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              valueText,
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.bodySmall!.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isOver
                      ? EarnWellColors.rose
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 7,
            backgroundColor: theme.colorScheme.outline.withAlpha(80),
            color: barColor,
          ),
        ),
      ],
    );
  }
}

class _CategorySpendRow extends StatelessWidget {
  const _CategorySpendRow({
    required this.item,
    required this.currencyCode,
    required this.hideAmounts,
  });

  final CategorySpendItem item;
  final String currencyCode;
  final bool hideAmounts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '${item.category} (${item.txCount})',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              hideAmounts ? '••••' : '${item.sharePct}%',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              CurrencyFormatter.formatCentavos(
                item.amountCentavos,
                currencyCode: currencyCode,
                hideAmounts: hideAmounts,
              ),
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.bodySmall!.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: (item.sharePct / 100).clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: theme.colorScheme.outline.withAlpha(70),
            color: theme.colorScheme.primary,
          ),
        ),
      ],
    );
  }
}
