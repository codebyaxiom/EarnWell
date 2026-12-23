import 'dart:math';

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
                      '$activeCount of ${goals.length} goals auto-funded on payday',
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
                  'Unassigned savings pool: ${CurrencyFormatter.formatCentavos(unassigned, currencyCode: currency, hideAmounts: hide)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: EarnWellColors.amber,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap + Deposit on any fund below to move money manually, or turn Auto-fund ON and sweep.',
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
                          goal.isActive
                              ? '${_goalTypeLabel(goal.goalType)} · Auto-fund ON ($sharePct% share)'
                              : '${_goalTypeLabel(goal.goalType)} · Manual only (auto-fund OFF)',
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
                  IconButton(
                    key: Key('goal-edit-${goal.id}'),
                    tooltip: 'Edit savings goal',
                    onPressed: () => _showEditSavingsGoalSheet(
                      context,
                      controller,
                      goal,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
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
                        final formatted = CurrencyFormatter.formatCentavos(
                          suggested,
                          currencyCode: currencyCode,
                        );
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Set 3-month emergency target?'),
                            content: Text(
                              'Sets a visual progress target of 3x your current cycle Needs + Bills ($formatted). This does not deduct or lock any money, and you can edit or clear it anytime.',
                            ),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                key: const Key('goal-suggest-ef-confirm'),
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(true),
                                child: const Text('Set target'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true) {
                          await controller.setSavingsGoalTarget(
                            goal.id,
                            suggested,
                          );
                        }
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
                    'Add wanted gadgets or travel trips, then tap + Add funds whenever you want to put money aside for them.',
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
                    key: Key('bucket-edit-${item.id}'),
                    tooltip: 'Edit bucket item',
                    onPressed: () => _showAddBucketItemSheet(
                      context,
                      controller,
                      initialItem: item,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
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
              if (item.status != BucketItemStatus.purchased) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton(
                      key: Key('bucket-fund-${item.id}'),
                      onPressed: () => _showBucketMoveDialog(
                        context,
                        controller,
                        item: item,
                        isAddFunds: true,
                      ),
                      child: const Text('+ Add funds'),
                    ),
                    OutlinedButton(
                      key: Key('bucket-withdraw-${item.id}'),
                      onPressed: item.fundedCentavos > 0
                          ? () => _showBucketMoveDialog(
                                context,
                                controller,
                                item: item,
                                isAddFunds: false,
                              )
                          : null,
                      child: const Text('- Withdraw'),
                    ),
                  ],
                ),
              ],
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
  bool _useUnassignedPool = true;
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
    final unassigned =
        widget.controller.activeCycle?.unassignedSavingsCentavos ?? 0;
    final showPoolOption = widget.isDeposit && unassigned > 0;
    final showWithdrawAll = !widget.isDeposit && widget.goal.currentCentavos > 0;

    return AlertDialog(
      title: Text(
        '${widget.isDeposit ? 'Deposit to' : 'Withdraw from'} ${widget.goal.name}',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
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
          if (showPoolOption) ...<Widget>[
            const SizedBox(height: 8),
            ActionChip(
              key: const Key('savings-fill-pool-chip'),
              label: Text(
                'Use full pool (${CurrencyFormatter.formatCentavos(unassigned, currencyCode: widget.controller.currencyCode)})',
              ),
              onPressed: () {
                _amountController.text = (unassigned / 100).toStringAsFixed(
                  unassigned % 100 == 0 ? 0 : 2,
                );
                setState(() {
                  _useUnassignedPool = true;
                  _errorText = null;
                });
              },
            ),
            SwitchListTile(
              key: const Key('savings-use-pool-switch'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Use Unassigned savings pool'),
              subtitle: Text(
                'Available: ${CurrencyFormatter.formatCentavos(unassigned, currencyCode: widget.controller.currencyCode)}',
              ),
              value: _useUnassignedPool,
              onChanged: (v) => setState(() => _useUnassignedPool = v),
            ),
          ],
          if (showWithdrawAll) ...<Widget>[
            const SizedBox(height: 8),
            ActionChip(
              key: const Key('savings-withdraw-all-chip'),
              label: Text(
                'Withdraw all (${CurrencyFormatter.formatCentavos(widget.goal.currentCentavos, currencyCode: widget.controller.currencyCode)})',
              ),
              onPressed: () {
                final full = widget.goal.currentCentavos;
                _amountController.text = (full / 100).toStringAsFixed(
                  full % 100 == 0 ? 0 : 2,
                );
                setState(() => _errorText = null);
              },
            ),
          ],
        ],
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
                    fromUnassignedPool: showPoolOption && _useUnassignedPool,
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

Future<void> _showEditSavingsGoalSheet(
  BuildContext context,
  EarnWellController controller,
  SavingsGoalModel goal,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _EditSavingsGoalSheet(
      controller: controller,
      goal: goal,
      parentMessenger: messenger,
    ),
  );
}

class _EditSavingsGoalSheet extends StatefulWidget {
  const _EditSavingsGoalSheet({
    required this.controller,
    required this.goal,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final SavingsGoalModel goal;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_EditSavingsGoalSheet> createState() => _EditSavingsGoalSheetState();
}

class _EditSavingsGoalSheetState extends State<_EditSavingsGoalSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _targetController;
  late int _selectedWeight;
  String? _errorText;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.goal.name);
    final t = widget.goal.targetCentavos;
    _targetController = TextEditingController(
      text: t == null
          ? ''
          : (t / 100).toStringAsFixed(t % 100 == 0 ? 0 : 2),
    );
    _selectedWeight = widget.goal.allocationWeight;
  }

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
    final weights = <int>{10, 20, 25, 30, 50, _selectedWeight}.toList()..sort();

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
              'Edit savings goal',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit-goal-name'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Goal name',
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit-goal-target'),
              controller: _targetController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Target amount (optional)',
                prefixText: '$symbol ',
              ),
            ),
            if (widget.goal.targetCentavos != null) ...<Widget>[
              const SizedBox(height: 4),
              TextButton(
                key: const Key('edit-goal-clear-target'),
                onPressed: _isSaving
                    ? null
                    : () async {
                        setState(() => _isSaving = true);
                        await widget.controller.updateSavingsGoalDetails(
                          goalId: widget.goal.id,
                          clearTarget: true,
                        );
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                        widget.parentMessenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Cleared target for ${widget.goal.name}.',
                            ),
                          ),
                        );
                      },
                child: const Text('Clear target'),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Share weight',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: weights.map((w) {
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
                key: const Key('edit-goal-save'),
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
                        final rawTarget = _targetController.text.trim();
                        int? parsedTarget;
                        if (rawTarget.isNotEmpty) {
                          parsedTarget =
                              CurrencyFormatter.parseCentavos(rawTarget);
                          if (parsedTarget == null || parsedTarget <= 0) {
                            setState(
                              () => _errorText =
                                  'Enter a target greater than zero or leave blank.',
                            );
                            return;
                          }
                        }
                        setState(() => _isSaving = true);
                        await widget.controller.updateSavingsGoalDetails(
                          goalId: widget.goal.id,
                          name: name,
                          targetCentavos: parsedTarget,
                          clearTarget: rawTarget.isEmpty,
                          allocationWeight: _selectedWeight,
                        );
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                        widget.parentMessenger.showSnackBar(
                          SnackBar(content: Text('Updated "$name".')),
                        );
                      },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Save changes'),
                ),
              ),
            ),
          ],
        ),
      ),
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
  bool _autoFundOnPayday = false;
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
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('custom-goal-autofund-switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-fund on payday'),
              subtitle: const Text(
                'Off by default. Deposit manually anytime, or turn on to receive a share on payday.',
              ),
              value: _autoFundOnPayday,
              onChanged: (v) => setState(() => _autoFundOnPayday = v),
            ),
            const SizedBox(height: 14),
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
                          isActive: _autoFundOnPayday,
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

