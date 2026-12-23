import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/time_manila.dart';
import '../../data/repositories/budget_repository.dart';
import '../../domain/engine/budget_guidance.dart';
import '../../domain/engine/payday_allocator.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';

/// Opens a sheet to record an ad-hoc chunk payment toward a [RecurringItemModel]
/// of type [RecurringItemType.flexibleLoan].
Future<void> showFlexibleLoanChunkSheet(
  BuildContext context,
  EarnWellController controller,
  RecurringItemModel loan,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _FlexibleLoanChunkSheet(
      controller: controller,
      loan: loan,
      parentMessenger: messenger,
    ),
  );
}

/// Opens the Payday Split Wizard bottom sheet with 3-Way Leftover Prompt,
/// payslip deduction confirmation, Deficit Guard, and live preview.
Future<void> showPaydayWizardSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PaydayWizardSheet(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

/// Opens the sheet to edit the active payday cycle (next payday date, net pay,
/// bills reserved, and split ratio) without deleting logged expenses.
Future<void> showEditCycleSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _EditCycleSheet(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

/// Opens the sheet to assign unallocated salary cash into Needs, Fun, or Savings.
Future<void> showAssignAvailableCashSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AssignAvailableCashSheet(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

/// Opens the Mid-Cycle Extra Income mini-allocator sheet.
Future<void> showExtraIncomeSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ExtraIncomeSheet(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

/// Opens the sheet to add or edit a Manual Bill, Manual Loan, Flexible Loan,
/// or Payslip Deduction.
Future<void> showAddRecurringItemSheet(
  BuildContext context,
  EarnWellController controller, {
  RecurringItemModel? initialItem,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddRecurringItemSheet(
      controller: controller,
      parentMessenger: messenger,
      initialItem: initialItem,
    ),
  );
}

class _PaydayWizardSheet extends StatefulWidget {
  const _PaydayWizardSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_PaydayWizardSheet> createState() => _PaydayWizardSheetState();
}

class _PaydayWizardSheetState extends State<_PaydayWizardSheet> {
  final TextEditingController _netController = TextEditingController();
  final TextEditingController _needsController = TextEditingController();
  final TextEditingController _funController = TextEditingController();
  final TextEditingController _savingsController = TextEditingController();

  late PayCadence _cadence;
  late int _daysUntilPayday;
  Set<String> _selectedManualIds = <String>{};
  final Set<String> _manuallyToggledManualIds = <String>{};
  late Set<String> _selectedPayslipIds;
  bool _markManualPaidOnStart = false;

  int _funWantsPct = 100;

  late LeftoverStrategy _leftoverStrategy;
  String? _selectedLeftoverLoanId;
  bool _coverDeficitFromSavings = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final cycle = widget.controller.activeCycle;
    _cadence = cycle?.cadence ?? PayCadence.semiMonthly;
    _daysUntilPayday = switch (_cadence) {
      PayCadence.semiMonthly => 15,
      PayCadence.monthly => 30,
      PayCadence.biweekly => 14,
      PayCadence.weekly => 7,
    };
    _funWantsPct = 100;
    if (cycle != null && cycle.netIncomeCentavos > 0) {
      _netController.text = (cycle.netIncomeCentavos ~/ 100).toString();
    }

    _recomputeSmartManualSelection();
    _selectedPayslipIds = widget.controller.payslipDeductions
        .where((i) => i.isActive)
        .map((i) => i.id)
        .toSet();

    final activeFlexLoans = widget.controller.activeFlexibleLoans;
    _selectedLeftoverLoanId =
        activeFlexLoans.isNotEmpty ? activeFlexLoans.first.id : null;

    final hasLeftover = _previousLeftoverTotal > 0;
    _leftoverStrategy =
        hasLeftover ? LeftoverStrategy.fresh : LeftoverStrategy.none;
  }

  void _recomputeSmartManualSelection() {
    final startYmd = widget.controller.todayYmd;
    final nextPaydayYmd = TimeManila.addDaysToYmd(startYmd, _daysUntilPayday);
    final next = <String>{};
    for (final item
        in widget.controller.manualBillsAndLoans.where((i) => i.isActive)) {
      if (_manuallyToggledManualIds.contains(item.id)) {
        if (_selectedManualIds.contains(item.id)) {
          next.add(item.id);
        }
      } else if (RecurringScheduleHelper.isDueInCycle(
        item,
        startDate: startYmd,
        nextPaydayDate: nextPaydayYmd,
      )) {
        next.add(item.id);
      }
    }
    _selectedManualIds = next;
  }

  @override
  void dispose() {
    _netController.dispose();
    _needsController.dispose();
    _funController.dispose();
    _savingsController.dispose();
    super.dispose();
  }

  int get _needsCentavos =>
      CurrencyFormatter.parseCentavos(_needsController.text) ?? 0;

  int get _funCentavos =>
      CurrencyFormatter.parseCentavos(_funController.text) ?? 0;

  int get _savingsCentavos =>
      CurrencyFormatter.parseCentavos(_savingsController.text) ?? 0;

  String _formatPlainInput(int centavos) =>
      (centavos / 100).toStringAsFixed(centavos % 100 == 0 ? 0 : 2);

  int get _previousLeftoverNeeds =>
      widget.controller.dailySnapshot?.unspentNeedsCycleCentavos ?? 0;

  int get _previousLeftoverFun =>
      widget.controller.dailySnapshot?.unspentFunCycleCentavos ?? 0;

  int get _previousLeftoverTotal => _previousLeftoverNeeds + _previousLeftoverFun;

  int get _netIncomeCentavos =>
      CurrencyFormatter.parseCentavos(_netController.text) ?? 0;

  List<RecurringItemModel> get _confirmedManual => widget
      .controller.manualBillsAndLoans
      .where((i) => i.isActive && _selectedManualIds.contains(i.id))
      .toList();

  List<RecurringItemModel> get _confirmedPayslip => widget
      .controller.payslipDeductions
      .where((i) => i.isActive && _selectedPayslipIds.contains(i.id))
      .toList();

  SavingsGoalModel? get _highestBalanceGoal {
    final funded = widget.controller.savingsGoals
        .where((g) => g.currentCentavos > 0)
        .toList()
      ..sort((a, b) => b.currentCentavos.compareTo(a.currentCentavos));
    return funded.isEmpty ? null : funded.first;
  }

  RecurringItemModel? get _selectedLeftoverLoan {
    final id = _selectedLeftoverLoanId;
    if (id == null) return null;
    for (final loan in widget.controller.activeFlexibleLoans) {
      if (loan.id == id) return loan;
    }
    return null;
  }

  PaydayAllocationPlan _buildPreview() {
    final coverGoal = _highestBalanceGoal;
    final coverCap =
        (_coverDeficitFromSavings && coverGoal != null) ? coverGoal.currentCentavos : 0;

    return PaydayAllocator.allocate(
      PaydayAllocationRequest(
        netIncomeCentavos: _netIncomeCentavos,
        manualBillsAndLoans: _confirmedManual,
        payslipDeductions: _confirmedPayslip,
        savingsGoals: widget.controller.savingsGoals,
        bucketListItems: widget.controller.bucketListItems,
        needsPct: 50,
        wantsPct: 30,
        savingsPct: 20,
        funWantsPct: _funWantsPct,
        leftoverStrategy: _leftoverStrategy,
        previousLeftoverNeedsCentavos: _previousLeftoverNeeds,
        previousLeftoverFunCentavos: _previousLeftoverFun,
        leftoverFlexibleLoanRemainingCentavos:
            _selectedLeftoverLoan?.remainingBalanceCentavos ?? 0,
        deficitCoverFromSavingsCentavos: coverCap,
        customNeedsCentavos: _needsCentavos,
        customFunCentavos: _funCentavos,
        customSavingsCentavos: _savingsCentavos,
      ),
    );
  }

  Future<void> _submit() async {
    if (_netIncomeCentavos <= 0 || _isSaving) return;
    setState(() => _isSaving = true);

    final startYmd = widget.controller.todayYmd;
    final nextPaydayYmd = TimeManila.addDaysToYmd(startYmd, _daysUntilPayday);
    final coverGoal = _highestBalanceGoal;
    final coverAmount =
        (_coverDeficitFromSavings && coverGoal != null) ? coverGoal.currentCentavos : 0;

    try {
      final result = await widget.controller.startNewPaydayCycle(
        cycleLabel: 'Cycle $startYmd',
        cadence: _cadence,
        startDate: startYmd,
        nextPaydayDate: nextPaydayYmd,
        netIncomeCentavos: _netIncomeCentavos,
        confirmedManualBillsAndLoans: _confirmedManual,
        confirmedPayslipDeductions: _confirmedPayslip,
        markManualBillsPaidOnStart: _markManualPaidOnStart,
        needsPct: 50,
        wantsPct: 30,
        savingsPct: 20,
        funWantsPct: _funWantsPct,
        leftoverStrategy: _leftoverStrategy,
        leftoverFlexibleLoanId:
            _leftoverStrategy == LeftoverStrategy.payFlexibleLoan
                ? _selectedLeftoverLoanId
                : null,
        deficitCoverFromSavingsCentavos: coverAmount,
        deficitCoverGoalId: coverGoal?.id,
        customNeedsCentavos: _needsCentavos,
        customFunCentavos: _funCentavos,
        customSavingsCentavos: _savingsCentavos,
      );

      if (mounted) {
        Navigator.of(context).pop();
      }

      final daily = result.cycle.needsBudgetCentavos ~/ _daysUntilPayday;
      final dailyText = CurrencyFormatter.formatCentavos(
        daily,
        currencyCode: widget.controller.currencyCode,
        hideAmounts: widget.controller.hideAmounts,
      );
      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            'Started ${result.cycle.cycleLabel}. Daily limit: $dailyText / day.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = widget.controller.currencyCode;
    final symbol = CurrencyFormatter.symbolFor(currency);
    final plan = _buildPreview();
    final dailyLimit = plan.needsBudgetCentavos ~/ max(1, _daysUntilPayday);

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
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'New payday split',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            if (_previousLeftoverTotal > 0) ...<Widget>[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Previous cycle leftover: ${CurrencyFormatter.formatCentavos(_previousLeftoverTotal, currencyCode: currency)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('Sweep to savings'),
                          selected:
                              _leftoverStrategy == LeftoverStrategy.sweepToSavings,
                          onSelected: (_) => setState(
                            () => _leftoverStrategy =
                                LeftoverStrategy.sweepToSavings,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('Rollover'),
                          selected:
                              _leftoverStrategy == LeftoverStrategy.rollover,
                          onSelected: (_) => setState(
                            () => _leftoverStrategy = LeftoverStrategy.rollover,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('Start fresh'),
                          selected: _leftoverStrategy == LeftoverStrategy.fresh,
                          onSelected: (_) => setState(
                            () => _leftoverStrategy = LeftoverStrategy.fresh,
                          ),
                        ),
                        if (widget.controller.activeFlexibleLoans.isNotEmpty)
                          ChoiceChip(
                            label: const Text('Pay flexible loan'),
                            selected: _leftoverStrategy ==
                                LeftoverStrategy.payFlexibleLoan,
                            onSelected: (_) => setState(() {
                              _leftoverStrategy =
                                  LeftoverStrategy.payFlexibleLoan;
                              _selectedLeftoverLoanId ??= widget
                                  .controller.activeFlexibleLoans.first.id;
                            }),
                          ),
                      ],
                    ),
                    if (_leftoverStrategy == LeftoverStrategy.payFlexibleLoan &&
                        widget.controller.activeFlexibleLoans.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final loan in widget.controller.activeFlexibleLoans)
                            ChoiceChip(
                              label: Text(
                                '${loan.name} (${CurrencyFormatter.formatCentavos(loan.remainingBalanceCentavos, currencyCode: currency)} left)',
                              ),
                              selected: _selectedLeftoverLoanId == loan.id,
                              onSelected: (_) => setState(
                                () => _selectedLeftoverLoanId = loan.id,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            TextField(
              key: const Key('payday-net-input'),
              controller: _netController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Net salary received',
                prefixText: '$symbol ',
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('15th & 30th'),
                  selected: _cadence == PayCadence.semiMonthly,
                  onSelected: (_) => setState(() {
                    _cadence = PayCadence.semiMonthly;
                    _daysUntilPayday = 15;
                    _recomputeSmartManualSelection();
                  }),
                ),
                ChoiceChip(
                  label: const Text('Monthly'),
                  selected: _cadence == PayCadence.monthly,
                  onSelected: (_) => setState(() {
                    _cadence = PayCadence.monthly;
                    _daysUntilPayday = 30;
                    _recomputeSmartManualSelection();
                  }),
                ),
                ChoiceChip(
                  label: const Text('Every 2 weeks'),
                  selected: _cadence == PayCadence.biweekly,
                  onSelected: (_) => setState(() {
                    _cadence = PayCadence.biweekly;
                    _daysUntilPayday = 14;
                    _recomputeSmartManualSelection();
                  }),
                ),
                ChoiceChip(
                  label: const Text('Weekly'),
                  selected: _cadence == PayCadence.weekly,
                  onSelected: (_) => setState(() {
                    _cadence = PayCadence.weekly;
                    _daysUntilPayday = 7;
                    _recomputeSmartManualSelection();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (pickerContext) {
                final startYmd = widget.controller.todayYmd;
                final nextPaydayYmd =
                    TimeManila.addDaysToYmd(startYmd, _daysUntilPayday);
                final formattedNext = TimeManila.formatShortYmd(
                  nextPaydayYmd,
                  includeYear: true,
                );
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Next payday date',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$formattedNext ($_daysUntilPayday days)',
                              style: EarnWellTheme.tabularStyle(
                                theme.textTheme.bodyMedium!.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const Key('payday-date-picker-btn'),
                        onPressed: () async {
                          final todayDt = TimeManila.toDateTime(startYmd);
                          final currentDt =
                              TimeManila.toDateTime(nextPaydayYmd);
                          final picked = await showDatePicker(
                            context: pickerContext,
                            initialDate: currentDt.isAfter(todayDt)
                                ? currentDt
                                : todayDt.add(const Duration(days: 1)),
                            firstDate: todayDt.add(const Duration(days: 1)),
                            lastDate: todayDt.add(const Duration(days: 90)),
                          );
                          if (picked != null && mounted) {
                            final pickedYmd = TimeManila.fromDateTime(picked);
                            final delta =
                                TimeManila.daysBetweenYmd(startYmd, pickedYmd);
                            setState(() {
                              _daysUntilPayday = delta.clamp(1, 90);
                              _recomputeSmartManualSelection();
                            });
                          }
                        },
                        icon: const Icon(Icons.calendar_today_outlined, size: 16),
                        label: const Text('Pick date'),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (widget.controller.manualBillsAndLoans
                .any((i) => i.isActive)) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                'Manual bills & loans (deducted first)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final item
                  in widget.controller.manualBillsAndLoans.where((i) => i.isActive))
                Builder(
                  builder: (_) {
                    final startYmd = widget.controller.todayYmd;
                    final nextPaydayYmd =
                        TimeManila.addDaysToYmd(startYmd, _daysUntilPayday);
                    final isDueNow = RecurringScheduleHelper.isDueInCycle(
                      item,
                      startDate: startYmd,
                      nextPaydayDate: nextPaydayYmd,
                    );
                    final subtitleText =
                        item.billingFrequency == BillingFrequency.perPayday
                            ? 'Every payday'
                            : item.dueDay != null
                                ? (isDueNow
                                    ? 'Due day ${item.dueDay} · Due this cutoff'
                                    : 'Due day ${item.dueDay} · Next cutoff (optional)')
                                : 'No due day set (checked every payday)';
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _selectedManualIds.contains(item.id),
                      onChanged: (checked) => setState(() {
                        _manuallyToggledManualIds.add(item.id);
                        if (checked == true) {
                          _selectedManualIds.add(item.id);
                        } else {
                          _selectedManualIds.remove(item.id);
                        }
                      }),
                      title: Text(item.name),
                      subtitle: Text(subtitleText),
                      secondary: Text(
                        CurrencyFormatter.formatCentavos(
                          item.amountCentavos,
                          currencyCode: currency,
                        ),
                        style: EarnWellTheme.tabularStyle(
                          theme.textTheme.bodyMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Already paid this cycle'),
                value: _markManualPaidOnStart,
                onChanged: (v) => setState(() => _markManualPaidOnStart = v),
              ),
            ],
            if (widget.controller.payslipDeductions
                .any((i) => i.isActive)) ...<Widget>[
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Payslip deductions (${_confirmedPayslip.length} confirmed)',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text(
                  'Auto-cut on payslip; advances installment countdown without subtracting from net pay.',
                ),
                children: <Widget>[
                  for (final item in widget.controller.payslipDeductions
                      .where((i) => i.isActive))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _selectedPayslipIds.contains(item.id),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selectedPayslipIds.add(item.id);
                        } else {
                          _selectedPayslipIds.remove(item.id);
                        }
                      }),
                      title: Text(item.name),
                      secondary: Text(
                        CurrencyFormatter.formatCentavos(
                          item.amountCentavos,
                          currencyCode: currency,
                        ),
                        style: EarnWellTheme.tabularStyle(
                          theme.textTheme.bodyMedium!,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Builder(
              builder: (_) {
                final guidance = BudgetGuidance.forAvailable(
                  availableAfterBillsCentavos: plan.allocatableRemainderCentavos,
                  needsCentavos: _needsCentavos,
                  funCentavos: _funCentavos,
                  savingsCentavos: _savingsCentavos,
                );
                return _GuidedBudgetEditor(
                  currencyCode: currency,
                  guidance: guidance,
                  needsController: _needsController,
                  funController: _funController,
                  savingsController: _savingsController,
                  needsInputKey: const Key('payday-needs-input'),
                  funInputKey: const Key('payday-fun-input'),
                  savingsInputKey: const Key('payday-savings-input'),
                  applyAllKey: const Key('payday-apply-503020-btn'),
                  needsGuideChipKey: const Key('payday-guide-needs-chip'),
                  funGuideChipKey: const Key('payday-guide-fun-chip'),
                  savingsGuideChipKey: const Key('payday-guide-savings-chip'),
                  summaryKey: const Key('payday-available-summary'),
                  onChanged: () => setState(() {}),
                  onApplyAll: () => setState(() {
                    _needsController.text =
                        _formatPlainInput(guidance.suggestedNeedsCentavos);
                    _funController.text =
                        _formatPlainInput(guidance.suggestedFunCentavos);
                    _savingsController.text =
                        _formatPlainInput(guidance.suggestedSavingsCentavos);
                  }),
                  onApplyNeeds: () => setState(
                    () => _needsController.text =
                        _formatPlainInput(guidance.suggestedNeedsCentavos),
                  ),
                  onApplyFun: () => setState(
                    () => _funController.text =
                        _formatPlainInput(guidance.suggestedFunCentavos),
                  ),
                  onApplySavings: () => setState(
                    () => _savingsController.text =
                        _formatPlainInput(guidance.suggestedSavingsCentavos),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Text(
              'Wants split (Fun vs Bucket list)',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('payday-wants-100'),
                  label: const Text('100 / 0 (Manual)'),
                  selected: _funWantsPct == 100,
                  onSelected: (_) => setState(() => _funWantsPct = 100),
                ),
                ChoiceChip(
                  label: const Text('70 / 30'),
                  selected: _funWantsPct == 70,
                  onSelected: (_) => setState(() => _funWantsPct = 70),
                ),
                ChoiceChip(
                  key: const Key('payday-wants-50'),
                  label: const Text('50 / 50'),
                  selected: _funWantsPct == 50,
                  onSelected: (_) => setState(() => _funWantsPct = 50),
                ),
              ],
            ),
            if (plan.hadDeficit) ...<Widget>[
              const SizedBox(height: 14),
              Material(
                key: const Key('payday-deficit-banner'),
                color: EarnWellColors.rose.withAlpha(24),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: EarnWellColors.rose.withAlpha(110)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Deficit guard: bills exceed net pay by ${CurrencyFormatter.formatCentavos(plan.rawShortfallCentavos, currencyCode: currency)}.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: EarnWellColors.rose,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Uncheck a deferrable bill above or cover the gap from savings.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (_highestBalanceGoal != null)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            'Cover up to ${CurrencyFormatter.formatCentavos(_highestBalanceGoal!.currentCentavos, currencyCode: currency)} from ${_highestBalanceGoal!.name}',
                          ),
                          value: _coverDeficitFromSavings,
                          onChanged: (v) =>
                              setState(() => _coverDeficitFromSavings = v),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.colorScheme.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Split preview',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _WizardRow(
                    label: 'Daily spendable (Needs)',
                    value:
                        '${CurrencyFormatter.formatCentavos(dailyLimit, currencyCode: currency)} / day',
                    accent: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Fun money + Bucket list',
                    value:
                        '${CurrencyFormatter.formatCentavos(plan.funBudgetCentavos, currencyCode: currency)} + ${CurrencyFormatter.formatCentavos(plan.bucketBudgetCentavos, currencyCode: currency)}',
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Savings total',
                    value: CurrencyFormatter.formatCentavos(
                      plan.savingsBudgetCentavos,
                      currencyCode: currency,
                    ),
                  ),
                  if (max(
                        0,
                        plan.allocatableRemainderCentavos -
                            (_needsCentavos + _funCentavos + _savingsCentavos),
                      ) >
                      0) ...<Widget>[
                    const SizedBox(height: 4),
                    _WizardRow(
                      label: 'Available to budget later',
                      value: CurrencyFormatter.formatCentavos(
                        max(
                          0,
                          plan.allocatableRemainderCentavos -
                              (_needsCentavos + _funCentavos + _savingsCentavos),
                        ),
                        currencyCode: currency,
                      ),
                      accent: EarnWellColors.amber,
                    ),
                  ],
                  if (plan.flexibleLoanPaydownCentavos > 0) ...<Widget>[
                    const SizedBox(height: 4),
                    _WizardRow(
                      label: 'Flexible loan paydown',
                      value: CurrencyFormatter.formatCentavos(
                        plan.flexibleLoanPaydownCentavos,
                        currencyCode: currency,
                      ),
                      accent: EarnWellColors.emerald,
                    ),
                  ],
                  if (plan.unassignedSavingsCentavos > 0) ...<Widget>[
                    const SizedBox(height: 4),
                    _WizardRow(
                      label: 'Unassigned savings holding',
                      value: CurrencyFormatter.formatCentavos(
                        plan.unassignedSavingsCentavos,
                        currencyCode: currency,
                      ),
                      accent: EarnWellColors.amber,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('payday-confirm-btn'),
                onPressed: (_netIncomeCentavos > 0 && !_isSaving) ? _submit : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isSaving ? 'Applying split...' : 'Confirm payday split',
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

class _EditCycleSheet extends StatefulWidget {
  const _EditCycleSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_EditCycleSheet> createState() => _EditCycleSheetState();
}

class _GuidedBudgetEditor extends StatelessWidget {
  const _GuidedBudgetEditor({
    required this.currencyCode,
    required this.guidance,
    required this.needsController,
    required this.funController,
    required this.savingsController,
    required this.needsInputKey,
    required this.funInputKey,
    required this.savingsInputKey,
    required this.applyAllKey,
    required this.needsGuideChipKey,
    required this.funGuideChipKey,
    required this.savingsGuideChipKey,
    required this.summaryKey,
    required this.onChanged,
    required this.onApplyAll,
    required this.onApplyNeeds,
    required this.onApplyFun,
    required this.onApplySavings,
  });

  final String currencyCode;
  final BudgetGuidanceSnapshot guidance;
  final TextEditingController needsController;
  final TextEditingController funController;
  final TextEditingController savingsController;
  final Key needsInputKey;
  final Key funInputKey;
  final Key savingsInputKey;
  final Key applyAllKey;
  final Key needsGuideChipKey;
  final Key funGuideChipKey;
  final Key savingsGuideChipKey;
  final Key summaryKey;
  final VoidCallback onChanged;
  final VoidCallback onApplyAll;
  final VoidCallback onApplyNeeds;
  final VoidCallback onApplyFun;
  final VoidCallback onApplySavings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final symbol = CurrencyFormatter.symbolFor(currencyCode);
    final isOver = guidance.overAllocatedCentavos > 0;
    final statusAccent =
        isOver ? EarnWellColors.amber : EarnWellColors.emerald;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Your budget amounts (50 / 30 / 20 is only a guide)',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          key: summaryKey,
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: statusAccent.withAlpha(18),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: statusAccent.withAlpha(90)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _WizardRow(
                label: 'Available after bills',
                value: CurrencyFormatter.formatCentavos(
                  guidance.availableAfterBillsCentavos,
                  currencyCode: currencyCode,
                ),
              ),
              const SizedBox(height: 4),
              _WizardRow(
                label: isOver
                    ? 'Over available (advisory)'
                    : 'Unassigned left to budget',
                value: CurrencyFormatter.formatCentavos(
                  isOver
                      ? guidance.overAllocatedCentavos
                      : guidance.unallocatedCentavos,
                  currencyCode: currencyCode,
                ),
                accent: statusAccent,
              ),
              const SizedBox(height: 8),
              ActionChip(
                key: applyAllKey,
                avatar: const Icon(Icons.auto_fix_high_outlined, size: 16),
                label: const Text('Use 50/30/20 suggestion'),
                onPressed: guidance.availableAfterBillsCentavos > 0
                    ? onApplyAll
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          key: needsInputKey,
          controller: needsController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: 'Needs (daily essentials)',
            hintText: '0 (leave blank to decide later)',
            prefixText: '$symbol ',
          ),
        ),
        const SizedBox(height: 4),
        ActionChip(
          key: needsGuideChipKey,
          label: Text(
            'Use 50% guide (${CurrencyFormatter.formatCentavos(guidance.suggestedNeedsCentavos, currencyCode: currencyCode)})',
          ),
          onPressed: guidance.availableAfterBillsCentavos > 0
              ? onApplyNeeds
              : null,
        ),
        const SizedBox(height: 10),
        TextField(
          key: funInputKey,
          controller: funController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: 'Fun money (wants)',
            hintText: '0 (leave blank to decide later)',
            prefixText: '$symbol ',
          ),
        ),
        const SizedBox(height: 4),
        ActionChip(
          key: funGuideChipKey,
          label: Text(
            'Use 30% guide (${CurrencyFormatter.formatCentavos(guidance.suggestedFunCentavos, currencyCode: currencyCode)})',
          ),
          onPressed:
              guidance.availableAfterBillsCentavos > 0 ? onApplyFun : null,
        ),
        const SizedBox(height: 10),
        TextField(
          key: savingsInputKey,
          controller: savingsController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: 'Savings (optional)',
            hintText: '0 (save manually in Goals anytime)',
            prefixText: '$symbol ',
          ),
        ),
        const SizedBox(height: 4),
        ActionChip(
          key: savingsGuideChipKey,
          label: Text(
            'Use 20% guide (${CurrencyFormatter.formatCentavos(guidance.suggestedSavingsCentavos, currencyCode: currencyCode)})',
          ),
          onPressed: guidance.availableAfterBillsCentavos > 0
              ? onApplySavings
              : null,
        ),
      ],
    );
  }
}

class _EditCycleSheetState extends State<_EditCycleSheet> {
  final TextEditingController _netController = TextEditingController();
  final TextEditingController _billsController = TextEditingController();
  final TextEditingController _needsController = TextEditingController();
  final TextEditingController _funController = TextEditingController();
  final TextEditingController _savingsController = TextEditingController();

  late String _nextPaydayDate;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final cycle = widget.controller.activeCycle!;
    _nextPaydayDate = cycle.nextPaydayDate;
    _netController.text = _formatInput(cycle.netIncomeCentavos);
    _billsController.text = _formatInput(cycle.billsReservedCentavos);
    _needsController.text = _formatInput(cycle.needsBudgetCentavos);
    _funController.text = _formatInput(cycle.funBudgetCentavos);
    _savingsController.text = _formatInput(cycle.savingsBudgetCentavos);
  }

  String _formatInput(int centavos) =>
      (centavos / 100).toStringAsFixed(centavos % 100 == 0 ? 0 : 2);

  @override
  void dispose() {
    _netController.dispose();
    _billsController.dispose();
    _needsController.dispose();
    _funController.dispose();
    _savingsController.dispose();
    super.dispose();
  }

  int get _netCentavos => CurrencyFormatter.parseCentavos(_netController.text) ?? 0;
  int get _billsCentavos =>
      CurrencyFormatter.parseCentavos(_billsController.text) ?? 0;
  int get _needsCentavos =>
      CurrencyFormatter.parseCentavos(_needsController.text) ?? 0;
  int get _funCentavos =>
      CurrencyFormatter.parseCentavos(_funController.text) ?? 0;
  int get _savingsCentavos =>
      CurrencyFormatter.parseCentavos(_savingsController.text) ?? 0;

  int get _activeManualBillsTotal => widget.controller.manualBillsAndLoans
      .where((i) => i.isActive)
      .fold<int>(0, (sum, i) => sum + i.amountCentavos);

  int get _daysLeft {
    final raw =
        TimeManila.daysBetweenYmd(widget.controller.todayYmd, _nextPaydayDate);
    return raw < 1 ? 1 : raw;
  }

  Future<void> _save() async {
    if (_netCentavos <= 0) {
      setState(() => _error = 'Enter a net salary greater than zero.');
      return;
    }
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.controller.updateActiveCycleDetails(
        nextPaydayDate: _nextPaydayDate,
        netIncomeCentavos: _netCentavos,
        billsReservedCentavos: _billsCentavos,
        customNeedsBudgetCentavos: _needsCentavos,
        customFunBudgetCentavos: _funCentavos,
        customSavingsBudgetCentavos: _savingsCentavos,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            'Updated cycle until ${TimeManila.formatShortYmd(_nextPaydayDate, includeYear: true)} ($_daysLeft days left).',
          ),
        ),
      );
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = widget.controller.currencyCode;
    final symbol = CurrencyFormatter.symbolFor(currency);
    final cycle = widget.controller.activeCycle!;
    final guidance = BudgetGuidance.forAvailable(
      availableAfterBillsCentavos: max(0, _netCentavos - _billsCentavos),
      needsCentavos: _needsCentavos,
      funCentavos: _funCentavos,
      bucketCentavos: cycle.bucketBudgetCentavos,
      savingsCentavos: _savingsCentavos,
      rolloverCentavos: cycle.rolloverCentavos,
    );
    final dailyLimit = _needsCentavos ~/ _daysLeft;
    final activeBillsTotal = _activeManualBillsTotal;
    final showMatchBills =
        activeBillsTotal > 0 && activeBillsTotal != _billsCentavos;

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
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Edit active cycle',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Set your payday date, bills, and exact peso budgets without losing logged expenses.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outline),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Next payday date',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${TimeManila.formatShortYmd(_nextPaydayDate, includeYear: true)} ($_daysLeft days left)',
                          style: EarnWellTheme.tabularStyle(
                            theme.textTheme.bodyMedium!.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('edit-cycle-date-picker-btn'),
                    onPressed: () async {
                      final todayDt =
                          TimeManila.toDateTime(widget.controller.todayYmd);
                      final currentDt = TimeManila.toDateTime(_nextPaydayDate);
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: currentDt.isAfter(todayDt)
                            ? currentDt
                            : todayDt.add(const Duration(days: 1)),
                        firstDate: todayDt.add(const Duration(days: 1)),
                        lastDate: todayDt.add(const Duration(days: 90)),
                      );
                      if (picked != null && mounted) {
                        setState(
                          () => _nextPaydayDate = TimeManila.fromDateTime(picked),
                        );
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: const Text('Pick date'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: <int>[7, 14, 15, 30].map((d) {
                return ActionChip(
                  key: Key('edit-cycle-days-$d'),
                  label: Text('${d}d'),
                  onPressed: () => setState(
                    () => _nextPaydayDate = TimeManila.addDaysToYmd(
                      widget.controller.todayYmd,
                      d,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit-cycle-net-input'),
              controller: _netController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Net salary received',
                prefixText: '$symbol ',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit-cycle-bills-input'),
              controller: _billsController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Bills set aside',
                prefixText: '$symbol ',
              ),
            ),
            if (showMatchBills) ...<Widget>[
              const SizedBox(height: 6),
              ActionChip(
                key: const Key('edit-cycle-match-bills-chip'),
                label: Text(
                  'Match current bills (${CurrencyFormatter.formatCentavos(activeBillsTotal, currencyCode: currency)})',
                ),
                onPressed: () => setState(
                  () => _billsController.text = _formatInput(activeBillsTotal),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _GuidedBudgetEditor(
              currencyCode: currency,
              guidance: guidance,
              needsController: _needsController,
              funController: _funController,
              savingsController: _savingsController,
              needsInputKey: const Key('edit-cycle-needs-input'),
              funInputKey: const Key('edit-cycle-fun-input'),
              savingsInputKey: const Key('edit-cycle-savings-input'),
              applyAllKey: const Key('edit-cycle-apply-503020-btn'),
              needsGuideChipKey: const Key('edit-cycle-guide-needs-chip'),
              funGuideChipKey: const Key('edit-cycle-guide-fun-chip'),
              savingsGuideChipKey: const Key('edit-cycle-guide-savings-chip'),
              summaryKey: const Key('edit-cycle-available-summary'),
              onChanged: () => setState(() {}),
              onApplyAll: () => setState(() {
                _needsController.text =
                    _formatInput(guidance.suggestedNeedsCentavos);
                _funController.text =
                    _formatInput(guidance.suggestedFunCentavos);
                _savingsController.text =
                    _formatInput(guidance.suggestedSavingsCentavos);
              }),
              onApplyNeeds: () => setState(
                () => _needsController.text =
                    _formatInput(guidance.suggestedNeedsCentavos),
              ),
              onApplyFun: () => setState(
                () => _funController.text =
                    _formatInput(guidance.suggestedFunCentavos),
              ),
              onApplySavings: () => setState(
                () => _savingsController.text =
                    _formatInput(guidance.suggestedSavingsCentavos),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: theme.colorScheme.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Updated preview',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _WizardRow(
                    label: 'Daily limit (÷ $_daysLeft days)',
                    value:
                        '${CurrencyFormatter.formatCentavos(dailyLimit, currencyCode: currency)} / day',
                    accent: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Needs budget',
                    value: CurrencyFormatter.formatCentavos(
                      _needsCentavos,
                      currencyCode: currency,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Fun money budget',
                    value: CurrencyFormatter.formatCentavos(
                      _funCentavos,
                      currencyCode: currency,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Savings budget',
                    value: CurrencyFormatter.formatCentavos(
                      _savingsCentavos,
                      currencyCode: currency,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('edit-cycle-save-btn'),
                onPressed: _isSaving ? null : _save,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isSaving ? 'Saving...' : 'Save cycle changes',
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

class _AssignAvailableCashSheet extends StatefulWidget {
  const _AssignAvailableCashSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_AssignAvailableCashSheet> createState() =>
      _AssignAvailableCashSheetState();
}

class _AssignAvailableCashSheetState extends State<_AssignAvailableCashSheet> {
  final TextEditingController _amountController = TextEditingController();
  AssignCashTarget _target = AssignCashTarget.needs;
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  String _formatInput(int centavos) =>
      (centavos / 100).toStringAsFixed(centavos % 100 == 0 ? 0 : 2);

  Future<void> _submit() async {
    final amount = CurrencyFormatter.parseCentavos(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await widget.controller.assignAvailableCash(
        target: _target,
        amountCentavos: amount,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      final label = switch (_target) {
        AssignCashTarget.needs => 'Needs',
        AssignCashTarget.funMoney => 'Fun money',
        AssignCashTarget.savings => 'Savings',
      };
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            'Assigned ${CurrencyFormatter.formatCentavos(amount, currencyCode: widget.controller.currencyCode)} to $label.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = widget.controller.currencyCode;
    final symbol = CurrencyFormatter.symbolFor(currency);
    final cycle = widget.controller.activeCycle!;
    final guidance = BudgetGuidance.forCycle(cycle);
    final unallocated = guidance.unallocatedCentavos;

    final currentBudget = switch (_target) {
      AssignCashTarget.needs => cycle.needsBudgetCentavos,
      AssignCashTarget.funMoney => cycle.funBudgetCentavos,
      AssignCashTarget.savings => cycle.savingsBudgetCentavos,
    };
    final suggestedBudget = switch (_target) {
      AssignCashTarget.needs => guidance.suggestedNeedsCentavos,
      AssignCashTarget.funMoney => guidance.suggestedFunCentavos,
      AssignCashTarget.savings => guidance.suggestedSavingsCentavos,
    };
    final guidePctLabel = switch (_target) {
      AssignCashTarget.needs => '50%',
      AssignCashTarget.funMoney => '30%',
      AssignCashTarget.savings => '20%',
    };
    final gapToGuide = max(0, suggestedBudget - currentBudget);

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
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Assign available cash',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Available to budget: ${CurrencyFormatter.formatCentavos(unallocated, currencyCode: currency)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: EarnWellColors.amber,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('assign-target-needs'),
                  label: const Text('Needs'),
                  selected: _target == AssignCashTarget.needs,
                  onSelected: (_) => setState(() {
                    _target = AssignCashTarget.needs;
                    _error = null;
                  }),
                ),
                ChoiceChip(
                  key: const Key('assign-target-fun'),
                  label: const Text('Fun money'),
                  selected: _target == AssignCashTarget.funMoney,
                  onSelected: (_) => setState(() {
                    _target = AssignCashTarget.funMoney;
                    _error = null;
                  }),
                ),
                ChoiceChip(
                  key: const Key('assign-target-savings'),
                  label: const Text('Savings'),
                  selected: _target == AssignCashTarget.savings,
                  onSelected: (_) => setState(() {
                    _target = AssignCashTarget.savings;
                    _error = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Current: ${CurrencyFormatter.formatCentavos(currentBudget, currencyCode: currency)} · $guidePctLabel guide: ${CurrencyFormatter.formatCentavos(suggestedBudget, currencyCode: currency)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('assign-amount-input'),
              controller: _amountController,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: 'Amount to assign',
                prefixText: '$symbol ',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                if (gapToGuide > 0)
                  ActionChip(
                    key: const Key('assign-fill-guide-chip'),
                    label: Text(
                      'Fill to guide (+${CurrencyFormatter.formatCentavos(gapToGuide, currencyCode: currency)})',
                    ),
                    onPressed: () => setState(() {
                      _amountController.text = _formatInput(gapToGuide);
                      _error = null;
                    }),
                  ),
                if (unallocated > 0)
                  ActionChip(
                    key: const Key('assign-all-chip'),
                    label: Text(
                      'Assign all (${CurrencyFormatter.formatCentavos(unallocated, currencyCode: currency)})',
                    ),
                    onPressed: () => setState(() {
                      _amountController.text = _formatInput(unallocated);
                      _error = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('assign-confirm-btn'),
                onPressed: _isSaving ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(_isSaving ? 'Assigning...' : 'Assign'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExtraIncomeSheet extends StatefulWidget {
  const _ExtraIncomeSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_ExtraIncomeSheet> createState() => _ExtraIncomeSheetState();
}

class _ExtraIncomeSheetState extends State<_ExtraIncomeSheet> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();

  ExtraIncomeMode _mode = ExtraIncomeMode.savingsOnly;
  int _customNeedsPct = 60;
  int _customWantsPct = 10;
  int _customSavingsPct = 30;
  String? _selectedFlexibleLoanId;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final activeLoans = widget.controller.activeFlexibleLoans;
    _selectedFlexibleLoanId = activeLoans.isNotEmpty ? activeLoans.first.id : null;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final amount = CurrencyFormatter.parseCentavos(_amountController.text);
    if (title.isEmpty) {
      setState(() => _error = 'Enter an income label.');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (_mode == ExtraIncomeMode.flexibleLoan &&
        (_selectedFlexibleLoanId == null ||
            _selectedFlexibleLoanId!.isEmpty)) {
      setState(() => _error = 'Select a flexible loan to pay.');
      return;
    }

    setState(() {
      _error = null;
      _isSaving = true;
    });

    try {
      await widget.controller.addExtraIncomeToActiveCycle(
        title: title,
        amountCentavos: amount,
        mode: _mode,
        customNeedsPct: _mode == ExtraIncomeMode.custom ? _customNeedsPct : null,
        customWantsPct: _mode == ExtraIncomeMode.custom ? _customWantsPct : null,
        customSavingsPct:
            _mode == ExtraIncomeMode.custom ? _customSavingsPct : null,
        targetFlexibleLoanId:
            _mode == ExtraIncomeMode.flexibleLoan ? _selectedFlexibleLoanId : null,
      );

      if (mounted) {
        Navigator.of(context).pop();
      }
      final formatted = CurrencyFormatter.formatCentavos(
        amount,
        currencyCode: widget.controller.currencyCode,
        hideAmounts: widget.controller.hideAmounts,
      );
      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(content: Text('Added $title ($formatted) to active cycle.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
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
              'Add extra income',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Boosts your active cycle without closing it early.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('extra-income-title'),
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Income label',
                hintText: 'e.g. Side gig or bonus',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('extra-income-amount'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '$symbol ',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Allocation rule',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('100% Savings'),
                  selected: _mode == ExtraIncomeMode.savingsOnly,
                  onSelected: (_) =>
                      setState(() => _mode = ExtraIncomeMode.savingsOnly),
                ),
                ChoiceChip(
                  label: const Text('Same as cycle'),
                  selected: _mode == ExtraIncomeMode.standard,
                  onSelected: (_) =>
                      setState(() => _mode = ExtraIncomeMode.standard),
                ),
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _mode == ExtraIncomeMode.custom,
                  onSelected: (_) =>
                      setState(() => _mode = ExtraIncomeMode.custom),
                ),
                if (widget.controller.activeFlexibleLoans.isNotEmpty)
                  ChoiceChip(
                    label: const Text('Pay flexible loan'),
                    selected: _mode == ExtraIncomeMode.flexibleLoan,
                    onSelected: (_) => setState(() {
                      _mode = ExtraIncomeMode.flexibleLoan;
                      _selectedFlexibleLoanId ??=
                          widget.controller.activeFlexibleLoans.first.id;
                    }),
                  ),
              ],
            ),
            if (_mode == ExtraIncomeMode.flexibleLoan &&
                widget.controller.activeFlexibleLoans.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final loan in widget.controller.activeFlexibleLoans)
                    ChoiceChip(
                      label: Text(
                        '${loan.name} (${CurrencyFormatter.formatCentavos(loan.remainingBalanceCentavos, currencyCode: widget.controller.currencyCode)} left)',
                      ),
                      selected: _selectedFlexibleLoanId == loan.id,
                      onSelected: (_) =>
                          setState(() => _selectedFlexibleLoanId = loan.id),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Reduces balance immediately without altering Daily Spendable. Any excess above the remaining loan balance flows to Savings.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (_mode == ExtraIncomeMode.custom) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('60 / 10 / 30'),
                    selected: _customNeedsPct == 60 && _customSavingsPct == 30,
                    onSelected: (_) => setState(() {
                      _customNeedsPct = 60;
                      _customWantsPct = 10;
                      _customSavingsPct = 30;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('30 / 20 / 50'),
                    selected: _customNeedsPct == 30 && _customSavingsPct == 50,
                    onSelected: (_) => setState(() {
                      _customNeedsPct = 30;
                      _customWantsPct = 20;
                      _customSavingsPct = 50;
                    }),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('extra-income-save-btn'),
                onPressed: _isSaving ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(_isSaving ? 'Adding...' : 'Add extra income'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddRecurringItemSheet extends StatefulWidget {
  const _AddRecurringItemSheet({
    required this.controller,
    required this.parentMessenger,
    this.initialItem,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;
  final RecurringItemModel? initialItem;

  @override
  State<_AddRecurringItemSheet> createState() => _AddRecurringItemSheetState();
}

class _AddRecurringItemSheetState extends State<_AddRecurringItemSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _dueDayController = TextEditingController();
  final TextEditingController _totalInstallmentsController =
      TextEditingController();
  final TextEditingController _paidInstallmentsController =
      TextEditingController(text: '0');
  final TextEditingController _principalController = TextEditingController();
  final TextEditingController _paidCentavosController =
      TextEditingController(text: '0');

  RecurringItemType _type = RecurringItemType.manualBill;
  BillingFrequency _billingFrequency = BillingFrequency.monthly;
  bool _isSaving = false;
  String? _error;

  bool get _isEditing => widget.initialItem != null;

  String _formatCentavosForInput(int centavos) {
    if (centavos % 100 == 0) {
      return (centavos ~/ 100).toString();
    }
    return (centavos / 100).toStringAsFixed(2);
  }

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    if (item != null) {
      _type = item.itemType;
      _billingFrequency = item.billingFrequency == BillingFrequency.flexible
          ? BillingFrequency.monthly
          : item.billingFrequency;
      _nameController.text = item.name;
      if (item.isFlexibleLoan) {
        if (item.principalCentavos != null) {
          _principalController.text =
              _formatCentavosForInput(item.principalCentavos!);
        }
        _paidCentavosController.text =
            _formatCentavosForInput(item.paidCentavos);
      } else {
        _amountController.text = _formatCentavosForInput(item.amountCentavos);
        if (item.dueDay != null) {
          _dueDayController.text = item.dueDay.toString();
        }
        if (item.totalInstallments != null) {
          _totalInstallmentsController.text = item.totalInstallments.toString();
        }
        _paidInstallmentsController.text = item.paidInstallments.toString();
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _dueDayController.dispose();
    _totalInstallmentsController.dispose();
    _paidInstallmentsController.dispose();
    _principalController.dispose();
    _paidCentavosController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter an item name.');
      return;
    }

    if (_type == RecurringItemType.flexibleLoan) {
      final principal =
          CurrencyFormatter.parseCentavos(_principalController.text);
      if (principal == null || principal <= 0) {
        setState(
          () => _error = 'Enter total amount owed greater than zero.',
        );
        return;
      }
      final paidText = _paidCentavosController.text.trim();
      final paidSoFar = paidText.isEmpty
          ? 0
          : (CurrencyFormatter.parseCentavos(paidText) ?? -1);
      if (paidSoFar < 0 || paidSoFar > principal) {
        setState(
          () => _error = 'Paid so far cannot exceed total amount owed.',
        );
        return;
      }

      setState(() {
        _error = null;
        _isSaving = true;
      });
      try {
        await widget.controller.saveRecurringItem(
          id: widget.initialItem?.id,
          name: name,
          itemType: RecurringItemType.flexibleLoan,
          amountCentavos: 0,
          billingFrequency: BillingFrequency.flexible,
          principalCentavos: principal,
          paidCentavos: paidSoFar,
          priority: widget.initialItem?.priority ?? 1,
        );
        if (mounted) {
          Navigator.of(context).pop();
        }
        widget.parentMessenger.clearSnackBars();
        widget.parentMessenger.showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Updated "$name".'
                  : 'Saved flexible loan "$name".',
            ),
          ),
        );
      } finally {
        if (mounted) {
          setState(() => _isSaving = false);
        }
      }
      return;
    }

    final amount = CurrencyFormatter.parseCentavos(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter a valid amount greater than zero.');
      return;
    }

    int? dueDay;
    if (_type != RecurringItemType.salaryDeduction &&
        _billingFrequency == BillingFrequency.monthly &&
        _dueDayController.text.trim().isNotEmpty) {
      dueDay = int.tryParse(_dueDayController.text.trim());
      if (dueDay == null || dueDay < 1 || dueDay > 31) {
        setState(() => _error = 'Due day must be between 1 and 31.');
        return;
      }
    }

    int? totalInstallments;
    var paidInstallments = widget.initialItem?.paidInstallments ?? 0;
    if (_type != RecurringItemType.manualBill &&
        _totalInstallmentsController.text.trim().isNotEmpty) {
      totalInstallments =
          int.tryParse(_totalInstallmentsController.text.trim());
      if (totalInstallments == null || totalInstallments <= 0) {
        setState(() => _error = 'Total installments must be >= 1.');
        return;
      }
      paidInstallments =
          int.tryParse(_paidInstallmentsController.text.trim()) ?? 0;
      if (paidInstallments < 0 || paidInstallments > totalInstallments) {
        setState(() => _error = 'Paid count cannot exceed total installments.');
        return;
      }
    }

    setState(() {
      _error = null;
      _isSaving = true;
    });

    try {
      await widget.controller.saveRecurringItem(
        id: widget.initialItem?.id,
        name: name,
        itemType: _type,
        amountCentavos: amount,
        dueDay: dueDay,
        totalInstallments: totalInstallments,
        paidInstallments: paidInstallments,
        billingFrequency: _type == RecurringItemType.salaryDeduction
            ? BillingFrequency.perPayday
            : _billingFrequency,
        priority: widget.initialItem?.priority ?? 1,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Updated "$name".'
                : 'Saved recurring item "$name".',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final symbol = CurrencyFormatter.symbolFor(widget.controller.currencyCode);
    final isFlexible = _type == RecurringItemType.flexibleLoan;
    final isSalaryDeduction = _type == RecurringItemType.salaryDeduction;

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
              _isEditing
                  ? 'Edit bill, loan, or deduction'
                  : 'Add bill, loan, or deduction',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('recurring-type-manual-bill'),
                  label: const Text('Manual bill'),
                  selected: _type == RecurringItemType.manualBill,
                  onSelected: (_) => setState(() {
                    _type = RecurringItemType.manualBill;
                    _error = null;
                  }),
                ),
                ChoiceChip(
                  key: const Key('recurring-type-manual-loan'),
                  label: const Text('Monthly loan'),
                  selected: _type == RecurringItemType.manualLoan,
                  onSelected: (_) => setState(() {
                    _type = RecurringItemType.manualLoan;
                    _error = null;
                  }),
                ),
                ChoiceChip(
                  key: const Key('recurring-type-flexible-loan'),
                  label: const Text('Family / flexible loan'),
                  selected: isFlexible,
                  onSelected: (_) => setState(() {
                    _type = RecurringItemType.flexibleLoan;
                    _error = null;
                  }),
                ),
                ChoiceChip(
                  key: const Key('recurring-type-payslip'),
                  label: const Text('Payslip deduction'),
                  selected: isSalaryDeduction,
                  onSelected: (_) => setState(() {
                    _type = RecurringItemType.salaryDeduction;
                    _error = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('recurring-name-input'),
              controller: _nameController,
              decoration: InputDecoration(
                labelText: isFlexible ? 'Who you owe / loan name' : 'Item name',
                hintText:
                    isFlexible ? 'e.g. Mom or Ate Maria' : 'e.g. Internet or GLoan',
              ),
            ),
            const SizedBox(height: 12),
            if (isFlexible) ...<Widget>[
              TextField(
                key: const Key('recurring-principal-input'),
                controller: _principalController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Total amount owed',
                  prefixText: '$symbol ',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('recurring-paid-centavos-input'),
                controller: _paidCentavosController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Already paid so far (optional)',
                  prefixText: '$symbol ',
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: Text(
                  'Low priority. Never deducted on payday and will not trigger overdue alerts. Pay in chunks whenever you have extra money.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ] else ...<Widget>[
              TextField(
                key: const Key('recurring-amount-input'),
                controller: _amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: '$symbol ',
                  errorText: _error,
                ),
              ),
              if (!isSalaryDeduction) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  'Billing frequency',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('Monthly'),
                      selected: _billingFrequency == BillingFrequency.monthly,
                      onSelected: (_) => setState(
                        () => _billingFrequency = BillingFrequency.monthly,
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Every payday'),
                      selected: _billingFrequency == BillingFrequency.perPayday,
                      onSelected: (_) => setState(
                        () => _billingFrequency = BillingFrequency.perPayday,
                      ),
                    ),
                  ],
                ),
                if (_billingFrequency == BillingFrequency.monthly) ...<Widget>[
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('recurring-due-day-input'),
                    controller: _dueDayController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Due day of month (optional, 1-31)',
                      helperText:
                          'Auto-checked only on the payday cutoff covering this date',
                    ),
                  ),
                ],
              ],
              if (_type != RecurringItemType.manualBill) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        key: const Key('recurring-total-inst-input'),
                        controller: _totalInstallmentsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Total payments',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('recurring-paid-inst-input'),
                        controller: _paidInstallmentsController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Paid so far',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('recurring-save-btn'),
                onPressed: _isSaving ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isSaving
                        ? 'Saving...'
                        : (_isEditing ? 'Save changes' : 'Save item'),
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

class _FlexibleLoanChunkSheet extends StatefulWidget {
  const _FlexibleLoanChunkSheet({
    required this.controller,
    required this.loan,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final RecurringItemModel loan;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_FlexibleLoanChunkSheet> createState() =>
      _FlexibleLoanChunkSheetState();
}

class _FlexibleLoanChunkSheetState extends State<_FlexibleLoanChunkSheet> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  FlexibleLoanPaymentSource _source = FlexibleLoanPaymentSource.externalCash;
  String? _selectedGoalId;
  bool _isSaving = false;
  String? _error;

  List<SavingsGoalModel> get _fundedGoals => widget.controller.savingsGoals
      .where((g) => g.currentCentavos > 0)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    final funded = _fundedGoals;
    _selectedGoalId = funded.isNotEmpty ? funded.first.id : null;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setAmountCentavos(int centavos) {
    final wholeOrDecimal = (centavos % 100 == 0)
        ? (centavos ~/ 100).toString()
        : (centavos / 100).toStringAsFixed(2);
    setState(() {
      _amountController.text = wholeOrDecimal;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final amount = CurrencyFormatter.parseCentavos(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter a chunk amount greater than zero.');
      return;
    }

    if (_source == FlexibleLoanPaymentSource.savingsGoal) {
      final goal = _fundedGoals
          .where((g) => g.id == _selectedGoalId)
          .cast<SavingsGoalModel?>()
          .firstWhere((_) => true, orElse: () => null);
      if (goal == null) {
        setState(() => _error = 'Choose a funded savings goal first.');
        return;
      }
      final needed = min(amount, widget.loan.remainingBalanceCentavos);
      if (goal.currentCentavos < needed) {
        setState(
          () => _error =
              '${goal.name} only has ${CurrencyFormatter.formatCentavos(goal.currentCentavos, currencyCode: widget.controller.currencyCode)}.',
        );
        return;
      }
    }

    setState(() {
      _error = null;
      _isSaving = true;
    });

    try {
      final result = await widget.controller.payFlexibleLoanChunk(
        loanId: widget.loan.id,
        amountCentavos: amount,
        source: _source,
        sourceSavingsGoalId: _source == FlexibleLoanPaymentSource.savingsGoal
            ? _selectedGoalId
            : null,
        note: _noteController.text,
      );

      if (mounted) {
        Navigator.of(context).pop();
      }
      final formatted = CurrencyFormatter.formatCentavos(
        result.appliedAmountCentavos,
        currencyCode: widget.controller.currencyCode,
        hideAmounts: widget.controller.hideAmounts,
      );
      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            result.reachedPaidOff
                ? 'Paid $formatted toward ${widget.loan.name}. Loan fully settled!'
                : 'Paid $formatted toward ${widget.loan.name}.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = widget.controller.currencyCode;
    final symbol = CurrencyFormatter.symbolFor(currency);
    final remaining = widget.loan.remainingBalanceCentavos;
    final quarter = max(100, (remaining * 25) ~/ 100);
    final half = max(100, remaining ~/ 2);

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
              'Pay chunk: ${widget.loan.name}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Remaining balance: ${CurrencyFormatter.formatCentavos(remaining, currencyCode: currency)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ActionChip(
                  label: Text(
                    '25% (${CurrencyFormatter.formatCentavos(quarter, currencyCode: currency)})',
                  ),
                  onPressed: () => _setAmountCentavos(quarter),
                ),
                ActionChip(
                  label: Text(
                    '50% (${CurrencyFormatter.formatCentavos(half, currencyCode: currency)})',
                  ),
                  onPressed: () => _setAmountCentavos(half),
                ),
                ActionChip(
                  label: const Text('Pay full'),
                  onPressed: () => _setAmountCentavos(remaining),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('flexible-chunk-amount-input'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Chunk amount',
                prefixText: '$symbol ',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Payment source',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Extra / spare cash'),
                  selected: _source == FlexibleLoanPaymentSource.externalCash,
                  onSelected: (_) => setState(
                    () => _source = FlexibleLoanPaymentSource.externalCash,
                  ),
                ),
                ChoiceChip(
                  label: const Text('Fun money'),
                  selected: _source == FlexibleLoanPaymentSource.funMoney,
                  onSelected: (_) => setState(
                    () => _source = FlexibleLoanPaymentSource.funMoney,
                  ),
                ),
                if (_fundedGoals.isNotEmpty)
                  ChoiceChip(
                    label: const Text('Savings goal'),
                    selected: _source == FlexibleLoanPaymentSource.savingsGoal,
                    onSelected: (_) => setState(
                      () => _source = FlexibleLoanPaymentSource.savingsGoal,
                    ),
                  ),
              ],
            ),
            if (_source == FlexibleLoanPaymentSource.savingsGoal &&
                _fundedGoals.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final goal in _fundedGoals)
                    ChoiceChip(
                      label: Text(
                        '${goal.name} (${CurrencyFormatter.formatCentavos(goal.currentCentavos, currencyCode: currency)})',
                      ),
                      selected: _selectedGoalId == goal.id,
                      onSelected: (_) =>
                          setState(() => _selectedGoalId = goal.id),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('flexible-chunk-note-input'),
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. From sideline payment',
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('flexible-chunk-save-btn'),
                onPressed: _isSaving ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(_isSaving ? 'Recording...' : 'Pay chunk'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WizardRow extends StatelessWidget {
  const _WizardRow({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: EarnWellTheme.tabularStyle(
            theme.textTheme.bodySmall!.copyWith(
              fontWeight: FontWeight.w700,
              color: accent ?? theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
