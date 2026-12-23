import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/services/app_lock_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/secure_storage_service.dart';
import '../core/utils/time_manila.dart';
import '../data/backup/local_backup_service.dart';
import '../data/db/earnwell_database.dart';
import '../data/db/earnwell_schema.dart';
import '../data/remote/earnwell_api_client.dart';
import '../data/repositories/budget_repository.dart';
import '../data/sync/sync_engine.dart';
import '../domain/engine/balance_reconciler.dart';
import '../domain/engine/bucket_list_allocator.dart';
import '../domain/engine/budget_guidance.dart';
import '../domain/engine/daily_spendable_calculator.dart';
import '../domain/engine/insights_calculator.dart';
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
    NotificationGateway? notificationGateway,
    AppLockGateway? appLockGateway,
    LocalBackupService? backupService,
    SecureStorageGateway? secureStorage,
    http.Client? httpClient,
    EarnWellApiClient? apiClient,
    Future<void> Function(Duration)? syncDelayFn,
  })  : _prefs = prefs,
        _hasCustomTodayProvider = todayYmdProvider != null,
        _todayYmdProvider = todayYmdProvider ?? TimeManila.todayManilaYmd,
        notificationCoordinator = NotificationCoordinator(
          notificationGateway ?? const NoopNotificationGateway(),
        ),
        appLockGateway = appLockGateway ?? const NoopAppLockGateway(),
        backupService = backupService ?? LocalBackupService(database),
        _secureStorage = secureStorage ?? MemorySecureStorageGateway() {
    if (apiClient != null) {
      _apiClient = apiClient;
      _ownsApiClient = false;
    } else {
      _apiClient = EarnWellApiClient(
        baseUrl: _defaultApiBaseUrl,
        httpClient: httpClient,
        onSessionRevoked: (reason) => signOutCloud(reason: reason),
      );
      _ownsApiClient = true;
    }
    syncEngine = SyncEngine(
      database: database,
      apiClient: _apiClient,
      delayFn: syncDelayFn,
    );
  }

  static const String _defaultApiBaseUrl = String.fromEnvironment(
    'EARNWELL_API_URL',
    defaultValue: 'https://earnwell-nu.vercel.app',
  );
  static const String _secureJwtKey = 'earnwell_jwt_token';
  static const String _prefApiBaseUrlKey = 'earnwell_api_base_url';
  static const String _prefActiveOwnerKey = 'earnwell_active_owner_id';
  static const String _prefCloudUserJsonKey = 'earnwell_cloud_user_json';
  static const String _prefLastSyncPrefix = 'earnwell_last_sync_at_';
  static const String _prefCurrencyKey = 'earnwell_currency';
  static const String _prefThemeModeKey = 'earnwell_theme_mode';
  static const String _prefHideAmountsKey = 'earnwell_hide_amounts';
  static const String _prefAppLockKey = 'earnwell_app_lock_enabled';
  static const String _prefAppLockTimeoutKey =
      'earnwell_app_lock_timeout_minutes';
  static const List<int> appLockTimeoutOptions = <int>[0, 1, 5, 10, 15];
  static const String _prefLastOverspendKey = 'earnwell_last_overspend_alert_ymd';
  static const String _prefNotifBillsKey = 'earnwell_notif_bills';
  static const String _prefNotifPaydayKey = 'earnwell_notif_payday';
  static const String _prefNotifOverspendKey = 'earnwell_notif_overspend';
  static const String _prefNotifGoalsKey = 'earnwell_notif_goals';
  static const String _prefNotifDailyKey = 'earnwell_notif_daily';
  static const String _prefNotifDailyHourKey = 'earnwell_notif_daily_hour';
  static const String _prefNotifDailyMinuteKey = 'earnwell_notif_daily_minute';
  static const String _prefNotifWeeklyKey = 'earnwell_notif_weekly';
  static const String _prefNotifWeeklyHourKey = 'earnwell_notif_weekly_hour';
  static const String _prefNotifWeeklyMinuteKey = 'earnwell_notif_weekly_minute';

  final EarnWellDatabase database;
  final BudgetRepository repository;
  final NotificationCoordinator notificationCoordinator;
  final AppLockGateway appLockGateway;
  final LocalBackupService backupService;
  final SecureStorageGateway _secureStorage;
  late final EarnWellApiClient _apiClient;
  late final bool _ownsApiClient;
  late final SyncEngine syncEngine;
  SharedPreferences? _prefs;
  final bool _hasCustomTodayProvider;
  final String Function() _todayYmdProvider;

  bool isLoading = false;
  bool isInitialized = false;
  String? lastError;

  String apiBaseUrl = _defaultApiBaseUrl;
  String activeOwnerId = localOwnerUserId;
  CloudUserProfile? cloudUser;
  String? lastSyncAtIso;
  int pendingDirtyCount = 0;
  bool isSyncing = false;
  String? lastSyncError;

  bool get isCloudSignedIn => cloudUser != null;

  String currencyCode = 'PHP';
  ThemeMode themeMode = ThemeMode.dark;
  bool hideAmounts = false;
  bool appLockEnabled = false;
  int appLockTimeoutMinutes = 5;
  NotificationPreferences notificationPrefs = const NotificationPreferences();
  String? lastOverspendAlertYmd;

  PaydayCycleModel? activeCycle;
  List<PaydayCycleModel> allCycles = <PaydayCycleModel>[];
  Map<String, List<ExpenseModel>> expensesByCycleId =
      <String, List<ExpenseModel>>{};
  String? selectedInsightsCycleId;
  DailySpendableSnapshot? dailySnapshot;
  List<ExpenseModel> cycleExpenses = <ExpenseModel>[];
  List<RecurringItemModel> recurringItems = <RecurringItemModel>[];
  Set<String> paidRecurringIdsInCycle = <String>{};
  List<SavingsGoalModel> savingsGoals = <SavingsGoalModel>[];
  List<SavingsTransactionModel> savingsTransactions =
      <SavingsTransactionModel>[];
  List<BucketListItemModel> bucketListItems = <BucketListItemModel>[];
  List<KeywordRuleModel> keywordRules = <KeywordRuleModel>[];

  InsightsSnapshot get insightsSnapshot => InsightsCalculator.build(
        cycles: allCycles,
        expensesByCycleId: expensesByCycleId,
        selectedCycleId: selectedInsightsCycleId ?? activeCycle?.id,
        savingsGoals: savingsGoals,
        flexibleLoans: flexibleLoans,
        savingsTransactions: savingsTransactions,
      );

  BudgetGuidanceSnapshot? get budgetGuidance =>
      activeCycle == null ? null : BudgetGuidance.forCycle(activeCycle!);

  int get cycleSpentTotalCentavos =>
      cycleExpenses.fold<int>(0, (sum, e) => sum + e.amountCentavos);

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
      appLockEnabled = _prefs!.getBool(_prefAppLockKey) ?? false;
      final savedLockTimeout = _prefs!.getInt(_prefAppLockTimeoutKey);
      appLockTimeoutMinutes = (savedLockTimeout != null &&
              appLockTimeoutOptions.contains(savedLockTimeout))
          ? savedLockTimeout
          : 5;
      lastOverspendAlertYmd = _prefs!.getString(_prefLastOverspendKey);
      notificationPrefs = NotificationPreferences(
        billRemindersEnabled: _prefs!.getBool(_prefNotifBillsKey) ?? true,
        paydayReminderEnabled: _prefs!.getBool(_prefNotifPaydayKey) ?? true,
        overspendWarningEnabled: _prefs!.getBool(_prefNotifOverspendKey) ?? true,
        goalReachedEnabled: _prefs!.getBool(_prefNotifGoalsKey) ?? true,
        dailyCheckInEnabled: _prefs!.getBool(_prefNotifDailyKey) ?? true,
        dailyCheckInHour: _prefs!.getInt(_prefNotifDailyHourKey) ?? 20,
        dailyCheckInMinute: _prefs!.getInt(_prefNotifDailyMinuteKey) ?? 0,
        weeklySummaryEnabled: _prefs!.getBool(_prefNotifWeeklyKey) ?? true,
        weeklySummaryHour: _prefs!.getInt(_prefNotifWeeklyHourKey) ?? 19,
        weeklySummaryMinute: _prefs!.getInt(_prefNotifWeeklyMinuteKey) ?? 0,
      );

      await notificationCoordinator.initialize();

      apiBaseUrl = _prefs!.getString(_prefApiBaseUrlKey) ?? _defaultApiBaseUrl;
      _apiClient.updateBaseUrl(apiBaseUrl);

      activeOwnerId =
          _prefs!.getString(_prefActiveOwnerKey) ?? localOwnerUserId;
      repository.defaultUserId = activeOwnerId;

      final savedToken = await _secureStorage.read(_secureJwtKey);
      final savedUserJson = _prefs!.getString(_prefCloudUserJsonKey);
      if (savedToken != null &&
          savedToken.isNotEmpty &&
          savedUserJson != null &&
          savedUserJson.isNotEmpty) {
        try {
          final decoded = jsonDecode(savedUserJson);
          if (decoded is Map) {
            cloudUser = CloudUserProfile.fromJson(
              decoded.cast<String, Object?>(),
            );
          }
        } catch (_) {
          cloudUser = null;
        }
      } else {
        cloudUser = null;
      }
      lastSyncAtIso = _prefs!.getString('$_prefLastSyncPrefix$activeOwnerId');

      await database.open();
      await _loadAllData();
      await _syncNotifications();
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
        funWantsPct: 100,
        nowIso: _nowTimestampIso(),
      );

      await _loadAllData();
      await _syncNotifications();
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
      final isOverspent = dailySnapshot?.isOverspentToday ?? false;
      if (isOverspent && bucket == ExpenseBucket.needs) {
        final fired = await notificationCoordinator.maybeSendOverspendAlert(
          prefs: notificationPrefs,
          todayYmd: todayYmd,
          lastOverspendAlertYmd: lastOverspendAlertYmd,
          overspentByCentavos: dailySnapshot?.overspentByCentavos ?? 0,
          currencyCode: currencyCode,
        );
        if (fired) {
          lastOverspendAlertYmd = todayYmd;
          _prefs ??= await SharedPreferences.getInstance();
          await _prefs!.setString(_prefLastOverspendKey, todayYmd);
        }
      }
      notifyListeners();
      return (
        expense: expense,
        isOverspentToday: isOverspent,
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
      await notificationCoordinator.cancelBillRemindersForItem(item.id);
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
      await _syncNotifications();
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
      await notificationCoordinator.cancelBillRemindersForItem(itemId);
      await _loadAllData();
      await _syncNotifications();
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
    int funWantsPct = 100,
    LeftoverStrategy leftoverStrategy = LeftoverStrategy.none,
    String? leftoverFlexibleLoanId,
    int deficitCoverFromSavingsCentavos = 0,
    String? deficitCoverGoalId,
    int? customNeedsCentavos,
    int? customFunCentavos,
    int? customSavingsCentavos,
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
        customNeedsCentavos: customNeedsCentavos,
        customFunCentavos: customFunCentavos,
        customSavingsCentavos: customSavingsCentavos,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      await _notifyGoalMilestones(
        paydaySavingsGrants: result.plan.paydaySavingsAllocation.grants,
        sweepSavingsGrants: result.plan.sweepSavingsAllocation.grants,
        bucketGrants: result.plan.bucketAllocation.grants,
      );
      await _syncNotifications();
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
      await _notifyGoalMilestones(
        paydaySavingsGrants: res.plan.savingsAllocation.grants,
        bucketGrants: res.plan.bucketAllocation.grants,
      );
      await _syncNotifications();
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
    bool isActive = false,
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

  Future<void> updateSavingsGoalDetails({
    required String goalId,
    String? name,
    int? targetCentavos,
    bool clearTarget = false,
    int? allocationWeight,
  }) async {
    lastError = null;
    try {
      await repository.updateSavingsGoal(
        goalId: goalId,
        name: name,
        targetCentavos: targetCentavos,
        clearTarget: clearTarget,
        allocationWeight: allocationWeight,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not update savings goal: $err';
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> recordManualSavingsMove({
    required String goalId,
    required int amountCentavos,
    required bool isDeposit,
    bool fromUnassignedPool = false,
    String? note,
  }) async {
    lastError = null;
    try {
      final beforeGoal = savingsGoals
          .where((g) => g.id == goalId)
          .cast<SavingsGoalModel?>()
          .firstWhere((_) => true, orElse: () => null);
      final newBalance = await repository.recordManualSavingsTransaction(
        goalId: goalId,
        amountCentavos: amountCentavos,
        isDeposit: isDeposit,
        cycleId: activeCycle?.id,
        fromUnassignedPool: fromUnassignedPool,
        note: note,
        nowIso: _nowTimestampIso(),
      );
      if (isDeposit &&
          beforeGoal != null &&
          beforeGoal.targetCentavos != null &&
          beforeGoal.currentCentavos < beforeGoal.targetCentavos! &&
          newBalance >= beforeGoal.targetCentavos!) {
        await notificationCoordinator.sendGoalReachedAlert(
          prefs: notificationPrefs,
          name: beforeGoal.name,
          isBucketList: false,
        );
      }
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
      await _notifyGoalMilestones(paydaySavingsGrants: result.grants);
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

  Future<void> updateBucketListItemDetails({
    required String itemId,
    required String title,
    required BucketItemType itemType,
    required int targetCentavos,
    bool enableCoolingOff = true,
    String? referenceUrl,
  }) async {
    lastError = null;
    try {
      final existing = bucketListItems
          .where((i) => i.id == itemId)
          .cast<BucketListItemModel?>()
          .firstWhere((_) => true, orElse: () => null);
      final keepExistingCooling =
          enableCoolingOff && existing?.coolingOffUntil != null;
      final coolingUntil = enableCoolingOff
          ? (keepExistingCooling
              ? existing!.coolingOffUntil
              : TimeManila.addDaysToYmd(todayYmd, 7))
          : null;
      await repository.updateBucketListItem(
        itemId: itemId,
        title: title,
        itemType: itemType,
        targetCentavos: targetCentavos,
        coolingOffUntil: coolingUntil,
        clearCoolingOff: !enableCoolingOff,
        referenceUrl: referenceUrl,
        clearReferenceUrl: referenceUrl == null || referenceUrl.trim().isEmpty,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not update bucket list item: $err';
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<BucketListItemModel> recordManualBucketListMove({
    required String itemId,
    required int amountCentavos,
    required bool isAddFunds,
    bool adjustFunMoney = true,
  }) async {
    lastError = null;
    try {
      final beforeItem = bucketListItems
          .where((i) => i.id == itemId)
          .cast<BucketListItemModel?>()
          .firstWhere((_) => true, orElse: () => null);
      final updated = await repository.recordManualBucketListMove(
        itemId: itemId,
        amountCentavos: amountCentavos,
        isAddFunds: isAddFunds,
        cycleId: activeCycle?.id,
        adjustFunMoney: adjustFunMoney,
        nowIso: _nowTimestampIso(),
      );
      if (isAddFunds &&
          beforeItem != null &&
          beforeItem.status == BucketItemStatus.active &&
          updated.status == BucketItemStatus.ready) {
        await notificationCoordinator.sendGoalReachedAlert(
          prefs: notificationPrefs,
          name: updated.title,
          isBucketList: true,
        );
      }
      await _loadAllData();
      notifyListeners();
      return updated;
    } catch (err) {
      lastError = 'Could not update bucket list funds: $err';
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

  void selectInsightsCycle(String cycleId) {
    selectedInsightsCycleId = cycleId;
    notifyListeners();
  }

  Future<({bool ok, String? message})> setAppLockEnabled(bool enabled) async {
    if (!enabled) {
      appLockEnabled = false;
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_prefAppLockKey, false);
      notifyListeners();
      return (ok: true, message: 'App lock disabled.');
    }

    final supported = await appLockGateway.isDeviceSupported();
    if (!supported) {
      return (
        ok: false,
        message:
            'No biometric or device PIN security is configured on this device.',
      );
    }

    final verified = await appLockGateway.authenticate(
      reason: 'Confirm your identity to enable EarnWell App Lock',
    );
    if (!verified) {
      return (ok: false, message: 'Verification cancelled.');
    }

    appLockEnabled = true;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setBool(_prefAppLockKey, true);
    notifyListeners();
    return (ok: true, message: 'Biometric / PIN app lock enabled.');
  }

  Future<void> setAppLockTimeoutMinutes(int minutes) async {
    final normalized =
        appLockTimeoutOptions.contains(minutes) ? minutes : 5;
    appLockTimeoutMinutes = normalized;
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setInt(_prefAppLockTimeoutKey, normalized);
    notifyListeners();
  }

  Future<bool> authenticateAppUnlock() {
    return appLockGateway.authenticate(
      reason: 'Unlock EarnWell to view your budget',
    );
  }

  Future<void> updateNotificationPreferences(
    NotificationPreferences next,
  ) async {
    notificationPrefs = next;
    notifyListeners();
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setBool(_prefNotifBillsKey, next.billRemindersEnabled);
      await _prefs!.setBool(_prefNotifPaydayKey, next.paydayReminderEnabled);
      await _prefs!
          .setBool(_prefNotifOverspendKey, next.overspendWarningEnabled);
      await _prefs!.setBool(_prefNotifGoalsKey, next.goalReachedEnabled);
      await _prefs!.setBool(_prefNotifDailyKey, next.dailyCheckInEnabled);
      await _prefs!.setInt(_prefNotifDailyHourKey, next.dailyCheckInHour);
      await _prefs!.setInt(_prefNotifDailyMinuteKey, next.dailyCheckInMinute);
      await _prefs!.setBool(_prefNotifWeeklyKey, next.weeklySummaryEnabled);
      await _prefs!.setInt(_prefNotifWeeklyHourKey, next.weeklySummaryHour);
      await _prefs!.setInt(_prefNotifWeeklyMinuteKey, next.weeklySummaryMinute);
      await notificationCoordinator.requestPermissionIfNeeded();
      await _syncNotifications();
    } catch (err) {
      lastError = 'Could not update notification preferences: $err';
      notifyListeners();
    }
  }

  Future<void> sendTestNotification() {
    return notificationCoordinator.sendTestAlert();
  }

  Future<void> saveKeywordRule({
    required String keyword,
    required ExpenseBucket bucket,
    required String category,
  }) async {
    lastError = null;
    try {
      await repository.learnKeywordRule(
        keyword: keyword,
        bucket: bucket,
        category: category,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not save keyword rule: $err';
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  BalanceReconciliationPreview? previewBalanceReconciliation({
    required ReconcileBucket bucket,
    required int actualCashOnHandCentavos,
  }) {
    final cycle = activeCycle;
    final snapshot = dailySnapshot;
    if (cycle == null || snapshot == null || actualCashOnHandCentavos < 0) {
      return null;
    }
    return BalanceReconciler.preview(
      cycle: cycle,
      todayYmd: todayYmd,
      needsSpentBeforeTodayCentavos: snapshot.needsSpentBeforeTodayCentavos,
      needsSpentTodayCentavos: snapshot.needsSpentTodayCentavos,
      funSpentInCycleCentavos: snapshot.funSpentInCycleCentavos,
      bucket: bucket,
      actualCashOnHandCentavos: actualCashOnHandCentavos,
    );
  }

  Future<BalanceReconciliationResult?> reconcileActiveCycleBalance({
    required ReconcileBucket bucket,
    required int actualCashOnHandCentavos,
    String? note,
  }) async {
    final cycle = activeCycle;
    if (cycle == null) {
      return null;
    }
    lastError = null;
    try {
      final result = await repository.reconcileBucketBalance(
        cycleId: cycle.id,
        bucket: bucket,
        actualCashOnHandCentavos: actualCashOnHandCentavos,
        todayYmd: todayYmd,
        note: note,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      await _syncNotifications();
      notifyListeners();
      return result;
    } catch (err) {
      lastError = 'Could not reconcile balance: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> undoBalanceReconciliation(
    BalanceReconciliationResult result,
  ) async {
    lastError = null;
    try {
      await repository.undoBalanceReconciliation(
        result,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      await _syncNotifications();
      notifyListeners();
    } catch (err) {
      lastError = 'Could not undo reconciliation: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteKeywordRule(String ruleId) async {
    lastError = null;
    try {
      await repository.softDeleteKeywordRule(
        ruleId,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
    } catch (err) {
      lastError = 'Could not delete keyword rule: $err';
    }
    notifyListeners();
  }

  Future<String> exportBackupJson() {
    return backupService.exportJsonString(
      currencyCode: currencyCode,
      nowIso: _nowTimestampIso(),
    );
  }

  Future<File> exportBackupToFile() {
    return backupService.exportToDeviceFile(
      currencyCode: currencyCode,
      nowIso: _nowTimestampIso(),
    );
  }

  Future<List<LocalBackupFileInfo>> listBackupFiles() {
    return backupService.listDeviceBackups();
  }

  Future<BackupRestoreSummary> restoreBackupFromJson(String rawJson) async {
    isLoading = true;
    lastError = null;
    notifyListeners();
    try {
      final summary = await backupService.restoreFromJsonString(rawJson);
      await setCurrencyCode(summary.currencyCode);
      selectedInsightsCycleId = null;
      await _loadAllData();
      await _syncNotifications();
      return summary;
    } catch (err) {
      lastError = 'Backup restore failed: $err';
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _notifyGoalMilestones({
    List<SavingsGoalGrant> paydaySavingsGrants = const <SavingsGoalGrant>[],
    List<SavingsGoalGrant> sweepSavingsGrants = const <SavingsGoalGrant>[],
    List<BucketListGrant> bucketGrants = const <BucketListGrant>[],
  }) async {
    final celebratedGoals = <String>{};
    for (final grant in <SavingsGoalGrant>[
      ...paydaySavingsGrants,
      ...sweepSavingsGrants,
    ]) {
      if (grant.reachedTarget && celebratedGoals.add(grant.goalId)) {
        await notificationCoordinator.sendGoalReachedAlert(
          prefs: notificationPrefs,
          name: grant.goalName,
          isBucketList: false,
        );
      }
    }
    for (final grant in bucketGrants) {
      if (grant.reachedReady) {
        await notificationCoordinator.sendGoalReachedAlert(
          prefs: notificationPrefs,
          name: grant.title,
          isBucketList: true,
        );
      }
    }
  }

  Future<void> _syncNotifications() async {
    await notificationCoordinator.syncAllScheduled(
      prefs: notificationPrefs,
      activeCycle: activeCycle,
      recurringItems: recurringItems,
      paidRecurringIdsInCycle: paidRecurringIdsInCycle,
      currencyCode: currencyCode,
      totalSavedCentavos: totalSavedCentavos,
      cycleSpentCentavos: cycleSpentTotalCentavos,
      todayYmdOverride: _hasCustomTodayProvider ? todayYmd : null,
    );
  }

  Future<PaydayCycleModel> updateActiveCycleDetails({
    required String nextPaydayDate,
    required int netIncomeCentavos,
    required int billsReservedCentavos,
    int needsPct = 50,
    int wantsPct = 30,
    int savingsPct = 20,
    int? customNeedsBudgetCentavos,
    int? customFunBudgetCentavos,
    int? customSavingsBudgetCentavos,
  }) async {
    final cycle = activeCycle;
    if (cycle == null) {
      throw StateError('No active payday cycle available to edit.');
    }
    lastError = null;
    try {
      final updated = await repository.updateActiveCycle(
        cycleId: cycle.id,
        nextPaydayDate: nextPaydayDate,
        netIncomeCentavos: netIncomeCentavos,
        billsReservedCentavos: billsReservedCentavos,
        needsPct: needsPct,
        wantsPct: wantsPct,
        savingsPct: savingsPct,
        customNeedsBudgetCentavos: customNeedsBudgetCentavos,
        customFunBudgetCentavos: customFunBudgetCentavos,
        customSavingsBudgetCentavos: customSavingsBudgetCentavos,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      await _syncNotifications();
      notifyListeners();
      return updated;
    } catch (err) {
      lastError = 'Could not update active cycle: $err';
      notifyListeners();
      rethrow;
    }
  }

  Future<PaydayCycleModel> assignAvailableCash({
    required AssignCashTarget target,
    required int amountCentavos,
  }) async {
    final cycle = activeCycle;
    if (cycle == null) {
      throw StateError('No active payday cycle available.');
    }
    lastError = null;
    try {
      final updated = await repository.assignUnallocatedCash(
        cycleId: cycle.id,
        target: target,
        amountCentavos: amountCentavos,
        nowIso: _nowTimestampIso(),
      );
      await _loadAllData();
      await _syncNotifications();
      notifyListeners();
      return updated;
    } catch (err) {
      lastError = 'Could not assign cash: $err';
      notifyListeners();
      rethrow;
    }
  }

  /// Validates and normalizes the cloud sync server base URL.
  /// Enforces HTTPS in release builds (`AUD-01`).
  static String validateApiBaseUrl(
    String rawUrl, {
    bool requireHttps = kReleaseMode,
  }) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      throw ArgumentError('Enter a valid https:// server URL.');
    }
    if (requireHttps) {
      if (uri.scheme != 'https') {
        throw ArgumentError('Release builds require an https:// server URL.');
      }
    } else if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw ArgumentError('Enter a valid http:// or https:// server URL.');
    }
    var normalized = trimmed;
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  Future<void> updateApiBaseUrl(String rawUrl) async {
    final normalized = validateApiBaseUrl(rawUrl);
    apiBaseUrl = normalized;
    _apiClient.updateBaseUrl(normalized);
    lastSyncError = null;
    notifyListeners();
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_prefApiBaseUrlKey, normalized);
  }

  Future<AuthConfigResponse> fetchAuthConfig() {
    return _apiClient.getAuthConfig();
  }

  Future<void> signInWithCloud({
    required String email,
    required String password,
  }) async {
    lastSyncError = null;
    final auth = await _apiClient.login(email: email, password: password);
    await _completeCloudAuth(auth);
  }

  Future<void> registerWithCloud({
    required String email,
    required String password,
    String? displayName,
    String? inviteCode,
  }) async {
    lastSyncError = null;
    final auth = await _apiClient.register(
      email: email,
      password: password,
      displayName: displayName,
      currencyCode: currencyCode,
      inviteCode: inviteCode,
    );
    await _completeCloudAuth(auth);
  }

  Future<void> _completeCloudAuth(AuthResponse auth) async {
    if (auth.token.isEmpty || auth.user.id.isEmpty) {
      throw const FormatException('Server returned an incomplete auth session.');
    }
    _prefs ??= await SharedPreferences.getInstance();
    await _secureStorage.write(_secureJwtKey, auth.token);

    activeOwnerId = auth.user.id;
    cloudUser = auth.user;
    repository.defaultUserId = activeOwnerId;
    await _prefs!.setString(_prefActiveOwnerKey, activeOwnerId);
    await _prefs!.setString(
      _prefCloudUserJsonKey,
      jsonEncode(auth.user.toJson()),
    );

    await database.claimLocalOwnerRecords(auth.user.id);
    lastSyncAtIso = _prefs!.getString('$_prefLastSyncPrefix${auth.user.id}');
    lastSyncError = null;
    await _loadAllData();
    notifyListeners();

    await syncNow();
  }

  Future<SyncRunResult?> syncNow() async {
    if (isSyncing) {
      return null;
    }
    final token = await _secureStorage.read(_secureJwtKey);
    if (token == null || token.isEmpty || cloudUser == null) {
      return null;
    }

    isSyncing = true;
    lastSyncError = null;
    notifyListeners();

    try {
      final result = await syncEngine.syncNow(
        token: token,
        userId: activeOwnerId,
        since: lastSyncAtIso,
      );
      _prefs ??= await SharedPreferences.getInstance();
      lastSyncAtIso = result.serverTime;
      await _prefs!.setString(
        '$_prefLastSyncPrefix$activeOwnerId',
        result.serverTime,
      );
      await _loadAllData();
      return result;
    } on ApiException catch (err) {
      lastSyncError = err.message;
      if (err.statusCode != 401) {
        await syncEngine.reportClientError(
          code: 'SYNC_API_ERROR',
          message: err.message,
          metadata: <String, Object?>{'status_code': err.statusCode},
          token: token,
        );
      }
      return null;
    } catch (err) {
      lastSyncError = 'Sync failed: $err';
      await syncEngine.reportClientError(
        code: 'SYNC_UNEXPECTED_ERROR',
        message: err.toString(),
        token: token,
      );
      return null;
    } finally {
      isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> signOutCloud({String? reason}) async {
    await _secureStorage.delete(_secureJwtKey);
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.remove(_prefCloudUserJsonKey);
    cloudUser = null;
    lastSyncError = reason;
    // Keep activeOwnerId intact so all claimed local SQLite data stays visible offline.
    notifyListeners();
  }

  Future<void> _loadAllData() async {
    final cycle = await repository.getActiveCycle();
    activeCycle = cycle;
    allCycles = await repository.listAllCycles();
    expensesByCycleId = await repository.listExpensesByCycleIds(
      allCycles.map((c) => c.id).toList(growable: false),
    );
    recurringItems = await repository.listRecurringItems(activeOnly: false);
    savingsGoals = await repository.listSavingsGoals();
    savingsTransactions = await repository.listSavingsTransactionModels();
    bucketListItems = await repository.listBucketListItems();
    keywordRules = await repository.listKeywordRules();
    pendingDirtyCount = await repository.countDirtyRows();

    if (cycle != null) {
      dailySnapshot =
          await repository.getDailySpendableSnapshot(todayYmd: todayYmd);
      cycleExpenses = expensesByCycleId[cycle.id] ??
          await repository.listExpensesForCycle(cycle.id);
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

  @override
  void dispose() {
    if (_ownsApiClient) {
      _apiClient.close();
    }
    super.dispose();
  }
}
