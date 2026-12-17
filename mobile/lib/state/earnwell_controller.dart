import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/time_manila.dart';
import '../data/db/earnwell_database.dart';
import '../data/repositories/budget_repository.dart';
import '../domain/engine/daily_spendable_calculator.dart';
import '../domain/engine/payday_allocator.dart';
import '../domain/engine/savings_rebalancer.dart';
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
            !item.isFlexibleLoan &&
            !paidRecurringIdsInCycle.contains(item.id) &&
            (activeCycle == null ||
                RecurringScheduleHelper.isDueInCycle(
                  item,
                  startDate: activeCycle!.startDate,
                  nextPaydayDate: activeCycle!.nextPaydayDate,
                )),
      )
      .toList(growable: false);

  List<RecurringItemModel> get manualBillsAndLoans => recurringItems
      .where(
        (item) =>
            item.itemType != RecurringItemType.salaryDeduction &&
            !item.isFlexibleLoan,
      )
      .toList(growable: false);

  List<RecurringItemModel> get payslipDeductions => recurringItems
      .where((item) => item.itemType == RecurringItemType.salaryDeduction)
      .toList(growable: false);

  List<RecurringItemModel> get flexibleLoans {
    final list =
        recurringItems.where((item) => item.isFlexibleLoan).toList();
    list.sort((a, b) {
      if (a.isActive != b.isActive) {
        return a.isActive ? -1 : 1;
      }
      final prio = a.priority.compareTo(b.priority);
      if (prio != 0) return prio;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  List<RecurringItemModel> get activeFlexibleLoans => flexibleLoans
      .where((item) => item.isActive && item.remainingBalanceCentavos > 0)
      .toList(growable: false);

  List<RecurringItemModel> get paidOffFixedLoans => recurringItems
      .where(
        (item) =>
            item.itemType == RecurringItemType.manualLoan && !item.isActive,
      )
      .toList(growable: false);

  int get freedMonthlyLoanCentavos => paidOffFixedLoans.fold<int>(
        0,
        (sum, item) => sum + item.amountCentavos,
      );

  List<SavingsSharePreview> get savingsSharePreviews =>
      SavingsRebalancer.previewShares(savingsGoals);

  int get totalSavedCentavos =>
      savingsGoals.fold<int>(0, (sum, g) => sum + g.currentCentavos);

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

  Future<bool> markBillPaidInActiveCycle(RecurringItemModel item) async {
    final cycle = activeCycle;
    if (cycle == null) {
      return false;
    }
    lastError = null;
    var paidOffNow = false;
    try {
      paidOffNow = await repository.markRecurringItemPaidInCycle(
        cycleId: cycle.id,
        item: item,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not mark "${item.name}" paid: $err';
    }
    notifyListeners();
    return paidOffNow;
  }

  Future<void> saveRecurringItem({
    String? id,
    required String name,
    required RecurringItemType itemType,
    required int amountCentavos,
    int? dueDay,
    int? totalInstallments,
    int paidInstallments = 0,
    BillingFrequency? billingFrequency,
    int? principalCentavos,
    int paidCentavos = 0,
    int priority = 1,
  }) async {
    lastError = null;
    try {
      await repository.upsertRecurringItem(
        id: id,
        name: name,
        itemType: itemType,
        amountCentavos: amountCentavos,
        dueDay: dueDay,
        totalInstallments: totalInstallments,
        paidInstallments: paidInstallments,
        billingFrequency: billingFrequency,
        principalCentavos: principalCentavos,
        paidCentavos: paidCentavos,
        priority: priority,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not save recurring item: $err';
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<FlexibleLoanPaymentResult> payFlexibleLoanChunk({
    required String loanId,
    required int amountCentavos,
    required FlexibleLoanPaymentSource source,
    String? sourceSavingsGoalId,
    String? note,
  }) async {
    final cycle = activeCycle;
    if (cycle == null) {
      throw StateError('No active payday cycle available for loan payment.');
    }
    lastError = null;
    try {
      final result = await repository.recordFlexibleLoanChunkPayment(
        cycleId: cycle.id,
        loanId: loanId,
        amountCentavos: amountCentavos,
        source: source,
        sourceSavingsGoalId: sourceSavingsGoalId,
        note: note,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      notifyListeners();
      return result;
    } catch (err) {
      lastError = 'Could not record flexible loan payment: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<List<RecurringPaymentModel>> listRecurringPayments(String itemId) {
    return repository.listRecurringPaymentsForItem(itemId);
  }

  Future<void> deleteRecurringItem(String itemId) async {
    lastError = null;
    try {
      await repository.softDeleteRecurringItem(
        itemId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not remove recurring item: $err';
    }
    notifyListeners();
  }

  Future<PaydayCycleStartResult> startNewPaydayCycle({
    required String cycleLabel,
    required PayCadence cadence,
    required String startDate,
    required String nextPaydayDate,
    required int netIncomeCentavos,
    required List<RecurringItemModel> confirmedManualBillsAndLoans,
    required List<RecurringItemModel> confirmedPayslipDeductions,
    bool markManualBillsPaidOnStart = false,
    int needsPct = 50,
    int wantsPct = 30,
    int savingsPct = 20,
    int funWantsPct = 50,
    LeftoverStrategy leftoverStrategy = LeftoverStrategy.none,
    String? leftoverFlexibleLoanId,
    int deficitCoverFromSavingsCentavos = 0,
    String? deficitCoverGoalId,
  }) async {
    isLoading = true;
    lastError = null;
    notifyListeners();
    try {
      final result = await repository.startPaydayCycle(
        cycleLabel: cycleLabel,
        cadence: cadence,
        startDate: startDate,
        nextPaydayDate: nextPaydayDate,
        netIncomeCentavos: netIncomeCentavos,
        confirmedManualBillsAndLoans: confirmedManualBillsAndLoans,
        confirmedPayslipDeductions: confirmedPayslipDeductions,
        markManualBillsPaidOnStart: markManualBillsPaidOnStart,
        needsPct: needsPct,
        wantsPct: wantsPct,
        savingsPct: savingsPct,
        funWantsPct: funWantsPct,
        leftoverStrategy: leftoverStrategy,
        leftoverFlexibleLoanId: leftoverFlexibleLoanId,
        deficitCoverFromSavingsCentavos: deficitCoverFromSavingsCentavos,
        deficitCoverGoalId: deficitCoverGoalId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      return result;
    } catch (err) {
      lastError = 'Could not start payday split: $err';
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<ExtraIncomeApplyResult> addExtraIncomeToActiveCycle({
    required String title,
    required int amountCentavos,
    required ExtraIncomeMode mode,
    int? customNeedsPct,
    int? customWantsPct,
    int? customSavingsPct,
    String? targetFlexibleLoanId,
  }) async {
    final cycle = activeCycle;
    if (cycle == null) {
      throw StateError('No active payday cycle available for extra income.');
    }
    lastError = null;
    try {
      final res = await repository.addExtraIncome(
        cycleId: cycle.id,
        title: title,
        amountCentavos: amountCentavos,
        mode: mode,
        customNeedsPct: customNeedsPct,
        customWantsPct: customWantsPct,
        customSavingsPct: customSavingsPct,
        targetFlexibleLoanId: targetFlexibleLoanId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      notifyListeners();
      return res;
    } catch (err) {
      lastError = 'Could not add extra income: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> toggleSavingsGoal(
    String goalId, {
    required bool isActive,
  }) async {
    lastError = null;
    try {
      await repository.toggleSavingsGoal(
        goalId,
        isActive: isActive,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not update savings goal toggle: $err';
    }
    notifyListeners();
  }

  Future<SavingsGoalModel> createCustomSavingsGoal({
    required String name,
    SavingsGoalType goalType = SavingsGoalType.custom,
    int? targetCentavos,
    int allocationWeight = 25,
    bool isActive = true,
  }) async {
    lastError = null;
    try {
      final created = await repository.addCustomSavingsGoal(
        name: name,
        goalType: goalType,
        targetCentavos: targetCentavos,
        allocationWeight: allocationWeight,
        isActive: isActive,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      notifyListeners();
      return created;
    } catch (err) {
      lastError = 'Could not create savings goal: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setSavingsGoalTarget(String goalId, int? targetCentavos) async {
    lastError = null;
    try {
      await repository.updateSavingsGoal(
        goalId: goalId,
        targetCentavos: targetCentavos,
        clearTarget: targetCentavos == null,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not update savings target: $err';
    }
    notifyListeners();
  }

  Future<void> recordManualSavingsMove({
    required String goalId,
    required int amountCentavos,
    required bool isDeposit,
    String? note,
  }) async {
    lastError = null;
    try {
      await repository.recordManualSavingsTransaction(
        goalId: goalId,
        amountCentavos: amountCentavos,
        isDeposit: isDeposit,
        note: note,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not record savings transaction: $err';
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<SavingsAllocationResult?> sweepUnassignedSavings() async {
    final cycle = activeCycle;
    if (cycle == null) {
      return null;
    }
    lastError = null;
    try {
      final result = await repository.sweepUnassignedSavingsToActiveGoals(
        cycleId: cycle.id,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      notifyListeners();
      return result;
    } catch (err) {
      lastError = 'Could not sweep unassigned savings: $err';
      notifyListeners();
      return null;
    }
  }

  Future<BucketListItemModel> createBucketListItem({
    required String title,
    required BucketItemType itemType,
    required int targetCentavos,
    int? priority,
    bool enableCoolingOff = true,
    String? referenceUrl,
  }) async {
    lastError = null;
    try {
      final resolvedPriority = priority ??
          (bucketListItems.isEmpty
                  ? 0
                  : bucketListItems
                      .map((i) => i.priority)
                      .reduce((a, b) => a > b ? a : b)) +
              1;
      final coolingUntil =
          enableCoolingOff ? TimeManila.addDaysToYmd(todayYmd, 7) : null;

      final created = await repository.addBucketListItem(
        title: title,
        itemType: itemType,
        targetCentavos: targetCentavos,
        priority: resolvedPriority,
        coolingOffUntil: coolingUntil,
        referenceUrl: referenceUrl,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      notifyListeners();
      return created;
    } catch (err) {
      lastError = 'Could not save bucket list item: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> markBucketListItemBought(BucketListItemModel item) async {
    final cycle = activeCycle;
    if (cycle == null) {
      throw StateError('No active payday cycle available.');
    }
    lastError = null;
    final timestamp = _nowTimestampIso();
    try {
      await repository.logExpense(
        cycleId: cycle.id,
        bucket: ExpenseBucket.bucketList,
        category: 'Bucket List',
        amountCentavos: item.targetCentavos,
        note: item.title,
        bucketListItemId: item.id,
        spentAtIso: timestamp,
        nowIso: timestamp,
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not mark item purchased: $err';
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> deleteBucketListItem(String itemId) async {
    lastError = null;
    try {
      await repository.softDeleteBucketListItem(
        itemId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not remove bucket list item: $err';
    }
    notifyListeners();
  }

  Future<void> _loadAllData() async {
    final cycle = await repository.getActiveCycle();
    activeCycle = cycle;
    recurringItems = await repository.listRecurringItems(activeOnly: false);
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
