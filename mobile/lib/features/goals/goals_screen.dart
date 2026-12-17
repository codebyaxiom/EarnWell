import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/engine/bucket_list_allocator.dart';
import '../../domain/engine/savings_rebalancer.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';

/// Live Tab 3 (Goals): Segmented Savings (ON/OFF auto-rebalance + deposits +
/// Unassigned Savings sweep) and Bucket List (priority waterfall + cooling-off).
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({
    super.key,
    required this.controller,
  });

  final EarnWellController controller;

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  int _segment = 0; // 0 = Savings, 1 = Bucket list

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: ChoiceChip(
                key: const Key('goals-segment-savings'),
                label: const Center(child: Text('Savings')),
                selected: _segment == 0,
                onSelected: (_) => setState(() => _segment = 0),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ChoiceChip(
                key: const Key('goals-segment-bucket'),
                label: const Center(child: Text('Bucket list')),
                selected: _segment == 1,
                onSelected: (_) => setState(() => _segment = 1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_segment == 0)
          _SavingsSegmentView(controller: controller)
        else
          _BucketListSegmentView(controller: controller),
      ],
    );
  }
}

class _SavingsSegmentView extends StatelessWidget {
  const _SavingsSegmentView({required this.controller});

  final EarnWellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = controller.currencyCode;
    final hide = controller.hideAmounts;
    final goals = controller.savingsGoals;
    final previews = controller.savingsSharePreviews;
    final previewById = <String, SavingsSharePreview>{
      for (final p in previews) p.goalId: p,
    };
    final activeCount = goals.where((g) => g.isActive).length;
    final unassigned = controller.activeCycle?.unassignedSavingsCentavos ?? 0;
    final canSweep = goals.any((g) => g.isActive && !g.isFull);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Total saved',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      CurrencyFormatter.formatCentavos(
                        controller.totalSavedCentavos,
                        currencyCode: currency,
                        hideAmounts: hide,
                      ),
                      style: EarnWellTheme.tabularStyle(
                        theme.textTheme.headlineMedium!.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$activeCount of ${goals.length} goals active (ON)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Icon(
                  Icons.savings_outlined,
                  color: theme.colorScheme.primary,
                  size: 32,
                ),
              ],
            ),
          ),
        ),
        if (unassigned > 0) ...<Widget>[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: EarnWellColors.amber.withAlpha(22),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EarnWellColors.amber.withAlpha(110)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Unassigned savings holding: ${CurrencyFormatter.formatCentavos(unassigned, currencyCode: currency, hideAmounts: hide)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: EarnWellColors.amber,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Toggle at least one goal ON to sweep these funds automatically.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonal(
                  key: const Key('goals-sweep-unassigned-btn'),
                  onPressed: canSweep
                      ? () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final res = await controller.sweepUnassignedSavings();
                          if (res != null && res.totalAllocatedCentavos > 0) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Swept ${CurrencyFormatter.formatCentavos(res.totalAllocatedCentavos, currencyCode: currency)} to active goals.',
                                ),
                              ),
                            );
                          }
                        }
                      : null,
                  child: const Text('Sweep to active goals'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        for (final goal in goals)
          _SavingsGoalCard(
            goal: goal,
            shareBps: previewById[goal.id]?.effectiveBasisPoints ?? 0,
            currencyCode: currency,
            hideAmounts: hide,
            controller: controller,
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const Key('goals-add-custom-btn'),
            onPressed: () => _showAddCustomGoalSheet(context, controller),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add savings goal'),
          ),
        ),
      ],
    );
  }
}

class _SavingsGoalCard extends StatelessWidget {
  const _SavingsGoalCard({
    required this.goal,
    required this.shareBps,
    required this.currencyCode,
    required this.hideAmounts,
    required this.controller,
  });

