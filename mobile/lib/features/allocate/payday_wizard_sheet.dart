import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/time_manila.dart';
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

  late PayCadence _cadence;
  late int _daysUntilPayday;
  Set<String> _selectedManualIds = <String>{};
  final Set<String> _manuallyToggledManualIds = <String>{};
  late Set<String> _selectedPayslipIds;
  bool _markManualPaidOnStart = false;

  int _needsPct = 50;
  int _wantsPct = 30;
  int _savingsPct = 20;
  int _funWantsPct = 100;
  bool _showCustomSplit = false;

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
    _needsPct = cycle?.needsPct ?? 50;
    _wantsPct = cycle?.wantsPct ?? 30;
    _savingsPct = cycle?.savingsPct ?? 20;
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
        hasLeftover ? LeftoverStrategy.sweepToSavings : LeftoverStrategy.none;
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
    super.dispose();
  }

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
        needsPct: _needsPct,
        wantsPct: _wantsPct,
        savingsPct: _savingsPct,
        funWantsPct: _funWantsPct,
        leftoverStrategy: _leftoverStrategy,
        previousLeftoverNeedsCentavos: _previousLeftoverNeeds,
        previousLeftoverFunCentavos: _previousLeftoverFun,
        leftoverFlexibleLoanRemainingCentavos:
            _selectedLeftoverLoan?.remainingBalanceCentavos ?? 0,
        deficitCoverFromSavingsCentavos: coverCap,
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
        needsPct: _needsPct,
        wantsPct: _wantsPct,
        savingsPct: _savingsPct,
        funWantsPct: _funWantsPct,
        leftoverStrategy: _leftoverStrategy,
        leftoverFlexibleLoanId:
            _leftoverStrategy == LeftoverStrategy.payFlexibleLoan
                ? _selectedLeftoverLoanId
                : null,
        deficitCoverFromSavingsCentavos: coverAmount,
        deficitCoverGoalId: coverGoal?.id,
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
            Text(
              'Split ratio (Needs / Fun / Savings)',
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
                  label: const Text('50 / 30 / 20'),
                  selected: !_showCustomSplit &&
                      _needsPct == 50 &&
                      _wantsPct == 30 &&
                      _savingsPct == 20,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 50;
                    _wantsPct = 30;
                    _savingsPct = 20;
                  }),
                ),
                ChoiceChip(
                  label: const Text('60 / 20 / 20'),
                  selected: !_showCustomSplit &&
                      _needsPct == 60 &&
                      _wantsPct == 20 &&
                      _savingsPct == 20,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 60;
                    _wantsPct = 20;
                    _savingsPct = 20;
                  }),
                ),
                ChoiceChip(
                  label: const Text('40 / 30 / 30'),
                  selected: !_showCustomSplit &&
                      _needsPct == 40 &&
                      _wantsPct == 30 &&
                      _savingsPct == 30,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 40;
                    _wantsPct = 30;
                    _savingsPct = 30;
                  }),
                ),
                ChoiceChip(
                  key: const Key('split-preset-manual'),
                  label: const Text('70 / 30 / 0 (Manual)'),
                  selected: !_showCustomSplit &&
                      _needsPct == 70 &&
                      _wantsPct == 30 &&
                      _savingsPct == 0,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 70;
                    _wantsPct = 30;
                    _savingsPct = 0;
                  }),
                ),
                ChoiceChip(
                  key: const Key('split-preset-custom'),
                  label: const Text('Custom'),
                  selected: _showCustomSplit,
                  onSelected: (_) =>
                      setState(() => _showCustomSplit = !_showCustomSplit),
                ),
              ],
            ),
            if (_showCustomSplit) ...<Widget>[
              const SizedBox(height: 10),
              _CustomSplitSliders(
                needsPct: _needsPct,
                wantsPct: _wantsPct,
                onChanged: (needs, wants) => setState(() {
                  _needsPct = needs;
                  _wantsPct = wants;
                  _savingsPct = 100 - needs - wants;
                }),
              ),
            ],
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

class _CustomSplitSliders extends StatelessWidget {
  const _CustomSplitSliders({
    required this.needsPct,
    required this.wantsPct,
    required this.onChanged,
  });

