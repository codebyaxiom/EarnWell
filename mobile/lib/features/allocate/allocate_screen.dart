import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/time_manila.dart';
import '../../domain/engine/budget_guidance.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';
import 'payday_wizard_sheet.dart';

/// Live Tab 2 (Allocate): Active cycle summary, Payday Split Wizard,
/// mid-cycle Extra Income, Manual Bills & Loans, and Payslip Deductions.
class AllocateScreen extends StatelessWidget {
  const AllocateScreen({
    super.key,
    required this.controller,
  });

  final EarnWellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cycle = controller.activeCycle;
    final snapshot = controller.dailySnapshot;
    final guidance = controller.budgetGuidance;
    final currency = controller.currencyCode;
    final hide = controller.hideAmounts;
    final manualItems = controller.manualBillsAndLoans;
    final flexibleItems = controller.flexibleLoans;
    final activeFlexibleLoans = controller.activeFlexibleLoans;
    final freedMonthlyCentavos = controller.freedMonthlyLoanCentavos;
    final payslipItems = controller.payslipDeductions;

    final rawNeedsLeft = (cycle != null && snapshot != null)
        ? snapshot.needsBudgetCentavos -
            snapshot.needsSpentBeforeTodayCentavos -
            snapshot.needsSpentTodayCentavos
        : (cycle?.needsBudgetCentavos ?? 0);
    final liveFunLeft = snapshot?.funRemainingCentavos ??
        (cycle?.funBudgetCentavos ?? 0);
    final actualSaved =
        controller.insightsSnapshot.selectedCycle?.actualSavedCentavos ?? 0;
    final unassignedPool = cycle?.unassignedSavingsCentavos ?? 0;
    final savingsSubtitle = unassignedPool > 0
        ? '${CurrencyFormatter.formatCentavos(unassignedPool, currencyCode: currency, hideAmounts: hide)} in pool'
        : ((cycle?.savingsBudgetCentavos ?? 0) > 0
            ? 'of ${CurrencyFormatter.formatCentavos(cycle!.savingsBudgetCentavos, currencyCode: currency, hideAmounts: hide)} planned'
            : 'Manual savings');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
        Card(
          key: const Key('allocate-cycle-card'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            cycle?.cycleLabel ?? 'No active cycle',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (cycle != null && snapshot != null) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              'Until ${TimeManila.formatShortYmd(cycle.nextPaydayDate, includeYear: true)} · ${snapshot.daysRemainingInclusive} days left',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            cycle != null
                                ? 'Net pay: ${CurrencyFormatter.formatCentavos(cycle.netIncomeCentavos, currencyCode: currency, hideAmounts: hide)} · Bills: ${CurrencyFormatter.formatCentavos(cycle.billsReservedCentavos, currencyCode: currency, hideAmounts: hide)}'
                                : 'Run a payday split to create your first cycle.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (cycle != null) ...<Widget>[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const Key('allocate-edit-cycle-btn'),
                        onPressed: () => showEditCycleSheet(context, controller),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ],
                ),
                if (cycle != null) ...<Widget>[
                  if (guidance != null && guidance.unallocatedCentavos > 0) ...<Widget>[
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('allocate-unallocated-card'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: EarnWellColors.amber.withAlpha(22),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: EarnWellColors.amber.withAlpha(110)),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Available to budget: ${CurrencyFormatter.formatCentavos(guidance.unallocatedCentavos, currencyCode: currency, hideAmounts: hide)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: EarnWellColors.amber,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Unassigned cash from your salary. Assign it whenever you decide.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            key: const Key('allocate-assign-cash-btn'),
                            onPressed: () =>
                                showAssignAvailableCashSheet(context, controller),
                            child: const Text('+ Assign'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _AllocationMetricTile(
                          label: 'Needs',
                          value: CurrencyFormatter.formatCentavos(
                            rawNeedsLeft,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                          subtitle:
                              'Budget ${CurrencyFormatter.formatCentavos(cycle.needsBudgetCentavos, currencyCode: currency, hideAmounts: hide)}',
                          guideText: guidance != null
                              ? '50% guide: ${CurrencyFormatter.formatCentavos(guidance.suggestedNeedsCentavos, currencyCode: currency, hideAmounts: hide)}'
                              : null,
                          guideProgress: guidance != null
                              ? BudgetGuidance.marginRatio(
                                  cycle.needsBudgetCentavos,
                                  guidance.suggestedNeedsCentavos,
                                )
                              : null,
                          accent: rawNeedsLeft < 0
                              ? EarnWellColors.rose
                              : EarnWellColors.emerald,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _AllocationMetricTile(
                          label: 'Fun money',
                          value: CurrencyFormatter.formatCentavos(
                            liveFunLeft,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                          subtitle:
                              'Budget ${CurrencyFormatter.formatCentavos(cycle.funBudgetCentavos, currencyCode: currency, hideAmounts: hide)}',
                          guideText: guidance != null
                              ? '30% guide: ${CurrencyFormatter.formatCentavos(guidance.suggestedFunCentavos, currencyCode: currency, hideAmounts: hide)}'
                              : null,
                          guideProgress: guidance != null
                              ? BudgetGuidance.marginRatio(
                                  cycle.funBudgetCentavos,
                                  guidance.suggestedFunCentavos,
                                )
                              : null,
                          accent: liveFunLeft < 0
                              ? EarnWellColors.rose
                              : EarnWellColors.indigo,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _AllocationMetricTile(
                          label: 'Bucket list',
                          value: CurrencyFormatter.formatCentavos(
                            cycle.bucketBudgetCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                          subtitle: cycle.bucketBudgetCentavos == 0
                              ? 'Manual via Goals tab'
                              : 'Allocated this cycle',
                          accent: EarnWellColors.amber,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _AllocationMetricTile(
                          key: const Key('allocate-savings-tile'),
                          label: 'Savings',
                          value: CurrencyFormatter.formatCentavos(
                            actualSaved,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                          subtitle: savingsSubtitle,
                          guideText: guidance != null
                              ? '20% guide: ${CurrencyFormatter.formatCentavos(guidance.suggestedSavingsCentavos, currencyCode: currency, hideAmounts: hide)}'
                              : null,
                          guideProgress: guidance != null
                              ? BudgetGuidance.marginRatio(
                                  cycle.savingsBudgetCentavos,
                                  guidance.suggestedSavingsCentavos,
                                )
                              : null,
                          accent: EarnWellColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('allocate-new-payday-btn'),
                        onPressed: () =>
                            showPaydayWizardSheet(context, controller),
                        icon: const Icon(Icons.account_balance_wallet_outlined,
                            size: 18),
                        label: const Text('New payday split'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.tonalIcon(
                      key: const Key('allocate-extra-income-btn'),
                      onPressed: cycle == null
                          ? null
                          : () => showExtraIncomeSheet(context, controller),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Extra income'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Manual bills & loans',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            OutlinedButton.icon(
              key: const Key('allocate-add-recurring-btn'),
              onPressed: () => showAddRecurringItemSheet(context, controller),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add bill / loan'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (manualItems.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'No manual bills or loans yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add rent, utilities, or credit card loans so EarnWell sets them aside before splitting 50/30/20.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final item in manualItems)
            _RecurringItemCard(
              item: item,
              currencyCode: currency,
              hideAmounts: hide,
              isPaidInCycle: controller.paidRecurringIdsInCycle.contains(item.id),
              canMarkPaid: cycle != null &&
                  item.isActive &&
                  !controller.paidRecurringIdsInCycle.contains(item.id),
              onMarkPaid: () async {
                final messenger = ScaffoldMessenger.of(context);
                final paidOffNow =
                    await controller.markBillPaidInActiveCycle(item);
                messenger.clearSnackBars();
                if (paidOffNow &&
                    item.itemType == RecurringItemType.manualLoan &&
                    controller.activeFlexibleLoans.isNotEmpty) {
                  final freedText = CurrencyFormatter.formatCentavos(
                    item.amountCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '${item.name} paid off! Freed up $freedText/mo for your flexible loans.',
                      ),
                    ),
                  );
                } else {
                  messenger.showSnackBar(
                    SnackBar(content: Text('Marked ${item.name} paid.')),
                  );
                }
              },
              onEdit: () => showAddRecurringItemSheet(
                context,
                controller,
                initialItem: item,
              ),
              onDelete: () => controller.deleteRecurringItem(item.id),
            ),
        const SizedBox(height: 20),
        Text(
          'Family & flexible loans',
          key: const Key('allocate-flexible-loans-section'),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Low priority. Pay in chunks when you have extra money or after fixed loans finish.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        if (freedMonthlyCentavos > 0 && activeFlexibleLoans.isNotEmpty) ...<Widget>[
          Card(
            key: const Key('allocate-snowball-card'),
            color: EarnWellColors.emerald.withAlpha(24),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Snowball ready: ${CurrencyFormatter.formatCentavos(freedMonthlyCentavos, currencyCode: currency, hideAmounts: hide)}/mo freed',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: EarnWellColors.emerald,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Your paid-off fixed loans freed monthly room. Send a chunk toward ${activeFlexibleLoans.first.name}.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (cycle != null) ...<Widget>[
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      key: const Key('allocate-snowball-pay-btn'),
                      onPressed: () => showFlexibleLoanChunkSheet(
                        context,
                        controller,
                        activeFlexibleLoans.first,
                      ),
                      child: const Text('Pay chunk'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (flexibleItems.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No informal or family loans yet. Tap "Add bill / loan" above and choose Family / flexible loan for pay-when-you-can balances.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final item in flexibleItems)
            _FlexibleLoanCard(
              item: item,
              currencyCode: currency,
              hideAmounts: hide,
              canPayChunk: cycle != null &&
                  item.isActive &&
                  item.remainingBalanceCentavos > 0,
              onPayChunk: () =>
                  showFlexibleLoanChunkSheet(context, controller, item),
              onEdit: () => showAddRecurringItemSheet(
                context,
                controller,
                initialItem: item,
              ),
              onDelete: () => controller.deleteRecurringItem(item.id),
            ),
        const SizedBox(height: 20),
        Text(
          'Payslip deductions (auto-cut)',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Advances loan countdowns on payday without double-deducting net pay.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        if (payslipItems.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'No payslip deductions tracked. Tap "Add bill / loan" above and pick Payslip deduction for SSS/Pag-IBIG/GSIS loans.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final item in payslipItems)
            _RecurringItemCard(
              item: item,
              currencyCode: currency,
              hideAmounts: hide,
              isPaidInCycle: controller.paidRecurringIdsInCycle.contains(item.id),
              canMarkPaid: false,
              onMarkPaid: null,
              onEdit: () => showAddRecurringItemSheet(
                context,
                controller,
                initialItem: item,
              ),
              onDelete: () => controller.deleteRecurringItem(item.id),
            ),
        ],
      ),
    );
  }
}

class _AllocationMetricTile extends StatelessWidget {
  const _AllocationMetricTile({
    super.key,
    required this.label,
    required this.value,
    required this.accent,
    this.subtitle,
    this.guideText,
    this.guideProgress,
  });

  final String label;
  final String value;
  final Color accent;
  final String? subtitle;
  final String? guideText;
  final double? guideProgress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: EarnWellTheme.tabularStyle(
              theme.textTheme.titleSmall!.copyWith(
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (guideText != null) ...<Widget>[
            const SizedBox(height: 6),
            if (guideProgress != null) ...<Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: guideProgress,
                  minHeight: 4,
                  backgroundColor: theme.colorScheme.outline.withAlpha(80),
                  color: accent.withAlpha(180),
                ),
              ),
              const SizedBox(height: 3),
            ],
            Text(
              guideText!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecurringItemCard extends StatelessWidget {
  const _RecurringItemCard({
    required this.item,
    required this.currencyCode,
    required this.hideAmounts,
    required this.isPaidInCycle,
    required this.canMarkPaid,
    required this.onMarkPaid,
    required this.onEdit,
    required this.onDelete,
  });

  final RecurringItemModel item;
  final String currencyCode;
  final bool hideAmounts;
  final bool isPaidInCycle;
  final bool canMarkPaid;
  final VoidCallback? onMarkPaid;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[];
    if (item.itemType != RecurringItemType.salaryDeduction) {
      parts.add(
        item.billingFrequency == BillingFrequency.perPayday
            ? 'Every payday'
            : 'Monthly',
      );
    }
    if (item.dueDay != null) {
      parts.add('Due day ${item.dueDay}');
    }
    if (item.totalInstallments != null) {
      parts.add(
        '${item.paidInstallments} of ${item.totalInstallments} paid · ${item.remainingInstallments} left',
      );
    }
    if (!item.isActive) {
      parts.add('Paid off');
    } else if (isPaidInCycle) {
      parts.add('Paid this cycle');
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (parts.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        parts.join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Text(
                CurrencyFormatter.formatCentavos(
                  item.amountCentavos,
                  currencyCode: currencyCode,
                  hideAmounts: hideAmounts,
                ),
                style: EarnWellTheme.tabularStyle(
                  theme.textTheme.bodyMedium!.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (canMarkPaid && onMarkPaid != null) ...<Widget>[
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: onMarkPaid,
                  child: const Text('Mark paid'),
                ),
              ],
              IconButton(
                key: Key('edit-recurring-${item.id}'),
                tooltip: 'Edit item',
                visualDensity: VisualDensity.compact,
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
              ),
              IconButton(
                tooltip: 'Delete recurring item',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlexibleLoanCard extends StatelessWidget {
  const _FlexibleLoanCard({
    required this.item,
    required this.currencyCode,
    required this.hideAmounts,
    required this.canPayChunk,
    required this.onPayChunk,
    required this.onEdit,
    required this.onDelete,
  });

  final RecurringItemModel item;
  final String currencyCode;
  final bool hideAmounts;
  final bool canPayChunk;
  final VoidCallback onPayChunk;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final principal = item.principalCentavos ?? item.paidCentavos;
    final remaining = item.remainingBalanceCentavos;
    final isSettled = item.isPaidOff || !item.isActive || remaining == 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.name,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSettled
                              ? 'Paid off'
                              : '${CurrencyFormatter.formatCentavos(remaining, currencyCode: currencyCode, hideAmounts: hideAmounts)} left',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isSettled
                                ? EarnWellColors.emerald
                                : EarnWellColors.amber,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canPayChunk)
                    FilledButton.tonal(
                      key: Key('flexible-pay-chunk-${item.id}'),
                      onPressed: onPayChunk,
                      child: const Text('+ Pay chunk'),
                    ),
                  IconButton(
                    key: Key('edit-recurring-${item.id}'),
                    tooltip: 'Edit item',
                    visualDensity: VisualDensity.compact,
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: 'Delete flexible loan',
                    visualDensity: VisualDensity.compact,
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: isSettled ? 1.0 : item.flexibleProgress,
                  minHeight: 7,
                  backgroundColor: theme.colorScheme.outline.withAlpha(80),
                  color: isSettled
                      ? EarnWellColors.emerald
                      : theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${CurrencyFormatter.formatCentavos(item.paidCentavos, currencyCode: currencyCode, hideAmounts: hideAmounts)} of ${CurrencyFormatter.formatCentavos(principal, currencyCode: currencyCode, hideAmounts: hideAmounts)} paid',
                style: EarnWellTheme.tabularStyle(
                  theme.textTheme.bodySmall!.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
