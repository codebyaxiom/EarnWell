import 'package:earnwell/core/utils/currency_formatter.dart';
import 'package:earnwell/core/utils/time_manila.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CurrencyFormatter', () {
    test('formats PHP and USD integer centavos without floating-point drift', () {
      expect(CurrencyFormatter.formatCentavos(0), '₱0.00');
      expect(CurrencyFormatter.formatCentavos(2000000), '₱20,000.00');
      expect(CurrencyFormatter.formatCentavos(123456789), '₱1,234,567.89');
      expect(
        CurrencyFormatter.formatCentavos(4995, currencyCode: 'USD'),
        r'$49.95',
      );
    });

    test('supports negative, explicit positive sign, and privacy masking', () {
      expect(CurrencyFormatter.formatCentavos(-15050), '-₱150.50');
      expect(
        CurrencyFormatter.formatCentavos(50000, showSign: true),
        '+₱500.00',
      );
      expect(
        CurrencyFormatter.formatCentavos(0, showSign: true),
        '₱0.00',
      );
      expect(
        CurrencyFormatter.formatCentavos(2000000, hideAmounts: true),
        '••••',
      );
    });

    test('parses formatted currency strings into centavos cleanly', () {
      expect(CurrencyFormatter.parseCentavos('20,000'), 2000000);
      expect(CurrencyFormatter.parseCentavos('₱180.50'), 18050);
      expect(CurrencyFormatter.parseCentavos('95.5'), 9550);
      expect(CurrencyFormatter.parseCentavos('.5'), 50);
      expect(CurrencyFormatter.parseCentavos('PHP 1,250.25'), 125025);
      expect(CurrencyFormatter.parseCentavos('-50'), isNull);
      expect(CurrencyFormatter.parseCentavos('abc'), isNull);
      expect(CurrencyFormatter.parseCentavos('   '), isNull);
    });
  });

  group('TimeManila', () {
    test('anchors timestamps explicitly to +08:00 regardless of UTC rollover', () {
      // 2026-12-14 18:30:15.042 UTC == 2026-12-15 02:30:15.042 +08:00
      final sampleUtc = DateTime.utc(2026, 12, 14, 18, 30, 15, 42);
      expect(
        TimeManila.nowManilaIso(clockUtc: sampleUtc),
        '2026-12-15T02:30:15.042+08:00',
      );
      expect(TimeManila.todayManilaYmd(clockUtc: sampleUtc), '2026-12-15');
    });

    test('computes deterministic calendar days and adds days across month boundaries', () {
      expect(TimeManila.daysBetweenYmd('2026-12-15', '2026-12-30'), 15);
      expect(TimeManila.daysBetweenYmd('2026-12-30', '2026-12-15'), -15);
      expect(TimeManila.daysBetweenYmd('2026-12-15', '2026-12-15'), 0);
      expect(TimeManila.addDaysToYmd('2026-12-20', 15), '2027-01-04');
      expect(
        () => TimeManila.daysBetweenYmd('2026-02-30', '2026-03-01'),
        throwsFormatException,
      );
    });

    test('evaluates monthly dueDay inside cycle windows including year wrap and short Feb', () {
      // Dec 15 -> Dec 30 covers days 15..29; day 30 belongs to next cutoff.
      expect(
        TimeManila.isDueDayInCycleWindow(
          dueDay: 20,
          startYmd: '2026-12-15',
          nextPaydayYmd: '2026-12-30',
        ),
        isTrue,
      );
      expect(
        TimeManila.isDueDayInCycleWindow(
          dueDay: 30,
          startYmd: '2026-12-15',
          nextPaydayYmd: '2026-12-30',
        ),
        isFalse,
      );
      expect(
        TimeManila.isDueDayInCycleWindow(
          dueDay: 5,
          startYmd: '2026-12-15',
          nextPaydayYmd: '2026-12-30',
        ),
        isFalse,
      );

      // Dec 30 -> Jan 15 wraps across year boundary and covers day 30 & day 5.
      expect(
        TimeManila.isDueDayInCycleWindow(
          dueDay: 30,
          startYmd: '2026-12-30',
          nextPaydayYmd: '2027-01-15',
        ),
        isTrue,
      );
      expect(
        TimeManila.isDueDayInCycleWindow(
          dueDay: 5,
          startYmd: '2026-12-30',
          nextPaydayYmd: '2027-01-15',
        ),
        isTrue,
      );

      // Non-leap Feb 15 -> Mar 01 clamps dueDay 31 to Feb 28 cleanly.
      expect(
        TimeManila.isDueDayInCycleWindow(
          dueDay: 31,
          startYmd: '2026-02-15',
          nextPaydayYmd: '2026-03-01',
        ),
        isTrue,
      );
    });
  });
}
