import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/budget_models.dart';
import '../utils/currency_formatter.dart';
import '../utils/time_manila.dart';

/// User toggles and times for all 6 on-device EarnWell notifications.
class NotificationPreferences {
  const NotificationPreferences({
    this.billRemindersEnabled = true,
    this.paydayReminderEnabled = true,
    this.overspendWarningEnabled = true,
    this.goalReachedEnabled = true,
    this.dailyCheckInEnabled = true,
    this.dailyCheckInHour = 20,
    this.dailyCheckInMinute = 0,
    this.weeklySummaryEnabled = true,
    this.weeklySummaryHour = 19,
    this.weeklySummaryMinute = 0,
  });

  final bool billRemindersEnabled;
  final bool paydayReminderEnabled;
  final bool overspendWarningEnabled;
  final bool goalReachedEnabled;
  final bool dailyCheckInEnabled;
  final int dailyCheckInHour;
  final int dailyCheckInMinute;
  final bool weeklySummaryEnabled;
  final int weeklySummaryHour;
  final int weeklySummaryMinute;

  NotificationPreferences copyWith({
    bool? billRemindersEnabled,
    bool? paydayReminderEnabled,
    bool? overspendWarningEnabled,
    bool? goalReachedEnabled,
    bool? dailyCheckInEnabled,
    int? dailyCheckInHour,
    int? dailyCheckInMinute,
    bool? weeklySummaryEnabled,
    int? weeklySummaryHour,
    int? weeklySummaryMinute,
  }) {
    return NotificationPreferences(
      billRemindersEnabled: billRemindersEnabled ?? this.billRemindersEnabled,
      paydayReminderEnabled:
          paydayReminderEnabled ?? this.paydayReminderEnabled,
      overspendWarningEnabled:
          overspendWarningEnabled ?? this.overspendWarningEnabled,
      goalReachedEnabled: goalReachedEnabled ?? this.goalReachedEnabled,
      dailyCheckInEnabled: dailyCheckInEnabled ?? this.dailyCheckInEnabled,
      dailyCheckInHour: dailyCheckInHour ?? this.dailyCheckInHour,
      dailyCheckInMinute: dailyCheckInMinute ?? this.dailyCheckInMinute,
      weeklySummaryEnabled: weeklySummaryEnabled ?? this.weeklySummaryEnabled,
      weeklySummaryHour: weeklySummaryHour ?? this.weeklySummaryHour,
      weeklySummaryMinute: weeklySummaryMinute ?? this.weeklySummaryMinute,
    );
  }
}

/// Repeat cadence for scheduled local notifications.
enum NotificationRepeat {
  none,
  daily,
  weekly,
}

