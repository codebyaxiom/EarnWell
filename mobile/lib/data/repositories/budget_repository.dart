import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/time_manila.dart';
import '../../domain/engine/daily_spendable_calculator.dart';
import '../../domain/engine/payday_allocator.dart';
import '../../domain/engine/savings_rebalancer.dart';
import '../../domain/models/budget_models.dart';
import '../db/earnwell_database.dart';
import '../db/earnwell_schema.dart';

class PaydayCycleStartResult {
  const PaydayCycleStartResult({
    required this.cycle,
    required this.plan,
  });

  final PaydayCycleModel cycle;
  final PaydayAllocationPlan plan;
}

class ExtraIncomeApplyResult {
  const ExtraIncomeApplyResult({
    required this.cycle,
    required this.plan,
  });

  final PaydayCycleModel cycle;
  final ExtraIncomeAllocationPlan plan;
}

/// Offline-first ACID repository bridging pure Dart financial calculators with
/// local SQLite storage (`EarnWellDatabase`).
class BudgetRepository {
  BudgetRepository(
    this._db, {
    Uuid? uuid,
  }) : _uuid = uuid ?? const Uuid();

  final EarnWellDatabase _db;
  final Uuid _uuid;

  Future<PaydayCycleModel?> getActiveCycle({
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    final rows = await db.query(
      'payday_cycles',
      where: "user_id = ? AND status = 'active' AND deleted_at IS NULL",
      whereArgs: <Object?>[userId],
      orderBy: 'start_date DESC, updated_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return PaydayCycleModel.fromMap(rows.first);
  }

  Future<List<RecurringItemModel>> listRecurringItems({
    String userId = localOwnerUserId,
    bool activeOnly = true,
  }) async {
    final db = await _db.open();
    final where = activeOnly
        ? 'user_id = ? AND is_active = 1 AND deleted_at IS NULL'
        : 'user_id = ? AND deleted_at IS NULL';
    final rows = await db.query(
      'recurring_items',
      where: where,
      whereArgs: <Object?>[userId],
      orderBy: 'item_type ASC, due_day ASC, name ASC',
    );
    return rows.map(RecurringItemModel.fromMap).toList();
  }

  Future<RecurringItemModel> upsertRecurringItem({
    String? id,
    required String name,
    required RecurringItemType itemType,
    required int amountCentavos,
    int? dueDay,
    int? totalInstallments,
    int paidInstallments = 0,
    bool isActive = true,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final item = RecurringItemModel(
      id: id ?? _uuid.v4(),
      userId: userId,
      name: name.trim(),
      itemType: itemType,
      amountCentavos: amountCentavos,
      dueDay: dueDay,
      totalInstallments: totalInstallments,
      paidInstallments: paidInstallments,
      isActive: isActive,
      updatedAt: nowIso ?? TimeManila.nowManilaIso(),
      syncStatus: 'dirty',
    );

    await db.insert(
      'recurring_items',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return item;
  }

  Future<List<SavingsGoalModel>> listSavingsGoals({
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    final rows = await db.query(
      'savings_goals',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[userId],
      orderBy: 'sort_order ASC, updated_at ASC',
    );
    return rows.map(SavingsGoalModel.fromMap).toList();
  }

  Future<SavingsGoalModel> addCustomSavingsGoal({
    required String name,
    SavingsGoalType goalType = SavingsGoalType.custom,
    int? targetCentavos,
    int currentCentavos = 0,
    String? targetDate,
    int allocationWeight = 25,
    bool isActive = true,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final maxSort = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COALESCE(MAX(sort_order), 0) FROM savings_goals WHERE user_id = ?',
            <Object?>[userId],
          ),
        ) ??
        0;

    final goal = SavingsGoalModel(
      id: _uuid.v4(),
      userId: userId,
      name: name.trim(),
      goalType: goalType,
      targetCentavos: targetCentavos,
      currentCentavos: currentCentavos,
      targetDate: targetDate,
      allocationWeight: allocationWeight,
      isActive: isActive,
      sortOrder: maxSort + 1,
      updatedAt: nowIso ?? TimeManila.nowManilaIso(),
      syncStatus: 'dirty',
    );

    await db.insert('savings_goals', goal.toMap());
    return goal;
  }

  Future<void> toggleSavingsGoal(
    String goalId, {
    required bool isActive,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    await db.update(
      'savings_goals',
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': nowIso ?? TimeManila.nowManilaIso(),
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[goalId, userId],
    );
  }

  Future<List<BucketListItemModel>> listBucketListItems({
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    final rows = await db.query(
      'bucket_list_items',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[userId],
      orderBy: 'priority ASC, updated_at ASC',
    );
    return rows.map(BucketListItemModel.fromMap).toList();
  }

  Future<BucketListItemModel> addBucketListItem({
    required String title,
    required BucketItemType itemType,
    required int targetCentavos,
    int priority = 1,
    String? targetDate,
    String? referenceUrl,
    String? localImagePath,
    String? coolingOffUntil,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final item = BucketListItemModel(
      id: _uuid.v4(),
      userId: userId,
      title: title.trim(),
      itemType: itemType,
      targetCentavos: targetCentavos,
      priority: priority,
      targetDate: targetDate,
      referenceUrl: referenceUrl,
      localImagePath: localImagePath,
      coolingOffUntil: coolingOffUntil,
      status: BucketItemStatus.active,
      updatedAt: nowIso ?? TimeManila.nowManilaIso(),
      syncStatus: 'dirty',
    );

    await db.insert('bucket_list_items', item.toMap());
    return item;
  }

  Future<void> softDeleteRecurringItem(
    String itemId, {
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    await db.update(
      'recurring_items',
      <String, Object?>{
        'deleted_at': now,
        'is_active': 0,
        'updated_at': now,
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[itemId, userId],
    );
  }

  Future<void> toggleRecurringItemActive(
    String itemId, {
    required bool isActive,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    await db.update(
      'recurring_items',
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': nowIso ?? TimeManila.nowManilaIso(),
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[itemId, userId],
    );
  }

  Future<void> updateSavingsGoal({
    required String goalId,
    int? targetCentavos,
    bool clearTarget = false,
    int? allocationWeight,
    String? targetDate,
    bool clearTargetDate = false,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final updates = <String, Object?>{
      'updated_at': nowIso ?? TimeManila.nowManilaIso(),
      'sync_status': 'dirty',
    };
    if (clearTarget) {
      updates['target_centavos'] = null;
    } else if (targetCentavos != null) {
      updates['target_centavos'] = targetCentavos;
    }
    if (allocationWeight != null) {
      updates['allocation_weight'] = allocationWeight;
    }
    if (clearTargetDate) {
      updates['target_date'] = null;
    } else if (targetDate != null) {
      updates['target_date'] = targetDate;
    }

    await db.update(
      'savings_goals',
      updates,
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[goalId, userId],
    );
  }

  /// Records a manual deposit or withdrawal on [goalId] inside one transaction.
  Future<int> recordManualSavingsTransaction({
    required String goalId,
    required int amountCentavos,
    required bool isDeposit,
    String? note,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    if (amountCentavos <= 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Transaction amount must be > 0.',
      );
    }
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final rows = await txn.query(
        'savings_goals',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[goalId, userId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Savings goal "$goalId" not found.');
      }

      final goal = SavingsGoalModel.fromMap(rows.first);
      final current = goal.currentCentavos;
      final newBalance =
          isDeposit ? current + amountCentavos : max(0, current - amountCentavos);
      final appliedAmount = isDeposit ? amountCentavos : (current - newBalance);

      if (appliedAmount > 0) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': goal.id,
          'cycle_id': null,
          'tx_type': isDeposit ? 'manual_deposit' : 'withdrawal',
          'amount_centavos': appliedAmount,
          'note': note?.trim() ??
              (isDeposit ? 'Manual deposit' : 'Manual withdrawal'),
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });

        await txn.update(
          'savings_goals',
          <String, Object?>{
            'current_centavos': newBalance,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[goal.id],
        );
      }
      return newBalance;
    });
  }

  /// Sweeps holding `unassigned_savings_centavos` on [cycleId] into active goals.
  Future<SavingsAllocationResult> sweepUnassignedSavingsToActiveGoals({
    required String cycleId,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final cycleRows = await txn.query(
        'payday_cycles',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[cycleId, userId],
        limit: 1,
      );
      if (cycleRows.isEmpty) {
        throw StateError('Payday cycle "$cycleId" not found.');
      }

      final cycle = PaydayCycleModel.fromMap(cycleRows.first);
      final unassigned = cycle.unassignedSavingsCentavos;
      if (unassigned <= 0) {
        return const SavingsAllocationResult(
          totalRequestedCentavos: 0,
          grants: <SavingsGoalGrant>[],
          unassignedSavingsCentavos: 0,
          totalAllocatedCentavos: 0,
        );
      }

      final goals = (await txn.query(
        'savings_goals',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[userId],
        orderBy: 'sort_order ASC, updated_at ASC',
      ))
          .map(SavingsGoalModel.fromMap)
          .toList();

      final allocation = SavingsRebalancer.allocate(
        amountCentavos: unassigned,
        goals: goals,
      );

      for (final grant in allocation.grants) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': grant.goalId,
          'cycle_id': cycleId,
          'tx_type': 'sweep',
          'amount_centavos': grant.amountCentavos,
          'note': 'Swept from Unassigned Savings',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
        await txn.update(
          'savings_goals',
          <String, Object?>{
            'current_centavos': grant.newCentavos,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[grant.goalId],
        );
      }

      await txn.update(
        'payday_cycles',
        <String, Object?>{
          'unassigned_savings_centavos': allocation.unassignedSavingsCentavos,
          'updated_at': now,
          'sync_status': 'dirty',
        },
        where: 'id = ?',
        whereArgs: <Object?>[cycleId],
      );

      return allocation;
    });
  }

  Future<void> softDeleteBucketListItem(
    String itemId, {
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    await db.update(
      'bucket_list_items',
      <String, Object?>{
        'deleted_at': now,
        'updated_at': now,
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[itemId, userId],
    );
  }

  Future<void> updateBucketListPriority(
    String itemId, {
    required int priority,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    await db.update(
      'bucket_list_items',
      <String, Object?>{
        'priority': priority,
        'updated_at': nowIso ?? TimeManila.nowManilaIso(),
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[itemId, userId],
    );
  }

  Future<List<KeywordRuleModel>> listKeywordRules({
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    final rows = await db.query(
      'keyword_rules',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[userId],
      orderBy: 'hit_count DESC, keyword ASC',
    );
    return rows.map(KeywordRuleModel.fromMap).toList();
  }

  Future<void> learnKeywordRule({
    required String keyword,
    required ExpenseBucket bucket,
    required String category,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    if (bucket == ExpenseBucket.bucketList) {
      throw ArgumentError(
        'Keyword rules only support needs or fun_money buckets.',
      );
    }
    final normalized = keyword.trim().toLowerCase();
    if (normalized.isEmpty) {
      return;
    }
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    await db.transaction((txn) async {
      await _learnKeywordRuleTxn(
        txn,
        keyword: normalized,
        bucket: bucket,
        category: category.trim(),
        userId: userId,
        nowIso: now,
      );
    });
  }

  Future<List<ExpenseModel>> listExpensesForCycle(
    String cycleId, {
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    final rows = await db.query(
      'expenses',
      where: 'user_id = ? AND cycle_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[userId, cycleId],
      orderBy: 'spent_at DESC, updated_at DESC',
    );
    return rows.map(ExpenseModel.fromMap).toList();
  }

  Future<List<Map<String, Object?>>> listSavingsTransactions({
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    return db.query(
      'savings_transactions',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[userId],
      orderBy: 'tx_date DESC, updated_at DESC',
    );
  }

  /// Starts a new PaydayCycle atomically, closing any active prior cycle,
  /// computing 3-layer allocations, logging recurring payments without double-
  /// deducting payslip deductions, and updating savings & bucket list balances.
  Future<PaydayCycleStartResult> startPaydayCycle({
    required String cycleLabel,
    required PayCadence cadence,
    required String startDate,
    required String nextPaydayDate,
    required int netIncomeCentavos,
    List<RecurringItemModel>? confirmedManualBillsAndLoans,
    List<RecurringItemModel>? confirmedPayslipDeductions,
    bool markManualBillsPaidOnStart = true,
    int needsPct = 50,
    int wantsPct = 30,
    int savingsPct = 20,
    int funWantsPct = 50,
    LeftoverStrategy leftoverStrategy = LeftoverStrategy.none,
    int deficitCoverFromSavingsCentavos = 0,
    String? deficitCoverGoalId,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final activeRows = await txn.query(
        'payday_cycles',
        where: "user_id = ? AND status = 'active' AND deleted_at IS NULL",
        whereArgs: <Object?>[userId],
        orderBy: 'start_date DESC, updated_at DESC',
        limit: 1,
      );

      var prevLeftoverNeeds = 0;
      var prevLeftoverFun = 0;
      if (activeRows.isNotEmpty) {
        final prevCycle = PaydayCycleModel.fromMap(activeRows.first);
        final prevNeedsSpent = Sqflite.firstIntValue(
              await txn.rawQuery(
                "SELECT COALESCE(SUM(amount_centavos), 0) FROM expenses WHERE user_id = ? AND cycle_id = ? AND bucket = 'needs' AND deleted_at IS NULL",
                <Object?>[userId, prevCycle.id],
              ),
            ) ??
            0;
        final prevFunSpent = Sqflite.firstIntValue(
              await txn.rawQuery(
                "SELECT COALESCE(SUM(amount_centavos), 0) FROM expenses WHERE user_id = ? AND cycle_id = ? AND bucket = 'fun_money' AND deleted_at IS NULL",
                <Object?>[userId, prevCycle.id],
              ),
            ) ??
            0;
        prevLeftoverNeeds = max(0, prevCycle.needsBudgetCentavos - prevNeedsSpent);
        prevLeftoverFun = max(0, prevCycle.funBudgetCentavos - prevFunSpent);

        await txn.update(
          'payday_cycles',
          <String, Object?>{
            'status': 'closed',
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[prevCycle.id],
        );
      }

      final allActiveRecurring = (await txn.query(
        'recurring_items',
        where: 'user_id = ? AND is_active = 1 AND deleted_at IS NULL',
        whereArgs: <Object?>[userId],
      ))
          .map(RecurringItemModel.fromMap)
          .toList();

      final manualItems = confirmedManualBillsAndLoans ??
          allActiveRecurring
              .where((i) => i.itemType != RecurringItemType.salaryDeduction)
              .toList();
      final payslipItems = confirmedPayslipDeductions ??
          allActiveRecurring
              .where((i) => i.itemType == RecurringItemType.salaryDeduction)
              .toList();

      var savingsGoals = (await txn.query(
        'savings_goals',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[userId],
        orderBy: 'sort_order ASC, updated_at ASC',
      ))
          .map(SavingsGoalModel.fromMap)
          .toList();

      final newCycleId = _uuid.v4();

      // Apply deficit withdrawal from the chosen savings goal first if requested.
      var actualDeficitCover = 0;
      if (deficitCoverFromSavingsCentavos > 0 && deficitCoverGoalId != null) {
        final goalIdx =
            savingsGoals.indexWhere((g) => g.id == deficitCoverGoalId);
        if (goalIdx != -1) {
          final targetGoal = savingsGoals[goalIdx];
          actualDeficitCover =
              min(targetGoal.currentCentavos, deficitCoverFromSavingsCentavos);
          if (actualDeficitCover > 0) {
            final newBalance = targetGoal.currentCentavos - actualDeficitCover;
            savingsGoals[goalIdx] = targetGoal.copyWith(
              currentCentavos: newBalance,
              updatedAt: now,
            );
            await txn.update(
              'savings_goals',
              <String, Object?>{
                'current_centavos': newBalance,
                'updated_at': now,
                'sync_status': 'dirty',
              },
              where: 'id = ?',
              whereArgs: <Object?>[targetGoal.id],
            );
            await txn.insert('savings_transactions', <String, Object?>{
              'id': _uuid.v4(),
              'user_id': userId,
              'goal_id': targetGoal.id,
              'cycle_id': null,
              'tx_type': 'deficit_cover',
              'amount_centavos': actualDeficitCover,
              'note': 'Deficit cover for $cycleLabel',
              'tx_date': now,
              'updated_at': now,
              'server_updated_at': null,
              'deleted_at': null,
              'sync_status': 'dirty',
            });
          }
        }
      }

      final bucketItems = (await txn.query(
        'bucket_list_items',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[userId],
        orderBy: 'priority ASC, updated_at ASC',
      ))
          .map(BucketListItemModel.fromMap)
          .toList();

      final plan = PaydayAllocator.allocate(
        PaydayAllocationRequest(
          netIncomeCentavos: netIncomeCentavos,
          manualBillsAndLoans: manualItems,
          payslipDeductions: payslipItems,
          savingsGoals: savingsGoals,
          bucketListItems: bucketItems,
          needsPct: needsPct,
          wantsPct: wantsPct,
          savingsPct: savingsPct,
          funWantsPct: funWantsPct,
          leftoverStrategy: leftoverStrategy,
          previousLeftoverNeedsCentavos: prevLeftoverNeeds,
          previousLeftoverFunCentavos: prevLeftoverFun,
          deficitCoverFromSavingsCentavos: actualDeficitCover,
        ),
      );

      final cycle = PaydayCycleModel(
        id: newCycleId,
        userId: userId,
        cycleLabel: cycleLabel.trim(),
        cadence: cadence,
        startDate: startDate,
        nextPaydayDate: nextPaydayDate,
        netIncomeCentavos: plan.netIncomeCentavos,
        billsReservedCentavos: plan.billsReservedCentavos,
        needsPct: plan.needsPct,
        wantsPct: plan.wantsPct,
        savingsPct: plan.savingsPct,
        funWantsPct: plan.funWantsPct,
        needsBudgetCentavos: plan.needsBudgetCentavos,
        funBudgetCentavos: plan.funBudgetCentavos,
        bucketBudgetCentavos: plan.bucketBudgetCentavos,
        savingsBudgetCentavos: plan.savingsBudgetCentavos,
        unassignedSavingsCentavos: plan.unassignedSavingsCentavos,
        rolloverCentavos: plan.rolloverCentavos,
        status: 'active',
        updatedAt: now,
        syncStatus: 'dirty',
      );
      await txn.insert('payday_cycles', cycle.toMap());

      await txn.insert('income_entries', <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'cycle_id': newCycleId,
        'title': cycle.cycleLabel,
        'source_type': 'salary',
        'amount_centavos': plan.netIncomeCentavos,
        'allocation_mode': 'standard',
        'received_at': now,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      });

      final allConfirmedItems = <RecurringItemModel>[
        if (markManualBillsPaidOnStart) ...plan.confirmedManualBillsAndLoans,
        ...plan.confirmedPayslipDeductions,
      ];
      for (final item in allConfirmedItems) {
        await txn.insert('recurring_payments', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'cycle_id': newCycleId,
          'recurring_item_id': item.id,
          'amount_centavos': item.amountCentavos,
          'status': 'paid',
          'paid_at': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });

        final total = item.totalInstallments;
        final nextPaid = total != null
            ? min(total, item.paidInstallments + 1)
            : item.paidInstallments + 1;
        final stillActive =
            total != null && nextPaid >= total ? 0 : (item.isActive ? 1 : 0);

        await txn.update(
          'recurring_items',
          <String, Object?>{
            'paid_installments': nextPaid,
            'is_active': stillActive,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[item.id],
        );
      }

      // Persist Payday Savings grants + Sweep grants cleanly.
      for (final grant in plan.paydaySavingsAllocation.grants) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': grant.goalId,
          'cycle_id': newCycleId,
          'tx_type': 'payday_split',
          'amount_centavos': grant.amountCentavos,
          'note': 'Payday allocation (${cycle.cycleLabel})',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
        await txn.update(
          'savings_goals',
          <String, Object?>{
            'current_centavos': grant.newCentavos,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[grant.goalId],
        );
      }

      for (final grant in plan.sweepSavingsAllocation.grants) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': grant.goalId,
          'cycle_id': newCycleId,
          'tx_type': 'sweep',
          'amount_centavos': grant.amountCentavos,
          'note': 'Leftover sweep (${cycle.cycleLabel})',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
        await txn.update(
          'savings_goals',
          <String, Object?>{
            'current_centavos': grant.newCentavos,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[grant.goalId],
        );
      }

      if (plan.paydaySavingsAllocation.unassignedSavingsCentavos > 0) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': null,
          'cycle_id': newCycleId,
          'tx_type': 'payday_split',
          'amount_centavos':
              plan.paydaySavingsAllocation.unassignedSavingsCentavos,
          'note': 'Unassigned Savings Holding (${cycle.cycleLabel})',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
      }

      if (plan.sweepSavingsAllocation.unassignedSavingsCentavos > 0) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': null,
          'cycle_id': newCycleId,
          'tx_type': 'sweep',
          'amount_centavos':
              plan.sweepSavingsAllocation.unassignedSavingsCentavos,
          'note': 'Unassigned Savings Sweep Holding (${cycle.cycleLabel})',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
      }

      for (final grant in plan.bucketAllocation.grants) {
        await txn.update(
          'bucket_list_items',
          <String, Object?>{
            'funded_centavos': grant.newFundedCentavos,
            'status': grant.reachedReady ? 'ready' : 'active',
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[grant.itemId],
        );
      }

      return PaydayCycleStartResult(cycle: cycle, plan: plan);
    });
  }

  /// Adds mid-cycle extra income into [cycleId] without closing the active cycle.
  Future<ExtraIncomeApplyResult> addExtraIncome({
    required String cycleId,
    required String title,
    required int amountCentavos,
    required ExtraIncomeMode mode,
    int? customNeedsPct,
    int? customWantsPct,
    int? customSavingsPct,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final cycleRows = await txn.query(
        'payday_cycles',
        where: "id = ? AND user_id = ? AND status = 'active' AND deleted_at IS NULL",
        whereArgs: <Object?>[cycleId, userId],
        limit: 1,
      );
      if (cycleRows.isEmpty) {
        throw StateError('Active payday cycle "$cycleId" not found.');
      }
      final activeCycle = PaydayCycleModel.fromMap(cycleRows.first);

      final savingsGoals = (await txn.query(
        'savings_goals',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[userId],
        orderBy: 'sort_order ASC, updated_at ASC',
      ))
          .map(SavingsGoalModel.fromMap)
          .toList();

      final bucketItems = (await txn.query(
        'bucket_list_items',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[userId],
        orderBy: 'priority ASC, updated_at ASC',
      ))
          .map(BucketListItemModel.fromMap)
          .toList();

      final plan = ExtraIncomeAllocator.allocateExtra(
        amountCentavos: amountCentavos,
        mode: mode,
        activeCycle: activeCycle,
        savingsGoals: savingsGoals,
        bucketListItems: bucketItems,
        customNeedsPct: customNeedsPct,
        customWantsPct: customWantsPct,
        customSavingsPct: customSavingsPct,
      );

      await txn.insert('income_entries', <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'cycle_id': activeCycle.id,
        'title': title.trim(),
        'source_type': 'extra',
        'amount_centavos': amountCentavos,
        'allocation_mode': mode.dbValue,
        'received_at': now,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      });

      final updatedCycle = activeCycle.copyWith(
        netIncomeCentavos: activeCycle.netIncomeCentavos + amountCentavos,
        needsBudgetCentavos:
            activeCycle.needsBudgetCentavos + plan.needsDeltaCentavos,
        funBudgetCentavos:
            activeCycle.funBudgetCentavos + plan.funDeltaCentavos,
        bucketBudgetCentavos:
            activeCycle.bucketBudgetCentavos + plan.bucketDeltaCentavos,
        savingsBudgetCentavos:
            activeCycle.savingsBudgetCentavos + plan.savingsDeltaCentavos,
        unassignedSavingsCentavos: activeCycle.unassignedSavingsCentavos +
            plan.unassignedSavingsDeltaCentavos,
        updatedAt: now,
        syncStatus: 'dirty',
      );
      await txn.update(
        'payday_cycles',
        updatedCycle.toMap(),
        where: 'id = ?',
        whereArgs: <Object?>[updatedCycle.id],
      );

      for (final grant in plan.savingsAllocation.grants) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': grant.goalId,
          'cycle_id': activeCycle.id,
          'tx_type': 'payday_split',
          'amount_centavos': grant.amountCentavos,
          'note': 'Extra income (${title.trim()})',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
        await txn.update(
          'savings_goals',
          <String, Object?>{
            'current_centavos': grant.newCentavos,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[grant.goalId],
        );
      }

      if (plan.savingsAllocation.unassignedSavingsCentavos > 0) {
        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': userId,
          'goal_id': null,
          'cycle_id': activeCycle.id,
          'tx_type': 'payday_split',
          'amount_centavos': plan.savingsAllocation.unassignedSavingsCentavos,
          'note': 'Unassigned Extra Income Holding (${title.trim()})',
          'tx_date': now,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
      }

      for (final grant in plan.bucketAllocation.grants) {
        await txn.update(
          'bucket_list_items',
          <String, Object?>{
            'funded_centavos': grant.newFundedCentavos,
            'status': grant.reachedReady ? 'ready' : 'active',
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ?',
          whereArgs: <Object?>[grant.itemId],
        );
      }

      return ExtraIncomeApplyResult(cycle: updatedCycle, plan: plan);
    });
  }

  /// Logs an expense atomically, optionally learning a keyword rule and marking
  /// a linked bucket list item as `purchased`.
  Future<ExpenseModel> logExpense({
    required String cycleId,
    required ExpenseBucket bucket,
    required String category,
    required int amountCentavos,
    String? note,
    String? bucketListItemId,
    String? spentAtIso,
    String? learnKeyword,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    if (amountCentavos < 0) {
      throw ArgumentError.value(amountCentavos, 'amountCentavos');
    }
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    final spentAt = spentAtIso ?? now;

    return db.transaction((txn) async {
      final expense = ExpenseModel(
        id: _uuid.v4(),
        userId: userId,
        cycleId: cycleId,
        bucketListItemId: bucketListItemId,
        bucket: bucket,
        category: category.trim(),
        note: note?.trim(),
        amountCentavos: amountCentavos,
        spentAt: spentAt,
        updatedAt: now,
        syncStatus: 'dirty',
      );
      await txn.insert('expenses', expense.toMap());

      if (bucketListItemId != null) {
        await txn.update(
          'bucket_list_items',
          <String, Object?>{
            'status': BucketItemStatus.purchased.dbValue,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: <Object?>[bucketListItemId, userId],
        );
      }

      if (learnKeyword != null &&
          learnKeyword.trim().isNotEmpty &&
          bucket != ExpenseBucket.bucketList) {
        await _learnKeywordRuleTxn(
          txn,
          keyword: learnKeyword.trim().toLowerCase(),
          bucket: bucket,
          category: category.trim(),
          userId: userId,
          nowIso: now,
        );
      }

      return expense;
    });
  }

  /// Soft-deletes an expense while preserving it for sync and 1-tap Undo.
  Future<void> softDeleteExpense(
    String expenseId, {
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    await db.update(
      'expenses',
      <String, Object?>{
        'deleted_at': now,
        'updated_at': now,
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[expenseId, userId],
    );
  }

  /// Restores a previously soft-deleted expense (e.g. Undo SnackBar).
  Future<void> restoreExpense(
    String expenseId, {
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    await db.update(
      'expenses',
      <String, Object?>{
        'deleted_at': null,
        'updated_at': now,
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: <Object?>[expenseId, userId],
    );
  }

  /// Returns IDs of recurring items already marked paid inside [cycleId].
  Future<Set<String>> listPaidRecurringItemIdsForCycle(
    String cycleId, {
    String userId = localOwnerUserId,
  }) async {
    final db = await _db.open();
    final rows = await db.query(
      'recurring_payments',
      columns: <String>['recurring_item_id'],
      where:
          "user_id = ? AND cycle_id = ? AND status = 'paid' AND deleted_at IS NULL",
      whereArgs: <Object?>[userId, cycleId],
    );
    return rows.map((r) => r['recurring_item_id']! as String).toSet();
  }

  /// Marks [item] paid inside [cycleId] and advances its installment counter.
  Future<void> markRecurringItemPaidInCycle({
    required String cycleId,
    required RecurringItemModel item,
    String userId = localOwnerUserId,
    String? nowIso,
  }) async {
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    await db.transaction((txn) async {
      final existing = await txn.query(
        'recurring_payments',
        columns: <String>['id'],
        where:
            "user_id = ? AND cycle_id = ? AND recurring_item_id = ? AND status = 'paid' AND deleted_at IS NULL",
        whereArgs: <Object?>[userId, cycleId, item.id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return;
      }

      await txn.insert('recurring_payments', <String, Object?>{
        'id': _uuid.v4(),
        'user_id': userId,
        'cycle_id': cycleId,
        'recurring_item_id': item.id,
        'amount_centavos': item.amountCentavos,
        'status': 'paid',
        'paid_at': now,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      });

      final total = item.totalInstallments;
      final nextPaid = total != null
          ? min(total, item.paidInstallments + 1)
          : item.paidInstallments + 1;
      final stillActive =
          total != null && nextPaid >= total ? 0 : (item.isActive ? 1 : 0);

      await txn.update(
        'recurring_items',
        <String, Object?>{
          'paid_installments': nextPaid,
          'is_active': stillActive,
          'updated_at': now,
          'sync_status': 'dirty',
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[item.id, userId],
      );
    });
  }

  /// Computes live Start-of-Day Daily Spendable for the active cycle.
  Future<DailySpendableSnapshot?> getDailySpendableSnapshot({
    String? todayYmd,
    String userId = localOwnerUserId,
  }) async {
    final activeCycle = await getActiveCycle(userId: userId);
    if (activeCycle == null) {
      return null;
    }

    final db = await _db.open();
    final resolvedTodayYmd = todayYmd ?? TimeManila.todayManilaYmd();

    final needsBeforeToday = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COALESCE(SUM(amount_centavos), 0)
            FROM expenses
            WHERE user_id = ? AND cycle_id = ? AND bucket = 'needs'
              AND deleted_at IS NULL AND substr(spent_at, 1, 10) < ?
            ''',
            <Object?>[userId, activeCycle.id, resolvedTodayYmd],
          ),
        ) ??
        0;

    final needsToday = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COALESCE(SUM(amount_centavos), 0)
            FROM expenses
            WHERE user_id = ? AND cycle_id = ? AND bucket = 'needs'
              AND deleted_at IS NULL AND substr(spent_at, 1, 10) = ?
            ''',
            <Object?>[userId, activeCycle.id, resolvedTodayYmd],
          ),
        ) ??
        0;

    final funSpentInCycle = Sqflite.firstIntValue(
          await db.rawQuery(
            '''
            SELECT COALESCE(SUM(amount_centavos), 0)
            FROM expenses
            WHERE user_id = ? AND cycle_id = ? AND bucket = 'fun_money'
              AND deleted_at IS NULL
            ''',
            <Object?>[userId, activeCycle.id],
          ),
        ) ??
        0;

    return DailySpendableCalculator.calculate(
      cycle: activeCycle,
      todayYmd: resolvedTodayYmd,
      needsSpentBeforeTodayCentavos: needsBeforeToday,
      needsSpentTodayCentavos: needsToday,
      funSpentInCycleCentavos: funSpentInCycle,
    );
  }

  Future<void> _learnKeywordRuleTxn(
    Transaction txn, {
    required String keyword,
    required ExpenseBucket bucket,
    required String category,
    required String userId,
    required String nowIso,
  }) async {
    final existing = await txn.query(
      'keyword_rules',
      where: 'user_id = ? AND keyword = ?',
      whereArgs: <Object?>[userId, keyword],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final currentHits = (existing.first['hit_count'] as int?) ?? 0;
      await txn.update(
        'keyword_rules',
        <String, Object?>{
          'bucket': bucket.dbValue,
          'category': category,
          'hit_count': currentHits + 1,
          'deleted_at': null,
          'updated_at': nowIso,
          'sync_status': 'dirty',
        },
        where: 'id = ?',
        whereArgs: <Object?>[existing.first['id']],
      );
      return;
    }

    await txn.insert('keyword_rules', <String, Object?>{
      'id': _uuid.v4(),
      'user_id': userId,
      'keyword': keyword,
      'bucket': bucket.dbValue,
      'category': category,
      'hit_count': 1,
      'updated_at': nowIso,
      'server_updated_at': null,
      'deleted_at': null,
      'sync_status': 'dirty',
    });
  }
}
