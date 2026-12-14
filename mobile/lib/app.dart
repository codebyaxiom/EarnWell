import 'package:flutter/material.dart';

import 'core/theme/earnwell_theme.dart';
import 'core/utils/currency_formatter.dart';
import 'core/utils/time_manila.dart';

/// Root EarnWell application shell with 4 bottom pillars and center Quick-Add.
class EarnWellApp extends StatefulWidget {
  const EarnWellApp({super.key});

  @override
  State<EarnWellApp> createState() => _EarnWellAppState();
}

class _EarnWellAppState extends State<EarnWellApp> {
  int _currentIndex = 0;
  ThemeMode _themeMode = ThemeMode.dark;
  bool _hideAmounts = false;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  void _toggleHideAmounts() {
    setState(() {
      _hideAmounts = !_hideAmounts;
    });
  }

  Future<void> _openQuickAddSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            24 + MediaQuery.viewInsetsOf(sheetContext).bottom,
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
                    'Quick Add Expense',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Offline quick entry parser and confirm strip will wire here in Phase 3.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EarnWell',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: EarnWellTheme.light(),
      darkTheme: EarnWellTheme.dark(),
      home: Builder(
        builder: (homeContext) {
          final theme = Theme.of(homeContext);
          return Scaffold(
            appBar: AppBar(
              title: const Text(
                'EarnWell',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              actions: <Widget>[
                IconButton(
                  key: const Key('toggle-hide-amounts'),
                  tooltip: _hideAmounts ? 'Show amounts' : 'Hide amounts',
                  onPressed: _toggleHideAmounts,
                  icon: Icon(
                    _hideAmounts
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
                IconButton(
                  key: const Key('toggle-theme-mode'),
                  tooltip: _themeMode == ThemeMode.dark
                      ? 'Switch to light mode'
                      : 'Switch to dark mode',
                  onPressed: _toggleTheme,
                  icon: Icon(
                    _themeMode == ThemeMode.dark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                  ),
                ),
              ],
            ),
            body: IndexedStack(
              index: _currentIndex,
              children: <Widget>[
                _PillarPlaceholderView(
                  key: const Key('view-today'),
                  icon: Icons.today_rounded,
                  title: 'Today',
                  subtitle: 'Daily Spendable & today expenses (${TimeManila.todayManilaYmd()})',
                  previewLabel: 'Sample Daily Spendable',
                  previewValue: CurrencyFormatter.formatCentavos(
                    40000,
                    hideAmounts: _hideAmounts,
                  ),
                ),
                _PillarPlaceholderView(
                  key: const Key('view-allocate'),
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Allocate',
                  subtitle: 'Payday split wizard, manual bills/loans & payslip deductions',
                  previewLabel: 'Sample Net Cycle',
                  previewValue: CurrencyFormatter.formatCentavos(
                    2000000,
                    hideAmounts: _hideAmounts,
                  ),
                ),
                _PillarPlaceholderView(
                  key: const Key('view-goals'),
                  icon: Icons.flag_outlined,
                  title: 'Goals',
                  subtitle: 'Savings ON/OFF auto-rebalance & Bucket List priorities',
                  previewLabel: 'Sample Savings Target',
                  previewValue: CurrencyFormatter.formatCentavos(
                    6000000,
                    hideAmounts: _hideAmounts,
                  ),
                ),
                _PillarPlaceholderView(
                  key: const Key('view-insights'),
                  icon: Icons.insights_rounded,
                  title: 'Insights',
                  subtitle: 'Cycle comparisons, category trends & settings',
                  previewLabel: 'Sample Saved This Cycle',
                  previewValue: CurrencyFormatter.formatCentavos(
                    240000,
                    hideAmounts: _hideAmounts,
                  ),
                ),
              ],
            ),
            bottomNavigationBar: Container(
              decoration: BoxDecoration(
                color: theme.navigationBarTheme.backgroundColor,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outline, width: 1),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 68,
                  child: Row(
                    children: <Widget>[
                      _BottomNavItem(
                        key: const Key('nav-today'),
                        icon: Icons.today_outlined,
                        activeIcon: Icons.today_rounded,
                        label: 'Today',
                        selected: _currentIndex == 0,
                        onTap: () => setState(() => _currentIndex = 0),
                      ),
                      _BottomNavItem(
                        key: const Key('nav-allocate'),
                        icon: Icons.pie_chart_outline_rounded,
                        activeIcon: Icons.pie_chart_rounded,
                        label: 'Allocate',
                        selected: _currentIndex == 1,
                        onTap: () => setState(() => _currentIndex = 1),
                      ),
                      Expanded(
                        child: Center(
                          child: Semantics(
                            button: true,
                            label: 'Quick Add',
                            child: Material(
                              color: theme.colorScheme.primary,
                              shape: const CircleBorder(),
                              child: InkWell(
                                key: const Key('nav-quick-add'),
                                customBorder: const CircleBorder(),
                                onTap: () => _openQuickAddSheet(homeContext),
                                child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: theme.colorScheme.onPrimary,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      _BottomNavItem(
                        key: const Key('nav-goals'),
                        icon: Icons.flag_outlined,
                        activeIcon: Icons.flag_rounded,
                        label: 'Goals',
                        selected: _currentIndex == 2,
                        onTap: () => setState(() => _currentIndex = 2),
                      ),
                      _BottomNavItem(
                        key: const Key('nav-insights'),
                        icon: Icons.insights_outlined,
                        activeIcon: Icons.insights_rounded,
                        label: 'Insights',
                        selected: _currentIndex == 3,
                        onTap: () => setState(() => _currentIndex = 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    super.key,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(selected ? activeIcon : icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillarPlaceholderView extends StatelessWidget {
  const _PillarPlaceholderView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.previewLabel,
    required this.previewValue,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String previewLabel;
  final String previewValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: theme.colorScheme.primary, size: 26),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      previewLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      previewValue,
                      style: EarnWellTheme.tabularStyle(
                        theme.textTheme.titleMedium!.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
