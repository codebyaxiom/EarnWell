import 'dart:math';

import '../models/budget_models.dart';

class SavingsSharePreview {
  const SavingsSharePreview({
    required this.goalId,
    required this.goalName,
    required this.isActive,
    required this.isFull,
    required this.effectiveBasisPoints,
  });

  final String goalId;
  final String goalName;
  final bool isActive;
  final bool isFull;

  /// Effective share out of 10000 basis points (e.g. 5000 = 50.00%).
  final int effectiveBasisPoints;
}

class SavingsGoalGrant {
  const SavingsGoalGrant({
    required this.goalId,
    required this.goalName,
    required this.amountCentavos,
    required this.previousCentavos,
    required this.newCentavos,
    required this.reachedTarget,
  });

  final String goalId;
  final String goalName;
  final int amountCentavos;
  final int previousCentavos;
  final int newCentavos;
  final bool reachedTarget;
}

class SavingsAllocationResult {
  const SavingsAllocationResult({
    required this.totalRequestedCentavos,
    required this.grants,
    required this.unassignedSavingsCentavos,
    required this.totalAllocatedCentavos,
  });

  final int totalRequestedCentavos;
  final List<SavingsGoalGrant> grants;
  final int unassignedSavingsCentavos;
  final int totalAllocatedCentavos;
}

/// Deterministic integer-centavo savings rebalancer and goal calculator.
abstract final class SavingsRebalancer {
  /// Computes live percentage shares (in basis points summing to 10000) across
  /// active, non-full goals. Inactive or already-full goals receive 0 bps.
  static List<SavingsSharePreview> previewShares(List<SavingsGoalModel> goals) {
    final eligible = goals
        .where((g) => g.deletedAt == null && g.isActive && !g.isFull)
        .toList();

    final bpsById = <String, int>{};
    if (eligible.isNotEmpty) {
      final rawTotalWeight = eligible.fold<int>(
        0,
        (sum, g) => sum + max(0, g.allocationWeight),
      );
      final useEqualFallback = rawTotalWeight <= 0;
      final totalWeight = useEqualFallback ? eligible.length : rawTotalWeight;

      final ordered = List<SavingsGoalModel>.from(eligible)
        ..sort((a, b) {
          final wa = useEqualFallback ? 1 : max(0, a.allocationWeight);
          final wb = useEqualFallback ? 1 : max(0, b.allocationWeight);
          final weightCmp = wb.compareTo(wa);
          if (weightCmp != 0) return weightCmp;
          final sortCmp = a.sortOrder.compareTo(b.sortOrder);
          if (sortCmp != 0) return sortCmp;
          return a.id.compareTo(b.id);
        });

      var allocatedBps = 0;
      for (final g in ordered) {
        final weight = useEqualFallback ? 1 : max(0, g.allocationWeight);
        final share = (10000 * weight) ~/ totalWeight;
        bpsById[g.id] = share;
        allocatedBps += share;
      }

      var remainderBps = 10000 - allocatedBps;
      var idx = 0;
      while (remainderBps > 0 && ordered.isNotEmpty) {
        final targetId = ordered[idx % ordered.length].id;
        bpsById[targetId] = (bpsById[targetId] ?? 0) + 1;
        remainderBps--;
        idx++;
      }
    }

    return goals
        .where((g) => g.deletedAt == null)
        .map(
          (g) => SavingsSharePreview(
            goalId: g.id,
            goalName: g.name,
            isActive: g.isActive,
            isFull: g.isFull,
            effectiveBasisPoints: bpsById[g.id] ?? 0,
          ),
        )
        .toList();
  }

  /// Allocates [amountCentavos] across active [goals] via iterative
  /// water-filling with cap spillover. Unabsorbable funds (when all goals are
  /// OFF or 100% full) route to [SavingsAllocationResult.unassignedSavingsCentavos].
  static SavingsAllocationResult allocate({
    required int amountCentavos,
    required List<SavingsGoalModel> goals,
  }) {
    if (amountCentavos < 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Cannot allocate negative savings amount.',
      );
    }
    if (amountCentavos == 0) {
      return const SavingsAllocationResult(
        totalRequestedCentavos: 0,
        grants: <SavingsGoalGrant>[],
        unassignedSavingsCentavos: 0,
        totalAllocatedCentavos: 0,
      );
    }

    final activeGoals = goals.where((g) => g.deletedAt == null).toList()
      ..sort((a, b) {
        final sortCmp = a.sortOrder.compareTo(b.sortOrder);
        return sortCmp != 0 ? sortCmp : a.id.compareTo(b.id);
      });

    final currentById = <String, int>{
      for (final g in activeGoals) g.id: g.currentCentavos,
    };
    final grantsById = <String, int>{
      for (final g in activeGoals) g.id: 0,
    };

