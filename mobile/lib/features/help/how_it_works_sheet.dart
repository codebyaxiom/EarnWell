import 'package:flutter/material.dart';

import '../../core/theme/earnwell_theme.dart';

/// Opens a plain-English quick guide explaining how EarnWell organizes money.
Future<void> showHowItWorksSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        key: const Key('how-it-works-sheet'),
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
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
                'How EarnWell works',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Simple offline-first budgeting in 4 steps.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              const _GuideStepCard(
                step: '1',
                title: 'Set up Payday (Allocate)',
                body:
                    'Enter your salary, next payday date, and bills. EarnWell shows a 50/30/20 suggestion margin as a guide, but you decide the exact peso amounts for Needs, Fun, and Savings (or leave cash in Available to budget and assign it anytime).',
                accent: EarnWellColors.emerald,
              ),
              const SizedBox(height: 10),
              const _GuideStepCard(
                step: '2',
                title: 'Spend Safely Each Day (Today)',
                body:
                    'Safe to spend today divides your remaining Needs by the days left until next payday. Fun money stays separate so treats never shrink your daily food budget.',
                accent: EarnWellColors.indigo,
              ),
              const SizedBox(height: 10),
              const _GuideStepCard(
                step: '3',
                title: 'Fund Goals Manually (Goals)',
                body:
                    'Savings goals and Bucket list items stay manual by default. Tap + Deposit or + Add funds whenever you actually set money aside.',
                accent: EarnWellColors.amber,
              ),
              const SizedBox(height: 10),
              const _GuideStepCard(
                step: '4',
                title: 'Track Real Progress (Insights)',
                body:
                    'Insights shows actual spending vs. plan and real net savings (deposits minus withdrawals).',
                accent: EarnWellColors.emerald,
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.scaffoldBackgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Quick tips when numbers feel off',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '- Forgot to log expenses? Tap Reconcile cash on Today and enter your real wallet total (excluding bills and savings).',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '- Wrong payday date or split %? Tap Edit on the top card in Allocate to fix it anytime without losing logged expenses.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('how-it-works-close-btn'),
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Got it'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _GuideStepCard extends StatelessWidget {
  const _GuideStepCard({
    required this.step,
    required this.title,
    required this.body,
    required this.accent,
  });

  final String step;
  final String title;
  final String body;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              radius: 14,
              backgroundColor: accent.withAlpha(32),
              child: Text(
                step,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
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
    );
  }
}
