import 'package:earnwell/app.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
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
      todayYmdProvider: () => '2026-12-15',
    );
    await controller.initialize();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedOnboardedCycle() async {
    await controller.completeFastOnboarding(
      currencyCode: 'PHP',
      cadence: PayCadence.semiMonthly,
      cycleLabel: 'Cycle 2026-12-15',
      startDate: '2026-12-15',
      nextPaydayDate: '2026-12-30',
      netIncomeCentavos: 2000000,
      bills: const <OnboardingBillDraft>[
        OnboardingBillDraft(
          name: 'Rent',
          amountCentavos: 800000,
        ),
      ],
    );
  }

  testWidgets('Fast Onboarding -> live preview -> Today screen -> See the math -> Mark paid',
      (WidgetTester tester) async {
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Step 1 of 2'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('onboarding-net-pay')),
      '20000',
    );
    await tester.ensureVisible(find.byKey(const Key('onboarding-next')));
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();

    expect(find.text('Step 2 of 2'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('onboarding-bill-name')),
      'Rent',
    );
    await tester.enterText(
      find.byKey(const Key('onboarding-bill-amount')),
      '8000',
    );
    await tester.ensureVisible(find.byKey(const Key('onboarding-add-bill')));
    await tester.tap(find.byKey(const Key('onboarding-add-bill')));
    await tester.pumpAndSettle();

    expect(find.text('₱400.00 / day'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('onboarding-submit')));
    await tester.tap(find.byKey(const Key('onboarding-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('today-hero-card')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('today-hero-amount')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱400.00',
    );
    await tester.scrollUntilVisible(
      find.text('Rent'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Rent'), findsOneWidget);

    // Expand "See the math" breakdown.
    await tester.scrollUntilVisible(
      find.byKey(const Key('today-see-math-toggle')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('today-see-math-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Needs budget'), findsOneWidget);
    expect(find.text('₱6,000.00'), findsNWidgets(2));

    // Mark Rent paid on Due-Soon strip.
    final rentBill = controller.unpaidManualBillsInCycle.single;
    final markPaidFinder = find.byKey(Key('mark-paid-${rentBill.id}'));
    await tester.scrollUntilVisible(
      markPaidFinder,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(markPaidFinder);
    await tester.pumpAndSettle();

    expect(controller.unpaidManualBillsInCycle, isEmpty);
    expect(find.text('Marked Rent paid'), findsOneWidget);
  });

  testWidgets('Quick-Add offline parser logs Jollibee 180 and updates Today spendable',
      (WidgetTester tester) async {
    await seedOnboardedCycle();
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav-quick-add')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('quick-add-input')),
      'jollibee 180',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quick-add-confirm-strip')), findsOneWidget);
    expect(find.text('₱180.00'), findsOneWidget);
    expect(find.text('Save ₱180.00 expense'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('quick-add-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-add-save')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱220.00',
    );
    await tester.scrollUntilVisible(
      find.text('Jollibee'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Jollibee'), findsOneWidget);
  });

  testWidgets('Quick-Add learns unknown keyword rule into SQLite when category is selected',
      (WidgetTester tester) async {
    await seedOnboardedCycle();
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('nav-quick-add')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('quick-add-input')),
      'kwek 50',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quick-add-learn-toggle')), findsOneWidget);
    final foodChip = find.widgetWithText(ChoiceChip, 'Food');
    await tester.ensureVisible(foodChip);
    await tester.pumpAndSettle();
    await tester.tap(foodChip);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('quick-add-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-add-save')));
    await tester.pumpAndSettle();

    final rules = await repo.listKeywordRules();
    final learned = rules.where((r) => r.keyword == 'kwek').toList();
    expect(learned, hasLength(1));
    expect(learned.single.category, 'Food');
    expect(learned.single.bucket, ExpenseBucket.needs);
  });

  testWidgets('Expense soft-delete updates Today and Undo SnackBar restores cleanly',
      (WidgetTester tester) async {
    await seedOnboardedCycle();
    await controller.logQuickExpense(
      bucket: ExpenseBucket.needs,
      category: 'Food',
      amountCentavos: 18000,
      note: 'Jollibee',
    );

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱220.00',
    );
    await tester.scrollUntilVisible(
      find.text('Jollibee'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Jollibee'), findsOneWidget);

    final expense = controller.todayExpenses.single;
    final deleteFinder = find.byKey(Key('delete-expense-${expense.id}'));
    await tester.ensureVisible(deleteFinder);
    await tester.pumpAndSettle();
    await tester.tap(deleteFinder);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('today-hero-amount')),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱400.00',
    );
    expect(find.text('Jollibee'), findsNothing);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱220.00',
    );
    await tester.scrollUntilVisible(
      find.text('Jollibee'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Jollibee'), findsOneWidget);
  });

  testWidgets('TodayScreen displays Deficit Guard banner and Net pay vs Bills in See the math',
      (WidgetTester tester) async {
    await controller.completeFastOnboarding(
      currencyCode: 'PHP',
      cadence: PayCadence.monthly,
      cycleLabel: 'Cycle 2026-12-17',
      startDate: '2026-12-17',
      nextPaydayDate: '2027-01-16',
      netIncomeCentavos: 500000, // PHP 5,000 net pay
      bills: const <OnboardingBillDraft>[
        OnboardingBillDraft(
          name: 'Rent',
          amountCentavos: 400000,
        ),
        OnboardingBillDraft(
          name: 'Internet',
          amountCentavos: 250000,
          itemType: RecurringItemType.manualLoan,
        ),
      ],
    );

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('today-deficit-banner')), findsOneWidget);
    expect(find.text('Bills exceed net pay by ₱1,500.00'), findsOneWidget);

    await tester.tap(find.byKey(const Key('today-see-math-toggle')));
    await tester.pumpAndSettle();

    expect(find.text('Salary received'), findsOneWidget);
    expect(find.text('₱5,000.00'), findsOneWidget);
    expect(find.text('Bills set aside'), findsOneWidget);
    expect(find.text('₱6,500.00'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Monthly loan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Monthly loan'), findsOneWidget);
  });
}
