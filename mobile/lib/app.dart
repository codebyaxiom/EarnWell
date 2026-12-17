import 'dart:async';

import 'package:flutter/material.dart';

import 'core/theme/earnwell_theme.dart';
import 'core/utils/currency_formatter.dart';
import 'data/db/earnwell_database.dart';
import 'data/repositories/budget_repository.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/quick_add/quick_add_sheet.dart';
import 'features/today/today_screen.dart';
import 'state/earnwell_controller.dart';

/// Root EarnWell application shell with 4 bottom pillars and center Quick-Add.
class EarnWellApp extends StatefulWidget {
  const EarnWellApp({
    super.key,
    this.controller,
  });

  final EarnWellController? controller;

  @override
  State<EarnWellApp> createState() => _EarnWellAppState();
}

class _EarnWellAppState extends State<EarnWellApp> {
  late final EarnWellController _controller;
  late final bool _ownsController;
  EarnWellDatabase? _ownedDatabase;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final db = EarnWellDatabase();
      _ownedDatabase = db;
      _controller = EarnWellController(
        database: db,
        repository: BudgetRepository(db),
      );
      _ownsController = true;
    }

    if (!_controller.isInitialized) {
      unawaited(_controller.initialize());
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
      unawaited(_ownedDatabase?.close());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'EarnWell',
          debugShowCheckedModeBanner: false,
          themeMode: _controller.themeMode,
          theme: EarnWellTheme.light(),
          darkTheme: EarnWellTheme.dark(),
          home: _buildRootContent(),
        );
      },
    );
  }

  Widget _buildRootContent() {
    if (!_controller.isInitialized) {
      return Scaffold(
        body: Center(
          child: _controller.lastError != null
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.error_outline_rounded,
                        color: EarnWellColors.rose,
                        size: 36,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _controller.lastError!,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _controller.initialize,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : const CircularProgressIndicator(),
        ),
      );
    }

    if (_controller.needsOnboarding) {
      return OnboardingScreen(controller: _controller);
    }

    return Builder(
      builder: (homeContext) {
        final theme = Theme.of(homeContext);
        final currency = _controller.currencyCode;
        final hide = _controller.hideAmounts;
        final cycle = _controller.activeCycle;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'EarnWell',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            actions: <Widget>[
              IconButton(
                key: const Key('toggle-hide-amounts'),
                tooltip: hide ? 'Show amounts' : 'Hide amounts',
                onPressed: _controller.toggleHideAmounts,
                icon: Icon(
                  hide
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              IconButton(
                key: const Key('toggle-theme-mode'),
                tooltip: _controller.themeMode == ThemeMode.dark
                    ? 'Switch to light mode'
                    : 'Switch to dark mode',
                onPressed: _controller.toggleThemeMode,
                icon: Icon(
                  _controller.themeMode == ThemeMode.dark
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
              ),
            ],
          ),
          body: IndexedStack(
            index: _currentIndex,
            children: <Widget>[
              TodayScreen(
                key: const Key('view-today'),
                controller: _controller,
                onOpenQuickAdd: () =>
                    showQuickAddSheet(homeContext, _controller),
              ),
              _PillarPlaceholderView(
                key: const Key('view-allocate'),
                icon: Icons.account_balance_wallet_outlined,
                title: 'Allocate',
                subtitle:
                    'Payday split wizard, manual bills/loans & payslip deductions',
                previewLabel: 'Active cycle net pay',
                previewValue: CurrencyFormatter.formatCentavos(
                  cycle?.netIncomeCentavos ?? 0,
                  currencyCode: currency,
                  hideAmounts: hide,
                ),
              ),
              _PillarPlaceholderView(
                key: const Key('view-goals'),
                icon: Icons.flag_outlined,
                title: 'Goals',
                subtitle:
                    'Savings ON/OFF auto-rebalance & Bucket List priorities',
                previewLabel: 'Total saved across goals',
                previewValue: CurrencyFormatter.formatCentavos(
                  _controller.savingsGoals.fold<int>(
                    0,
                    (sum, g) => sum + g.currentCentavos,
                  ),
                  currencyCode: currency,
                  hideAmounts: hide,
                ),
              ),
              _PillarPlaceholderView(
                key: const Key('view-insights'),
                icon: Icons.insights_rounded,
                title: 'Insights',
                subtitle: 'Cycle comparisons, category trends & settings',
                previewLabel: 'Cycle savings allocation',
                previewValue: CurrencyFormatter.formatCentavos(
                  cycle?.savingsBudgetCentavos ?? 0,
                  currencyCode: currency,
                  hideAmounts: hide,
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
                              onTap: () =>
                                  showQuickAddSheet(homeContext, _controller),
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