Future<void> _showBucketMoveDialog(
  BuildContext context,
  EarnWellController controller, {
  required BucketListItemModel item,
  required bool isAddFunds,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await showDialog<void>(
    context: context,
    builder: (_) => _BucketMoveDialog(
      controller: controller,
      item: item,
      isAddFunds: isAddFunds,
      parentMessenger: messenger,
    ),
  );
}

class _BucketMoveDialog extends StatefulWidget {
  const _BucketMoveDialog({
    required this.controller,
    required this.item,
    required this.isAddFunds,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final BucketListItemModel item;
  final bool isAddFunds;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_BucketMoveDialog> createState() => _BucketMoveDialogState();
}

class _BucketMoveDialogState extends State<_BucketMoveDialog> {
  final TextEditingController _amountController = TextEditingController();
  bool _adjustFunMoney = true;
  String? _errorText;
  bool _isSaving = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.controller.currencyCode;
    final symbol = CurrencyFormatter.symbolFor(currency);
    final hasCycle = widget.controller.activeCycle != null;
    final funLeft = max(
      0,
      widget.controller.dailySnapshot?.unspentFunCycleCentavos ?? 0,
    );
    final remaining = widget.item.remainingToTargetCentavos;

    return AlertDialog(
      title: Text(
        '${widget.isAddFunds ? 'Add funds to' : 'Withdraw from'} ${widget.item.title}',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            key: const Key('bucket-move-amount'),
            controller: _amountController,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount',
              prefixText: '$symbol ',
              errorText: _errorText,
            ),
          ),
          if (widget.isAddFunds && remaining > 0) ...<Widget>[
            const SizedBox(height: 8),
            ActionChip(
              key: const Key('bucket-fill-remaining-chip'),
              label: Text(
                'Fill remaining (${CurrencyFormatter.formatCentavos(remaining, currencyCode: currency)})',
              ),
              onPressed: () {
                _amountController.text = (remaining / 100).toStringAsFixed(
                  remaining % 100 == 0 ? 0 : 2,
                );
                setState(() => _errorText = null);
              },
            ),
          ],
          if (!widget.isAddFunds && widget.item.fundedCentavos > 0) ...<Widget>[
            const SizedBox(height: 8),
            ActionChip(
              key: const Key('bucket-withdraw-all-chip'),
              label: Text(
                'Withdraw all (${CurrencyFormatter.formatCentavos(widget.item.fundedCentavos, currencyCode: currency)})',
              ),
              onPressed: () {
                final full = widget.item.fundedCentavos;
                _amountController.text = (full / 100).toStringAsFixed(
                  full % 100 == 0 ? 0 : 2,
                );
                setState(() => _errorText = null);
              },
            ),
          ],
          if (hasCycle) ...<Widget>[
            const SizedBox(height: 6),
            SwitchListTile(
              key: Key(
                widget.isAddFunds
                    ? 'bucket-deduct-fun-switch'
                    : 'bucket-return-fun-switch',
              ),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                widget.isAddFunds
                    ? 'Deduct from Fun money'
                    : 'Return to Fun money',
              ),
              subtitle: Text(
                widget.isAddFunds
                    ? 'Fun money left: ${CurrencyFormatter.formatCentavos(funLeft, currencyCode: currency)}. Turn off to fund externally.'
                    : 'Adds the withdrawn amount back to your Fun money budget.',
              ),
              value: _adjustFunMoney,
              onChanged: (v) => setState(() => _adjustFunMoney = v),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('bucket-move-confirm'),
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
                  await widget.controller.recordManualBucketListMove(
                    itemId: widget.item.id,
                    amountCentavos: centavos,
                    isAddFunds: widget.isAddFunds,
                    adjustFunMoney: hasCycle && _adjustFunMoney,
                  );
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                  widget.parentMessenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        '${widget.isAddFunds ? 'Added' : 'Withdrew'} ${CurrencyFormatter.formatCentavos(centavos, currencyCode: currency)} (${widget.item.title}).',
                      ),
                    ),
                  );
                },
          child: Text(widget.isAddFunds ? 'Add funds' : 'Withdraw'),
        ),
      ],
    );
  }
}

