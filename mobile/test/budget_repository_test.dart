import 'package:earnwell/data/db/earnwell_database.dart';
import 'package:earnwell/data/repositories/budget_repository.dart';
import 'package:earnwell/domain/engine/quick_entry_parser.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
  });

  group('BudgetRepository offline lifecycle', () {
    late EarnWellDatabase db;
    late BudgetRepository repo;

    setUp(() async {
      db = EarnWellDatabase(
        databaseFactory: databaseFactoryFfiNoIsolate,
        dbPath: inMemoryDatabasePath,
      );
      repo = BudgetRepository(db);
      await db.open();
    });

    tearDown(() async {
      await db.close();
    });

    test('runs full payday -> extra income -> expense + learning -> bucket purchase -> all-goals-OFF cycle', () async {
      // 1. Add payslip deduction (SSS) + manual loan (SPayLater) + bucket list item.
      await repo.upsertRecurringItem(
        name: 'SSS Salary Loan',
        itemType: RecurringItemType.salaryDeduction,
        amountCentavos: 150000,
        totalInstallments: 12,
        paidInstallments: 4,
      );
      await repo.upsertRecurringItem(
        name: 'SPayLater',
        itemType: RecurringItemType.manualLoan,
        amountCentavos: 800000,
        dueDay: 20,
        totalInstallments: 6,
        paidInstallments: 2,
      );
      final headphones = await repo.addBucketListItem(
        title: 'Studio Headphones',
        itemType: BucketItemType.item,
        targetCentavos: 180000, // Exact PHP 1,800 from 1st payday bucket split
        priority: 1,
      );

      // 2. Start Cycle 1: PHP 20,000 Net Pay -> 8,000 manual loan -> 12,000 50/30/20.
      final start1 = await repo.startPaydayCycle(
        cycleLabel: 'Dec 15 Cutoff',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-15',
        nextPaydayDate: '2026-12-30',
        netIncomeCentavos: 2000000,
        nowIso: '2026-12-15T08:00:00.000+08:00',
      );
      expect(start1.cycle.needsBudgetCentavos, 600000);
      expect(start1.cycle.funBudgetCentavos, 180000);
      expect(start1.cycle.bucketBudgetCentavos, 180000);
      expect(start1.cycle.savingsBudgetCentavos, 240000);

      // Verify both payslip & manual loan installments incremented without double-cutting Net Pay.
      final recurringAfter1 = await repo.listRecurringItems();
      final sssAfter1 =
          recurringAfter1.firstWhere((i) => i.name == 'SSS Salary Loan');
      final spayAfter1 = recurringAfter1.firstWhere((i) => i.name == 'SPayLater');
      expect(sssAfter1.paidInstallments, 5);
      expect(sssAfter1.remainingInstallments, 7);
      expect(spayAfter1.paidInstallments, 3);
      expect(spayAfter1.remainingInstallments, 3);

      // Verify Bucket List item reached 'ready' and Savings goals updated atomically.
      final bucketAfter1 = await repo.listBucketListItems();
      expect(bucketAfter1.single.id, headphones.id);
      expect(bucketAfter1.single.status, BucketItemStatus.ready);
      expect(bucketAfter1.single.fundedCentavos, 180000);

      final goalsAfter1 = await repo.listSavingsGoals();
      final totalSaved1 =
          goalsAfter1.fold<int>(0, (sum, g) => sum + g.currentCentavos);
      expect(totalSaved1, 240000);

      // 3. Add mid-cycle extra income (PHP 3,000 -> 100% Savings).
      final extraRes = await repo.addExtraIncome(
        cycleId: start1.cycle.id,
        title: 'Tutoring Side Gig',
        amountCentavos: 300000,
        mode: ExtraIncomeMode.savingsOnly,
        nowIso: '2026-12-15T11:00:00.000+08:00',
      );
      expect(extraRes.cycle.status, 'active');
      expect(extraRes.cycle.netIncomeCentavos, 2300000);
      expect(extraRes.cycle.savingsBudgetCentavos, 540000);

      // 4. Parse & log Day 1 expense + learn custom keyword rule, check Day 1 & Day 2 limits.
      final parsedUnknown = QuickEntryParser.parse(
        'karinderia 260',
        rules: await repo.listKeywordRules(),
      );
      expect(parsedUnknown.suggestedLearnKeyword, 'karinderia');

      await repo.logExpense(
        cycleId: start1.cycle.id,
        bucket: ExpenseBucket.needs,
        category: 'Food',
        amountCentavos: parsedUnknown.amountCentavos,
        note: parsedUnknown.note,
        spentAtIso: '2026-12-15T12:30:00.000+08:00',
        learnKeyword: parsedUnknown.suggestedLearnKeyword,
        nowIso: '2026-12-15T12:30:00.000+08:00',
      );

      final snapDay1 = await repo.getDailySpendableSnapshot(
        todayYmd: '2026-12-15',
      );
      expect(snapDay1!.dailyLimitCentavos, 40000);
      expect(snapDay1.remainingTodayCentavos, 14000);

      final snapDay2 = await repo.getDailySpendableSnapshot(
        todayYmd: '2026-12-16',
      );
      expect(snapDay2!.dailyLimitCentavos, 41000); // Roll-forward from Day 1!

      // Verify learned keyword now auto-matches.
      final parsedLearned = QuickEntryParser.parse(
        'karinderia 120',
        rules: await repo.listKeywordRules(),
      );
      expect(parsedLearned.matchedKeyword, 'karinderia');
      expect(parsedLearned.category, 'Food');

      // 5. Mark ready Bucket List item purchased without altering Needs daily spendable.
      await repo.logExpense(
        cycleId: start1.cycle.id,
        bucket: ExpenseBucket.bucketList,
        category: 'Bucket List',
        note: headphones.title,
        bucketListItemId: headphones.id,
        amountCentavos: headphones.targetCentavos,
        spentAtIso: '2026-12-16T10:00:00.000+08:00',
        nowIso: '2026-12-16T10:00:00.000+08:00',
      );
      final bucketAfterBuy = await repo.listBucketListItems();
      expect(bucketAfterBuy.single.status, BucketItemStatus.purchased);

      final snapDay2AfterBuy = await repo.getDailySpendableSnapshot(
        todayYmd: '2026-12-16',
      );
      expect(snapDay2AfterBuy!.dailyLimitCentavos, 41000);

      // 6. Toggle ALL savings goals OFF and start Cycle 2 sweeping Cycle 1 leftovers.
      for (final g in goalsAfter1) {
        await repo.toggleSavingsGoal(g.id, isActive: false);
      }

      // Cycle 1 leftover Needs = 600,000 - 26,000 = 574,000; Fun = 180,000. Total sweep = 754,000.
      final start2 = await repo.startPaydayCycle(
        cycleLabel: 'Dec 30 Cutoff',
        cadence: PayCadence.semiMonthly,
        startDate: '2026-12-30',
        nextPaydayDate: '2027-01-15',
        netIncomeCentavos: 2000000,
        leftoverStrategy: LeftoverStrategy.sweepToSavings,
        nowIso: '2026-12-30T08:00:00.000+08:00',
      );

      // Cycle 2 payday savings = 240,000 + sweep = 754,000 -> total unassigned = 994,000.
      expect(start2.cycle.unassignedSavingsCentavos, 994000);

      final txList = await repo.listSavingsTransactions();
      final unassignedSum = txList
          .where((row) => row['goal_id'] == null)
          .fold<int>(0, (sum, row) => sum + (row['amount_centavos']! as int));
      expect(unassignedSum, 994000);
    });
  });
}