  final int needsPct;
  final int wantsPct;
  final void Function(int needs, int wants) onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final savingsPct = 100 - needsPct - wantsPct;
    final maxWants = (100 - needsPct).clamp(0, 100);
    final clampedWants = wantsPct.clamp(0, maxWants);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Needs: $needsPct%',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: EarnWellColors.emerald,
            ),
          ),
          Slider(
            value: needsPct.toDouble(),
            min: 0,
            max: 100,
            divisions: 20,
            label: '$needsPct%',
            onChanged: (v) {
              final nextNeeds = (v / 5).round() * 5;
              final nextWants = min(wantsPct, 100 - nextNeeds);
              onChanged(nextNeeds, nextWants);
            },
          ),
          Text(
            'Wants / Fun: $clampedWants%',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: EarnWellColors.indigo,
            ),
          ),
          Slider(
            value: clampedWants.toDouble(),
            min: 0,
            max: maxWants == 0 ? 5 : maxWants.toDouble(),
            divisions: maxWants == 0 ? 1 : (maxWants ~/ 5),
            label: '$clampedWants%',
            onChanged: maxWants == 0
                ? null
                : (v) {
                    final nextWants =
                        ((v / 5).round() * 5).clamp(0, maxWants);
                    onChanged(needsPct, nextWants);
                  },
          ),
          Text(
            'Savings: $savingsPct%',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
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

class _EditCycleSheetState extends State<_EditCycleSheet> {
  final TextEditingController _netController = TextEditingController();
  final TextEditingController _billsController = TextEditingController();

  late String _nextPaydayDate;
  late int _needsPct;
  late int _wantsPct;
  late int _savingsPct;
  bool _showCustomSplit = false;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final cycle = widget.controller.activeCycle!;
    _nextPaydayDate = cycle.nextPaydayDate;
    _netController.text = _formatInput(cycle.netIncomeCentavos);
    _billsController.text = _formatInput(cycle.billsReservedCentavos);
    _needsPct = cycle.needsPct;
    _wantsPct = cycle.wantsPct;
    _savingsPct = cycle.savingsPct;
    final matchesPreset =
        (_needsPct == 50 && _wantsPct == 30 && _savingsPct == 20) ||
            (_needsPct == 60 && _wantsPct == 20 && _savingsPct == 20) ||
            (_needsPct == 70 && _wantsPct == 30 && _savingsPct == 0);
    _showCustomSplit = !matchesPreset;
  }

  String _formatInput(int centavos) =>
      (centavos / 100).toStringAsFixed(centavos % 100 == 0 ? 0 : 2);

  @override
  void dispose() {
    _netController.dispose();
    _billsController.dispose();
    super.dispose();
  }

  int get _netCentavos => CurrencyFormatter.parseCentavos(_netController.text) ?? 0;
  int get _billsCentavos =>
      CurrencyFormatter.parseCentavos(_billsController.text) ?? 0;

  int get _activeManualBillsTotal => widget.controller.manualBillsAndLoans
      .where((i) => i.isActive)
      .fold<int>(0, (sum, i) => sum + i.amountCentavos);

  int get _daysLeft {
    final raw =
        TimeManila.daysBetweenYmd(widget.controller.todayYmd, _nextPaydayDate);
    return raw < 1 ? 1 : raw;
  }

  ({int needs, int wants, int savings}) _previewSplit() {
    final remainder = max(0, _netCentavos - _billsCentavos);
    var needs = (remainder * _needsPct) ~/ 100;
    var wants = (remainder * _wantsPct) ~/ 100;
    var savings = (remainder * _savingsPct) ~/ 100;
    var rem = remainder - (needs + wants + savings);
    while (rem > 0) {
      if (_needsPct > 0) {
        needs++;
        rem--;
        if (rem == 0) break;
      }
      if (_wantsPct > 0) {
        wants++;
        rem--;
        if (rem == 0) break;
      }
      if (_savingsPct > 0) {
        savings++;
        rem--;
      }
    }
    return (needs: needs, wants: wants, savings: savings);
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
        needsPct: _needsPct,
        wantsPct: _wantsPct,
        savingsPct: _savingsPct,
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
    final split = _previewSplit();
    final dailyLimit = split.needs ~/ _daysLeft;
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
              'Fix your next payday date, salary, bills, or split ratio without losing logged expenses.',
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
            Text(
              'Split ratio (Needs / Fun / Savings)',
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
                  label: const Text('50 / 30 / 20'),
                  selected: !_showCustomSplit &&
                      _needsPct == 50 &&
                      _wantsPct == 30 &&
                      _savingsPct == 20,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 50;
                    _wantsPct = 30;
                    _savingsPct = 20;
                  }),
                ),
                ChoiceChip(
                  label: const Text('60 / 20 / 20'),
                  selected: !_showCustomSplit &&
                      _needsPct == 60 &&
                      _wantsPct == 20 &&
                      _savingsPct == 20,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 60;
                    _wantsPct = 20;
                    _savingsPct = 20;
                  }),
                ),
                ChoiceChip(
                  key: const Key('edit-cycle-preset-manual'),
                  label: const Text('70 / 30 / 0 (Manual)'),
                  selected: !_showCustomSplit &&
                      _needsPct == 70 &&
                      _wantsPct == 30 &&
                      _savingsPct == 0,
                  onSelected: (_) => setState(() {
                    _showCustomSplit = false;
                    _needsPct = 70;
                    _wantsPct = 30;
                    _savingsPct = 0;
                  }),
                ),
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _showCustomSplit,
                  onSelected: (_) =>
                      setState(() => _showCustomSplit = !_showCustomSplit),
                ),
              ],
            ),
            if (_showCustomSplit) ...<Widget>[
              const SizedBox(height: 10),
              _CustomSplitSliders(
                needsPct: _needsPct,
                wantsPct: _wantsPct,
                onChanged: (needs, wants) => setState(() {
                  _needsPct = needs;
                  _wantsPct = wants;
                  _savingsPct = 100 - needs - wants;
                }),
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
                    label: 'Needs ($_needsPct%)',
                    value: CurrencyFormatter.formatCentavos(
                      split.needs,
                      currencyCode: currency,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Fun / Wants ($_wantsPct%)',
                    value: CurrencyFormatter.formatCentavos(
                      split.wants,
                      currencyCode: currency,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _WizardRow(
                    label: 'Savings ($_savingsPct%)',
                    value: CurrencyFormatter.formatCentavos(
                      split.savings,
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