/// Dependency-inversion contract for scheduling and showing local notifications.
abstract class NotificationGateway {
  Future<void> initialize();
  Future<bool> requestPermissionIfNeeded();
  Future<void> showImmediate({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
  });
  Future<void> scheduleInexact({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required DateTime scheduledAtManila,
    NotificationRepeat repeat = NotificationRepeat.none,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

/// Safe no-op gateway used in automated tests and unsupported desktop hosts.
class NoopNotificationGateway implements NotificationGateway {
  const NoopNotificationGateway();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermissionIfNeeded() async => true;

  @override
  Future<void> showImmediate({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
  }) async {}

  @override
  Future<void> scheduleInexact({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required DateTime scheduledAtManila,
    NotificationRepeat repeat = NotificationRepeat.none,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

/// Production Android/iOS implementation using `flutter_local_notifications`
/// and Play-safe `AndroidScheduleMode.inexactAllowWhileIdle`.
class LocalNotificationGateway implements NotificationGateway {
  LocalNotificationGateway();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  tz.Location? _manilaLocation;

  bool get _isSupportedMobile => Platform.isAndroid || Platform.isIOS;

  @override
  Future<void> initialize() async {
    if (_initialized || !_isSupportedMobile) {
      return;
    }
    try {
      tz_data.initializeTimeZones();
      _manilaLocation = tz.getLocation('Asia/Manila');

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidInit,
        iOS: iosInit,
      );
      await _plugin.initialize(settings);
      _initialized = true;
    } catch (_) {
      // Defensive guard so notification init never blocks offline app launch.
    }
  }

  @override
  Future<bool> requestPermissionIfNeeded() async {
    if (!_isSupportedMobile) {
      return false;
    }
    await initialize();
    if (!_initialized) {
      return false;
    }
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? true;
      }
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            true;
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  @override
  Future<void> showImmediate({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
  }) async {
    if (!_isSupportedMobile) {
      return;
    }
    await initialize();
    if (!_initialized) {
      return;
    }
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(),
      );
      await _plugin.show(id, title, body, details);
    } catch (_) {
      // Ignore platform notification failures silently.
    }
  }

  @override
  Future<void> scheduleInexact({
    required int id,
    required String channelId,
    required String channelName,
    required String title,
    required String body,
    required DateTime scheduledAtManila,
    NotificationRepeat repeat = NotificationRepeat.none,
  }) async {
    if (!_isSupportedMobile) {
      return;
    }
    await initialize();
    if (!_initialized || _manilaLocation == null) {
      return;
    }
    try {
      final target = tz.TZDateTime(
        _manilaLocation!,
        scheduledAtManila.year,
        scheduledAtManila.month,
        scheduledAtManila.day,
        scheduledAtManila.hour,
        scheduledAtManila.minute,
      );
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: const DarwinNotificationDetails(),
      );
      final matchComponents = switch (repeat) {
        NotificationRepeat.none => null,
        NotificationRepeat.daily => DateTimeComponents.time,
        NotificationRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
      };
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        target,
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchComponents,
      );
    } catch (_) {
      // Ignore scheduling failures on restricted OEM builds.
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_initialized) {
      return;
    }
    try {
      await _plugin.cancel(id);
    } catch (_) {}
  }

  @override
  Future<void> cancelAll() async {
    if (!_initialized) {
      return;
    }
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}

/// Coordinates all 6 EarnWell local notifications using deterministic IDs
/// and Play-safe inexact scheduling anchored to `Asia/Manila`.
class NotificationCoordinator {
  NotificationCoordinator(this._gateway);

  static const String channelReminders = 'earnwell_reminders';
  static const String channelRemindersName = 'Bill & Payday Reminders';
  static const String channelAlerts = 'earnwell_alerts';
  static const String channelAlertsName = 'Budget Alerts & Milestones';
  static const String channelSummaries = 'earnwell_summaries';
  static const String channelSummariesName = 'Check-ins & Weekly Summaries';

  static const int paydayId = 1001;
  static const int overspendId = 1002;
  static const int goalReachedId = 1003;
  static const int dailyCheckInId = 1004;
  static const int weeklySummaryId = 1005;
  static const int testAlertId = 1099;

  final NotificationGateway _gateway;
  final Set<int> _scheduledBillIds = <int>{};

  static int billReminder3DaysId(String itemId) {
    return 2000 + (_stableHash(itemId) % 20000);
  }

  static int billReminderDueDayId(String itemId) {
    return 22000 + (_stableHash(itemId) % 20000);
  }

  static int _stableHash(String input) {
    var hash = 0x811c9dc5;
    for (final codeUnit in input.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  Future<void> initialize() => _gateway.initialize();

  Future<bool> requestPermissionIfNeeded() =>
      _gateway.requestPermissionIfNeeded();

  /// Cancels both 3-day and due-day reminders for a bill or loan immediately.
  Future<void> cancelBillRemindersForItem(String itemId) async {
    final id3 = billReminder3DaysId(itemId);
    final id0 = billReminderDueDayId(itemId);
    await _gateway.cancel(id3);
    await _gateway.cancel(id0);
    _scheduledBillIds.remove(id3);
    _scheduledBillIds.remove(id0);
  }

  /// Synchronizes all recurring reminders against current preferences & cycle.
  Future<void> syncAllScheduled({
    required NotificationPreferences prefs,
    required PaydayCycleModel? activeCycle,
    required List<RecurringItemModel> recurringItems,
    required Set<String> paidRecurringIdsInCycle,
    required String currencyCode,
    required int totalSavedCentavos,
    required int cycleSpentCentavos,
    String? todayYmdOverride,
  }) async {
    final nowManila = todayYmdOverride != null
        ? _parseYmdAt(todayYmdOverride, 8, 0)
        : TimeManila.nowManila();

    // Clear previously scheduled bill reminders before recomputing cleanly.
    for (final id in _scheduledBillIds.toList()) {
      await _gateway.cancel(id);
    }
    _scheduledBillIds.clear();

    // 1. Bill & Loan due reminders (manual_bill & manual_loan only; never flexible_loan).
    if (prefs.billRemindersEnabled) {
      for (final item in recurringItems) {
        if (!item.isActive ||
            item.deletedAt != null ||
            item.isFlexibleLoan ||
            item.itemType == RecurringItemType.salaryDeduction ||
            item.dueDay == null ||
            paidRecurringIdsInCycle.contains(item.id)) {
          continue;
        }
        final nextDueDate = _nextOccurrenceOfDueDay(nowManila, item.dueDay!);
        final amountText = CurrencyFormatter.formatCentavos(
          item.amountCentavos,
          currencyCode: currencyCode,
        );

        final dueMorning = DateTime.utc(
          nextDueDate.year,
          nextDueDate.month,
          nextDueDate.day,
          8,
          30,
        );
        if (dueMorning.isAfter(nowManila)) {
          final id0 = billReminderDueDayId(item.id);
          await _gateway.scheduleInexact(
            id: id0,
            channelId: channelReminders,
            channelName: channelRemindersName,
            title: '${item.name} is due today',
            body: 'Amount set aside: $amountText. Open EarnWell to mark it paid.',
            scheduledAtManila: dueMorning,
          );
          _scheduledBillIds.add(id0);
        }

        final threeDaysBefore = dueMorning.subtract(const Duration(days: 3));
        if (threeDaysBefore.isAfter(nowManila)) {
          final id3 = billReminder3DaysId(item.id);
          await _gateway.scheduleInexact(
            id: id3,
            channelId: channelReminders,
            channelName: channelRemindersName,
            title: '${item.name} due in 3 days',
            body: '$amountText reserved in your current payday plan.',
            scheduledAtManila: threeDaysBefore,
          );
          _scheduledBillIds.add(id3);
        }
      }
    }

    // 2. Payday morning reminder (08:00 Asia/Manila).
    if (prefs.paydayReminderEnabled && activeCycle != null) {
      final paydayMorning = _parseYmdAt(activeCycle.nextPaydayDate, 8, 0);
      if (paydayMorning.isAfter(nowManila)) {
        await _gateway.scheduleInexact(
          id: paydayId,
          channelId: channelReminders,
          channelName: channelRemindersName,
          title: 'Payday is here',
          body: 'Tap to run your payday split and set your new daily limit.',
          scheduledAtManila: paydayMorning,
        );
      } else {
        await _gateway.cancel(paydayId);
      }
    } else {
      await _gateway.cancel(paydayId);
    }

    // 5. Daily evening check-in (adjustable, default 20:00 Asia/Manila).
    if (prefs.dailyCheckInEnabled) {
      final nextDaily = _nextDailyTime(
        nowManila,
        prefs.dailyCheckInHour,
        prefs.dailyCheckInMinute,
      );
      await _gateway.scheduleInexact(
        id: dailyCheckInId,
        channelId: channelSummaries,
        channelName: channelSummariesName,
        title: 'Log today\'s expenses?',
        body: 'A quick 10-second check-in keeps your daily limit accurate.',
        scheduledAtManila: nextDaily,
        repeat: NotificationRepeat.daily,
      );
    } else {
      await _gateway.cancel(dailyCheckInId);
    }

    // 6. Weekly Sunday summary (adjustable, default 19:00 Asia/Manila).
    if (prefs.weeklySummaryEnabled) {
      final nextSunday = _nextSundayTime(
        nowManila,
        prefs.weeklySummaryHour,
        prefs.weeklySummaryMinute,
      );
      final spentText = CurrencyFormatter.formatCentavos(
        cycleSpentCentavos,
        currencyCode: currencyCode,
      );
      final savedText = CurrencyFormatter.formatCentavos(
        totalSavedCentavos,
        currencyCode: currencyCode,
      );
      await _gateway.scheduleInexact(
        id: weeklySummaryId,
        channelId: channelSummaries,
        channelName: channelSummariesName,
        title: 'Weekly EarnWell summary',
        body: 'Cycle spent: $spentText. Total saved: $savedText. Tap to review Insights.',
        scheduledAtManila: nextSunday,
        repeat: NotificationRepeat.weekly,
      );
    } else {
      await _gateway.cancel(weeklySummaryId);
    }
  }

  /// 3. Daily overspend warning, strictly debounced to max 1 alert per day.
  Future<bool> maybeSendOverspendAlert({
    required NotificationPreferences prefs,
    required String todayYmd,
    required String? lastOverspendAlertYmd,
    required int overspentByCentavos,
    required String currencyCode,
  }) async {
    if (!prefs.overspendWarningEnabled || lastOverspendAlertYmd == todayYmd) {
      return false;
    }
    final amountText = CurrencyFormatter.formatCentavos(
      overspentByCentavos,
      currencyCode: currencyCode,
    );
    await _gateway.showImmediate(
      id: overspendId,
      channelId: channelAlerts,
      channelName: channelAlertsName,
      title: 'Over today\'s limit by $amountText',
      body: 'No worries. Tomorrow\'s daily spendable auto-recalibrates cleanly.',
    );
    return true;
  }

  /// 4. Immediate celebration when a Savings Goal or Bucket List item hits 100%.
  Future<void> sendGoalReachedAlert({
    required NotificationPreferences prefs,
    required String name,
    required bool isBucketList,
  }) async {
    if (!prefs.goalReachedEnabled) {
      return;
    }
    await _gateway.showImmediate(
      id: goalReachedId,
      channelId: channelAlerts,
      channelName: channelAlertsName,
      title: isBucketList ? 'Bucket list ready: $name' : 'Goal reached: $name',
      body: isBucketList
          ? '100% funded! Check Goals whenever you are ready to buy.'
          : 'You hit 100% on $name. Future payday splits will auto-rebalance.',
    );
  }

  /// Sends an immediate sample notification for the Settings XOS health check.
  Future<void> sendTestAlert() async {
    await _gateway.requestPermissionIfNeeded();
    await _gateway.showImmediate(
      id: testAlertId,
      channelId: channelAlerts,
      channelName: channelAlertsName,
      title: 'EarnWell reminders are active',
      body: 'Offline alerts are working on this device.',
    );
  }

  static DateTime _parseYmdAt(String ymd, int hour, int minute) {
    final parts = ymd.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
      hour,
      minute,
    );
  }

  static DateTime _nextOccurrenceOfDueDay(DateTime nowManila, int dueDay) {
    final lastThisMonth = DateTime.utc(nowManila.year, nowManila.month + 1, 0).day;
    final clampedThis = dueDay > lastThisMonth ? lastThisMonth : dueDay;
    final candidateThis =
        DateTime.utc(nowManila.year, nowManila.month, clampedThis, 8, 30);
    if (candidateThis.isAfter(nowManila)) {
      return candidateThis;
    }
    var nextYear = nowManila.year;
    var nextMonth = nowManila.month + 1;
    if (nextMonth > 12) {
      nextMonth = 1;
      nextYear++;
    }
    final lastNextMonth = DateTime.utc(nextYear, nextMonth + 1, 0).day;
    final clampedNext = dueDay > lastNextMonth ? lastNextMonth : dueDay;
    return DateTime.utc(nextYear, nextMonth, clampedNext, 8, 30);
  }

  static DateTime _nextDailyTime(DateTime nowManila, int hour, int minute) {
    final todayCandidate =
        DateTime.utc(nowManila.year, nowManila.month, nowManila.day, hour, minute);
    if (todayCandidate.isAfter(nowManila)) {
      return todayCandidate;
    }
    return todayCandidate.add(const Duration(days: 1));
  }

  static DateTime _nextSundayTime(DateTime nowManila, int hour, int minute) {
    final daysUntilSunday = (DateTime.sunday - nowManila.weekday) % 7;
    var candidate = DateTime.utc(
      nowManila.year,
      nowManila.month,
      nowManila.day + daysUntilSunday,
      hour,
      minute,
    );
    if (!candidate.isAfter(nowManila)) {
      candidate = candidate.add(const Duration(days: 7));
    }
    return candidate;
  }
}
