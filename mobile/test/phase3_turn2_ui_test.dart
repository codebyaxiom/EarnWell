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

  testWidgets('Allocate tab adds recurring items and applies mid-cycle extra income',
      (WidgetTester tester) async {
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('nav-allocate')));

    // Add Payslip deduction: SSS Loan 1,500 (4 of 12 paid).
    await tapVisible(
      tester,
      find.byKey(const Key('allocate-add-recurring-btn')),
    );
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Payslip deduction'));
    await tester.enterText(
      find.byKey(const Key('recurring-name-input')),
      'SSS Loan',
    );
    await tester.enterText(
      find.byKey(const Key('recurring-amount-input')),
      '1500',
    );
    await tester.enterText(
      find.byKey(const Key('recurring-total-inst-input')),
      '12',
    );
    await tester.enterText(
      find.byKey(const Key('recurring-paid-inst-input')),
      '4',
    );
    await tapVisible(tester, find.byKey(const Key('recurring-save-btn')));

    // Add Manual bill: Internet 1,500.
    await tapVisible(
      tester,
      find.byKey(const Key('allocate-add-recurring-btn')),
    );
    await tester.enterText(
      find.byKey(const Key('recurring-name-input')),
      'Internet',
    );
    await tester.enterText(
      find.byKey(const Key('recurring-amount-input')),
      '1500',
    );
    await tapVisible(tester, find.byKey(const Key('recurring-save-btn')));

    expect(find.text('SSS Loan'), findsOneWidget);
    expect(find.text('4 of 12 paid · 8 left'), findsOneWidget);
    expect(find.text('Internet'), findsOneWidget);

    // Add mid-cycle Extra Income: PHP 3,000 -> 100% Savings.
    await tapVisible(
      tester,
      find.byKey(const Key('allocate-extra-income-btn')),
    );
    await tester.enterText(
      find.byKey(const Key('extra-income-title')),
      'Side gig',
    );
    await tester.enterText(
      find.byKey(const Key('extra-income-amount')),
      '3000',
    );
    await tapVisible(tester, find.byKey(const Key('extra-income-save-btn')));

    expect(controller.activeCycle!.status, 'active');
    expect(controller.activeCycle!.netIncomeCentavos, 2300000);
    expect(controller.totalSavedCentavos, 540000); // 2,400 + 3,000
  });

  testWidgets('Payday Wizard surfaces Deficit Guard, sweeps leftovers, and advances payslip without double-cut',
      (WidgetTester tester) async {
    await controller.saveRecurringItem(
      name: 'SSS Loan',
      itemType: RecurringItemType.salaryDeduction,
      amountCentavos: 150000,
      totalInstallments: 12,
      paidInstallments: 4,
    );

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('nav-allocate')));
    await tapVisible(tester, find.byKey(const Key('allocate-new-payday-btn')));

    // Entering net pay below 8,000 Rent activates Deficit Guard banner.
    await tester.enterText(find.byKey(const Key('payday-net-input')), '500');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('payday-deficit-banner')), findsOneWidget);

    // Entering 20,000 clears Deficit Guard and keeps Sweep to savings ready.
    await tester.enterText(find.byKey(const Key('payday-net-input')), '20000');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('payday-deficit-banner')), findsNothing);
    expect(find.text('Sweep to savings'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('payday-confirm-btn')));

    final sss =
        controller.payslipDeductions.firstWhere((i) => i.name == 'SSS Loan');
    expect(sss.paidInstallments, 5);
    expect(controller.activeCycle!.billsReservedCentavos, 800000);
    expect(controller.activeCycle!.needsBudgetCentavos, 600000);
  });

  testWidgets('Goals Savings tab auto-rebalances ON/OFF toggles, creates custom goal, and records deposits',
      (WidgetTester tester) async {
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('nav-goals')));

    final efGoal = controller.savingsGoals
        .firstWhere((g) => g.goalType == SavingsGoalType.emergency);
    final sinkingGoal = controller.savingsGoals
        .firstWhere((g) => g.goalType == SavingsGoalType.sinking);

    expect(
      tester.widget<Text>(find.byKey(Key('goal-share-${efGoal.id}'))).data,
      'Emergency · 50.0% share',
    );

    // Toggle Sinking Fund OFF -> Emergency rebalances from 50.0% to 71.4%.
    await tapVisible(tester, find.byKey(Key('goal-toggle-${sinkingGoal.id}')));
    expect(
      tester.widget<Text>(find.byKey(Key('goal-share-${efGoal.id}'))).data,
      'Emergency · 71.4% share',
    );

    // Create custom goal "Laptop Fund" with 20,000 target.
    await tapVisible(tester, find.byKey(const Key('goals-add-custom-btn')));
    await tester.enterText(
      find.byKey(const Key('custom-goal-name')),
      'Laptop Fund',
    );
    await tester.enterText(
      find.byKey(const Key('custom-goal-target')),
      '20000',
    );
    await tapVisible(tester, find.byKey(const Key('custom-goal-save')));

    final laptop =
        controller.savingsGoals.firstWhere((g) => g.name == 'Laptop Fund');
    expect(find.text('Laptop Fund'), findsOneWidget);

    // Deposit PHP 500 manually into Laptop Fund.
    await tapVisible(tester, find.byKey(Key('goal-deposit-${laptop.id}')));
    await tester.enterText(
      find.byKey(const Key('savings-move-amount')),
      '500',
    );
    await tapVisible(tester, find.byKey(const Key('savings-move-confirm')));

    final updatedLaptop =
        controller.savingsGoals.firstWhere((g) => g.id == laptop.id);
    expect(updatedLaptop.currentCentavos, 50000);
    expect(find.text('₱500.00'), findsWidgets);
  });

  testWidgets('Goals Bucket List cooling-off, payday funding -> Ready to buy -> Purchased keeps Needs untouched',
      (WidgetTester tester) async {
    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    await tapVisible(tester, find.byKey(const Key('nav-goals')));
    await tapVisible(tester, find.byKey(const Key('goals-segment-bucket')));
    await tapVisible(tester, find.byKey(const Key('goals-add-bucket-btn')));

    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Travel'));
    await tester.enterText(
      find.byKey(const Key('bucket-title-input')),
      'Japan Trip',
    );
    await tester.enterText(
      find.byKey(const Key('bucket-target-input')),
      '1800',
    );
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('bucket-cooloff-switch')))
          .value,
      isTrue,
    );
    await tapVisible(tester, find.byKey(const Key('bucket-save-btn')));

    expect(find.text('Japan Trip'), findsOneWidget);
    expect(find.text('Cooling off: 7d left'), findsOneWidget);

    // Run a payday split (20k net - 8k Rent = 12k -> 1,800 bucket funding -> 100% Ready).
    await tapVisible(tester, find.byKey(const Key('nav-allocate')));
    await tapVisible(tester, find.byKey(const Key('allocate-new-payday-btn')));
    await tapVisible(tester, find.byKey(const Key('payday-confirm-btn')));

    await tapVisible(tester, find.byKey(const Key('nav-goals')));
    await tapVisible(tester, find.byKey(const Key('goals-segment-bucket')));

    expect(find.text('Ready to buy!'), findsOneWidget);
    final tripItem = controller.bucketListItems.single;
    await tapVisible(tester, find.byKey(Key('bucket-buy-${tripItem.id}')));

    // Confirm cooling-off override dialog.
    expect(find.text('Cooling-off reminder'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('bucket-buy-confirm')));

    expect(find.text('Purchased'), findsOneWidget);
    expect(
      controller.bucketListItems.single.status,
      BucketItemStatus.purchased,
    );

    // Verify Needs daily limit remains untouched (PHP 400.00).
    await tapVisible(tester, find.byKey(const Key('nav-today')));
    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱400.00',
    );
  });
}