    var remaining = amountCentavos;
    while (remaining > 0) {
      final eligible = activeGoals.where((g) {
        if (!g.isActive) return false;
        final target = g.targetCentavos;
        if (target == null) return true;
        return currentById[g.id]! < target;
      }).toList();

      if (eligible.isEmpty) {
        break;
      }

      final rawWeightSum = eligible.fold<int>(
        0,
        (sum, g) => sum + max(0, g.allocationWeight),
      );
      final useEqualFallback = rawWeightSum <= 0;
      final totalWeight = useEqualFallback ? eligible.length : rawWeightSum;

      final ordered = List<SavingsGoalModel>.from(eligible)
        ..sort((a, b) {
          final wa = useEqualFallback ? 1 : max(0, a.allocationWeight);
          final wb = useEqualFallback ? 1 : max(0, b.allocationWeight);
          final weightCmp = wb.compareTo(wa);
          if (weightCmp != 0) return weightCmp;
          final sortCmp = a.sortOrder.compareTo(b.sortOrder);
          if (sortCmp != 0) return sortCmp;
          return a.id.compareTo(b.id);
        });

      final provisional = <String, int>{};
      var provisionalSum = 0;
      for (final g in ordered) {
        final w = useEqualFallback ? 1 : max(0, g.allocationWeight);
        final share = (remaining * w) ~/ totalWeight;
        provisional[g.id] = share;
        provisionalSum += share;
      }

      var rem = remaining - provisionalSum;
      var idx = 0;
      while (rem > 0) {
        final g = ordered[idx % ordered.length];
        provisional[g.id] = (provisional[g.id] ?? 0) + 1;
        rem--;
        idx++;
      }

      var consumedThisPass = 0;
      for (final g in ordered) {
        final desired = provisional[g.id] ?? 0;
        if (desired <= 0) continue;

        final target = g.targetCentavos;
        final current = currentById[g.id]!;
        final room = target == null ? desired : max(0, target - current);
        final applied = min(desired, room);

        if (applied > 0) {
          currentById[g.id] = current + applied;
          grantsById[g.id] = (grantsById[g.id] ?? 0) + applied;
          consumedThisPass += applied;
        }
      }

      if (consumedThisPass == 0) {
        break;
      }
      remaining -= consumedThisPass;
    }

    final grants = <SavingsGoalGrant>[];
    var totalAllocated = 0;
    for (final g in activeGoals) {
      final grantAmount = grantsById[g.id] ?? 0;
      if (grantAmount <= 0) continue;
      final newCentavos = currentById[g.id]!;
      final reachedTarget =
          g.targetCentavos != null && newCentavos >= g.targetCentavos!;
      grants.add(
        SavingsGoalGrant(
          goalId: g.id,
          goalName: g.name,
          amountCentavos: grantAmount,
          previousCentavos: g.currentCentavos,
          newCentavos: newCentavos,
          reachedTarget: reachedTarget,
        ),
      );
      totalAllocated += grantAmount;
    }

    return SavingsAllocationResult(
      totalRequestedCentavos: amountCentavos,
      grants: grants,
      unassignedSavingsCentavos: remaining,
      totalAllocatedCentavos: totalAllocated,
    );
  }

  /// Auto-suggests an Emergency Fund target (default 3 months of Needs + Bills).
  static int suggestEmergencyFundTarget({
    required int monthlyNeedsAndBillsCentavos,
    int months = 3,
  }) {
    if (monthlyNeedsAndBillsCentavos < 0) {
      throw ArgumentError.value(
        monthlyNeedsAndBillsCentavos,
        'monthlyNeedsAndBillsCentavos',
        'Monthly baseline cannot be negative.',
      );
    }
    if (months < 1) {
      throw ArgumentError.value(months, 'months', 'Months must be >= 1.');
    }
    return monthlyNeedsAndBillsCentavos * months;
  }

  /// Computes ceiling integer per-payday contribution needed for a Sinking Fund.
  static int sinkingFundPerPayday({
    required int targetCentavos,
    required int currentCentavos,
    required int paydaysRemaining,
  }) {
    if (targetCentavos < 0) {
      throw ArgumentError.value(targetCentavos, 'targetCentavos');
    }
    if (currentCentavos < 0) {
      throw ArgumentError.value(currentCentavos, 'currentCentavos');
    }
    if (paydaysRemaining < 1) {
      throw ArgumentError.value(
        paydaysRemaining,
        'paydaysRemaining',
        'Paydays remaining must be >= 1.',
      );
    }
    final remaining = targetCentavos - currentCentavos;
    if (remaining <= 0) {
      return 0;
    }
    return (remaining + paydaysRemaining - 1) ~/ paydaysRemaining;
  }
}
