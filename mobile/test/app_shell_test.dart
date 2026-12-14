import 'package:earnwell/app.dart';
import 'package:earnwell/core/theme/earnwell_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('EarnWellApp defaults to dark mode, switches 4 tabs, and opens Quick-Add',
      (WidgetTester tester) async {
    await tester.pumpWidget(const EarnWellApp());

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);
    expect(materialApp.darkTheme?.scaffoldBackgroundColor, EarnWellColors.darkBg);

    expect(find.text('Today'), findsWidgets);
    expect(find.text('Allocate'), findsWidgets);
    expect(find.text('Goals'), findsWidgets);
    expect(find.text('Insights'), findsWidgets);
    expect(find.text('₱400.00'), findsOneWidget);

    // Privacy mask hides amounts immediately.
    await tester.tap(find.byKey(const Key('toggle-hide-amounts')));
    await tester.pump();
    expect(find.text('••••'), findsWidgets);
    expect(find.text('₱400.00'), findsNothing);

    // Switch across primary pillars cleanly.
    await tester.tap(find.byKey(const Key('nav-allocate')));
    await tester.pump();
    expect(
      find.text('Payday split wizard, manual bills/loans & payslip deductions'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('nav-goals')));
    await tester.pump();
    expect(
      find.text('Savings ON/OFF auto-rebalance & Bucket List priorities'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('nav-insights')));
    await tester.pump();
    expect(
      find.text('Cycle comparisons, category trends & settings'),
      findsOneWidget,
    );

    // Center (+) Quick-Add opens bottom sheet cleanly.
    await tester.tap(find.byKey(const Key('nav-quick-add')));
    await tester.pumpAndSettle();
    expect(find.text('Quick Add Expense'), findsOneWidget);
  });
}
