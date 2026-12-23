import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/time_manila.dart';
import '../../domain/engine/balance_reconciler.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';
import 'reconcile_balance_sheet.dart';

/// Live Tab 1 (Today): Daily Spendable ring, math breakdown, Fun Money,
/// Due-Soon Bills, and Today's Expenses with Undo support.
class TodayScreen extends StatefulWidget {
  const TodayScreen({
    super.key,
    required this.controller,
    required this.onOpenQuickAdd,
  });

  final EarnWellController controller;
  final VoidCallback onOpenQuickAdd;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  bool _showMath = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final cycle = controller.activeCycle;
    final snapshot = controller.dailySnapshot;
    final guidance = controller.budgetGuidance;
    final currency = controller.currencyCode;
    final hide = controller.hideAmounts;

    if (cycle == null || snapshot == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.today_rounded, size: 28),
                  const SizedBox(height: 12),
                  Text(
                    'No active payday cycle',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Start a payday cycle to unlock your live Daily Spendable limit.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final ratio = snapshot.dailyLimitCentavos > 0
        ? (snapshot.remainingTodayCentavos / snapshot.dailyLimitCentavos)
            .clamp(0.0, 1.0)
        : 0.0;
    final hasDeficitLock = cycle.needsBudgetCentavos == 0 &&
        cycle.billsReservedCentavos >= cycle.netIncomeCentavos &&
        cycle.netIncomeCentavos > 0;
    final ringColor = snapshot.isOverspentToday
        ? EarnWellColors.rose
        : (hasDeficitLock || ratio < 0.2
            ? EarnWellColors.amber
            : EarnWellColors.emerald);

    final todayExpenses = controller.todayExpenses;
    final totalSpentTodayCentavos = todayExpenses.fold<int>(
      0,
      (sum, e) => sum + e.amountCentavos,
    );
    final unpaidBills = controller.unpaidManualBillsInCycle;
    final rawNeedsLeft = snapshot.needsBudgetCentavos -
        snapshot.needsSpentBeforeTodayCentavos -
        snapshot.needsSpentTodayCentavos;
    final totalSpendableLeft = rawNeedsLeft + snapshot.funRemainingCentavos;
    final nextPaydayLabel =
        TimeManila.formatShortYmd(cycle.nextPaydayDate, includeYear: true);
    final nextPaydayShort = TimeManila.formatShortYmd(cycle.nextPaydayDate);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: <Widget>[
        Card(
          key: const Key('today-hero-card'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            cycle.cycleLabel,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Until $nextPaydayLabel',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: ringColor.withAlpha(28),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        snapshot.isPaydayDue
                            ? 'Payday due'
                            : '${snapshot.daysRemainingInclusive} days left',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: ringColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          SizedBox(
                            width: 68,
                            height: 68,
                            child: CircularProgressIndicator(
                              value: snapshot.isOverspentToday ? 1.0 : ratio,
                              strokeWidth: 7,
                              strokeCap: StrokeCap.round,
                              backgroundColor: theme.colorScheme.outline,
                              color: ringColor,
                            ),
                          ),
                          Icon(
                            snapshot.isOverspentToday
                                ? Icons.warning_amber_rounded
                                : Icons.shield_outlined,
                            color: ringColor,
                            size: 24,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            snapshot.isOverspentToday
                                ? 'Over today\'s limit'
                                : 'Safe to spend today',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: snapshot.isOverspentToday
                                  ? EarnWellColors.rose
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatCentavos(
                              snapshot.isOverspentToday
                                  ? snapshot.overspentByCentavos
                                  : snapshot.remainingTodayCentavos,
                              currencyCode: currency,
                              hideAmounts: hide,
                            ),
                            key: const Key('today-hero-amount'),
                            style: EarnWellTheme.tabularStyle(
                              theme.textTheme.headlineMedium!.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                                color: snapshot.isOverspentToday
                                    ? EarnWellColors.rose
                                    : theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            snapshot.isOverspentToday
                                ? 'Tomorrow recalibrates to ${CurrencyFormatter.formatCentavos(snapshot.tomorrowProjectedLimitCentavos, currencyCode: currency, hideAmounts: hide)} / day'
                                : 'Daily limit: ${CurrencyFormatter.formatCentavos(snapshot.dailyLimitCentavos, currencyCode: currency, hideAmounts: hide)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (cycle.needsBudgetCentavos == 0 &&
                              guidance != null &&
                              guidance.unallocatedCentavos > 0 &&
                              !hasDeficitLock) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              'Assign a Needs budget in Allocate to set your daily limit (50% guide: ${CurrencyFormatter.formatCentavos(guidance.suggestedNeedsCentavos, currencyCode: currency, hideAmounts: hide)}).',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: EarnWellColors.amber,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: InkWell(
                        key: const Key('today-see-math-toggle'),
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _showMath = !_showMath),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: <Widget>[
                              Text(
                                'See the math',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                _showMath
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: theme.colorScheme.primary,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('today-reconcile-needs-btn'),
                      onPressed: () => showReconcileBalanceSheet(
                        context,
                        controller,
                        initialBucket: ReconcileBucket.needs,
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Reconcile'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 220),
                  crossFadeState: _showMath
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  firstChild: const SizedBox.shrink(),
                  secondChild: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.scaffoldBackgroundColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.colorScheme.outline),
                    ),
                    child: Column(
                      children: <Widget>[
                        _MathRow(
                          label: 'Salary received',
                          value: CurrencyFormatter.formatCentavos(
                            cycle.netIncomeCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label: 'Bills set aside',
                          value: CurrencyFormatter.formatCentavos(
                            cycle.billsReservedCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label: 'Needs budget',
                          value: CurrencyFormatter.formatCentavos(
                            snapshot.needsBudgetCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label: 'Needs spent before today',
                          value: CurrencyFormatter.formatCentavos(
                            snapshot.needsSpentBeforeTodayCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label: 'Needs left at start of today',
                          value: CurrencyFormatter.formatCentavos(
                            snapshot.needsAvailableStartOfDayCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label:
                              'Daily limit (÷ ${snapshot.daysRemainingInclusive}d until $nextPaydayShort)',
                          value: CurrencyFormatter.formatCentavos(
                            snapshot.dailyLimitCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label: 'Needs spent today',
                          value: CurrencyFormatter.formatCentavos(
                            snapshot.needsSpentTodayCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _MathRow(
                          label: 'Tomorrow\'s estimate',
                          value: CurrencyFormatter.formatCentavos(
                            snapshot.tomorrowProjectedLimitCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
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
        if (hasDeficitLock) ...<Widget>[
          const SizedBox(height: 12),
          Material(
            key: const Key('today-deficit-banner'),
            color: EarnWellColors.amber.withAlpha(24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: EarnWellColors.amber.withAlpha(110)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.info_outline_rounded,
                    color: EarnWellColors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          cycle.billsReservedCentavos > cycle.netIncomeCentavos
                              ? 'Bills exceed net pay by ${CurrencyFormatter.formatCentavos(cycle.billsReservedCentavos - cycle.netIncomeCentavos, currencyCode: currency, hideAmounts: hide)}'
                              : 'Bills use 100% of net pay',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: EarnWellColors.amber,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Deficit Guard set daily spending to ${CurrencyFormatter.formatCentavos(0, currencyCode: currency, hideAmounts: hide)}. Open Allocate to defer a bill, move an informal loan to Family / flexible loan, or re-run your payday split.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          key: const Key('today-total-cash-card'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                            'Total spendable cash left',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Needs ${CurrencyFormatter.formatCentavos(rawNeedsLeft, currencyCode: currency, hideAmounts: hide)} + Fun ${CurrencyFormatter.formatCentavos(snapshot.funRemainingCentavos, currencyCode: currency, hideAmounts: hide)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (guidance != null &&
                              guidance.unallocatedCentavos > 0) ...<Widget>[
                            const SizedBox(height: 2),
                            Text(
                              'Plus ${CurrencyFormatter.formatCentavos(guidance.unallocatedCentavos, currencyCode: currency, hideAmounts: hide)} unassigned in Allocate (Available to budget)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: EarnWellColors.amber,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.formatCentavos(
                        totalSpendableLeft,
                        currencyCode: currency,
                        hideAmounts: hide,
                      ),
                      key: const Key('today-total-cash-amount'),
                      style: EarnWellTheme.tabularStyle(
                        theme.textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.w800,
                          color: totalSpendableLeft < 0
                              ? EarnWellColors.rose
                              : EarnWellColors.emerald,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    key: const Key('today-reconcile-total-btn'),
                    onPressed: () => showReconcileBalanceSheet(
                      context,
                      controller,
                      initialBucket: ReconcileBucket.totalWallet,
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: const Text('Reconcile cash'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          key: const Key('today-fun-money-card'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Fun money (guilt-free)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Spent this cycle: ${CurrencyFormatter.formatCentavos(snapshot.funSpentInCycleCentavos, currencyCode: currency, hideAmounts: hide)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  CurrencyFormatter.formatCentavos(
                    snapshot.funRemainingCentavos,
                    currencyCode: currency,
                    hideAmounts: hide,
                  ),
                  key: const Key('today-fun-money-amount'),
                  style: EarnWellTheme.tabularStyle(
                    theme.textTheme.titleMedium!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: snapshot.funRemainingCentavos < 0
                          ? EarnWellColors.rose
                          : EarnWellColors.indigo,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: const Key('today-reconcile-fun-btn'),
                  tooltip: 'Reconcile Fun money',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => showReconcileBalanceSheet(
                    context,
                    controller,
                    initialBucket: ReconcileBucket.funMoney,
                  ),
                  icon: Icon(
                    Icons.tune_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (unpaidBills.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Text(
            'Bills & loans due',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in unpaidBills)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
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
                            Text(
                              item.dueDay != null
                                  ? 'Due day ${item.dueDay}'
                                  : (item.itemType ==
                                          RecurringItemType.manualLoan
                                      ? 'Monthly loan'
                                      : 'Manual bill'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        CurrencyFormatter.formatCentavos(
                          item.amountCentavos,
                          currencyCode: currency,
                          hideAmounts: hide,
                        ),
                        style: EarnWellTheme.tabularStyle(
                          theme.textTheme.bodyMedium!.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.tonal(
                        key: Key('mark-paid-${item.id}'),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await controller.markBillPaidInActiveCycle(item);
                          messenger.showSnackBar(
                            SnackBar(content: Text('Marked ${item.name} paid')),
                          );
                        },
                        child: const Text('Mark paid'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Today\'s expenses',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              CurrencyFormatter.formatCentavos(
                totalSpentTodayCentavos,
                currencyCode: currency,
                hideAmounts: hide,
              ),
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (todayExpenses.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.receipt_long_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'No expenses logged yet today.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tap Quick Add to log food, commute, or fun treats in seconds.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const Key('today-empty-log-cta'),
                    onPressed: widget.onOpenQuickAdd,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Log first expense'),
                  ),
                ],
              ),
            ),
          )
        else
          for (final expense in todayExpenses)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: expense.bucket == ExpenseBucket.funMoney
                        ? EarnWellColors.indigo.withAlpha(32)
                        : EarnWellColors.emerald.withAlpha(28),
                    child: Icon(
                      _iconForCategory(expense.category),
                      size: 18,
                      color: expense.bucket == ExpenseBucket.funMoney
                          ? EarnWellColors.indigo
                          : EarnWellColors.emerald,
                    ),
                  ),
                  title: Text(
                    (expense.note != null && expense.note!.trim().isNotEmpty)
                        ? expense.note!
                        : expense.category,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${expense.category} · ${_bucketLabel(expense.bucket)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        CurrencyFormatter.formatCentavos(
                          expense.amountCentavos,
                          currencyCode: currency,
                          hideAmounts: hide,
                        ),
                        style: EarnWellTheme.tabularStyle(
                          theme.textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('delete-expense-${expense.id}'),
                        tooltip: 'Remove expense',
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final label = (expense.note != null &&
                                  expense.note!.trim().isNotEmpty)
                              ? expense.note!
                              : expense.category;
                          final formatted = CurrencyFormatter.formatCentavos(
                            expense.amountCentavos,
                            currencyCode: currency,
                            hideAmounts: hide,
                          );
                          await controller.softDeleteExpense(expense.id);
                          messenger.clearSnackBars();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text('Removed $label ($formatted)'),
                              duration: const Duration(seconds: 5),
                              persist: false,
                              showCloseIcon: true,
                              action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () =>
                                    controller.restoreExpense(expense.id),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.delete_outline_rounded, size: 19),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  String _bucketLabel(ExpenseBucket bucket) {
    switch (bucket) {
      case ExpenseBucket.needs:
        return 'Needs';
      case ExpenseBucket.funMoney:
        return 'Fun money';
      case ExpenseBucket.bucketList:
        return 'Bucket list';
    }
  }

  IconData _iconForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'food':
        return Icons.restaurant_outlined;
      case 'groceries':
        return Icons.shopping_basket_outlined;
      case 'transport':
        return Icons.directions_car_outlined;
      case 'utilities':
        return Icons.bolt_outlined;
      case 'health':
        return Icons.medical_services_outlined;
      case 'treats':
        return Icons.local_cafe_outlined;
      case 'entertainment':
        return Icons.movie_outlined;
      case 'shopping':
        return Icons.shopping_bag_outlined;
      default:
        return Icons.receipt_outlined;
    }
  }
}

class _MathRow extends StatelessWidget {
  const _MathRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: EarnWellTheme.tabularStyle(
            theme.textTheme.bodySmall!.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
