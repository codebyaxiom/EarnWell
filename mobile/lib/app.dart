import 'dart:async';

import 'package:flutter/material.dart';

import 'core/services/app_lock_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/secure_storage_service.dart';
import 'core/theme/earnwell_theme.dart';
import 'data/db/earnwell_database.dart';
import 'data/repositories/budget_repository.dart';
import 'features/allocate/allocate_screen.dart';
import 'features/goals/goals_screen.dart';
import 'features/help/how_it_works_sheet.dart';
import 'features/insights/insights_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/quick_add/quick_add_sheet.dart';
import 'features/settings/settings_screen.dart';
import 'features/today/today_screen.dart';
import 'state/earnwell_controller.dart';

/// Root EarnWell application shell with 4 bottom pillars and center Quick-Add.
class EarnWellApp extends StatefulWidget {
  const EarnWellApp({
    super.key,
    this.controller,
    this.clockProvider,
  });

  final EarnWellController? controller;
  final DateTime Function()? clockProvider;

  @override
  State<EarnWellApp> createState() => _EarnWellAppState();
}

class _EarnWellAppState extends State<EarnWellApp>
    with WidgetsBindingObserver {
  late final EarnWellController _controller;
  late final bool _ownsController;
  EarnWellDatabase? _ownedDatabase;
  int _currentIndex = 0;
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _checkedInitialLock = false;
  DateTime? _backgroundedAt;

  DateTime _now() => widget.clockProvider?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      final db = EarnWellDatabase();
      _ownedDatabase = db;
      _controller = EarnWellController(
        database: db,
        repository: BudgetRepository(db),
        notificationGateway: LocalNotificationGateway(),
        appLockGateway: LocalAuthAppLockGateway(),
        secureStorage: FlutterSecureStorageGateway(),
      );
      _ownsController = true;
    }

    _controller.addListener(_onControllerUpdated);
    if (_controller.isInitialized) {
      _applyInitialLockIfNeeded();
    } else {
      unawaited(_controller.initialize());
    }
  }

  void _onControllerUpdated() {
    if (_controller.isInitialized && !_checkedInitialLock) {
      _applyInitialLockIfNeeded();
    }
    if (!_controller.appLockEnabled &&
        (_isLocked || _backgroundedAt != null)) {
      _backgroundedAt = null;
      if (_isLocked && mounted) {
        setState(() => _isLocked = false);
      }
    }
  }

  void _applyInitialLockIfNeeded() {
    _checkedInitialLock = true;
    if (_controller.appLockEnabled) {
      _isLocked = true;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.appLockEnabled || _isAuthenticating || !mounted) {
      return;
    }
    if (state == AppLifecycleState.paused) {
      if (_isLocked) return;
      if (_controller.appLockTimeoutMinutes <= 0) {
        _backgroundedAt = null;
        setState(() => _isLocked = true);
      } else {
        _backgroundedAt ??= _now();
      }
    } else if (state == AppLifecycleState.resumed) {
      final leftAt = _backgroundedAt;
      _backgroundedAt = null;
      if (leftAt == null || _isLocked) return;
      final elapsed = _now().difference(leftAt);
      if (elapsed >= Duration(minutes: _controller.appLockTimeoutMinutes)) {
        setState(() => _isLocked = true);
      }
    }
  }

  Future<void> _unlockApp() async {
    if (_isAuthenticating) return;
    setState(() => _isAuthenticating = true);
    try {
      final ok = await _controller.authenticateAppUnlock();
      if (ok && mounted) {
        _backgroundedAt = null;
        setState(() => _isLocked = false);
      }
    } finally {
      if (mounted) {
        setState(() => _isAuthenticating = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerUpdated);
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
          builder: (context, child) {
            return Stack(
              children: <Widget>[
                if (child != null) child,
                if (_controller.isInitialized &&
                    _controller.appLockEnabled &&
                    _isLocked)
                  Positioned.fill(child: _buildLockScreen()),
              ],
            );
          },
          home: _buildRootContent(),
        );
      },
    );
  }

  Widget _buildLockScreen() {
    return Scaffold(
      key: const Key('app-lock-screen'),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 48,
                  color: EarnWellColors.emerald,
                ),
                const SizedBox(height: 16),
                const Text(
                  'EarnWell is locked',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Authenticate to view your offline budget.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('app-lock-unlock-btn'),
                  onPressed: _isAuthenticating ? null : _unlockApp,
                  icon: const Icon(Icons.fingerprint_rounded),
                  label: const Text('Unlock'),
                ),
              ],
            ),
          ),
        ),
      ),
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
        final hide = _controller.hideAmounts;

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'EarnWell',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            actions: <Widget>[
              IconButton(
                key: const Key('open-help-btn'),
                tooltip: 'How EarnWell works',
                onPressed: () => showHowItWorksSheet(homeContext),
                icon: const Icon(Icons.help_outline_rounded),
              ),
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
              IconButton(
                key: const Key('open-settings-btn'),
                tooltip: 'Settings',
                onPressed: () {
                  Navigator.of(homeContext).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsScreen(controller: _controller),
                    ),
                  );
                },
                icon: const Icon(Icons.settings_outlined),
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
              AllocateScreen(
                key: const Key('view-allocate'),
                controller: _controller,
              ),
              GoalsScreen(
                key: const Key('view-goals'),
                controller: _controller,
              ),
              InsightsScreen(
                key: const Key('view-insights'),
                controller: _controller,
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
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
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
      ),
    );
  }
}
