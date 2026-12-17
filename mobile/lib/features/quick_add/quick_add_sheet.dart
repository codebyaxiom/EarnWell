import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/engine/quick_entry_parser.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';

/// Opens the offline Quick-Add expense bottom sheet with live parser preview.
Future<void> showQuickAddSheet(
  BuildContext context,
  EarnWellController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _QuickAddSheetContent(
      controller: controller,
      parentMessenger: messenger,
    ),
  );
}

class _QuickAddSheetContent extends StatefulWidget {
  const _QuickAddSheetContent({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_QuickAddSheetContent> createState() => _QuickAddSheetContentState();
}

class _QuickAddSheetContentState extends State<_QuickAddSheetContent> {
  static const List<String> _categories = <String>[
    'Food',
    'Groceries',
    'Transport',
    'Utilities',
    'Health',
    'Treats',
    'Entertainment',
    'Shopping',
    'Other',
  ];

  final TextEditingController _inputController = TextEditingController();

  QuickEntryParseResult _parsed = const QuickEntryParseResult(isValid: false);
  ExpenseBucket _selectedBucket = ExpenseBucket.needs;
  String _selectedCategory = 'Other';
  bool _bucketManuallyPicked = false;
  bool _categoryManuallyPicked = false;
  bool _learnKeyword = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _onInputChanged(String raw) {
    final next = QuickEntryParser.parse(
      raw,
      rules: widget.controller.keywordRules,
    );
    setState(() {
      _parsed = next;
      if (raw.trim().isEmpty) {
        _bucketManuallyPicked = false;
        _categoryManuallyPicked = false;
      }
      if (next.isValid) {
        if (!_bucketManuallyPicked) {
          _selectedBucket = next.bucket;
        }
        if (!_categoryManuallyPicked) {
          _selectedCategory = next.category;
        }
      }
    });
  }

  Future<void> _submit() async {
    if (!_parsed.isValid || _isSaving) {
      return;
    }

    setState(() => _isSaving = true);
    final candidateKeyword =
        _parsed.suggestedLearnKeyword ?? _parsed.matchedKeyword;
    final shouldLearn = _learnKeyword &&
        candidateKeyword != null &&
        (_parsed.suggestedLearnKeyword != null ||
            _categoryManuallyPicked ||
            _bucketManuallyPicked);

    try {
      final result = await widget.controller.logQuickExpense(
        bucket: _selectedBucket,
        category: _selectedCategory,
        amountCentavos: _parsed.amountCentavos,
        note: _parsed.note,
        learnKeyword: shouldLearn ? candidateKeyword : null,
      );

      if (mounted) {
        Navigator.of(context).pop();
      }

      final amountText = CurrencyFormatter.formatCentavos(
        _parsed.amountCentavos,
        currencyCode: widget.controller.currencyCode,
        hideAmounts: widget.controller.hideAmounts,
      );
      final bucketLabel =
          _selectedBucket == ExpenseBucket.funMoney ? 'Fun money' : 'Needs';
      final overspentNote =
          _selectedBucket == ExpenseBucket.needs && result.isOverspentToday
              ? ' Daily limit exceeded; tomorrow will recalibrate.'
              : '';

      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            'Saved ${_parsed.note} ($amountText) to $bucketLabel.$overspentNote',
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
    final candidateKeyword =
        _parsed.suggestedLearnKeyword ?? _parsed.matchedKeyword;
    final showLearnOption = _parsed.isValid &&
        candidateKeyword != null &&
        (_parsed.suggestedLearnKeyword != null ||
            _categoryManuallyPicked ||
            _bucketManuallyPicked);

    final formattedAmount = _parsed.isValid
        ? CurrencyFormatter.formatCentavos(
            _parsed.amountCentavos,
            currencyCode: currency,
          )
        : null;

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
            Row(
              children: <Widget>[
                Icon(
                  Icons.bolt_rounded,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  'Quick Add expense',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('quick-add-input'),
              controller: _inputController,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onChanged: _onInputChanged,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Expense shortcut',
                helperText:
                    'Type e.g. jollibee 180, grab 250.50, or 1.2k groceries',
              ),
            ),
            const SizedBox(height: 16),
            if (_parsed.isValid)
              Container(
                key: const Key('quick-add-confirm-strip'),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            _parsed.note,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          formattedAmount!,
                          style: EarnWellTheme.tabularStyle(
                            theme.textTheme.titleLarge!.copyWith(
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Bucket',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: <Widget>[
                        ChoiceChip(
                          key: const Key('quick-add-bucket-needs'),
                          label: const Text('Needs'),
                          selected: _selectedBucket == ExpenseBucket.needs,
                          onSelected: (_) => setState(() {
                            _selectedBucket = ExpenseBucket.needs;
                            _bucketManuallyPicked = true;
                          }),
                        ),
                        ChoiceChip(
                          key: const Key('quick-add-bucket-fun'),
                          label: const Text('Fun money'),
                          selected: _selectedBucket == ExpenseBucket.funMoney,
                          onSelected: (_) => setState(() {
                            _selectedBucket = ExpenseBucket.funMoney;
                            _bucketManuallyPicked = true;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Category',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.map((cat) {
                        return ChoiceChip(
                          label: Text(cat),
                          selected: _selectedCategory == cat,
                          onSelected: (_) => setState(() {
                            _selectedCategory = cat;
                            _categoryManuallyPicked = true;
                          }),
                        );
                      }).toList(),
                    ),
                    if (showLearnOption) ...<Widget>[
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () =>
                            setState(() => _learnKeyword = !_learnKeyword),
                        child: Row(
                          children: <Widget>[
                            Checkbox(
                              key: const Key('quick-add-learn-toggle'),
                              value: _learnKeyword,
                              onChanged: (val) => setState(
                                () => _learnKeyword = val ?? true,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                "Remember '$candidateKeyword' as $_selectedCategory",
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              )
            else if (_inputController.text.trim().isNotEmpty &&
                _parsed.errorMessage != null)
              Text(
                _parsed.errorMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: EarnWellColors.amber,
                ),
              ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('quick-add-save'),
                onPressed: (_parsed.isValid && !_isSaving) ? _submit : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isSaving
                        ? 'Saving...'
                        : (formattedAmount != null
                            ? 'Save $formattedAmount expense'
                            : 'Save expense'),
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
