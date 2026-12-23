import 'package:earnwell/core/theme/earnwell_theme.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/features/allocate/allocate_screen.dart';
import 'package:earnwell/state/earnwell_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('editing a recurring loan preserves recurring_payments history (no cascade wipe)', () async {
    final db = EarnWellDatabase(
      databaseFactory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
    );
    await db.open();
    addTearDown(db.close);
    final repo = BudgetRepository(db);

    final loan = await repo.upsertRecurringItem(
      name: 'SPayLater',
      itemType: RecurringItemType.manualLoan,
      amountCentavos: 200000,
      dueDay: 15,
      totalInstallments: 6,
      paidInstallments: 1,
      nowIso: '2026-12-15T08:00:00.000+08:00',
    );
    final start = await repo.startPaydayCycle(
      cycleLabel: 'Dec 15',
      cadence: PayCadence.semiMonthly,
      startDate: '2026-12-15',
      nextPaydayDate: '2026-12-30',
      netIncomeCentavos: 2000000,
      confirmedManualBillsAndLoans: <RecurringItemModel>[loan],
      markManualBillsPaidOnStart: true,
      nowIso: '2026-12-15T08:00:00.000+08:00',
    );

    final paymentsBefore = await repo.listRecurringPaymentsForItem(loan.id);
    expect(paymentsBefore.length, 1);

    // Edit loan amount (variable monthly statement) and keep existing payment history intact.
    final updated = await repo.upsertRecurringItem(
      id: loan.id,
      name: 'SPayLater',
      itemType: RecurringItemType.manualLoan,
      amountCentavos: 245050,
      dueDay: 15,
      totalInstallments: 6,
      paidInstallments: 2,
      nowIso: '2026-12-20T09:00:00.000+08:00',
    );
    expect(updated.amountCentavos, 245050);

    final paymentsAfter = await repo.listRecurringPaymentsForItem(loan.id);
    expect(paymentsAfter.length, 1);
    expect(paymentsAfter.first.id, paymentsBefore.first.id);
    expect(
      (await repo.listPaidRecurringItemIdsForCycle(start.cycle.id))
          .contains(loan.id),
      isTrue,
    );

    // Raising paidInstallments to equal totalInstallments marks loan paid off.
    final paidOff = await repo.upsertRecurringItem(
      id: loan.id,
      name: 'SPayLater',
      itemType: RecurringItemType.manualLoan,
      amountCentavos: 245050,
      dueDay: 15,
      totalInstallments: 6,
      paidInstallments: 6,
      nowIso: '2026-12-21T09:00:00.000+08:00',
    );
    expect(paidOff.isActive, isFalse);
  });

  testWidgets('AllocateScreen edits monthly loan amount and flexible loan principal cleanly', (tester) async {
    final db = EarnWellDatabase(
      databaseFactory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
    );
    await db.open();
    addTearDown(db.close);
    final repo = BudgetRepository(db);
    final controller = EarnWellController(
      database: db,
      repository: repo,
      todayYmdProvider: () => '2026-12-15',
    );
    await controller.initialize();
    await controller.completeFastOnboarding(
      currencyCode: 'PHP',
      cadence: PayCadence.semiMonthly,
      cycleLabel: 'Dec 15',
      startDate: '2026-12-15',
      nextPaydayDate: '2026-12-30',
      netIncomeCentavos: 2000000,
      bills: const <OnboardingBillDraft>[],
    );

    await controller.saveRecurringItem(
      name: 'SPayLater',
      itemType: RecurringItemType.manualLoan,
      amountCentavos: 200000,
      dueDay: 15,
      totalInstallments: 6,
      paidInstallments: 1,
    );
    await controller.saveRecurringItem(
      name: 'Mom',
      itemType: RecurringItemType.flexibleLoan,
      amountCentavos: 0,
      billingFrequency: BillingFrequency.flexible,
      principalCentavos: 500000,
      paidCentavos: 100000,
    );

    final monthlyLoan = controller.manualBillsAndLoans.single;
    final flexLoan = controller.flexibleLoans.single;

    await tester.pumpWidget(
      MaterialApp(
        theme: EarnWellTheme.dark(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, __) => AllocateScreen(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₱2,000.00'), findsOneWidget);

    // Edit monthly loan amount from 2000 -> 2450.50.
    await tester.tap(find.byKey(Key('edit-recurring-${monthlyLoan.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Edit bill, loan, or deduction'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('recurring-amount-input')),
      '2450.50',
    );
    final saveBtn = find.byKey(const Key('recurring-save-btn'));
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(find.text('₱2,450.50'), findsOneWidget);
    expect(controller.manualBillsAndLoans.single.amountCentavos, 245050);

    // Edit flexible loan principal from 5000 -> 7500.
    final flexEditBtn = find.byKey(Key('edit-recurring-${flexLoan.id}'));
    await tester.ensureVisible(flexEditBtn);
    await tester.tap(flexEditBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('recurring-principal-input')),
      '7500',
    );
    final saveBtn2 = find.byKey(const Key('recurring-save-btn'));
    await tester.ensureVisible(saveBtn2);
    await tester.tap(saveBtn2);
    await tester.pumpAndSettle();

    expect(find.text('₱6,500.00 left'), findsOneWidget);
    expect(controller.flexibleLoans.single.principalCentavos, 750000);
    expect(controller.flexibleLoans.single.paidCentavos, 100000);
  });
}
