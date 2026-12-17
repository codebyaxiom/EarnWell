import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/time_manila.dart';
import '../data/db/earnwell_database.dart';
import '../data/repositories/budget_repository.dart';
import '../domain/engine/daily_spendable_calculator.dart';
import '../domain/models/budget_models.dart';

class OnboardingBillDraft {
  const OnboardingBillDraft({
    required this.name,
    required this.amountCentavos,
    this.itemType = RecurringItemType.manualBill,
    this.dueDay,
  });

  final String name;
  final int amountCentavos;
  final RecurringItemType itemType;
  final int? dueDay;
}

/// Central application state controller bridging SQLite offline persistence
/// and reactive Flutter views.
class EarnWellController extends ChangeNotifier {
  EarnWellController({
    required this.database,
    required this.repository,
    SharedPreferences? prefs,
    String Function()? todayYmdProvider,
  })  : _prefs = prefs,
        _hasCustomTodayProvider = todayYmdProvider != null,
        _todayYmdProvider = todayYmdProvider ?? TimeManila.todayManilaYmd;

  static const String _prefCurrencyKey = 'earnwell_currency';
  static const String _prefThemeModeKey = 'earnwell_theme_mode';
  static const String _prefHideAmountsKey = 'earnwell_hide_amounts';

  final EarnWellDatabase database;
  final BudgetRepository repository;
  SharedPreferences? _prefs;
  final bool _hasCustomTodayProvider;
  final String Function() _todayYmdProvider;

  bool isLoading = false;
  bool isInitialized = false;
  String? lastError;

  String currencyCode = 'PHP';
  ThemeMode themeMode = ThemeMode.dark;
  bool hideAmounts = false;

  PaydayCycleModel? activeCycle;
  DailySpendableSnapshot? dailySnapshot;
  List<ExpenseModel> cycleExpenses = <ExpenseModel>[];
  List<RecurringItemModel> recurringItems = <RecurringItemModel>[];
  Set<String> paidRecurringIdsInCycle = <String>{};
  List<SavingsGoalModel> savingsGoals = <SavingsGoalModel>[];
  List<BucketListItemModel> bucketListItems = <BucketListItemModel>[];
  List<KeywordRuleModel> keywordRules = <KeywordRuleModel>[];

  String get todayYmd => _todayYmdProvider();
  bool get needsOnboarding => isInitialized && activeCycle == null;

  List<ExpenseModel> get todayExpenses => cycleExpenses
      .where((e) => e.spentAt.startsWith(todayYmd))
      .toList(growable: false);

  List<RecurringItemModel> get unpaidManualBillsInCycle => recurringItems
      .where(
        (item) =>
            item.isActive &&
            item.itemType != RecurringItemType.salaryDeduction &&
            !paidRecurringIdsInCycle.contains(item.id),
      )
      .toList(growable: false);

  /// Initializes preferences, opens SQLite, and loads active budget state.
  Future<void> initialize() async {
    isLoading = true;
    lastError = null;
    notifyListeners();

    try {
      _prefs ??= await SharedPreferences.getInstance();
      currencyCode = _prefs!.getString(_prefCurrencyKey) ?? 'PHP';
      final savedTheme = _prefs!.getString(_prefThemeModeKey);
      themeMode = savedTheme == 'light' ? ThemeMode.light : ThemeMode.dark;
      hideAmounts = _prefs!.getBool(_prefHideAmountsKey) ?? false;

      await database.open();
      await _loadAllData();
      isInitialized = true;
    } catch (err) {
      lastError = 'Unable to initialize offline budget storage: $err';
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Reloads active cycle, daily spendable, bills, goals, and rules from SQLite.
  Future<void> refreshAll() async {
    lastError = null;
    try {
      await _loadAllData();
    } catch (err) {
      lastError = 'Failed to refresh budget data: $err';
    }
    notifyListeners();
  }

  Future<void> setCurrencyCode(String code) async {
    final normalized = code.trim().toUpperCase();
    currencyCode = normalized;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(_prefCurrencyKey, normalized);
    } catch (err) {
      lastError = 'Could not save currency preference: $err';
      notifyListeners();
    }
  }

  Future<void> toggleThemeMode() async {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(
        _prefThemeModeKey,
        themeMode == ThemeMode.light ? 'light' : 'dark',
      );
    } catch (err) {
      lastError = 'Could not save theme preference: $err';
      notifyListeners();
    }
  }

