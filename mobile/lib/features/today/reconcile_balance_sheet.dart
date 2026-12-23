import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../domain/engine/balance_reconciler.dart';
import '../../state/earnwell_controller.dart';

/// Opens the modal bottom sheet to reconcile total wallet cash (Needs + Fun),
/// Needs, or Fun money against real cash on hand, with live preview & Undo.
Future<void> showReconcileBalanceSheet(
  BuildContext context,
  EarnWellController controller, {
  ReconcileBucket initialBucket = ReconcileBucket.totalWallet,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ReconcileBalanceSheet(
      controller: controller,
      parentMessenger: messenger,
      initialBucket: initialBucket,
    ),
  );
}

class _ReconcileBalanceSheet extends StatefulWidget {
  const _ReconcileBalanceSheet({
    required this.controller,
    required this.parentMessenger,
    required this.initialBucket,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;
  final ReconcileBucket initialBucket;

  @override
  State<_ReconcileBalanceSheet> createState() => _ReconcileBalanceSheetState();
}

class _ReconcileBalanceSheetState extends State<_ReconcileBalanceSheet> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  late ReconcileBucket _bucket;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bucket = widget.initialBucket;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int? _parsedAmountCentavos() {
    return CurrencyFormatter.parseCentavos(_amountController.text);
  }

  int _currentRemainingCentavos() {
    final snapshot = widget.controller.dailySnapshot;
    if (snapshot == null) {
      return 0;
    }
    final rawNeedsLeft = snapshot.needsBudgetCentavos -
        snapshot.needsSpentBeforeTodayCentavos -
        snapshot.needsSpentTodayCentavos;
    if (_bucket == ReconcileBucket.totalWallet) {
      return rawNeedsLeft + snapshot.funRemainingCentavos;
    }
    if (_bucket == ReconcileBucket.needs) {
      return rawNeedsLeft;
    }
    return snapshot.funRemainingCentavos;
  }

  Future<void> _submit(BalanceReconciliationPreview preview) async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await widget.controller.reconcileActiveCycleBalance(
        bucket: _bucket,
        actualCashOnHandCentavos: preview.actualCashOnHandCentavos,
        note: _noteController.text,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      if (result != null && result.didChange) {
        final currency = widget.controller.currencyCode;
        final deltaText = CurrencyFormatter.formatCentavos(
          result.preview.deltaCentavos,
          currencyCode: currency,
        );
        final String msg;
        if (_bucket == ReconcileBucket.totalWallet) {
          msg = result.preview.direction == ReconciliationDirection.missedExpenses
              ? 'Reconciled total cash: logged $deltaText adjustment.'
              : 'Reconciled total cash: added $deltaText to Needs & Fun.';
        } else {
          final bucketLabel =
              _bucket == ReconcileBucket.needs ? 'Needs' : 'Fun money';
          msg =
              result.preview.direction == ReconciliationDirection.missedExpenses
                  ? 'Logged $deltaText balance adjustment for $bucketLabel.'
                  : 'Added $deltaText to $bucketLabel budget.';
        }

        widget.parentMessenger.clearSnackBars();
        widget.parentMessenger.showSnackBar(
          SnackBar(
            content: Text(msg),
            duration: const Duration(seconds: 5),
            persist: false,
            showCloseIcon: true,
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                widget.controller.undoBalanceReconciliation(result);
              },
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = widget.controller.currencyCode;
    final currentRemaining = _currentRemainingCentavos();
    final parsed = _parsedAmountCentavos();
    final preview = parsed != null
        ? widget.controller.previewBalanceReconciliation(
            bucket: _bucket,
            actualCashOnHandCentavos: parsed,
          )
        : null;
    final canSubmit = !_submitting &&
        preview != null &&
        preview.direction != ReconciliationDirection.alreadyBalanced;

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
              'Reconcile cash on hand',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Match EarnWell to the real cash you have left so your daily limit stays accurate.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('reconcile-bucket-total'),
                  label: const Text('Total cash'),
                  selected: _bucket == ReconcileBucket.totalWallet,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() {
                            _bucket = ReconcileBucket.totalWallet;
                            _error = null;
                          }),
                ),
                ChoiceChip(
                  key: const Key('reconcile-bucket-needs'),
                  label: const Text('Needs'),
                  selected: _bucket == ReconcileBucket.needs,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() {
                            _bucket = ReconcileBucket.needs;
                            _error = null;
                          }),
                ),
                ChoiceChip(
                  key: const Key('reconcile-bucket-fun'),
                  label: const Text('Fun money'),
                  selected: _bucket == ReconcileBucket.funMoney,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() {
                            _bucket = ReconcileBucket.funMoney;
                            _error = null;
                          }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.colorScheme.outline),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    switch (_bucket) {
                      ReconcileBucket.totalWallet =>
                        'EarnWell shows (Needs + Fun)',
                      ReconcileBucket.needs => 'EarnWell shows (Needs left)',
                      ReconcileBucket.funMoney =>
                        'EarnWell shows (Fun money left)',
                    },
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    CurrencyFormatter.formatCentavos(
                      currentRemaining,
                      currencyCode: currency,
                    ),
                    style: EarnWellTheme.tabularStyle(
                      theme.textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_bucket == ReconcileBucket.totalWallet) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                'Enter the total spending cash in your wallet or bank right now (excluding bills & savings).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('reconcile-amount-input'),
              controller: _amountController,
              enabled: !_submitting,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Actual cash on hand now',
                hintText: '0.00',
                prefixText: '${CurrencyFormatter.symbolFor(currency)} ',
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('reconcile-note-input'),
              controller: _noteController,
              enabled: !_submitting,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Missed 3 days of commute & food',
              ),
            ),
            if (preview != null) ...<Widget>[
              const SizedBox(height: 14),
              _ReconcilePreviewCard(
                preview: preview,
                currencyCode: currency,
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('reconcile-submit-btn'),
                onPressed: canSubmit ? () => _submit(preview) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _submitting ? 'Applying...' : 'Apply reconciliation',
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

class _ReconcilePreviewCard extends StatelessWidget {
  const _ReconcilePreviewCard({
    required this.preview,
    required this.currencyCode,
  });

  final BalanceReconciliationPreview preview;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bucketLabel =
        preview.bucket == ReconcileBucket.needs ? 'Needs' : 'Fun money';
    final deltaFormatted = CurrencyFormatter.formatCentavos(
      preview.deltaCentavos,
      currencyCode: currencyCode,
    );
    final isMissed =
        preview.direction == ReconciliationDirection.missedExpenses;
    final isBalanced =
        preview.direction == ReconciliationDirection.alreadyBalanced;
    final accent = isMissed ? EarnWellColors.amber : EarnWellColors.emerald;

    final String headline;
    if (isBalanced) {
      headline = 'Already matches your cash on hand.';
    } else if (preview.bucket == ReconcileBucket.totalWallet) {
      headline = isMissed
          ? 'Log $deltaFormatted unlogged spending across Needs & Fun'
          : 'Add $deltaFormatted across Needs & Fun budgets';
    } else if (isMissed) {
      headline =
          'Log $deltaFormatted unlogged spending (backdated to yesterday)';
    } else {
      headline = 'Add $deltaFormatted to $bucketLabel budget';
    }

    return Container(
      key: const Key('reconcile-preview-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withAlpha(22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withAlpha(110)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            headline,
            style: theme.textTheme.bodySmall?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (!isBalanced && preview.bucket == ReconcileBucket.totalWallet) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'New Needs left: ${CurrencyFormatter.formatCentavos(preview.newNeedsRemainingCentavos, currencyCode: currencyCode)}',
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.bodySmall!.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              'New Fun money: ${CurrencyFormatter.formatCentavos(preview.newFunRemainingCentavos, currencyCode: currencyCode)}',
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.bodySmall!.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (!isBalanced &&
              (preview.bucket == ReconcileBucket.needs ||
                  preview.bucket == ReconcileBucket.totalWallet)) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'New Daily limit: ${CurrencyFormatter.formatCentavos(preview.previousDailyLimitCentavos, currencyCode: currencyCode)} -> ${CurrencyFormatter.formatCentavos(preview.newDailyLimitCentavos, currencyCode: currencyCode)}',
              style: EarnWellTheme.tabularStyle(
                theme.textTheme.bodySmall!.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (!isBalanced) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Bills, Savings, and Bucket List are untouched.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