  final SavingsGoalModel goal;
  final int shareBps;
  final String currencyCode;
  final bool hideAmounts;
  final EarnWellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sharePct = (shareBps / 100).toStringAsFixed(1);
    final target = goal.targetCentavos;
    final progress = (target != null && target > 0)
        ? (goal.currentCentavos / target).clamp(0.0, 1.0)
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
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
                          goal.name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_goalTypeLabel(goal.goalType)} · $sharePct% share',
                          key: Key('goal-share-${goal.id}'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: goal.isActive
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: Key('goal-toggle-${goal.id}'),
                    value: goal.isActive,
                    onChanged: (v) =>
                        controller.toggleSavingsGoal(goal.id, isActive: v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    CurrencyFormatter.formatCentavos(
                      goal.currentCentavos,
                      currencyCode: currencyCode,
                      hideAmounts: hideAmounts,
                    ),
                    style: EarnWellTheme.tabularStyle(
                      theme.textTheme.titleMedium!.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (target != null)
                    Text(
                      'Target: ${CurrencyFormatter.formatCentavos(target, currencyCode: currencyCode, hideAmounts: hideAmounts)}',
                      style: EarnWellTheme.tabularStyle(
                        theme.textTheme.bodySmall!.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              if (progress != null) ...<Widget>[
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton(
                    key: Key('goal-deposit-${goal.id}'),
                    onPressed: () => _showSavingsMoveDialog(
                      context,
                      controller,
                      goal: goal,
                      isDeposit: true,
                    ),
                    child: const Text('+ Deposit'),
                  ),
                  OutlinedButton(
                    key: Key('goal-withdraw-${goal.id}'),
                    onPressed: goal.currentCentavos > 0
                        ? () => _showSavingsMoveDialog(
                              context,
                              controller,
                              goal: goal,
                              isDeposit: false,
                            )
                        : null,
                    child: const Text('- Withdraw'),
                  ),
                  if (goal.goalType == SavingsGoalType.emergency &&
                      goal.targetCentavos == null &&
                      controller.activeCycle != null)
                    TextButton(
                      key: Key('goal-suggest-ef-${goal.id}'),
                      onPressed: () async {
                        final cycle = controller.activeCycle!;
                        final monthlyBaseline =
                            cycle.needsBudgetCentavos + cycle.billsReservedCentavos;
                        final suggested =
                            SavingsRebalancer.suggestEmergencyFundTarget(
                          monthlyNeedsAndBillsCentavos: monthlyBaseline,
                          months: 3,
                        );
                        await controller.setSavingsGoalTarget(
                          goal.id,
                          suggested,
                        );
                      },
                      child: const Text('Set 3-mo target'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _goalTypeLabel(SavingsGoalType type) {
    switch (type) {
      case SavingsGoalType.emergency:
        return 'Emergency';
      case SavingsGoalType.sinking:
        return 'Sinking';
      case SavingsGoalType.investment:
        return 'Long-Term';
      case SavingsGoalType.custom:
        return 'Custom';
    }
  }
}

class _BucketListSegmentView extends StatelessWidget {
  const _BucketListSegmentView({required this.controller});

  final EarnWellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = controller.currencyCode;
    final hide = controller.hideAmounts;
    final items = controller.bucketListItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Priority bucket list',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            FilledButton.tonalIcon(
              key: const Key('goals-add-bucket-btn'),
              onPressed: () => _showAddBucketItemSheet(context, controller),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add bucket item'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'No bucket list items yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Add wanted gadgets or travel trips so your Wants allocation fills them in priority order.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () =>
                        _showAddBucketItemSheet(context, controller),
                    child: const Text('Add first bucket list item'),
                  ),
                ],
              ),
            ),
          )
        else
          for (final item in items)
            _BucketItemCard(
              item: item,
              currencyCode: currency,
              hideAmounts: hide,
              controller: controller,
            ),
      ],
    );
  }
}

class _BucketItemCard extends StatelessWidget {
  const _BucketItemCard({
    required this.item,
    required this.currencyCode,
    required this.hideAmounts,
    required this.controller,
  });

