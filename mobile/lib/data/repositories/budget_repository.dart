import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/time_manila.dart';
import '../../domain/engine/balance_reconciler.dart';
import '../../domain/engine/daily_spendable_calculator.dart';
import '../../domain/engine/payday_allocator.dart';
import '../../domain/engine/savings_rebalancer.dart';
import '../../domain/models/budget_models.dart';
import '../db/earnwell_database.dart';
import '../db/earnwell_schema.dart';

enum AssignCashTarget {
  needs,
  funMoney,
  savings,
}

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

class FlexibleLoanPaymentResult {
  const FlexibleLoanPaymentResult({
    required this.updatedLoan,
    required this.appliedAmountCentavos,
    required this.reachedPaidOff,
  });

  final RecurringItemModel updatedLoan;
  final int appliedAmountCentavos;
  final bool reachedPaidOff;
}

class BalanceReconciliationResult {
  const BalanceReconciliationResult({
    required this.preview,
    required this.cycleId,
    this.createdExpenseId,
    this.createdExpenseIds = const <String>[],
    this.previousBucketBudgetCentavos,
    this.previousNeedsBudgetCentavos,
    this.previousFunBudgetCentavos,
  });

  final BalanceReconciliationPreview preview;
  final String cycleId;
  final String? createdExpenseId;
  final List<String> createdExpenseIds;
  final int? previousBucketBudgetCentavos;
  final int? previousNeedsBudgetCentavos;
  final int? previousFunBudgetCentavos;

  bool get didChange =>
      preview.direction != ReconciliationDirection.alreadyBalanced;
}

/// Offline-first ACID repository bridging pure Dart financial calculators with
/// local SQLite storage (`EarnWellDatabase`).
class BudgetRepository {
  BudgetRepository(
    this._db, {
    Uuid? uuid,
    String initialUserId = localOwnerUserId,
  })  : _uuid = uuid ?? const Uuid(),
        defaultUserId = initialUserId;

  final EarnWellDatabase _db;
  final Uuid _uuid;
  String defaultUserId;

