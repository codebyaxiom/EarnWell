import 'dart:math';

import '../models/budget_models.dart';

/// Non-blocking 50 / 30 / 20 guidance snapshot paired with the user's chosen
/// peso budgets and any remaining unallocated cash.
class BudgetGuidanceSnapshot {
  const BudgetGuidanceSnapshot({
    required this.availableAfterBillsCentavos,
    required this.suggestedNeedsCentavos,
    required this.suggestedFunCentavos,
    required this.suggestedSavingsCentavos,
    required this.allocatedCentavos,
    required this.unallocatedCentavos,
    required this.overAllocatedCentavos,
  });

  final int availableAfterBillsCentavos;
  final int suggestedNeedsCentavos;
  final int suggestedFunCentavos;
  final int suggestedSavingsCentavos;
  final int allocatedCentavos;
  final int unallocatedCentavos;
  final int overAllocatedCentavos;
}

/// Pure Dart helper computing advisory 50 / 30 / 20 margins without forcing
/// those percentages onto the user's actual budgets.
abstract final class BudgetGuidance {
  static BudgetGuidanceSnapshot forAvailable({
    required int availableAfterBillsCentavos,
    int needsCentavos = 0,
    int funCentavos = 0,
    int bucketCentavos = 0,
    int savingsCentavos = 0,
    int rolloverCentavos = 0,
  }) {
    final int available = max(0, availableAfterBillsCentavos);
    final int suggestedNeeds = (available * 50) ~/ 100;
    final int suggestedFun = (available * 30) ~/ 100;
    final int suggestedSavings = max(0, available - suggestedNeeds - suggestedFun);

    final int rawAllocated =
        needsCentavos + funCentavos + bucketCentavos + savingsCentavos;
    final int safeRollover = max(0, rolloverCentavos);
    final int allocated = max(0, rawAllocated - safeRollover);
    final int unallocated = max(0, available - allocated);
    final int overAllocated = max(0, allocated - available);

    return BudgetGuidanceSnapshot(
      availableAfterBillsCentavos: available,
      suggestedNeedsCentavos: suggestedNeeds,
      suggestedFunCentavos: suggestedFun,
      suggestedSavingsCentavos: suggestedSavings,
      allocatedCentavos: allocated,
      unallocatedCentavos: unallocated,
      overAllocatedCentavos: overAllocated,
    );
  }

  static BudgetGuidanceSnapshot forCycle(PaydayCycleModel cycle) {
    final available = max(0, cycle.netIncomeCentavos - cycle.billsReservedCentavos);
    return forAvailable(
      availableAfterBillsCentavos: available,
      needsCentavos: cycle.needsBudgetCentavos,
      funCentavos: cycle.funBudgetCentavos,
      bucketCentavos: cycle.bucketBudgetCentavos,
      savingsCentavos: cycle.savingsBudgetCentavos,
      rolloverCentavos: cycle.rolloverCentavos,
    );
  }

  /// Visual progress ratio comparing chosen budget to its suggested margin.
  static double marginRatio(int actualBudgetCentavos, int suggestedCentavos) {
    if (suggestedCentavos <= 0) {
      return 0.0;
    }
    return (actualBudgetCentavos / suggestedCentavos).clamp(0.0, 1.0);
  }
}
