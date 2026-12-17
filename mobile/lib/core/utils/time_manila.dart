/// Explicit Asia/Manila (UTC+8) date and timestamp helpers.
///
/// Uses pure UTC offset math so calendar-day calculations stay deterministic
/// regardless of the host device's local timezone or DST rules.
abstract final class TimeManila {
  static const Duration manilaOffset = Duration(hours: 8);

  /// Returns the current Asia/Manila wall-clock timestamp represented as a
  /// UTC [DateTime] instance containing Manila calendar/time fields.
  static DateTime nowManila({DateTime? clockUtc}) {
    final utc = (clockUtc ?? DateTime.now().toUtc()).toUtc();
    return utc.add(manilaOffset);
  }

  /// Formats [clockUtc] (or current UTC time) as an ISO-8601 string explicitly
  /// anchored to `+08:00` (`YYYY-MM-DDTHH:mm:ss.mmm+08:00`).
  static String nowManilaIso({DateTime? clockUtc}) {
    final manila = nowManila(clockUtc: clockUtc);
    final year = manila.year.toString().padLeft(4, '0');
    final month = manila.month.toString().padLeft(2, '0');
    final day = manila.day.toString().padLeft(2, '0');
    final hour = manila.hour.toString().padLeft(2, '0');
    final minute = manila.minute.toString().padLeft(2, '0');
    final second = manila.second.toString().padLeft(2, '0');
    final milli = manila.millisecond.toString().padLeft(3, '0');
    return '$year-$month-${day}T$hour:$minute:$second.$milli+08:00';
  }

  /// Returns today's calendar date in Asia/Manila as `YYYY-MM-DD`.
  static String todayManilaYmd({DateTime? clockUtc}) {
    final manila = nowManila(clockUtc: clockUtc);
    final year = manila.year.toString().padLeft(4, '0');
    final month = manila.month.toString().padLeft(2, '0');
    final day = manila.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// Computes deterministic calendar-day delta (`endYmd - startYmd`) in days.
  ///
  /// Both inputs must follow `YYYY-MM-DD`.
  static int daysBetweenYmd(String startYmd, String endYmd) {
    final start = _parseStrictYmd(startYmd);
    final end = _parseStrictYmd(endYmd);
    return end.difference(start).inDays;
  }

  /// Adds [days] calendar days to a `YYYY-MM-DD` date string deterministically.
  static String addDaysToYmd(String startYmd, int days) {
    final start = _parseStrictYmd(startYmd);
    final target = start.add(Duration(days: days));
    final year = target.year.toString().padLeft(4, '0');
    final month = target.month.toString().padLeft(2, '0');
    final day = target.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static DateTime _parseStrictYmd(String ymd) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(ymd.trim());
    if (match == null) {
      throw FormatException('Expected YYYY-MM-DD date string, got: "$ymd"');
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final parsed = DateTime.utc(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw FormatException('Invalid calendar date: "$ymd"');
    }
    return parsed;
  }
}
