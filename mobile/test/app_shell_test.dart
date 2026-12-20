import 'package:earnwell/app.dart';
import 'package:earnwell/core/theme/earnwell_theme.dart';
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

  testWidgets('EarnWellApp defaults to dark mode, switches 4 tabs, and opens Quick-Add',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final db = EarnWellDatabase(
      databaseFactory: databaseFactoryFfiNoIsolate,
      dbPath: inMemoryDatabasePath,
    );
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
      cycleLabel: 'Dec 15 Cutoff',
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

    await tester.pumpWidget(EarnWellApp(controller: controller));
    await tester.pumpAndSettle();

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);
    expect(materialApp.darkTheme?.scaffoldBackgroundColor, EarnWellColors.darkBg);

    expect(find.text('Today'), findsWidgets);
    expect(find.text('Allocate'), findsWidgets);
    expect(find.text('Goals'), findsWidgets);
    expect(find.text('Insights'), findsWidgets);
    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '₱400.00',
    );

    // Privacy mask hides amounts immediately.
    await tester.tap(find.byKey(const Key('toggle-hide-amounts')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('today-hero-amount'))).data,
      '••••',
    );
    expect(find.text('₱400.00'), findsNothing);

    // Switch across primary pillars cleanly.
    await tester.tap(find.byKey(const Key('nav-allocate')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('allocate-cycle-card')), findsOneWidget);
    expect(find.text('New payday split'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-goals')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('goals-segment-savings')), findsOneWidget);
    expect(find.text('Emergency Fund'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-insights')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('insights-plan-card')), findsOneWidget);
    expect(find.byKey(const Key('open-settings-btn')), findsOneWidget);

    // Center (+) Quick-Add opens live offline Quick-Add sheet cleanly.
    await tester.tap(find.byKey(const Key('nav-quick-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-add-input')), findsOneWidget);

    await db.close();
  });
}