  final BucketListItemModel item;
  final String currencyCode;
  final bool hideAmounts;
  final EarnWellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = item.targetCentavos > 0
        ? (item.fundedCentavos / item.targetCentavos).clamp(0.0, 1.0)
        : 0.0;
    final coolingDays = BucketListAllocator.coolingOffDaysRemaining(
      item,
      todayYmd: controller.todayYmd,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: theme.colorScheme.primary.withAlpha(28),
                    child: Icon(
                      item.itemType == BucketItemType.travel
                          ? Icons.flight_takeoff_rounded
                          : Icons.shopping_bag_outlined,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Priority #${item.priority} · ${item.itemType == BucketItemType.travel ? 'Travel' : 'Item'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete bucket item',
                    onPressed: () => controller.deleteBucketListItem(item.id),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  if (coolingDays > 0 &&
                      item.status != BucketItemStatus.purchased)
                    _StatusChip(
                      label: 'Cooling off: ${coolingDays}d left',
                      color: EarnWellColors.amber,
                    ),
                  if (item.status == BucketItemStatus.ready)
                    const _StatusChip(
                      label: 'Ready to buy!',
                      color: EarnWellColors.emerald,
                    ),
                  if (item.status == BucketItemStatus.purchased)
                    const _StatusChip(
                      label: 'Purchased',
                      color: EarnWellColors.indigo,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    CurrencyFormatter.formatCentavos(
                      item.fundedCentavos,
                      currencyCode: currencyCode,
                      hideAmounts: hideAmounts,
                    ),
                    style: EarnWellTheme.tabularStyle(
                      theme.textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    'of ${CurrencyFormatter.formatCentavos(item.targetCentavos, currencyCode: currencyCode, hideAmounts: hideAmounts)}',
                    style: EarnWellTheme.tabularStyle(
                      theme.textTheme.bodySmall!.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                borderRadius: BorderRadius.circular(4),
              ),
              if (item.status == BucketItemStatus.ready) ...<Widget>[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: Key('bucket-buy-${item.id}'),
                    onPressed: controller.activeCycle == null
                        ? null
                        : () => _confirmPurchase(
                              context,
                              controller,
                              item,
                              coolingDays: coolingDays,
                            ),
                    child: const Text('Mark as bought'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmPurchase(
    BuildContext context,
    EarnWellController controller,
    BucketListItemModel item, {
    required int coolingDays,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (coolingDays > 0) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Cooling-off reminder'),
          content: Text(
            'Cooling-off ends in $coolingDays days for "${item.title}". Buy anyway?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Wait'),
            ),
            FilledButton(
              key: const Key('bucket-buy-confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Buy anyway'),
            ),
          ],
        ),
      );
      if (proceed != true) {
        return;
      }
    }

    await controller.markBucketListItemBought(item);
    messenger.showSnackBar(
      SnackBar(content: Text('Marked "${item.title}" purchased.')),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

Future<void> _showSavingsMoveDialog(
  BuildContext context,
  EarnWellController controller, {
  required SavingsGoalModel goal,
  required bool isDeposit,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await showDialog<void>(
    context: context,
    builder: (_) => _SavingsMoveDialog(
      controller: controller,
      goal: goal,
      isDeposit: isDeposit,
      parentMessenger: messenger,
    ),
  );
}

class _SavingsMoveDialog extends StatefulWidget {
  const _SavingsMoveDialog({
    required this.controller,
    required this.goal,
    required this.isDeposit,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final SavingsGoalModel goal;
  final bool isDeposit;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_SavingsMoveDialog> createState() => _SavingsMoveDialogState();
}

class _SavingsMoveDialogState extends State<_SavingsMoveDialog> {
  final TextEditingController _amountController = TextEditingController();
  String? _errorText;
  bool _isSaving = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final symbol = CurrencyFormatter.symbolFor(widget.controller.currencyCode);
    return AlertDialog(
      title: Text(
        '${widget.isDeposit ? 'Deposit to' : 'Withdraw from'} ${widget.goal.name}',
      ),
      content: TextField(
        key: const Key('savings-move-amount'),
        controller: _amountController,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Amount',
          prefixText: '$symbol ',
          errorText: _errorText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('savings-move-confirm'),
          onPressed: _isSaving
              ? null
              : () async {
                  final centavos =
                      CurrencyFormatter.parseCentavos(_amountController.text);
                  if (centavos == null || centavos <= 0) {
                    setState(() => _errorText = 'Enter a valid amount.');
                    return;
                  }
                  setState(() => _isSaving = true);
                  await widget.controller.recordManualSavingsMove(
                    goalId: widget.goal.id,
                    amountCentavos: centavos,
                    isDeposit: widget.isDeposit,
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                  widget.parentMessenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '${widget.isDeposit ? 'Deposited' : 'Withdrew'} ${CurrencyFormatter.formatCentavos(centavos, currencyCode: widget.controller.currencyCode)} (${widget.goal.name}).',
                      ),
                    ),
                  );
                },
          child: Text(widget.isDeposit ? 'Deposit' : 'Withdraw'),
        ),
      ],
    );
  }
}

Future<void> _showAddCustomGoalSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddCustomGoalSheet(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

class _AddCustomGoalSheet extends StatefulWidget {
  const _AddCustomGoalSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_AddCustomGoalSheet> createState() => _AddCustomGoalSheetState();
}

class _AddCustomGoalSheetState extends State<_AddCustomGoalSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _targetController = TextEditingController();
  SavingsGoalType _selectedType = SavingsGoalType.custom;
  int _selectedWeight = 25;
  String? _errorText;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final symbol = CurrencyFormatter.symbolFor(widget.controller.currencyCode);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'New savings goal',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('custom-goal-name'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Goal name',
                hintText: 'e.g. Laptop Fund',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('custom-goal-target'),
              controller: _targetController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Target amount (optional)',
                prefixText: '$symbol ',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Type',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _selectedType == SavingsGoalType.custom,
                  onSelected: (_) =>
                      setState(() => _selectedType = SavingsGoalType.custom),
                ),
                ChoiceChip(
                  label: const Text('Sinking'),
                  selected: _selectedType == SavingsGoalType.sinking,
                  onSelected: (_) =>
                      setState(() => _selectedType = SavingsGoalType.sinking),
                ),
                ChoiceChip(
                  label: const Text('Long-Term'),
                  selected: _selectedType == SavingsGoalType.investment,
                  onSelected: (_) => setState(
                    () => _selectedType = SavingsGoalType.investment,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Share weight',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: <int>[10, 25, 50].map((w) {
                return ChoiceChip(
                  label: Text('$w'),
                  selected: _selectedWeight == w,
                  onSelected: (_) => setState(() => _selectedWeight = w),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('custom-goal-save'),
                onPressed: _isSaving
                    ? null
                    : () async {
                        final name = _nameController.text.trim();
                        if (name.isEmpty) {
                          setState(
                            () => _errorText = 'Enter a savings goal name.',
                          );
                          return;
                        }
                        setState(() => _isSaving = true);
                        final target = _targetController.text.trim().isEmpty
                            ? null
                            : CurrencyFormatter.parseCentavos(
                                _targetController.text,
                              );
                        await widget.controller.createCustomSavingsGoal(
                          name: name,
                          goalType: _selectedType,
                          targetCentavos: target,
                          allocationWeight: _selectedWeight,
                        );
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                        widget.parentMessenger.showSnackBar(
                          SnackBar(
                            content: Text('Added "$name" savings goal.'),
                          ),
                        );
                      },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Save savings goal'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showAddBucketItemSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddBucketItemSheet(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

class _AddBucketItemSheet extends StatefulWidget {
  const _AddBucketItemSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_AddBucketItemSheet> createState() => _AddBucketItemSheetState();
}

class _AddBucketItemSheetState extends State<_AddBucketItemSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _targetController = TextEditingController();
  final TextEditingController _linkController = TextEditingController();
  BucketItemType _selectedType = BucketItemType.item;
  bool _enableCoolingOff = true;
  String? _errorText;
  bool _isSaving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _targetController.dispose();
    _linkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final symbol = CurrencyFormatter.symbolFor(widget.controller.currencyCode);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'New bucket list item',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Item'),
                  selected: _selectedType == BucketItemType.item,
                  onSelected: (_) =>
                      setState(() => _selectedType = BucketItemType.item),
                ),
                ChoiceChip(
                  label: const Text('Travel'),
                  selected: _selectedType == BucketItemType.travel,
                  onSelected: (_) =>
                      setState(() => _selectedType = BucketItemType.travel),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('bucket-title-input'),
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Item or trip title',
                hintText: 'e.g. Japan Trip',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('bucket-target-input'),
              controller: _targetController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Estimated cost',
                prefixText: '$symbol ',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _linkController,
              decoration: const InputDecoration(
                labelText: 'Reference link (optional)',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('bucket-cooloff-switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('7-day cooling-off timer'),
              subtitle: const Text(
                'Helps guard against impulse buys before marking purchased.',
              ),
              value: _enableCoolingOff,
              onChanged: (v) => setState(() => _enableCoolingOff = v),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('bucket-save-btn'),
                onPressed: _isSaving
                    ? null
                    : () async {
                        final title = _titleController.text.trim();
                        final target = CurrencyFormatter.parseCentavos(
                          _targetController.text,
                        );
                        if (title.isEmpty) {
                          setState(() => _errorText = 'Enter a title.');
                          return;
                        }
                        if (target == null || target <= 0) {
                          setState(
                            () => _errorText = 'Enter a cost greater than zero.',
                          );
                          return;
                        }
                        setState(() => _isSaving = true);
                        await widget.controller.createBucketListItem(
                          title: title,
                          itemType: _selectedType,
                          targetCentavos: target,
                          enableCoolingOff: _enableCoolingOff,
                          referenceUrl: _linkController.text.trim().isEmpty
                              ? null
                              : _linkController.text.trim(),
                        );
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                        widget.parentMessenger.showSnackBar(
                          SnackBar(
                            content: Text('Added "$title" to bucket list.'),
                          ),
                        );
                      },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Save bucket item'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