  Future<void> toggleHideAmounts() async {
    hideAmounts = !hideAmounts;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_prefHideAmountsKey, hideAmounts);
    } catch (err) {
      lastError = 'Could not save privacy mask preference: $err';
      notifyListeners();
    }
  }

  /// Completes 60-second onboarding, saving optional bills and creating Cycle 1.
  Future<PaydayCycleStartResult> completeFastOnboarding({
    required String currencyCode,
    required PayCadence cadence,
    required String cycleLabel,
    required String startDate,
    required String nextPaydayDate,
    required int netIncomeCentavos,
    required List<OnboardingBillDraft> bills,
    int needsPct = 50,
    int wantsPct = 30,
    int savingsPct = 20,
  }) async {
    isLoading = true;
    lastError = null;
    notifyListeners();

    try {
      await setCurrencyCode(currencyCode);

      final createdBills = <RecurringItemModel>[];
      for (final draft in bills) {
        final saved = await repository.upsertRecurringItem(
          name: draft.name,
          itemType: draft.itemType,
          amountCentavos: draft.amountCentavos,
          dueDay: draft.dueDay,
          nowIso: _nowTimestampIso(),
        );
        createdBills.add(saved);
      }

      final result = await repository.startPaydayCycle(
        cycleLabel: cycleLabel,
        cadence: cadence,
        startDate: startDate,
        nextPaydayDate: nextPaydayDate,
        netIncomeCentavos: netIncomeCentavos,
        confirmedManualBillsAndLoans: createdBills,
        confirmedPayslipDeductions: const <RecurringItemModel>[],
        markManualBillsPaidOnStart: false,
        needsPct: needsPct,
        wantsPct: wantsPct,
        savingsPct: savingsPct,
        nowIso: _nowTimestampIso(),
      );

      await _loadAllData();
      return result;
    } catch (err) {
      lastError = 'Could not start your first budget cycle: $err';
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Logs an expense from Quick-Add and returns whether Needs is now overspent.
  Future<({ExpenseModel expense, bool isOverspentToday})> logQuickExpense({
    required ExpenseBucket bucket,
    required String category,
    required int amountCentavos,
    required String note,
    String? learnKeyword,
  }) async {
    final cycle = activeCycle;
    if (cycle == null) {
      throw StateError('No active payday cycle available for logging expenses.');
    }

    lastError = null;
    final timestamp = _nowTimestampIso();
    try {
      final expense = await repository.logExpense(
        cycleId: cycle.id,
        bucket: bucket,
        category: category,
        amountCentavos: amountCentavos,
        note: note,
        spentAtIso: timestamp,
        learnKeyword: learnKeyword,
        nowIso: timestamp,
      );

      await _loadAllData();
      notifyListeners();
      return (
        expense: expense,
        isOverspentToday: dailySnapshot?.isOverspentToday ?? false,
      );
    } catch (err) {
      lastError = 'Could not save expense: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> softDeleteExpense(String expenseId) async {
    lastError = null;
    try {
      await repository.softDeleteExpense(
        expenseId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not remove expense: $err';
    }
    notifyListeners();
  }

  Future<void> restoreExpense(String expenseId) async {
    lastError = null;
    try {
      await repository.restoreExpense(
        expenseId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not restore expense: $err';
    }
    notifyListeners();
  }

  Future<void> markBillPaidInActiveCycle(RecurringItemModel item) async {
    final cycle = activeCycle;
    if (cycle == null) {
      return;
    }
    lastError = null;
    try {
      await repository.markRecurringItemPaidInCycle(
        cycleId: cycle.id,
        item: item,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not mark "${item.name}" paid: $err';
    }
    notifyListeners();
  }

  Future<void> _loadAllData() async {
    final cycle = await repository.getActiveCycle();
    activeCycle = cycle;
    recurringItems = await repository.listRecurringItems();
    savingsGoals = await repository.listSavingsGoals();
    bucketListItems = await repository.listBucketListItems();
    keywordRules = await repository.listKeywordRules();

    if (cycle != null) {
      dailySnapshot =
          await repository.getDailySpendableSnapshot(todayYmd: todayYmd);
      cycleExpenses = await repository.listExpensesForCycle(cycle.id);
      paidRecurringIdsInCycle =
          await repository.listPaidRecurringItemIdsForCycle(cycle.id);
    } else {
      dailySnapshot = null;
      cycleExpenses = <ExpenseModel>[];
      paidRecurringIdsInCycle = <String>{};
    }
  }

  String _nowTimestampIso() {
    if (_hasCustomTodayProvider) {
      return '${todayYmd}T12:00:00.000+08:00';
    }
    return TimeManila.nowManilaIso();
  }
}
