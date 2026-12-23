import 'package:earnwell/app.dart';
import 'package:earnwell/core/utils/time_manila.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/engine/balance_reconciler.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PaydayCycleModel _jeraldCycle() {
  return const PaydayCycleModel(
    id: 'cycle-jerald',
    userId: 'local_owner',
    cycleLabel: 'Cycle 2026-12-23',
    cadence: PayCadence.semiMonthly,
    startDate: '2026-12-23',
    nextPaydayDate: '2027-02-15', // 54 days from 2026-12-23
    netIncomeCentavos: 1600000, // PHP 16,000
    billsReservedCentavos: 255800, // PHP 2,558
    needsPct: 50,
    wantsPct: 30,
    savingsPct: 20,
    funWantsPct: 100,
    needsBudgetCentavos: 672100, // PHP 6,721.00
    funBudgetCentavos: 403260, // PHP 4,032.60
    bucketBudgetCentavos: 0,
    savingsBudgetCentavos: 268840, // PHP 2,688.40
    unassignedSavingsCentavos: 0,
    rolloverCentavos: 0,
    status: 'active',
    updatedAt: '2026-12-23T08:00:00.000+08:00',
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('TimeManila formatting & AUD-01 HTTPS guard', () {
    test('formats short dates and enforces HTTPS when requireHttps is true', () {
      expect(TimeManila.formatShortYmd('2027-01-07'), 'Jan 7');
      expect(
        TimeManila.formatShortYmd('2027-01-07', includeYear: true),
        'Jan 7, 2027',
      );
      final dt = TimeManila.toDateTime('2026-12-23');
      expect(TimeManila.fromDateTime(dt), '2026-12-23');

      expect(
        () => EarnWellController.validateApiBaseUrl(
          'http://example.com',
          requireHttps: true,
        ),
        throwsArgumentError,
      );
      expect(
        EarnWellController.validateApiBaseUrl(
          'https://earnwell-nu.vercel.app/',
          requireHttps: true,
        ),
        'https://earnwell-nu.vercel.app',
      );
      expect(
        EarnWellController.validateApiBaseUrl(
          'http://127.0.0.1:3111/',
          requireHttps: false,
        ),
        'http://127.0.0.1:3111',
      );
    });
  });

  group('BalanceReconciler totalWallet (pure Dart)', () {
    test('reconciles PHP 10,753.60 down to PHP 8,000.00 proportionally (5,000 Needs + 3,000 Fun)', () {
      final p = BalanceReconciler.preview(
        cycle: _jeraldCycle(),
        todayYmd: '2026-12-23',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 0,
        bucket: ReconcileBucket.totalWallet,
        actualCashOnHandCentavos: 800000,
      );

      expect(p.direction, ReconciliationDirection.missedExpenses);
      expect(p.currentRemainingCentavos, 1075360);
      expect(p.deltaCentavos, 275360);
      expect(p.newNeedsRemainingCentavos, 500000);
      expect(p.newFunRemainingCentavos, 300000);
      expect(p.needsDeltaCentavos + p.funDeltaCentavos, p.deltaCentavos);
      expect(p.previousDailyLimitCentavos, 12446);
      expect(p.newDailyLimitCentavos, 9259); // 500,000 ~/ 54
    });

    test('reconciles totalWallet upward proportionally by needsPct:wantsPct', () {
      final p = BalanceReconciler.preview(
        cycle: _jeraldCycle(),
        todayYmd: '2026-12-23',
        needsSpentBeforeTodayCentavos: 0,
        needsSpentTodayCentavos: 0,
        funSpentInCycleCentavos: 0,
        bucket: ReconcileBucket.totalWallet,
        actualCashOnHandCentavos: 1155360, // +PHP 800 surplus
      );

      expect(p.direction, ReconciliationDirection.surplusBudget);
      expect(p.deltaCentavos, 80000);
      expect(p.needsDeltaCentavos, 50000); // 5/8 of 800
      expect(p.funDeltaCentavos, 30000); // 3/8 of 800
      expect(p.newNeedsRemainingCentavos, 722100);
      expect(p.newFunRemainingCentavos, 433260);
    });
  });

  group('Wave 1 end-to-end UI (Total Cash Reconcile, Edit Cycle, Live Balances, Help Guide)', () {
    late EarnWellDatabase db;
    late BudgetRepository repo;
    late EarnWellController controller;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      db = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
      repo = BudgetRepository(db);
      controller = EarnWellController(
        database: db,
        repository: repo,
        todayYmdProvider: () => '2026-12-23',
      );
      await controller.initialize();
      await controller.completeFastOnboarding(
        currencyCode: 'PHP',
        cadence: PayCadence.semiMonthly,
        cycleLabel: 'Cycle 2026-12-23',
        startDate: '2026-12-23',
        nextPaydayDate: '2027-02-15', // 54 days
        netIncomeCentavos: 1600000,
        bills: const <OnboardingBillDraft>[
          OnboardingBillDraft(name: 'Boarding', amountCentavos: 175000),
          OnboardingBillDraft(name: 'Internet', amountCentavos: 80800),
        ],
      );
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('reconciles total cash to 8000 with 1-tap Undo, edits cycle (54d -> 15d, 70/30/0), and opens ? guide',
        (WidgetTester tester) async {
      await tester.pumpWidget(EarnWellApp(controller: controller));
      await tester.pumpAndSettle();

      // Help button (?) opens plain-English guide sheet.
      await tapVisible(tester, find.byKey(const Key('open-help-btn')));
      expect(find.byKey(const Key('how-it-works-sheet')), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('how-it-works-close-btn')));

      // Today shows Total spendable cash left = P10,753.60.
      expect(
        tester.widget<Text>(find.byKey(const Key('today-total-cash-amount'))).data,
        '₱10,753.60',
      );
      expect(find.text('Until Feb 15, 2027'), findsOneWidget);

      // Reconcile total cash down to 8,000 -> Needs 5,000 + Fun 3,000 = 8,000.
      await tapVisible(tester, find.byKey(const Key('today-reconcile-total-btn')));
      await tester.enterText(
        find.byKey(const Key('reconcile-amount-input')),
        '8000',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('New Needs left: ₱5,000.00'), findsOneWidget);
      expect(find.textContaining('New Fun money: ₱3,000.00'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('reconcile-submit-btn')));

      expect(
        tester.widget<Text>(find.byKey(const Key('today-total-cash-amount'))).data,
        '₱8,000.00',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('today-fun-money-amount'))).data,
        '₱3,000.00',
      );

      // Undo restores both backdated adjustment expenses cleanly.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('today-total-cash-amount'))).data,
        '₱10,753.60',
      );

      // Allocate tab shows live Savings (P0.00, not stale P2,688.40) and Edit button.
      await tapVisible(tester, find.byKey(const Key('nav-allocate')));
      final savingsTile = find.byKey(const Key('allocate-savings-tile'));
      expect(
        find.descendant(of: savingsTile, matching: find.text('₱0.00')),
        findsOneWidget,
      );

      // Edit active cycle: switch 54d -> 15d and set custom peso budgets (leave P2,442 unallocated).
      await tapVisible(tester, find.byKey(const Key('allocate-edit-cycle-btn')));
      await tapVisible(tester, find.byKey(const Key('edit-cycle-days-15')));
      await tester.ensureVisible(find.byKey(const Key('edit-cycle-needs-input')));
      await tester.enterText(
        find.byKey(const Key('edit-cycle-needs-input')),
        '8000',
      );
      await tester.ensureVisible(find.byKey(const Key('edit-cycle-fun-input')));
      await tester.enterText(
        find.byKey(const Key('edit-cycle-fun-input')),
        '3000',
      );
      await tester.ensureVisible(
        find.byKey(const Key('edit-cycle-savings-input')),
      );
      await tester.enterText(
        find.byKey(const Key('edit-cycle-savings-input')),
        '0',
      );
      await tapVisible(tester, find.byKey(const Key('edit-cycle-save-btn')));

      expect(controller.activeCycle!.needsBudgetCentavos, 800000);
      expect(controller.activeCycle!.funBudgetCentavos, 300000);
      expect(controller.activeCycle!.savingsBudgetCentavos, 0);
      expect(controller.budgetGuidance!.unallocatedCentavos, 244200);
      expect(controller.dailySnapshot!.daysRemainingInclusive, 15);
      expect(
        find.descendant(
          of: find.byKey(const Key('allocate-cycle-card')),
          matching: find.textContaining('15 days left'),
        ),
        findsOneWidget,
      );
    });
  });
}
