import 'package:earnwell/app.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/engine/budget_guidance.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('BudgetGuidance (pure Dart)', () {
    test('computes advisory 50/30/20 margins, unallocated, and over-allocated safely', () {
      final unalloc = BudgetGuidance.forAvailable(
        availableAfterBillsCentavos: 1345000, // PHP 13,450
        needsCentavos: 0,
        funCentavos: 0,
        savingsCentavos: 0,
      );
      expect(unalloc.suggestedNeedsCentavos, 672500); // 50%
      expect(unalloc.suggestedFunCentavos, 403500); // 30%
      expect(unalloc.suggestedSavingsCentavos, 269000); // 20%
      expect(unalloc.unallocatedCentavos, 1345000);
      expect(unalloc.overAllocatedCentavos, 0);

      final partial = BudgetGuidance.forAvailable(
        availableAfterBillsCentavos: 1345000,
        needsCentavos: 800000,
        funCentavos: 200000,
        savingsCentavos: 0,
      );
      expect(partial.allocatedCentavos, 1000000);
      expect(partial.unallocatedCentavos, 345000);
      expect(partial.overAllocatedCentavos, 0);

      final over = BudgetGuidance.forAvailable(
        availableAfterBillsCentavos: 1000000,
        needsCentavos: 700000,
        funCentavos: 400000,
      );
      expect(over.unallocatedCentavos, 0);
      expect(over.overAllocatedCentavos, 100000);
      expect(BudgetGuidance.marginRatio(800000, 672500), 1.0);
    });
  });

  testWidgets('Payday starts unallocated with 50/30/20 guide only, and + Assign allocates user-chosen pesos',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final db = EarnWellDatabase(
      databaseFactory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
    );
    addTearDown(db.close);
    final repo = BudgetRepository(db);
    final controller = EarnWellController(
      database: db,
      repository: repo,
      todayYmdProvider: () => '2026-12-23',
    );
    await controller.initialize();
    await controller.completeFastOnboarding(
      currencyCode: 'PHP',
      cadence: PayCadence.semiMonthly,
      cycleLabel: 'Initial',
      startDate: '2026-12-23',
      nextPaydayDate: '2027-01-07', // 15 days
      netIncomeCentavos: 1600000,
      bills: const <OnboardingBillDraft>[
        OnboardingBillDraft(name: 'Boarding', amountCentavos: 175000),
        OnboardingBillDraft(name: 'Internet', amountCentavos: 80000),
      ],
    );

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    // Start a brand-new payday WITHOUT applying 50/30/20 (boxes start blank -> 0).
    await tapVisible(find.byKey(const Key('nav-allocate')));
    await tapVisible(find.byKey(const Key('allocate-new-payday-btn')));
    expect(find.byKey(const Key('payday-available-summary')), findsOneWidget);
    expect(find.byKey(const Key('payday-guide-needs-chip')), findsOneWidget);
    expect(find.byKey(const Key('payday-guide-fun-chip')), findsOneWidget);
    expect(find.byKey(const Key('payday-guide-savings-chip')), findsOneWidget);
    await tapVisible(find.byKey(const Key('payday-confirm-btn')));

    expect(controller.activeCycle!.needsBudgetCentavos, 0);
    expect(controller.activeCycle!.funBudgetCentavos, 0);
    expect(controller.activeCycle!.savingsBudgetCentavos, 0);
    expect(controller.budgetGuidance!.unallocatedCentavos, 1345000);
    expect(find.byKey(const Key('allocate-unallocated-card')), findsOneWidget);

    // Assign PHP 8,000 to Needs via + Assign sheet.
    await tapVisible(find.byKey(const Key('allocate-assign-cash-btn')));
    await tester.enterText(find.byKey(const Key('assign-amount-input')), '8000');
    await tapVisible(find.byKey(const Key('assign-confirm-btn')));

    expect(controller.activeCycle!.needsBudgetCentavos, 800000);
    expect(controller.budgetGuidance!.unallocatedCentavos, 545000);

    // Assign PHP 2,000 to Fun money -> PHP 3,450 remains available to budget.
    await tapVisible(find.byKey(const Key('allocate-assign-cash-btn')));
    await tapVisible(find.byKey(const Key('assign-target-fun')));
    await tester.enterText(find.byKey(const Key('assign-amount-input')), '2000');
    await tapVisible(find.byKey(const Key('assign-confirm-btn')));

    expect(controller.activeCycle!.funBudgetCentavos, 200000);
    expect(controller.budgetGuidance!.unallocatedCentavos, 345000);

    // Verify Today shows updated daily limit (8,000 / 15 = 533.33) and unassigned note.
    await tapVisible(find.byKey(const Key('nav-today')));
    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱533.33',
    );
    expect(
      find.textContaining('Plus ₱3,450.00 unassigned in Allocate'),
      findsOneWidget,
    );
  });
}