  /// Counts local rows awaiting cloud upload across all 9 synced tables.
  Future<int> countDirtyRows({String? userId}) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    var total = 0;
    for (final table in syncedTableNames) {
      final count = Sqflite.firstIntValue(
            await db.rawQuery(
              "SELECT COUNT(*) FROM $table WHERE user_id = ? AND sync_status = 'dirty'",
              <Object?>[uid],
            ),
          ) ??
          0;
      total += count;
    }
    return total;
  }

  Future<PaydayCycleModel?> getActiveCycle({
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'payday_cycles',
      where: "user_id = ? AND status = 'active' AND deleted_at IS NULL",
      whereArgs: <Object?>[uid],
      orderBy: 'start_date DESC, updated_at DESC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return PaydayCycleModel.fromMap(rows.first);
  }

  Future<List<PaydayCycleModel>> listAllCycles({
    String? userId,
    int limit = 12,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'payday_cycles',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid],
      orderBy: 'start_date DESC, updated_at DESC',
      limit: limit,
    );
    return rows.map(PaydayCycleModel.fromMap).toList();
  }

  Future<List<RecurringItemModel>> listRecurringItems({
    String? userId,
    bool activeOnly = true,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final where = activeOnly
        ? 'user_id = ? AND is_active = 1 AND deleted_at IS NULL'
        : 'user_id = ? AND deleted_at IS NULL';
    final rows = await db.query(
      'recurring_items',
      where: where,
      whereArgs: <Object?>[uid],
      orderBy: 'item_type ASC, priority ASC, due_day ASC, name ASC',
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
    BillingFrequency? billingFrequency,
    int? principalCentavos,
    int paidCentavos = 0,
    int priority = 1,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final isFlexible = itemType == RecurringItemType.flexibleLoan;
    final resolvedFrequency = billingFrequency ??
        (isFlexible ? BillingFrequency.flexible : BillingFrequency.monthly);
    final resolvedPaidOff = isFlexible
        ? (principalCentavos != null && paidCentavos >= principalCentavos)
        : (totalInstallments != null && paidInstallments >= totalInstallments);
    final resolvedActive = resolvedPaidOff ? false : isActive;
    final now = nowIso ?? TimeManila.nowManilaIso();
    final item = RecurringItemModel(
      id: id ?? _uuid.v4(),
      userId: uid,
      name: name.trim(),
      itemType: itemType,
      amountCentavos: isFlexible ? 0 : amountCentavos,
      dueDay: isFlexible ? null : dueDay,
      totalInstallments: isFlexible ? null : totalInstallments,
      paidInstallments: paidInstallments,
      isActive: resolvedActive,
      billingFrequency: resolvedFrequency,
      principalCentavos: isFlexible ? principalCentavos : null,
      paidCentavos: isFlexible ? paidCentavos : 0,
      priority: priority,
      updatedAt: now,
      syncStatus: 'dirty',
    );

    if (id != null) {
      // Use explicit UPDATE instead of INSERT OR REPLACE so child rows in
      // `recurring_payments` are never wiped by `ON DELETE CASCADE`.
      final updated = await db.update(
        'recurring_items',
        <String, Object?>{
          'name': item.name,
          'item_type': item.itemType.dbValue,
          'amount_centavos': item.amountCentavos,
          'due_day': item.dueDay,
          'total_installments': item.totalInstallments,
          'paid_installments': item.paidInstallments,
          'is_active': item.isActive ? 1 : 0,
          'billing_frequency': item.billingFrequency.dbValue,
          'principal_centavos': item.principalCentavos,
          'paid_centavos': item.paidCentavos,
          'priority': item.priority,
          'updated_at': item.updatedAt,
          'deleted_at': null,
          'sync_status': 'dirty',
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[id, uid],
      );
      if (updated > 0) {
        return item;
      }
    }

    await db.insert('recurring_items', item.toMap());
    return item;
  }

  Future<List<RecurringPaymentModel>> listRecurringPaymentsForItem(
    String recurringItemId, {
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'recurring_payments',
      where: 'user_id = ? AND recurring_item_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid, recurringItemId],
      orderBy: 'paid_at DESC, updated_at DESC',
    );
    return rows.map(RecurringPaymentModel.fromMap).toList();
  }

  Future<List<SavingsGoalModel>> listSavingsGoals({
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'savings_goals',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid],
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
    bool isActive = false,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final maxSort = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COALESCE(MAX(sort_order), 0) FROM savings_goals WHERE user_id = ?',
            <Object?>[uid],
          ),
        ) ??
        0;

    final goal = SavingsGoalModel(
      id: _uuid.v4(),
      userId: uid,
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
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    await db.update(
      'savings_goals',
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': nowIso ?? TimeManila.nowManilaIso(),
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[goalId, uid],
    );
  }

  Future<List<BucketListItemModel>> listBucketListItems({
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'bucket_list_items',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid],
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
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final item = BucketListItemModel(
      id: _uuid.v4(),
      userId: uid,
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
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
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
      whereArgs: <Object?>[itemId, uid],
    );
  }

  Future<void> toggleRecurringItemActive(
    String itemId, {
    required bool isActive,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    await db.update(
      'recurring_items',
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': nowIso ?? TimeManila.nowManilaIso(),
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[itemId, uid],
    );
  }

  Future<void> updateSavingsGoal({
    required String goalId,
    String? name,
    SavingsGoalType? goalType,
    int? targetCentavos,
    bool clearTarget = false,
    int? allocationWeight,
    String? targetDate,
    bool clearTargetDate = false,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final updates = <String, Object?>{
      'updated_at': nowIso ?? TimeManila.nowManilaIso(),
      'sync_status': 'dirty',
    };
    if (name != null && name.trim().isNotEmpty) {
      updates['name'] = name.trim();
    }
    if (goalType != null) {
      updates['goal_type'] = goalType.dbValue;
    }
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
      whereArgs: <Object?>[goalId, uid],
    );
  }

  /// Records a manual deposit or withdrawal on [goalId] inside one transaction.
  /// When [isDeposit] and [fromUnassignedPool] are true and [cycleId] has an
  /// unassigned savings pool, the pool is decremented by up to [amountCentavos].
  Future<int> recordManualSavingsTransaction({
    required String goalId,
    required int amountCentavos,
    required bool isDeposit,
    String? cycleId,
    bool fromUnassignedPool = false,
    String? note,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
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
        whereArgs: <Object?>[goalId, uid],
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
        var usedFromPool = 0;
        if (isDeposit && fromUnassignedPool && cycleId != null) {
          final cycleRows = await txn.query(
            'payday_cycles',
            where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
            whereArgs: <Object?>[cycleId, uid],
            limit: 1,
          );
          if (cycleRows.isNotEmpty) {
            final cycle = PaydayCycleModel.fromMap(cycleRows.first);
            if (cycle.unassignedSavingsCentavos > 0) {
              usedFromPool =
                  min(cycle.unassignedSavingsCentavos, appliedAmount);
              await txn.update(
                'payday_cycles',
                <String, Object?>{
                  'unassigned_savings_centavos':
                      cycle.unassignedSavingsCentavos - usedFromPool,
                  'updated_at': now,
                  'sync_status': 'dirty',
                },
                where: 'id = ?',
                whereArgs: <Object?>[cycle.id],
              );
            }
          }
        }

        await txn.insert('savings_transactions', <String, Object?>{
          'id': _uuid.v4(),
          'user_id': uid,
          'goal_id': goal.id,
          'cycle_id': cycleId,
          'tx_type': isDeposit ? 'manual_deposit' : 'withdrawal',
          'amount_centavos': appliedAmount,
          'note': note?.trim() ??
              (isDeposit
                  ? (usedFromPool > 0
                      ? 'Manual deposit from savings pool'
                      : 'Manual deposit')
                  : 'Manual withdrawal'),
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
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final cycleRows = await txn.query(
        'payday_cycles',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[cycleId, uid],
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
        whereArgs: <Object?>[uid],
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
          'user_id': uid,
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
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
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
      whereArgs: <Object?>[itemId, uid],
    );
  }

  Future<void> updateBucketListPriority(
    String itemId, {
    required int priority,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    await db.update(
      'bucket_list_items',
      <String, Object?>{
        'priority': priority,
        'updated_at': nowIso ?? TimeManila.nowManilaIso(),
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[itemId, uid],
    );
  }

  /// Updates an existing bucket list item using explicit UPDATE (preserving
  /// funded amount and foreign-key links).
  Future<BucketListItemModel> updateBucketListItem({
    required String itemId,
    required String title,
    required BucketItemType itemType,
    required int targetCentavos,
    String? referenceUrl,
    bool clearReferenceUrl = false,
    String? coolingOffUntil,
    bool clearCoolingOff = false,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    if (targetCentavos <= 0) {
      throw ArgumentError.value(
        targetCentavos,
        'targetCentavos',
        'Target cost must be > 0.',
      );
    }
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final rows = await txn.query(
        'bucket_list_items',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[itemId, uid],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Bucket list item "$itemId" not found.');
      }

      final existing = BucketListItemModel.fromMap(rows.first);
      final nextStatus = (existing.status == BucketItemStatus.purchased ||
              existing.status == BucketItemStatus.archived)
          ? existing.status
          : (existing.fundedCentavos >= targetCentavos
              ? BucketItemStatus.ready
              : BucketItemStatus.active);

      final updates = <String, Object?>{
        'title': title.trim(),
        'item_type': itemType.dbValue,
        'target_centavos': targetCentavos,
        'status': nextStatus.dbValue,
        'updated_at': now,
        'sync_status': 'dirty',
      };
      if (clearReferenceUrl) {
        updates['reference_url'] = null;
      } else if (referenceUrl != null) {
        updates['reference_url'] = referenceUrl.trim().isEmpty
            ? null
            : referenceUrl.trim();
      }
      if (clearCoolingOff) {
        updates['cooling_off_until'] = null;
      } else if (coolingOffUntil != null) {
        updates['cooling_off_until'] = coolingOffUntil;
      }

      await txn.update(
        'bucket_list_items',
        updates,
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[itemId, uid],
      );

      final nextRefUrl = clearReferenceUrl
          ? null
          : (referenceUrl != null
              ? (referenceUrl.trim().isEmpty ? null : referenceUrl.trim())
              : existing.referenceUrl);
      final nextCooling = clearCoolingOff
          ? null
          : (coolingOffUntil ?? existing.coolingOffUntil);

      return existing.copyWith(
        title: title.trim(),
        itemType: itemType,
        targetCentavos: targetCentavos,
        status: nextStatus,
        referenceUrl: nextRefUrl,
        coolingOffUntil: nextCooling,
        updatedAt: now,
        syncStatus: 'dirty',
      );
    });
  }

  /// Manually adds funds to or withdraws funds from a bucket list item.
  /// When [adjustFunMoney] is true and [cycleId] is active, transfers between
  /// `fun_budget_centavos` and `bucket_budget_centavos` atomically.
  Future<BucketListItemModel> recordManualBucketListMove({
    required String itemId,
    required int amountCentavos,
    required bool isAddFunds,
    String? cycleId,
    bool adjustFunMoney = true,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    if (amountCentavos <= 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Move amount must be > 0.',
      );
    }
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final rows = await txn.query(
        'bucket_list_items',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[itemId, uid],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Bucket list item "$itemId" not found.');
      }

      final item = BucketListItemModel.fromMap(rows.first);
      final newFunded = isAddFunds
          ? item.fundedCentavos + amountCentavos
          : max(0, item.fundedCentavos - amountCentavos);
      final appliedAmount =
          isAddFunds ? amountCentavos : (item.fundedCentavos - newFunded);
      final newStatus = (item.status == BucketItemStatus.purchased ||
              item.status == BucketItemStatus.archived)
          ? item.status
          : (newFunded >= item.targetCentavos
              ? BucketItemStatus.ready
              : BucketItemStatus.active);

      await txn.update(
        'bucket_list_items',
        <String, Object?>{
          'funded_centavos': newFunded,
          'status': newStatus.dbValue,
          'updated_at': now,
          'sync_status': 'dirty',
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[item.id, uid],
      );

      if (appliedAmount > 0 && adjustFunMoney && cycleId != null) {
        final cycleRows = await txn.query(
          'payday_cycles',
          where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[cycleId, uid],
          limit: 1,
        );
        if (cycleRows.isNotEmpty) {
          final cycle = PaydayCycleModel.fromMap(cycleRows.first);
          if (isAddFunds) {
            final funSpent = Sqflite.firstIntValue(
                  await txn.rawQuery(
                    "SELECT COALESCE(SUM(amount_centavos), 0) FROM expenses WHERE user_id = ? AND cycle_id = ? AND bucket = 'fun_money' AND deleted_at IS NULL",
                    <Object?>[uid, cycleId],
                  ),
                ) ??
                0;
            final availableFun = max(0, cycle.funBudgetCentavos - funSpent);
            final deductFromFun = min(availableFun, appliedAmount);
            if (deductFromFun > 0) {
              await txn.update(
                'payday_cycles',
                <String, Object?>{
                  'fun_budget_centavos': cycle.funBudgetCentavos - deductFromFun,
                  'bucket_budget_centavos':
                      cycle.bucketBudgetCentavos + deductFromFun,
                  'updated_at': now,
                  'sync_status': 'dirty',
                },
                where: 'id = ?',
                whereArgs: <Object?>[cycle.id],
              );
            }
          } else {
            await txn.update(
              'payday_cycles',
              <String, Object?>{
                'fun_budget_centavos': cycle.funBudgetCentavos + appliedAmount,
                'bucket_budget_centavos':
                    max(0, cycle.bucketBudgetCentavos - appliedAmount),
                'updated_at': now,
                'sync_status': 'dirty',
              },
              where: 'id = ?',
              whereArgs: <Object?>[cycle.id],
            );
          }
        }
      }

      return item.copyWith(
        fundedCentavos: newFunded,
        status: newStatus,
        updatedAt: now,
        syncStatus: 'dirty',
      );
    });
  }

  Future<List<KeywordRuleModel>> listKeywordRules({
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'keyword_rules',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid],
      orderBy: 'hit_count DESC, keyword ASC',
    );
    return rows.map(KeywordRuleModel.fromMap).toList();
  }

  Future<void> learnKeywordRule({
    required String keyword,
    required ExpenseBucket bucket,
    required String category,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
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
        userId: uid,
        nowIso: now,
      );
    });
  }

  Future<void> softDeleteKeywordRule(
    String ruleId, {
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    await db.update(
      'keyword_rules',
      <String, Object?>{
        'deleted_at': now,
        'updated_at': now,
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[ruleId, uid],
    );
  }

  Future<Map<String, List<ExpenseModel>>> listExpensesByCycleIds(
    List<String> cycleIds, {
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    if (cycleIds.isEmpty) {
      return const <String, List<ExpenseModel>>{};
    }
    final db = await _db.open();
    final placeholders = List<String>.filled(cycleIds.length, '?').join(', ');
    final rows = await db.query(
      'expenses',
      where:
          'user_id = ? AND deleted_at IS NULL AND cycle_id IN ($placeholders)',
      whereArgs: <Object?>[uid, ...cycleIds],
      orderBy: 'spent_at DESC, updated_at DESC',
    );
    final result = <String, List<ExpenseModel>>{
      for (final id in cycleIds) id: <ExpenseModel>[],
    };
    for (final row in rows) {
      final exp = ExpenseModel.fromMap(row);
      result.putIfAbsent(exp.cycleId, () => <ExpenseModel>[]).add(exp);
    }
    return result;
  }

  Future<List<ExpenseModel>> listExpensesForCycle(
    String cycleId, {
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'expenses',
      where: 'user_id = ? AND cycle_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid, cycleId],
      orderBy: 'spent_at DESC, updated_at DESC',
    );
    return rows.map(ExpenseModel.fromMap).toList();
  }

  Future<List<Map<String, Object?>>> listSavingsTransactions({
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    return db.query(
      'savings_transactions',
      where: 'user_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[uid],
      orderBy: 'tx_date DESC, updated_at DESC',
    );
  }

  Future<List<SavingsTransactionModel>> listSavingsTransactionModels({
    String? userId,
  }) async {
    final rows = await listSavingsTransactions(userId: userId);
    return rows.map(SavingsTransactionModel.fromMap).toList();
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
    String? leftoverFlexibleLoanId,
    int deficitCoverFromSavingsCentavos = 0,
    String? deficitCoverGoalId,
    int? customNeedsCentavos,
    int? customFunCentavos,
    int? customSavingsCentavos,
    String? userId,
    String? nowIso,
  }) async {
    final resolvedUserId = userId ?? defaultUserId;
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final activeRows = await txn.query(
        'payday_cycles',
        where: "user_id = ? AND status = 'active' AND deleted_at IS NULL",
        whereArgs: <Object?>[resolvedUserId],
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
                <Object?>[resolvedUserId, prevCycle.id],
              ),
            ) ??
            0;
        final prevFunSpent = Sqflite.firstIntValue(
              await txn.rawQuery(
                "SELECT COALESCE(SUM(amount_centavos), 0) FROM expenses WHERE user_id = ? AND cycle_id = ? AND bucket = 'fun_money' AND deleted_at IS NULL",
                <Object?>[resolvedUserId, prevCycle.id],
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
        whereArgs: <Object?>[resolvedUserId],
      ))
          .map(RecurringItemModel.fromMap)
          .toList();

      final manualItems = confirmedManualBillsAndLoans ??
          allActiveRecurring
              .where(
                (i) =>
                    i.itemType != RecurringItemType.salaryDeduction &&
                    !i.isFlexibleLoan,
              )
              .toList();
      final payslipItems = confirmedPayslipDeductions ??
          allActiveRecurring
              .where((i) => i.itemType == RecurringItemType.salaryDeduction)
              .toList();

      RecurringItemModel? leftoverFlexibleLoan;
      if (leftoverStrategy == LeftoverStrategy.payFlexibleLoan &&
          leftoverFlexibleLoanId != null) {
        final loanRows = await txn.query(
          'recurring_items',
          where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[leftoverFlexibleLoanId, resolvedUserId],
          limit: 1,
        );
        if (loanRows.isNotEmpty) {
          final candidate = RecurringItemModel.fromMap(loanRows.first);
          if (candidate.isFlexibleLoan && candidate.isActive) {
            leftoverFlexibleLoan = candidate;
          }
        }
      }

      var savingsGoals = (await txn.query(
        'savings_goals',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[resolvedUserId],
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
              'user_id': resolvedUserId,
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
        whereArgs: <Object?>[resolvedUserId],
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
          leftoverFlexibleLoanRemainingCentavos:
              leftoverFlexibleLoan?.remainingBalanceCentavos ?? 0,
          deficitCoverFromSavingsCentavos: actualDeficitCover,
          customNeedsCentavos: customNeedsCentavos,
          customFunCentavos: customFunCentavos,
          customSavingsCentavos: customSavingsCentavos,
        ),
      );

      final cycle = PaydayCycleModel(
        id: newCycleId,
        userId: resolvedUserId,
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
        'user_id': resolvedUserId,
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
          'user_id': resolvedUserId,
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
          'user_id': resolvedUserId,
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
          'user_id': resolvedUserId,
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
          'user_id': resolvedUserId,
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
          'user_id': resolvedUserId,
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

      if (plan.flexibleLoanPaydownCentavos > 0 &&
          leftoverFlexibleLoan != null) {
        await _applyFlexibleLoanPaymentTxn(
          txn,
          loan: leftoverFlexibleLoan,
          cycleId: newCycleId,
          appliedAmountCentavos: plan.flexibleLoanPaydownCentavos,
          note: 'Cycle leftover chunk (${cycle.cycleLabel})',
          userId: resolvedUserId,
          nowIso: now,
        );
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
    String? targetFlexibleLoanId,
    String? userId,
    String? nowIso,
  }) async {
    final resolvedUserId = userId ?? defaultUserId;
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final cycleRows = await txn.query(
        'payday_cycles',
        where: "id = ? AND user_id = ? AND status = 'active' AND deleted_at IS NULL",
        whereArgs: <Object?>[cycleId, resolvedUserId],
        limit: 1,
      );
      if (cycleRows.isEmpty) {
        throw StateError('Active payday cycle "$cycleId" not found.');
      }
      final activeCycle = PaydayCycleModel.fromMap(cycleRows.first);

      RecurringItemModel? targetLoan;
      if (mode == ExtraIncomeMode.flexibleLoan) {
        if (targetFlexibleLoanId == null || targetFlexibleLoanId.isEmpty) {
          throw ArgumentError(
            'targetFlexibleLoanId is required when allocation mode is flexible_loan.',
          );
        }
        final loanRows = await txn.query(
          'recurring_items',
          where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[targetFlexibleLoanId, resolvedUserId],
          limit: 1,
        );
        if (loanRows.isEmpty) {
          throw StateError('Flexible loan "$targetFlexibleLoanId" not found.');
        }
        targetLoan = RecurringItemModel.fromMap(loanRows.first);
        if (!targetLoan.isFlexibleLoan) {
          throw ArgumentError(
            'Item "${targetLoan.name}" is not a flexible loan.',
          );
        }
      }

      final savingsGoals = (await txn.query(
        'savings_goals',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[resolvedUserId],
        orderBy: 'sort_order ASC, updated_at ASC',
      ))
          .map(SavingsGoalModel.fromMap)
          .toList();

      final bucketItems = (await txn.query(
        'bucket_list_items',
        where: 'user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[resolvedUserId],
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
        targetFlexibleLoanRemainingCentavos:
            targetLoan?.remainingBalanceCentavos,
      );

      await txn.insert('income_entries', <String, Object?>{
        'id': _uuid.v4(),
        'user_id': resolvedUserId,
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

      if (mode == ExtraIncomeMode.flexibleLoan &&
          targetLoan != null &&
          plan.flexibleLoanDeltaCentavos > 0) {
        await _applyFlexibleLoanPaymentTxn(
          txn,
          loan: targetLoan,
          cycleId: activeCycle.id,
          appliedAmountCentavos: plan.flexibleLoanDeltaCentavos,
          note: 'Extra income: ${title.trim()}',
          userId: resolvedUserId,
          nowIso: now,
        );
      }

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
          'user_id': resolvedUserId,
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
          'user_id': resolvedUserId,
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
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    if (amountCentavos < 0) {
      throw ArgumentError.value(amountCentavos, 'amountCentavos');
    }
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();
    final spentAt = spentAtIso ?? now;

    return db.transaction((txn) async {
      final expense = ExpenseModel(
        id: _uuid.v4(),
        userId: uid,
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
          whereArgs: <Object?>[bucketListItemId, uid],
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
          userId: uid,
          nowIso: now,
        );
      }

      return expense;
    });
  }

  /// Soft-deletes an expense while preserving it for sync and 1-tap Undo.
  Future<void> softDeleteExpense(
    String expenseId, {
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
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
      whereArgs: <Object?>[expenseId, uid],
    );
  }

  /// Restores a previously soft-deleted expense (e.g. Undo SnackBar).
  Future<void> restoreExpense(
    String expenseId, {
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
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
      whereArgs: <Object?>[expenseId, uid],
    );
  }

  /// Returns IDs of recurring items already marked paid inside [cycleId].
  Future<Set<String>> listPaidRecurringItemIdsForCycle(
    String cycleId, {
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final rows = await db.query(
      'recurring_payments',
      columns: <String>['recurring_item_id'],
      where:
          "user_id = ? AND cycle_id = ? AND status = 'paid' AND deleted_at IS NULL",
      whereArgs: <Object?>[uid, cycleId],
    );
    return rows.map((r) => r['recurring_item_id']! as String).toSet();
  }

  /// Marks [item] paid inside [cycleId] and advances its installment counter.
  ///
  /// Returns true when this payment settled the final installment and marked the
  /// loan paid off (`is_active = 0`).
  Future<bool> markRecurringItemPaidInCycle({
    required String cycleId,
    required RecurringItemModel item,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final existing = await txn.query(
        'recurring_payments',
        columns: <String>['id'],
        where:
            "user_id = ? AND cycle_id = ? AND recurring_item_id = ? AND status = 'paid' AND deleted_at IS NULL",
        whereArgs: <Object?>[uid, cycleId, item.id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return false;
      }

      await txn.insert('recurring_payments', <String, Object?>{
        'id': _uuid.v4(),
        'user_id': uid,
        'cycle_id': cycleId,
        'recurring_item_id': item.id,
        'amount_centavos': item.amountCentavos,
        'status': 'paid',
        'paid_at': now,
        'note': null,
        'updated_at': now,
        'server_updated_at': null,
        'deleted_at': null,
        'sync_status': 'dirty',
      });

      final total = item.totalInstallments;
      final nextPaid = total != null
          ? min(total, item.paidInstallments + 1)
          : item.paidInstallments + 1;
      final paidOffNow = total != null && nextPaid >= total && item.isActive;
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
        whereArgs: <Object?>[item.id, uid],
      );
      return paidOffNow;
    });
  }

  /// Applies a chunk payment toward a [RecurringItemType.flexibleLoan] inside
  /// one transaction, optionally debiting Fun Money or a Savings goal.
  Future<FlexibleLoanPaymentResult> recordFlexibleLoanChunkPayment({
    required String cycleId,
    required String loanId,
    required int amountCentavos,
    required FlexibleLoanPaymentSource source,
    String? sourceSavingsGoalId,
    String? note,
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    if (amountCentavos <= 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Chunk payment amount must be greater than zero.',
      );
    }

    final db = await _db.open();
    final now = nowIso ?? TimeManila.nowManilaIso();

    return db.transaction((txn) async {
      final loanRows = await txn.query(
        'recurring_items',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[loanId, uid],
        limit: 1,
      );
      if (loanRows.isEmpty) {
        throw StateError('Flexible loan "$loanId" not found.');
      }
      final loan = RecurringItemModel.fromMap(loanRows.first);
      if (!loan.isFlexibleLoan) {
        throw ArgumentError(
          'Recurring item "${loan.name}" is not a flexible loan.',
        );
      }

      final appliedAmount = min(amountCentavos, loan.remainingBalanceCentavos);
      if (appliedAmount <= 0) {
        return FlexibleLoanPaymentResult(
          updatedLoan: loan,
          appliedAmountCentavos: 0,
          reachedPaidOff: loan.isPaidOff,
        );
      }

      final cleanNote =
          (note != null && note.trim().isNotEmpty) ? note.trim() : null;

      switch (source) {
        case FlexibleLoanPaymentSource.externalCash:
          break;
        case FlexibleLoanPaymentSource.funMoney:
          await txn.insert('expenses', <String, Object?>{
            'id': _uuid.v4(),
            'user_id': uid,
            'cycle_id': cycleId,
            'bucket_list_item_id': null,
            'bucket': ExpenseBucket.funMoney.dbValue,
            'category': 'Loan Payment',
            'note': cleanNote ?? 'Chunk payment: ${loan.name}',
            'amount_centavos': appliedAmount,
            'spent_at': now,
            'updated_at': now,
            'server_updated_at': null,
            'deleted_at': null,
            'sync_status': 'dirty',
          });
        case FlexibleLoanPaymentSource.savingsGoal:
          if (sourceSavingsGoalId == null || sourceSavingsGoalId.isEmpty) {
            throw ArgumentError(
              'sourceSavingsGoalId is required when paying from a savings goal.',
            );
          }
          final goalRows = await txn.query(
            'savings_goals',
            where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
            whereArgs: <Object?>[sourceSavingsGoalId, uid],
            limit: 1,
          );
          if (goalRows.isEmpty) {
            throw StateError('Savings goal "$sourceSavingsGoalId" not found.');
          }
          final goal = SavingsGoalModel.fromMap(goalRows.first);
          if (goal.currentCentavos < appliedAmount) {
            throw ArgumentError(
              'Insufficient balance in "${goal.name}" for this chunk payment.',
            );
          }
          final newGoalBalance = goal.currentCentavos - appliedAmount;
          await txn.insert('savings_transactions', <String, Object?>{
            'id': _uuid.v4(),
            'user_id': uid,
            'goal_id': goal.id,
            'cycle_id': cycleId,
            'tx_type': 'withdrawal',
            'amount_centavos': appliedAmount,
            'note': cleanNote ?? 'Flexible loan chunk (${loan.name})',
            'tx_date': now,
            'updated_at': now,
            'server_updated_at': null,
            'deleted_at': null,
            'sync_status': 'dirty',
          });
          await txn.update(
            'savings_goals',
            <String, Object?>{
              'current_centavos': newGoalBalance,
              'updated_at': now,
              'sync_status': 'dirty',
            },
            where: 'id = ? AND user_id = ?',
            whereArgs: <Object?>[goal.id, uid],
          );
      }

      return _applyFlexibleLoanPaymentTxn(
        txn,
        loan: loan,
        cycleId: cycleId,
        appliedAmountCentavos: appliedAmount,
        note: cleanNote ??
            switch (source) {
              FlexibleLoanPaymentSource.externalCash => 'Extra / spare cash',
              FlexibleLoanPaymentSource.funMoney => 'From Fun money',
              FlexibleLoanPaymentSource.savingsGoal => 'From Savings',
            },
        userId: uid,
        nowIso: now,
      );
    });
  }

  Future<FlexibleLoanPaymentResult> _applyFlexibleLoanPaymentTxn(
    Transaction txn, {
    required RecurringItemModel loan,
    required String cycleId,
    required int appliedAmountCentavos,
    required String? note,
    required String userId,
    required String nowIso,
  }) async {
    await txn.insert('recurring_payments', <String, Object?>{
      'id': _uuid.v4(),
      'user_id': userId,
      'cycle_id': cycleId,
      'recurring_item_id': loan.id,
      'amount_centavos': appliedAmountCentavos,
      'status': 'paid',
      'paid_at': nowIso,
      'note': note,
      'updated_at': nowIso,
      'server_updated_at': null,
      'deleted_at': null,
      'sync_status': 'dirty',
    });

    final principal = loan.principalCentavos ?? (loan.paidCentavos + appliedAmountCentavos);
    final nextPaidCentavos = min(principal, loan.paidCentavos + appliedAmountCentavos);
    final nextPaidInstallments = loan.paidInstallments + 1;
    final reachedPaidOff = nextPaidCentavos >= principal;

    await txn.update(
      'recurring_items',
      <String, Object?>{
        'paid_centavos': nextPaidCentavos,
        'paid_installments': nextPaidInstallments,
        'is_active': reachedPaidOff ? 0 : 1,
        'updated_at': nowIso,
        'sync_status': 'dirty',
      },
      where: 'id = ? AND user_id = ?',
      whereArgs: <Object?>[loan.id, userId],
    );

    final updatedLoan = loan.copyWith(
      paidCentavos: nextPaidCentavos,
      paidInstallments: nextPaidInstallments,
      isActive: !reachedPaidOff,
      updatedAt: nowIso,
      syncStatus: 'dirty',
    );
    return FlexibleLoanPaymentResult(
      updatedLoan: updatedLoan,
      appliedAmountCentavos: appliedAmountCentavos,
      reachedPaidOff: reachedPaidOff,
    );
  }

  /// Computes live Start-of-Day Daily Spendable for the active cycle.
  Future<DailySpendableSnapshot?> getDailySpendableSnapshot({
    String? todayYmd,
    String? userId,
  }) async {
    final uid = userId ?? defaultUserId;
    final activeCycle = await getActiveCycle(userId: uid);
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
            <Object?>[uid, activeCycle.id, resolvedTodayYmd],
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
            <Object?>[uid, activeCycle.id, resolvedTodayYmd],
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
            <Object?>[uid, activeCycle.id],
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

  /// Updates an active payday cycle's end date, net income, bills reserved, and
  /// split ratios atomically without deleting expenses or touching savings goal balances.
  Future<PaydayCycleModel> updateActiveCycle({
    required String cycleId,
    required String nextPaydayDate,
    required int netIncomeCentavos,
    required int billsReservedCentavos,
    int needsPct = 50,
    int wantsPct = 30,
    int savingsPct = 20,
    int? customNeedsBudgetCentavos,
    int? customFunBudgetCentavos,
    int? customSavingsBudgetCentavos,
    String? userId,
    String? nowIso,
  }) async {
    if (netIncomeCentavos < 0 || billsReservedCentavos < 0) {
      throw ArgumentError('Income and bills amounts cannot be negative.');
    }
    if ((customNeedsBudgetCentavos ?? 0) < 0 ||
        (customFunBudgetCentavos ?? 0) < 0 ||
        (customSavingsBudgetCentavos ?? 0) < 0) {
      throw ArgumentError('Custom budget amounts cannot be negative.');
    }
    final useCustomAmounts = customNeedsBudgetCentavos != null ||
        customFunBudgetCentavos != null ||
        customSavingsBudgetCentavos != null;
    if (!useCustomAmounts) {
      if (needsPct < 0 || wantsPct < 0 || savingsPct < 0) {
        throw ArgumentError('Split percentages cannot be negative.');
      }
      if (needsPct + wantsPct + savingsPct != 100) {
        throw ArgumentError(
          'Needs ($needsPct) + Wants ($wantsPct) + Savings ($savingsPct) must sum to 100.',
        );
      }
    }
    // Validate strict YYYY-MM-DD syntax deterministically.
    TimeManila.daysBetweenYmd(nextPaydayDate, nextPaydayDate);

    final uid = userId ?? defaultUserId;
    final now = nowIso ?? TimeManila.nowManilaIso();
    final db = await _db.open();

    return db.transaction((txn) async {
      final rows = await txn.query(
        'payday_cycles',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[cycleId, uid],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Payday cycle "$cycleId" not found.');
      }
      final cycle = PaydayCycleModel.fromMap(rows.first);

      late final int nextNeeds;
      late final int nextFun;
      late final int nextBucket;
      late final int nextSavings;
      late final int nextUnassigned;
      late final int resolvedNeedsPct;
      late final int resolvedWantsPct;
      late final int resolvedSavingsPct;

      if (useCustomAmounts) {
        nextNeeds = customNeedsBudgetCentavos ?? cycle.needsBudgetCentavos;
        nextFun = customFunBudgetCentavos ?? cycle.funBudgetCentavos;
        nextBucket = cycle.bucketBudgetCentavos;
        nextSavings = customSavingsBudgetCentavos ?? cycle.savingsBudgetCentavos;
        final savingsDelta = nextSavings - cycle.savingsBudgetCentavos;
        if (nextSavings == 0) {
          nextUnassigned = 0;
        } else if (savingsDelta > 0) {
          nextUnassigned = cycle.unassignedSavingsCentavos + savingsDelta;
        } else {
          nextUnassigned = min(cycle.unassignedSavingsCentavos, nextSavings);
        }
        resolvedNeedsPct = 50;
        resolvedWantsPct = 30;
        resolvedSavingsPct = 20;
      } else {
        final remainder = max(0, netIncomeCentavos - billsReservedCentavos);
        var needs = (remainder * needsPct) ~/ 100;
        var wants = (remainder * wantsPct) ~/ 100;
        var savings = (remainder * savingsPct) ~/ 100;
        var rem = remainder - (needs + wants + savings);
        while (rem > 0) {
          if (needsPct > 0) {
            needs++;
            rem--;
            if (rem == 0) break;
          }
          if (wantsPct > 0) {
            wants++;
            rem--;
            if (rem == 0) break;
          }
          if (savingsPct > 0) {
            savings++;
            rem--;
          }
        }
        nextNeeds = needs;
        nextBucket = min(cycle.bucketBudgetCentavos, wants);
        nextFun = wants - nextBucket;
        nextSavings = savings;
        nextUnassigned = savings == 0
            ? 0
            : (cycle.unassignedSavingsCentavos > 0
                ? min(cycle.unassignedSavingsCentavos, savings)
                : 0);
        resolvedNeedsPct = needsPct;
        resolvedWantsPct = wantsPct;
        resolvedSavingsPct = savingsPct;
      }

      final updated = cycle.copyWith(
        nextPaydayDate: nextPaydayDate,
        netIncomeCentavos: netIncomeCentavos,
        billsReservedCentavos: billsReservedCentavos,
        needsPct: resolvedNeedsPct,
        wantsPct: resolvedWantsPct,
        savingsPct: resolvedSavingsPct,
        needsBudgetCentavos: nextNeeds,
        funBudgetCentavos: nextFun,
        bucketBudgetCentavos: nextBucket,
        savingsBudgetCentavos: nextSavings,
        unassignedSavingsCentavos: nextUnassigned,
        updatedAt: now,
        syncStatus: 'dirty',
      );
      await txn.update(
        'payday_cycles',
        updated.toMap(),
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[cycle.id, uid],
      );
      return updated;
    });
  }

  /// Assigns peso funds from unallocated salary into Needs, Fun money, or Savings.
  Future<PaydayCycleModel> assignUnallocatedCash({
    required String cycleId,
    required AssignCashTarget target,
    required int amountCentavos,
    String? userId,
    String? nowIso,
  }) async {
    if (amountCentavos <= 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Assign amount must be greater than zero.',
      );
    }
    final uid = userId ?? defaultUserId;
    final now = nowIso ?? TimeManila.nowManilaIso();
    final db = await _db.open();

    return db.transaction((txn) async {
      final rows = await txn.query(
        'payday_cycles',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[cycleId, uid],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Payday cycle "$cycleId" not found.');
      }
      final cycle = PaydayCycleModel.fromMap(rows.first);
      final updated = switch (target) {
        AssignCashTarget.needs => cycle.copyWith(
            needsBudgetCentavos: cycle.needsBudgetCentavos + amountCentavos,
            updatedAt: now,
            syncStatus: 'dirty',
          ),
        AssignCashTarget.funMoney => cycle.copyWith(
            funBudgetCentavos: cycle.funBudgetCentavos + amountCentavos,
            updatedAt: now,
            syncStatus: 'dirty',
          ),
        AssignCashTarget.savings => cycle.copyWith(
            savingsBudgetCentavos: cycle.savingsBudgetCentavos + amountCentavos,
            unassignedSavingsCentavos:
                cycle.unassignedSavingsCentavos + amountCentavos,
            updatedAt: now,
            syncStatus: 'dirty',
          ),
      };
      await txn.update(
        'payday_cycles',
        updated.toMap(),
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[cycle.id, uid],
      );
      return updated;
    });
  }

  /// Aligns [bucket] inside [cycleId] to [actualCashOnHandCentavos] atomically.
  ///
  /// Missed spending logs one `Balance Adjustment` expense backdated to
  /// yesterday so today's Daily Spendable recalibrates smoothly across
  /// remaining days. Surplus cash increases only the chosen bucket budget.
  Future<BalanceReconciliationResult> reconcileBucketBalance({
    required String cycleId,
    required ReconcileBucket bucket,
    required int actualCashOnHandCentavos,
    required String todayYmd,
    String? note,
    String? userId,
    String? nowIso,
  }) async {
    if (actualCashOnHandCentavos < 0) {
      throw ArgumentError.value(
        actualCashOnHandCentavos,
        'actualCashOnHandCentavos',
        'Actual cash on hand cannot be negative.',
      );
    }

    final uid = userId ?? defaultUserId;
    final now = nowIso ?? TimeManila.nowManilaIso();
    final db = await _db.open();

    return db.transaction((txn) async {
      final cycleRows = await txn.query(
        'payday_cycles',
        where: 'id = ? AND user_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[cycleId, uid],
        limit: 1,
      );
      if (cycleRows.isEmpty) {
        throw StateError('Payday cycle "$cycleId" not found.');
      }
      final cycle = PaydayCycleModel.fromMap(cycleRows.first);

      final needsBeforeToday = Sqflite.firstIntValue(
            await txn.rawQuery(
              '''
              SELECT COALESCE(SUM(amount_centavos), 0)
              FROM expenses
              WHERE user_id = ? AND cycle_id = ? AND bucket = 'needs'
                AND deleted_at IS NULL AND substr(spent_at, 1, 10) < ?
              ''',
              <Object?>[uid, cycle.id, todayYmd],
            ),
          ) ??
          0;
      final needsToday = Sqflite.firstIntValue(
            await txn.rawQuery(
              '''
              SELECT COALESCE(SUM(amount_centavos), 0)
              FROM expenses
              WHERE user_id = ? AND cycle_id = ? AND bucket = 'needs'
                AND deleted_at IS NULL AND substr(spent_at, 1, 10) = ?
              ''',
              <Object?>[uid, cycle.id, todayYmd],
            ),
          ) ??
          0;
      final funSpentInCycle = Sqflite.firstIntValue(
            await txn.rawQuery(
              '''
              SELECT COALESCE(SUM(amount_centavos), 0)
              FROM expenses
              WHERE user_id = ? AND cycle_id = ? AND bucket = 'fun_money'
                AND deleted_at IS NULL
              ''',
              <Object?>[uid, cycle.id],
            ),
          ) ??
          0;

      final preview = BalanceReconciler.preview(
        cycle: cycle,
        todayYmd: todayYmd,
        needsSpentBeforeTodayCentavos: needsBeforeToday,
        needsSpentTodayCentavos: needsToday,
        funSpentInCycleCentavos: funSpentInCycle,
        bucket: bucket,
        actualCashOnHandCentavos: actualCashOnHandCentavos,
      );

      if (preview.direction == ReconciliationDirection.alreadyBalanced) {
        return BalanceReconciliationResult(
          preview: preview,
          cycleId: cycle.id,
        );
      }

      if (preview.direction == ReconciliationDirection.missedExpenses) {
        final yesterdayYmd = TimeManila.addDaysToYmd(todayYmd, -1);
        final backdatedSpentAt = '${yesterdayYmd}T23:59:00.000+08:00';
        final cleanNote =
            (note != null && note.trim().isNotEmpty) ? note.trim() : null;

        if (bucket == ReconcileBucket.totalWallet) {
          final createdIds = <String>[];
          if (preview.needsDeltaCentavos > 0) {
            final needsExpId = _uuid.v4();
            createdIds.add(needsExpId);
            await txn.insert('expenses', <String, Object?>{
              'id': needsExpId,
              'user_id': uid,
              'cycle_id': cycle.id,
              'bucket_list_item_id': null,
              'bucket': ExpenseBucket.needs.dbValue,
              'category': 'Balance Adjustment',
              'note': cleanNote ?? 'Reconciled total cash (Needs share)',
              'amount_centavos': preview.needsDeltaCentavos,
              'spent_at': backdatedSpentAt,
              'updated_at': now,
              'server_updated_at': null,
              'deleted_at': null,
              'sync_status': 'dirty',
            });
          }
          if (preview.funDeltaCentavos > 0) {
            final funExpId = _uuid.v4();
            createdIds.add(funExpId);
            await txn.insert('expenses', <String, Object?>{
              'id': funExpId,
              'user_id': uid,
              'cycle_id': cycle.id,
              'bucket_list_item_id': null,
              'bucket': ExpenseBucket.funMoney.dbValue,
              'category': 'Balance Adjustment',
              'note': cleanNote ?? 'Reconciled total cash (Fun share)',
              'amount_centavos': preview.funDeltaCentavos,
              'spent_at': backdatedSpentAt,
              'updated_at': now,
              'server_updated_at': null,
              'deleted_at': null,
              'sync_status': 'dirty',
            });
          }
          return BalanceReconciliationResult(
            preview: preview,
            cycleId: cycle.id,
            createdExpenseId: createdIds.isEmpty ? null : createdIds.first,
            createdExpenseIds: createdIds,
          );
        }

        final expenseId = _uuid.v4();
        await txn.insert('expenses', <String, Object?>{
          'id': expenseId,
          'user_id': uid,
          'cycle_id': cycle.id,
          'bucket_list_item_id': null,
          'bucket': bucket == ReconcileBucket.needs
              ? ExpenseBucket.needs.dbValue
              : ExpenseBucket.funMoney.dbValue,
          'category': 'Balance Adjustment',
          'note': cleanNote ??
              (bucket == ReconcileBucket.needs
                  ? 'Reconciled cash on hand'
                  : 'Reconciled Fun money balance'),
          'amount_centavos': preview.deltaCentavos,
          'spent_at': backdatedSpentAt,
          'updated_at': now,
          'server_updated_at': null,
          'deleted_at': null,
          'sync_status': 'dirty',
        });
        return BalanceReconciliationResult(
          preview: preview,
          cycleId: cycle.id,
          createdExpenseId: expenseId,
          createdExpenseIds: <String>[expenseId],
        );
      }

      if (bucket == ReconcileBucket.totalWallet) {
        await txn.update(
          'payday_cycles',
          <String, Object?>{
            'needs_budget_centavos':
                cycle.needsBudgetCentavos + preview.needsDeltaCentavos,
            'fun_budget_centavos':
                cycle.funBudgetCentavos + preview.funDeltaCentavos,
            'updated_at': now,
            'sync_status': 'dirty',
          },
          where: 'id = ? AND user_id = ?',
          whereArgs: <Object?>[cycle.id, uid],
        );
        return BalanceReconciliationResult(
          preview: preview,
          cycleId: cycle.id,
          previousNeedsBudgetCentavos: cycle.needsBudgetCentavos,
          previousFunBudgetCentavos: cycle.funBudgetCentavos,
        );
      }

      final previousBudget = bucket == ReconcileBucket.needs
          ? cycle.needsBudgetCentavos
          : cycle.funBudgetCentavos;
      final column = bucket == ReconcileBucket.needs
          ? 'needs_budget_centavos'
          : 'fun_budget_centavos';
      await txn.update(
        'payday_cycles',
        <String, Object?>{
          column: previousBudget + preview.deltaCentavos,
          'updated_at': now,
          'sync_status': 'dirty',
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[cycle.id, uid],
      );
      return BalanceReconciliationResult(
        preview: preview,
        cycleId: cycle.id,
        previousBucketBudgetCentavos: previousBudget,
      );
    });
  }

  /// Reverts a reconciliation applied by [reconcileBucketBalance].
  Future<void> undoBalanceReconciliation(
    BalanceReconciliationResult result, {
    String? userId,
    String? nowIso,
  }) async {
    final uid = userId ?? defaultUserId;
    final now = nowIso ?? TimeManila.nowManilaIso();
    final db = await _db.open();

    final idsToDelete = <String>{
      if (result.createdExpenseId != null) result.createdExpenseId!,
      ...result.createdExpenseIds,
    };
    if (idsToDelete.isNotEmpty) {
      await db.transaction((txn) async {
        for (final expId in idsToDelete) {
          await txn.update(
            'expenses',
            <String, Object?>{
              'deleted_at': now,
              'updated_at': now,
              'sync_status': 'dirty',
            },
            where: 'id = ? AND user_id = ?',
            whereArgs: <Object?>[expId, uid],
          );
        }
      });
      return;
    }

    if (result.previousNeedsBudgetCentavos != null ||
        result.previousFunBudgetCentavos != null) {
      final updates = <String, Object?>{
        'updated_at': now,
        'sync_status': 'dirty',
      };
      if (result.previousNeedsBudgetCentavos != null) {
        updates['needs_budget_centavos'] = result.previousNeedsBudgetCentavos;
      }
      if (result.previousFunBudgetCentavos != null) {
        updates['fun_budget_centavos'] = result.previousFunBudgetCentavos;
      }
      await db.update(
        'payday_cycles',
        updates,
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[result.cycleId, uid],
      );
      return;
    }

    if (result.previousBucketBudgetCentavos != null) {
      final column = result.preview.bucket == ReconcileBucket.needs
          ? 'needs_budget_centavos'
          : 'fun_budget_centavos';
      await db.update(
        'payday_cycles',
        <String, Object?>{
          column: result.previousBucketBudgetCentavos,
          'updated_at': now,
          'sync_status': 'dirty',
        },
        where: 'id = ? AND user_id = ?',
        whereArgs: <Object?>[result.cycleId, uid],
      );
    }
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
