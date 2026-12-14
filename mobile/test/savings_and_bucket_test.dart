import 'package:earnwell/domain/engine/bucket_list_allocator.dart';
import 'package:earnwell/domain/engine/savings_rebalancer.dart';
import 'package:earnwell/domain/models/budget_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const now = '2026-12-14T10:00:00.000+08:00';

  SavingsGoalModel makeGoal({
    required String id,
    required String name,
    SavingsGoalType type = SavingsGoalType.custom,
    int? target,
    int current = 0,
    int weight = 50,
    bool isActive = true,
    int sortOrder = 1,
  }) {
    return SavingsGoalModel(
      id: id,
      userId: 'local_owner',
      name: name,
      goalType: type,
      targetCentavos: target,
      currentCentavos: current,
      allocationWeight: weight,
      isActive: isActive,
      sortOrder: sortOrder,
      updatedAt: now,
    );
  }

  group('SavingsRebalancer', () {
    test('ON/OFF toggle auto-rebalances remaining active shares to 10000 bps', () {
      final goals = <SavingsGoalModel>[
        makeGoal(id: 'g1', name: 'Emergency Fund', weight: 50, sortOrder: 1),
        makeGoal(id: 'g2', name: 'Sinking Fund', weight: 30, sortOrder: 2),
        makeGoal(id: 'g3', name: 'Long-Term', weight: 20, sortOrder: 3),
      ];

      final initialShares = SavingsRebalancer.previewShares(goals);
      expect(
        initialShares.fold<int>(0, (s, p) => s + p.effectiveBasisPoints),
        10000,
      );
      expect(initialShares[0].effectiveBasisPoints, 5000);
      expect(initialShares[1].effectiveBasisPoints, 3000);
      expect(initialShares[2].effectiveBasisPoints, 2000);

      // Toggle Sinking Fund OFF -> 50 / 20 rebalances to ~71.43% / ~28.57%.
      final toggled = <SavingsGoalModel>[
        goals[0],
        goals[1].copyWith(isActive: false),
        goals[2],
      ];
      final rebalanced = SavingsRebalancer.previewShares(toggled);
      expect(rebalanced[1].effectiveBasisPoints, 0);
      expect(rebalanced[0].effectiveBasisPoints, 7143);
      expect(rebalanced[2].effectiveBasisPoints, 2857);
      expect(
        rebalanced.fold<int>(0, (s, p) => s + p.effectiveBasisPoints),
        10000,
      );

      // Equal fallback when all active weights are 0.
      final zeroWeights = <SavingsGoalModel>[
        goals[0].copyWith(allocationWeight: 0),
        goals[1].copyWith(allocationWeight: 0),
      ];
      final equalShares = SavingsRebalancer.previewShares(zeroWeights);
      expect(equalShares[0].effectiveBasisPoints, 5000);
      expect(equalShares[1].effectiveBasisPoints, 5000);
    });

    test('spills cap excess proportionally to remaining active goals', () {
      final goals = <SavingsGoalModel>[
        makeGoal(
          id: 'g1',
          name: 'Emergency Fund',
          type: SavingsGoalType.emergency,
          target: 100000, // PHP 1,000 target
          current: 50000, // Needs only PHP 500 (50,000 centavos)
          weight: 50,
          sortOrder: 1,
        ),
        makeGoal(
          id: 'g2',
          name: 'Sinking Fund',
          type: SavingsGoalType.sinking,
          weight: 30,
          sortOrder: 2,
        ),
        makeGoal(
          id: 'g3',
          name: 'Long-Term',
          type: SavingsGoalType.investment,
          weight: 20,
          sortOrder: 3,
        ),
      ];

      // Allocate PHP 2,400 (240,000 centavos):
      // g1 caps at +50,000; remaining 190,000 splits 30:20 (114,000 : 76,000).
      final result = SavingsRebalancer.allocate(
        amountCentavos: 240000,
        goals: goals,
      );

      expect(result.unassignedSavingsCentavos, 0);
      expect(result.totalAllocatedCentavos, 240000);
      expect(result.grants.length, 3);

      final g1Grant = result.grants.firstWhere((g) => g.goalId == 'g1');
      final g2Grant = result.grants.firstWhere((g) => g.goalId == 'g2');
      final g3Grant = result.grants.firstWhere((g) => g.goalId == 'g3');

      expect(g1Grant.amountCentavos, 50000);
      expect(g1Grant.newCentavos, 100000);
      expect(g1Grant.reachedTarget, isTrue);

      expect(g2Grant.amountCentavos, 114000);
      expect(g3Grant.amountCentavos, 76000);
    });

    test('routes 100% to unassignedSavingsCentavos when all goals are OFF or full', () {
      final allOff = <SavingsGoalModel>[
        makeGoal(id: 'g1', name: 'Emergency Fund', isActive: false, sortOrder: 1),
        makeGoal(id: 'g2', name: 'Sinking Fund', isActive: false, sortOrder: 2),
      ];
      final offResult = SavingsRebalancer.allocate(
        amountCentavos: 240000,
        goals: allOff,
      );
      expect(offResult.grants, isEmpty);
      expect(offResult.totalAllocatedCentavos, 0);
      expect(offResult.unassignedSavingsCentavos, 240000);

      final allFull = <SavingsGoalModel>[
        makeGoal(
          id: 'g1',
          name: 'Emergency Fund',
          target: 50000,
          current: 50000,
          isActive: true,
        ),
      ];
      final fullResult = SavingsRebalancer.allocate(
        amountCentavos: 125000,
        goals: allFull,
      );
      expect(fullResult.grants, isEmpty);
      expect(fullResult.unassignedSavingsCentavos, 125000);
    });

    test('computes Emergency Fund 3-6 month target and Sinking Fund per-payday', () {
      expect(
        SavingsRebalancer.suggestEmergencyFundTarget(
          monthlyNeedsAndBillsCentavos: 2000000,
          months: 6,
        ),
        12000000,
      );
      // Remaining 10,000 centavos across 3 paydays -> ceiling 3,334 centavos.
      expect(
        SavingsRebalancer.sinkingFundPerPayday(
          targetCentavos: 25000,
          currentCentavos: 15000,
          paydaysRemaining: 3,
        ),
        3334,
      );
      expect(
        SavingsRebalancer.sinkingFundPerPayday(
          targetCentavos: 25000,
          currentCentavos: 25000,
          paydaysRemaining: 3,
        ),
        0,
      );
    });
  });

  group('BucketListAllocator', () {
    test('fills items by priority waterfall, marks ready, and spills overflow', () {
      final items = <BucketListItemModel>[
        BucketListItemModel(
          id: 'b2',
          userId: 'local_owner',
          title: 'Baguio Trip',
          itemType: BucketItemType.travel,
          targetCentavos: 300000,
          fundedCentavos: 0,
          priority: 2,
          updatedAt: now,
        ),
        BucketListItemModel(
          id: 'b1',
          userId: 'local_owner',
          title: 'Mechanical Keyboard',
          itemType: BucketItemType.item,
          targetCentavos: 150000,
          fundedCentavos: 50000, // Needs 100,000
          priority: 1,
          updatedAt: now,
        ),
      ];

      // Allocate 180,000 -> b1 takes 100,000 (ready), b2 takes 80,000.
      final partial = BucketListAllocator.allocate(
        amountCentavos: 180000,
        items: items,
      );
      expect(partial.overflowCentavos, 0);
      expect(partial.totalAllocatedCentavos, 180000);
      expect(partial.grants[0].itemId, 'b1');
      expect(partial.grants[0].amountCentavos, 100000);
      expect(partial.grants[0].reachedReady, isTrue);
      expect(partial.grants[1].itemId, 'b2');
      expect(partial.grants[1].amountCentavos, 80000);
      expect(partial.grants[1].reachedReady, isFalse);

      // Allocate 500,000 -> b1 takes 100,000, b2 takes 300,000, overflow 100,000.
      final capped = BucketListAllocator.allocate(
        amountCentavos: 500000,
        items: items,
      );
      expect(capped.totalAllocatedCentavos, 400000);
      expect(capped.overflowCentavos, 100000);
      expect(capped.grants.every((g) => g.reachedReady), isTrue);
    });

    test('evaluates 7-day cooling-off countdown and expiry cleanly', () {
      final item = BucketListItemModel(
        id: 'b1',
        userId: 'local_owner',
        title: 'Gaming Monitor',
        itemType: BucketItemType.item,
        targetCentavos: 900000,
        coolingOffUntil: '2026-12-21',
        updatedAt: now,
      );

      expect(
        BucketListAllocator.coolingOffDaysRemaining(
          item,
          todayYmd: '2026-12-14',
        ),
        7,
      );
      expect(
        BucketListAllocator.isInCoolingOff(item, todayYmd: '2026-12-14'),
        isTrue,
      );
      expect(
        BucketListAllocator.coolingOffDaysRemaining(
          item,
          todayYmd: '2026-12-21',
        ),
        0,
      );
      expect(
        BucketListAllocator.isInCoolingOff(item, todayYmd: '2026-12-22'),
        isFalse,
      );
    });
  });
}
