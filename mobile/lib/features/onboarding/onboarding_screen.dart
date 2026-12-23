import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/time_manila.dart';
import '../../domain/engine/payday_allocator.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';

/// Fast 2-step 60-second onboarding wizard with live allocation preview.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
  });

  final EarnWellController controller;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const List<String> _currencies = <String>['PHP', 'USD', 'EUR', 'SGD'];

  final TextEditingController _netPayController = TextEditingController();
  final TextEditingController _billNameController = TextEditingController();
  final TextEditingController _billAmountController = TextEditingController();

  int _step = 0;
  late String _currency;
  PayCadence _cadence = PayCadence.semiMonthly;
  int _daysUntilPayday = 15;
  RecurringItemType _billType = RecurringItemType.manualBill;
  final List<OnboardingBillDraft> _bills = <OnboardingBillDraft>[];

  String? _step1Error;
  String? _billError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _currency = _currencies.contains(widget.controller.currencyCode)
        ? widget.controller.currencyCode
        : 'PHP';
  }

  @override
  void dispose() {
    _netPayController.dispose();
    _billNameController.dispose();
    _billAmountController.dispose();
    super.dispose();
  }

  int get _parsedNetPayCentavos =>
      CurrencyFormatter.parseCentavos(_netPayController.text) ?? 0;

  void _selectCadence(PayCadence cadence) {
    setState(() {
      _cadence = cadence;
      switch (cadence) {
        case PayCadence.semiMonthly:
          _daysUntilPayday = 15;
        case PayCadence.monthly:
          _daysUntilPayday = 30;
        case PayCadence.biweekly:
          _daysUntilPayday = 14;
        case PayCadence.weekly:
          _daysUntilPayday = 7;
      }
    });
  }

  void _continueToBills() {
    final centavos = CurrencyFormatter.parseCentavos(_netPayController.text);
    if (centavos == null || centavos <= 0) {
      setState(() {
        _step1Error = 'Enter a net payday salary greater than zero.';
      });
      return;
    }
    setState(() {
      _step1Error = null;
      _step = 1;
    });
  }

  void _applyPreset(String label, RecurringItemType type) {
    setState(() {
      _billNameController.text = label;
      _billType = type;
      _billError = null;
    });
  }

  void _addBill() {
    final name = _billNameController.text.trim();
    final amount = CurrencyFormatter.parseCentavos(_billAmountController.text);
    if (name.isEmpty) {
      setState(() => _billError = 'Enter a bill or loan name.');
      return;
    }
    if (amount == null || amount <= 0) {
      setState(() => _billError = 'Enter a valid amount greater than zero.');
      return;
    }

    setState(() {
      _bills.add(
        OnboardingBillDraft(
          name: name,
          amountCentavos: amount,
          itemType: _billType,
        ),
      );
      _billNameController.clear();
      _billAmountController.clear();
      _billError = null;
    });
  }

  PaydayAllocationPlan _buildPreviewPlan() {
    final nowIso = '${widget.controller.todayYmd}T08:00:00.000+08:00';
    final recurring = <RecurringItemModel>[
      for (var i = 0; i < _bills.length; i++)
        RecurringItemModel(
          id: 'preview-$i',
          userId: 'local_owner',
          name: _bills[i].name,
          itemType: _bills[i].itemType,
          amountCentavos: _bills[i].amountCentavos,
          updatedAt: nowIso,
        ),
    ];

    return PaydayAllocator.allocate(
      PaydayAllocationRequest(
        netIncomeCentavos: _parsedNetPayCentavos,
        manualBillsAndLoans: recurring,
        savingsGoals: widget.controller.savingsGoals,
        bucketListItems: widget.controller.bucketListItems,
      ),
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    final startYmd = widget.controller.todayYmd;
    final nextPaydayYmd = TimeManila.addDaysToYmd(startYmd, _daysUntilPayday);

    try {
      await widget.controller.completeFastOnboarding(
        currencyCode: _currency,
        cadence: _cadence,
        cycleLabel: 'Cycle $startYmd',
        startDate: startYmd,
        nextPaydayDate: nextPaydayYmd,
        netIncomeCentavos: _parsedNetPayCentavos,
        bills: List<OnboardingBillDraft>.unmodifiable(_bills),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withAlpha(28),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _step == 0 ? 'Step 1 of 2' : 'Step 2 of 2',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _step == 0
                    ? 'Set your payday rhythm'
                    : 'Set aside bills & loans',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _step == 0
                    ? 'Tell EarnWell what hits your account and how many days it needs to last. No account signup required.'
                    : 'Fixed bills and manual loans are deducted first before splitting the remainder 50/30/20.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              if (_step == 0) _buildStep1(theme) else _buildStep2(theme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(ThemeData theme) {
    final symbol = CurrencyFormatter.symbolFor(_currency);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Currency',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _currencies.map((code) {
            return ChoiceChip(
              label: Text('$code (${CurrencyFormatter.symbolFor(code)})'),
              selected: _currency == code,
              onSelected: (_) => setState(() => _currency = code),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        Text(
          'Payday cadence',
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ChoiceChip(
              label: const Text('15th & 30th'),
              selected: _cadence == PayCadence.semiMonthly,
              onSelected: (_) => _selectCadence(PayCadence.semiMonthly),
            ),
            ChoiceChip(
              label: const Text('Monthly'),
              selected: _cadence == PayCadence.monthly,
              onSelected: (_) => _selectCadence(PayCadence.monthly),
            ),
            ChoiceChip(
              label: const Text('Every 2 weeks'),
              selected: _cadence == PayCadence.biweekly,
              onSelected: (_) => _selectCadence(PayCadence.biweekly),
            ),
            ChoiceChip(
              label: const Text('Weekly'),
              selected: _cadence == PayCadence.weekly,
              onSelected: (_) => _selectCadence(PayCadence.weekly),
            ),
          ],
        ),
        const SizedBox(height: 20),
        TextField(
          key: const Key('onboarding-net-pay'),
          controller: _netPayController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) {
            if (_step1Error != null) {
              setState(() => _step1Error = null);
            } else {
              setState(() {});
            }
          },
          decoration: InputDecoration(
            labelText: 'Net salary per payday',
            hintText: 'e.g. 20000',
            prefixText: '$symbol ',
            errorText: _step1Error,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Days until next payday',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Next payday: ${TimeManila.addDaysToYmd(widget.controller.todayYmd, _daysUntilPayday)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: <Widget>[
                    IconButton(
                      key: const Key('onboarding-days-minus'),
                      tooltip: 'Decrease days until payday',
                      onPressed: _daysUntilPayday > 1
                          ? () => setState(() => _daysUntilPayday--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text(
                      '$_daysUntilPayday d',
                      style: EarnWellTheme.tabularStyle(
                        theme.textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('onboarding-days-plus'),
                      tooltip: 'Increase days until payday',
                      onPressed: _daysUntilPayday < 60
                          ? () => setState(() => _daysUntilPayday++)
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const Key('onboarding-next'),
            onPressed: _continueToBills,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('Continue to bills'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2(ThemeData theme) {
    final symbol = CurrencyFormatter.symbolFor(_currency);
    final preview = _buildPreviewPlan();
    final dailyLimitCentavos = preview.needsBudgetCentavos ~/ _daysUntilPayday;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ActionChip(
              label: const Text('Rent'),
              onPressed: () =>
                  _applyPreset('Rent', RecurringItemType.manualBill),
            ),
            ActionChip(
              label: const Text('Electricity'),
              onPressed: () =>
                  _applyPreset('Electricity', RecurringItemType.manualBill),
            ),
            ActionChip(
              label: const Text('Internet'),
              onPressed: () =>
                  _applyPreset('Internet', RecurringItemType.manualBill),
            ),
            ActionChip(
              label: const Text('Loan'),
              onPressed: () =>
                  _applyPreset('Loan', RecurringItemType.manualLoan),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  key: const Key('onboarding-bill-name'),
                  controller: _billNameController,
                  decoration: const InputDecoration(
                    labelText: 'Bill or loan name',
                    hintText: 'e.g. Rent or SPayLater',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('onboarding-bill-amount'),
                  controller: _billAmountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Amount',
                    hintText: 'e.g. 8000',
                    prefixText: '$symbol ',
                    errorText: _billError,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('Bill'),
                      selected: _billType == RecurringItemType.manualBill,
                      onSelected: (_) => setState(
                        () => _billType = RecurringItemType.manualBill,
                      ),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Loan'),
                      selected: _billType == RecurringItemType.manualLoan,
                      onSelected: (_) => setState(
                        () => _billType = RecurringItemType.manualLoan,
                      ),
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      key: const Key('onboarding-add-bill'),
                      onPressed: _addBill,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add bill'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_bills.isNotEmpty) ...<Widget>[
          const SizedBox(height: 16),
          for (var i = 0; i < _bills.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  title: Text(_bills[i].name),
                  subtitle: Text(
                    _bills[i].itemType == RecurringItemType.manualLoan
                        ? 'Manual loan'
                        : 'Manual bill',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        CurrencyFormatter.formatCentavos(
                          _bills[i].amountCentavos,
                          currencyCode: _currency,
                        ),
                        style: EarnWellTheme.tabularStyle(
                          theme.textTheme.titleSmall!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () => setState(() => _bills.removeAt(i)),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 20),
        if (preview.hadDeficit) ...<Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: EarnWellColors.rose.withAlpha(24),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: EarnWellColors.rose.withAlpha(110)),
            ),
            child: Text(
              'Bills exceed net pay by ${CurrencyFormatter.formatCentavos(preview.rawShortfallCentavos, currencyCode: _currency)}. Remainder for 50/30/20 is floored at ${CurrencyFormatter.formatCentavos(0, currencyCode: _currency)}.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: EarnWellColors.rose,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Live allocation preview',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                _PreviewRow(
                  label: 'Daily spendable (Needs)',
                  value:
                      '${CurrencyFormatter.formatCentavos(dailyLimitCentavos, currencyCode: _currency)} / day',
                  highlightColor: theme.colorScheme.primary,
                ),
                const SizedBox(height: 8),
                _PreviewRow(
                  label: 'Bills & loans set aside',
                  value: CurrencyFormatter.formatCentavos(
                    preview.billsReservedCentavos,
                    currencyCode: _currency,
                  ),
                ),
                const SizedBox(height: 8),
                _PreviewRow(
                  label: 'Wants (Fun + Bucket List)',
                  value: CurrencyFormatter.formatCentavos(
                    preview.funBudgetCentavos + preview.bucketBudgetCentavos,
                    currencyCode: _currency,
                  ),
                ),
                const SizedBox(height: 8),
                _PreviewRow(
                  label: 'Savings (20%)',
                  value: CurrencyFormatter.formatCentavos(
                    preview.savingsBudgetCentavos,
                    currencyCode: _currency,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: <Widget>[
            TextButton(
              onPressed: _isSubmitting ? null : () => setState(() => _step = 0),
              child: const Text('Back'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const Key('onboarding-submit'),
                onPressed: _isSubmitting ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isSubmitting ? 'Starting budget...' : 'Start my budget',
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  final String label;
  final String value;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          style: EarnWellTheme.tabularStyle(
            theme.textTheme.bodyMedium!.copyWith(
              fontWeight: FontWeight.w700,
              color: highlightColor ?? theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}