Future<void> _showAddBucketItemSheet(
  BuildContext context,
  EarnWellController controller, {
  BucketListItemModel? initialItem,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddBucketItemSheet(
      controller: controller,
      parentMessenger: messenger,
      initialItem: initialItem,
    ),
  );
}

class _AddBucketItemSheet extends StatefulWidget {
  const _AddBucketItemSheet({
    required this.controller,
    required this.parentMessenger,
    this.initialItem,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;
  final BucketListItemModel? initialItem;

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

  bool get _isEditing => widget.initialItem != null;

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    if (item != null) {
      _titleController.text = item.title;
      _targetController.text = (item.targetCentavos / 100).toStringAsFixed(
        item.targetCentavos % 100 == 0 ? 0 : 2,
      );
      _linkController.text = item.referenceUrl ?? '';
      _selectedType = item.itemType;
      _enableCoolingOff = item.coolingOffUntil != null;
    }
  }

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
              _isEditing ? 'Edit bucket list item' : 'New bucket list item',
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
                        final link = _linkController.text.trim().isEmpty
                            ? null
                            : _linkController.text.trim();
                        if (_isEditing) {
                          await widget.controller.updateBucketListItemDetails(
                            itemId: widget.initialItem!.id,
                            title: title,
                            itemType: _selectedType,
                            targetCentavos: target,
                            enableCoolingOff: _enableCoolingOff,
                            referenceUrl: link,
                          );
                        } else {
                          await widget.controller.createBucketListItem(
                            title: title,
                            itemType: _selectedType,
                            targetCentavos: target,
                            enableCoolingOff: _enableCoolingOff,
                            referenceUrl: link,
                          );
                        }
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                        widget.parentMessenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              _isEditing
                                  ? 'Updated "$title".'
                                  : 'Added "$title" to bucket list.',
                            ),
                          ),
                        );
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isEditing ? 'Save changes' : 'Save bucket item',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
