import 'package:earnwell/core/theme/earnwell_theme.dart';
import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:earnwell/features/today/reconcile_balance_sheet.dart';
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

  Future<EarnWellController> makeInitializedController() async {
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
    return controller;
  }

  test('appLockTimeoutMinutes defaults to 5 and persists changes across restart',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = await makeInitializedController();
    expect(first.appLockTimeoutMinutes, 5);

    await first.setAppLockTimeoutMinutes(10);
    expect(first.appLockTimeoutMinutes, 10);

    final second = await makeInitializedController();
    expect(second.appLockTimeoutMinutes, 10);

    await second.setAppLockTimeoutMinutes(0);
    final third = await makeInitializedController();
    expect(third.appLockTimeoutMinutes, 0);
  });

  testWidgets('Reconcile Undo SnackBar has close icon and auto-dismisses',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final controller = await makeInitializedController();
    await controller.completeFastOnboarding(
      currencyCode: 'PHP',
      cadence: PayCadence.semiMonthly,
      cycleLabel: 'Dec Cycle',
      startDate: '2026-12-23',
      nextPaydayDate: '2027-01-07',
      netIncomeCentavos: 1200000,
      bills: const <OnboardingBillDraft>[
        OnboardingBillDraft(name: 'Internet', amountCentavos: 100000),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: EarnWellTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                key: const Key('open-reconcile-test-btn'),
                onPressed: () => showReconcileBalanceSheet(context, controller),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-reconcile-test-btn')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('reconcile-amount-input')),
      '8000',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reconcile-submit-btn')));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.persist, isFalse);
    expect(snackBar.showCloseIcon, isTrue);
    expect(snackBar.duration, const Duration(seconds: 5));

    // Advance past duration so SnackBar dismisses automatically.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
