/// Pure Dart domain enums and immutable models matching SQLite schema v1.
library;

const Object _unset = Object();

enum RecurringItemType {
  salaryDeduction('salary_deduction'),
  manualBill('manual_bill'),
  manualLoan('manual_loan'),
  flexibleLoan('flexible_loan');

  const RecurringItemType(this.dbValue);
  final String dbValue;

  static RecurringItemType fromDbValue(String value) {
    return RecurringItemType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown RecurringItemType',
      ),
    );
  }
}

enum BillingFrequency {
  monthly('monthly'),
  perPayday('per_payday'),
  flexible('flexible');

  const BillingFrequency(this.dbValue);
  final String dbValue;

  static BillingFrequency fromDbValue(String value) {
    return BillingFrequency.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown BillingFrequency',
      ),
    );
  }
}

enum PayCadence {
  semiMonthly('semi_monthly'),
  monthly('monthly'),
  biweekly('biweekly'),
  weekly('weekly');

  const PayCadence(this.dbValue);
  final String dbValue;

  static PayCadence fromDbValue(String value) {
    return PayCadence.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown PayCadence',
      ),
    );
  }
}

enum LeftoverStrategy {
  none,
  sweepToSavings,
  rollover,
  fresh,
  payFlexibleLoan,
}

enum ExtraIncomeMode {
  standard('standard'),
  savingsOnly('savings_only'),
  custom('custom'),
  flexibleLoan('flexible_loan');

  const ExtraIncomeMode(this.dbValue);
  final String dbValue;

  static ExtraIncomeMode fromDbValue(String value) {
    return ExtraIncomeMode.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown ExtraIncomeMode',
      ),
    );
  }
}

enum FlexibleLoanPaymentSource {
  externalCash,
  funMoney,
  savingsGoal,
}

enum SavingsGoalType {
  emergency('emergency'),
  sinking('sinking'),
  investment('investment'),
  custom('custom');

  const SavingsGoalType(this.dbValue);
  final String dbValue;

  static SavingsGoalType fromDbValue(String value) {
    return SavingsGoalType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown SavingsGoalType',
      ),
    );
  }
}

enum BucketItemType {
  item('item'),
  travel('travel');

  const BucketItemType(this.dbValue);
  final String dbValue;

  static BucketItemType fromDbValue(String value) {
    return BucketItemType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown BucketItemType',
      ),
    );
  }
}

enum BucketItemStatus {
  active('active'),
  ready('ready'),
  purchased('purchased'),
  archived('archived');

  const BucketItemStatus(this.dbValue);
  final String dbValue;

  static BucketItemStatus fromDbValue(String value) {
    return BucketItemStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown BucketItemStatus',
      ),
    );
  }
}

enum ExpenseBucket {
  needs('needs'),
  funMoney('fun_money'),
  bucketList('bucket_list');

  const ExpenseBucket(this.dbValue);
  final String dbValue;

  static ExpenseBucket fromDbValue(String value) {
    return ExpenseBucket.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => throw ArgumentError.value(
        value,
        'value',
        'Unknown ExpenseBucket',
      ),
    );
  }
}

class RecurringItemModel {
  const RecurringItemModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.itemType,
    required this.amountCentavos,
    this.dueDay,
    this.totalInstallments,
    this.paidInstallments = 0,
    this.isActive = true,
    BillingFrequency? billingFrequency,
    this.principalCentavos,
    this.paidCentavos = 0,
    this.priority = 1,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  }) : billingFrequency = billingFrequency ??
            (itemType == RecurringItemType.flexibleLoan
                ? BillingFrequency.flexible
                : BillingFrequency.monthly);

  final String id;
  final String userId;
  final String name;
  final RecurringItemType itemType;
  final int amountCentavos;
  final int? dueDay;
  final int? totalInstallments;
  final int paidInstallments;
  final bool isActive;
  final BillingFrequency billingFrequency;
  final int? principalCentavos;
  final int paidCentavos;
  final int priority;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  bool get isFlexibleLoan => itemType == RecurringItemType.flexibleLoan;

  /// Remaining installment count when [totalInstallments] is set, clamped at 0.
  int? get remainingInstallments {
    final total = totalInstallments;
    if (total == null) {
      return null;
    }
    final remaining = total - paidInstallments;
    return remaining < 0 ? 0 : remaining;
  }

  /// Remaining principal balance for flexible loans, clamped between 0 and principal.
  int get remainingBalanceCentavos {
    final principal = principalCentavos;
    if (principal == null || principal <= 0) {
      return 0;
    }
    final remaining = principal - paidCentavos;
    if (remaining < 0) return 0;
    if (remaining > principal) return principal;
    return remaining;
  }

  /// Paydown progress ratio in `[0.0, 1.0]` for flexible loans.
  double get flexibleProgress {
    final principal = principalCentavos;
    if (principal == null || principal <= 0) {
      return 0.0;
    }
    return (paidCentavos / principal).clamp(0.0, 1.0);
  }

  /// True when all installments or flexible principal balance have been settled.
  bool get isPaidOff => isFlexibleLoan
      ? (principalCentavos != null && paidCentavos >= principalCentavos!) ||
          !isActive
      : (totalInstallments != null && paidInstallments >= totalInstallments!) ||
          !isActive;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'name': name,
        'item_type': itemType.dbValue,
        'amount_centavos': amountCentavos,
        'due_day': dueDay,
        'total_installments': totalInstallments,
        'paid_installments': paidInstallments,
        'is_active': isActive ? 1 : 0,
        'billing_frequency': billingFrequency.dbValue,
        'principal_centavos': principalCentavos,
        'paid_centavos': paidCentavos,
        'priority': priority,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory RecurringItemModel.fromMap(Map<String, Object?> map) {
    final itemType = RecurringItemType.fromDbValue(map['item_type']! as String);
    final rawFrequency = map['billing_frequency'] as String?;
    return RecurringItemModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      name: map['name']! as String,
      itemType: itemType,
      amountCentavos: map['amount_centavos']! as int,
      dueDay: map['due_day'] as int?,
      totalInstallments: map['total_installments'] as int?,
      paidInstallments: (map['paid_installments'] as int?) ?? 0,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      billingFrequency: rawFrequency != null
          ? BillingFrequency.fromDbValue(rawFrequency)
          : (itemType == RecurringItemType.flexibleLoan
              ? BillingFrequency.flexible
              : BillingFrequency.monthly),
      principalCentavos: map['principal_centavos'] as int?,
      paidCentavos: (map['paid_centavos'] as int?) ?? 0,
      priority: (map['priority'] as int?) ?? 1,
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  RecurringItemModel copyWith({
    String? id,
    String? userId,
    String? name,
    RecurringItemType? itemType,
    int? amountCentavos,
    Object? dueDay = _unset,
    Object? totalInstallments = _unset,
    int? paidInstallments,
    bool? isActive,
    BillingFrequency? billingFrequency,
    Object? principalCentavos = _unset,
    int? paidCentavos,
    int? priority,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return RecurringItemModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      itemType: itemType ?? this.itemType,
      amountCentavos: amountCentavos ?? this.amountCentavos,
      dueDay: identical(dueDay, _unset) ? this.dueDay : dueDay as int?,
      totalInstallments: identical(totalInstallments, _unset)
          ? this.totalInstallments
          : totalInstallments as int?,
      paidInstallments: paidInstallments ?? this.paidInstallments,
      isActive: isActive ?? this.isActive,
      billingFrequency: billingFrequency ?? this.billingFrequency,
      principalCentavos: identical(principalCentavos, _unset)
          ? this.principalCentavos
          : principalCentavos as int?,
      paidCentavos: paidCentavos ?? this.paidCentavos,
      priority: priority ?? this.priority,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class RecurringPaymentModel {
  const RecurringPaymentModel({
    required this.id,
    required this.userId,
    required this.cycleId,
    required this.recurringItemId,
    required this.amountCentavos,
    this.status = 'paid',
    this.paidAt,
    this.note,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  });

  final String id;
  final String userId;
  final String cycleId;
  final String recurringItemId;
  final int amountCentavos;
  final String status;
  final String? paidAt;
  final String? note;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'cycle_id': cycleId,
        'recurring_item_id': recurringItemId,
        'amount_centavos': amountCentavos,
        'status': status,
        'paid_at': paidAt,
        'note': note,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory RecurringPaymentModel.fromMap(Map<String, Object?> map) {
    return RecurringPaymentModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      cycleId: map['cycle_id']! as String,
      recurringItemId: map['recurring_item_id']! as String,
      amountCentavos: map['amount_centavos']! as int,
      status: (map['status'] as String?) ?? 'paid',
      paidAt: map['paid_at'] as String?,
      note: map['note'] as String?,
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  RecurringPaymentModel copyWith({
    String? id,
    String? userId,
    String? cycleId,
    String? recurringItemId,
    int? amountCentavos,
    String? status,
    Object? paidAt = _unset,
    Object? note = _unset,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return RecurringPaymentModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      cycleId: cycleId ?? this.cycleId,
      recurringItemId: recurringItemId ?? this.recurringItemId,
      amountCentavos: amountCentavos ?? this.amountCentavos,
      status: status ?? this.status,
      paidAt: identical(paidAt, _unset) ? this.paidAt : paidAt as String?,
      note: identical(note, _unset) ? this.note : note as String?,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class PaydayCycleModel {
  const PaydayCycleModel({
    required this.id,
    required this.userId,
    required this.cycleLabel,
    required this.cadence,
    required this.startDate,
    required this.nextPaydayDate,
    required this.netIncomeCentavos,
    this.billsReservedCentavos = 0,
    this.needsPct = 50,
    this.wantsPct = 30,
    this.savingsPct = 20,
    this.funWantsPct = 50,
    this.needsBudgetCentavos = 0,
    this.funBudgetCentavos = 0,
    this.bucketBudgetCentavos = 0,
    this.savingsBudgetCentavos = 0,
    this.unassignedSavingsCentavos = 0,
    this.rolloverCentavos = 0,
    this.status = 'active',
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  });

  final String id;
  final String userId;
  final String cycleLabel;
  final PayCadence cadence;
  final String startDate;
  final String nextPaydayDate;
  final int netIncomeCentavos;
  final int billsReservedCentavos;
  final int needsPct;
  final int wantsPct;
  final int savingsPct;
  final int funWantsPct;
  final int needsBudgetCentavos;
  final int funBudgetCentavos;
  final int bucketBudgetCentavos;
  final int savingsBudgetCentavos;
  final int unassignedSavingsCentavos;
  final int rolloverCentavos;
  final String status;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'cycle_label': cycleLabel,
        'cadence': cadence.dbValue,
        'start_date': startDate,
        'next_payday_date': nextPaydayDate,
        'net_income_centavos': netIncomeCentavos,
        'bills_reserved_centavos': billsReservedCentavos,
        'needs_pct': needsPct,
        'wants_pct': wantsPct,
        'savings_pct': savingsPct,
        'fun_wants_pct': funWantsPct,
        'needs_budget_centavos': needsBudgetCentavos,
        'fun_budget_centavos': funBudgetCentavos,
        'bucket_budget_centavos': bucketBudgetCentavos,
        'savings_budget_centavos': savingsBudgetCentavos,
        'unassigned_savings_centavos': unassignedSavingsCentavos,
        'rollover_centavos': rolloverCentavos,
        'status': status,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory PaydayCycleModel.fromMap(Map<String, Object?> map) {
    return PaydayCycleModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      cycleLabel: map['cycle_label']! as String,
      cadence: PayCadence.fromDbValue(map['cadence']! as String),
      startDate: map['start_date']! as String,
      nextPaydayDate: map['next_payday_date']! as String,
      netIncomeCentavos: map['net_income_centavos']! as int,
      billsReservedCentavos: (map['bills_reserved_centavos'] as int?) ?? 0,
      needsPct: (map['needs_pct'] as int?) ?? 50,
      wantsPct: (map['wants_pct'] as int?) ?? 30,
      savingsPct: (map['savings_pct'] as int?) ?? 20,
      funWantsPct: (map['fun_wants_pct'] as int?) ?? 50,
      needsBudgetCentavos: (map['needs_budget_centavos'] as int?) ?? 0,
      funBudgetCentavos: (map['fun_budget_centavos'] as int?) ?? 0,
      bucketBudgetCentavos: (map['bucket_budget_centavos'] as int?) ?? 0,
      savingsBudgetCentavos: (map['savings_budget_centavos'] as int?) ?? 0,
      unassignedSavingsCentavos:
          (map['unassigned_savings_centavos'] as int?) ?? 0,
      rolloverCentavos: (map['rollover_centavos'] as int?) ?? 0,
      status: (map['status'] as String?) ?? 'active',
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  PaydayCycleModel copyWith({
    String? id,
    String? userId,
    String? cycleLabel,
    PayCadence? cadence,
    String? startDate,
    String? nextPaydayDate,
    int? netIncomeCentavos,
    int? billsReservedCentavos,
    int? needsPct,
    int? wantsPct,
    int? savingsPct,
    int? funWantsPct,
    int? needsBudgetCentavos,
    int? funBudgetCentavos,
    int? bucketBudgetCentavos,
    int? savingsBudgetCentavos,
    int? unassignedSavingsCentavos,
    int? rolloverCentavos,
    String? status,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return PaydayCycleModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      cycleLabel: cycleLabel ?? this.cycleLabel,
      cadence: cadence ?? this.cadence,
      startDate: startDate ?? this.startDate,
      nextPaydayDate: nextPaydayDate ?? this.nextPaydayDate,
      netIncomeCentavos: netIncomeCentavos ?? this.netIncomeCentavos,
      billsReservedCentavos:
          billsReservedCentavos ?? this.billsReservedCentavos,
      needsPct: needsPct ?? this.needsPct,
      wantsPct: wantsPct ?? this.wantsPct,
      savingsPct: savingsPct ?? this.savingsPct,
      funWantsPct: funWantsPct ?? this.funWantsPct,
      needsBudgetCentavos: needsBudgetCentavos ?? this.needsBudgetCentavos,
      funBudgetCentavos: funBudgetCentavos ?? this.funBudgetCentavos,
      bucketBudgetCentavos: bucketBudgetCentavos ?? this.bucketBudgetCentavos,
      savingsBudgetCentavos:
          savingsBudgetCentavos ?? this.savingsBudgetCentavos,
      unassignedSavingsCentavos:
          unassignedSavingsCentavos ?? this.unassignedSavingsCentavos,
      rolloverCentavos: rolloverCentavos ?? this.rolloverCentavos,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class SavingsGoalModel {
  const SavingsGoalModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.goalType,
    this.targetCentavos,
    this.currentCentavos = 0,
    this.targetDate,
    this.allocationWeight = 100,
    this.isActive = true,
    this.sortOrder = 0,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  });

  final String id;
  final String userId;
  final String name;
  final SavingsGoalType goalType;
  final int? targetCentavos;
  final int currentCentavos;
  final String? targetDate;
  final int allocationWeight;
  final bool isActive;
  final int sortOrder;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  /// Remaining centavos needed to reach [targetCentavos], or null if uncapped.
  int? get remainingToTargetCentavos {
    final target = targetCentavos;
    if (target == null) {
      return null;
    }
    final remaining = target - currentCentavos;
    return remaining < 0 ? 0 : remaining;
  }

  /// True when a finite target is set and has already been met or exceeded.
  bool get isFull {
    final remaining = remainingToTargetCentavos;
    return remaining != null && remaining == 0;
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'name': name,
        'goal_type': goalType.dbValue,
        'target_centavos': targetCentavos,
        'current_centavos': currentCentavos,
        'target_date': targetDate,
        'allocation_weight': allocationWeight,
        'is_active': isActive ? 1 : 0,
        'sort_order': sortOrder,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory SavingsGoalModel.fromMap(Map<String, Object?> map) {
    return SavingsGoalModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      name: map['name']! as String,
      goalType: SavingsGoalType.fromDbValue(map['goal_type']! as String),
      targetCentavos: map['target_centavos'] as int?,
      currentCentavos: (map['current_centavos'] as int?) ?? 0,
      targetDate: map['target_date'] as String?,
      allocationWeight: (map['allocation_weight'] as int?) ?? 100,
      isActive: ((map['is_active'] as int?) ?? 1) == 1,
      sortOrder: (map['sort_order'] as int?) ?? 0,
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  SavingsGoalModel copyWith({
    String? id,
    String? userId,
    String? name,
    SavingsGoalType? goalType,
    Object? targetCentavos = _unset,
    int? currentCentavos,
    Object? targetDate = _unset,
    int? allocationWeight,
    bool? isActive,
    int? sortOrder,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return SavingsGoalModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      goalType: goalType ?? this.goalType,
      targetCentavos: identical(targetCentavos, _unset)
          ? this.targetCentavos
          : targetCentavos as int?,
      currentCentavos: currentCentavos ?? this.currentCentavos,
      targetDate: identical(targetDate, _unset)
          ? this.targetDate
          : targetDate as String?,
      allocationWeight: allocationWeight ?? this.allocationWeight,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class SavingsTransactionModel {
  const SavingsTransactionModel({
    required this.id,
    required this.userId,
    this.goalId,
    this.cycleId,
    required this.txType,
    required this.amountCentavos,
    this.note,
    required this.txDate,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String userId;
  final String? goalId;
  final String? cycleId;
  final String txType;
  final int amountCentavos;
  final String? note;
  final String txDate;
  final String updatedAt;
  final String? deletedAt;

  factory SavingsTransactionModel.fromMap(Map<String, Object?> map) {
    return SavingsTransactionModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      goalId: map['goal_id'] as String?,
      cycleId: map['cycle_id'] as String?,
      txType: map['tx_type']! as String,
      amountCentavos: (map['amount_centavos'] as int?) ?? 0,
      note: map['note'] as String?,
      txDate: map['tx_date']! as String,
      updatedAt: map['updated_at']! as String,
      deletedAt: map['deleted_at'] as String?,
    );
  }
}

class BucketListItemModel {
  const BucketListItemModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.itemType,
    required this.targetCentavos,
    this.fundedCentavos = 0,
    this.priority = 1,
    this.targetDate,
    this.referenceUrl,
    this.localImagePath,
    this.coolingOffUntil,
    this.status = BucketItemStatus.active,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  });

  final String id;
  final String userId;
  final String title;
  final BucketItemType itemType;
  final int targetCentavos;
  final int fundedCentavos;
  final int priority;
  final String? targetDate;
  final String? referenceUrl;
  final String? localImagePath;
  final String? coolingOffUntil;
  final BucketItemStatus status;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  int get remainingToTargetCentavos {
    final remaining = targetCentavos - fundedCentavos;
    return remaining < 0 ? 0 : remaining;
  }

  bool get isReady =>
      status == BucketItemStatus.ready || fundedCentavos >= targetCentavos;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'title': title,
        'item_type': itemType.dbValue,
        'target_centavos': targetCentavos,
        'funded_centavos': fundedCentavos,
        'priority': priority,
        'target_date': targetDate,
        'reference_url': referenceUrl,
        'local_image_path': localImagePath,
        'cooling_off_until': coolingOffUntil,
        'status': status.dbValue,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory BucketListItemModel.fromMap(Map<String, Object?> map) {
    return BucketListItemModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      title: map['title']! as String,
      itemType: BucketItemType.fromDbValue(map['item_type']! as String),
      targetCentavos: map['target_centavos']! as int,
      fundedCentavos: (map['funded_centavos'] as int?) ?? 0,
      priority: (map['priority'] as int?) ?? 1,
      targetDate: map['target_date'] as String?,
      referenceUrl: map['reference_url'] as String?,
      localImagePath: map['local_image_path'] as String?,
      coolingOffUntil: map['cooling_off_until'] as String?,
      status: BucketItemStatus.fromDbValue(
        (map['status'] as String?) ?? 'active',
      ),
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  BucketListItemModel copyWith({
    String? id,
    String? userId,
    String? title,
    BucketItemType? itemType,
    int? targetCentavos,
    int? fundedCentavos,
    int? priority,
    Object? targetDate = _unset,
    Object? referenceUrl = _unset,
    Object? localImagePath = _unset,
    Object? coolingOffUntil = _unset,
    BucketItemStatus? status,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return BucketListItemModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      itemType: itemType ?? this.itemType,
      targetCentavos: targetCentavos ?? this.targetCentavos,
      fundedCentavos: fundedCentavos ?? this.fundedCentavos,
      priority: priority ?? this.priority,
      targetDate: identical(targetDate, _unset)
          ? this.targetDate
          : targetDate as String?,
      referenceUrl: identical(referenceUrl, _unset)
          ? this.referenceUrl
          : referenceUrl as String?,
      localImagePath: identical(localImagePath, _unset)
          ? this.localImagePath
          : localImagePath as String?,
      coolingOffUntil: identical(coolingOffUntil, _unset)
          ? this.coolingOffUntil
          : coolingOffUntil as String?,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class ExpenseModel {
  const ExpenseModel({
    required this.id,
    required this.userId,
    required this.cycleId,
    this.bucketListItemId,
    required this.bucket,
    required this.category,
    this.note,
    required this.amountCentavos,
    required this.spentAt,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  });

  final String id;
  final String userId;
  final String cycleId;
  final String? bucketListItemId;
  final ExpenseBucket bucket;
  final String category;
  final String? note;
  final int amountCentavos;
  final String spentAt;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'cycle_id': cycleId,
        'bucket_list_item_id': bucketListItemId,
        'bucket': bucket.dbValue,
        'category': category,
        'note': note,
        'amount_centavos': amountCentavos,
        'spent_at': spentAt,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory ExpenseModel.fromMap(Map<String, Object?> map) {
    return ExpenseModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      cycleId: map['cycle_id']! as String,
      bucketListItemId: map['bucket_list_item_id'] as String?,
      bucket: ExpenseBucket.fromDbValue(map['bucket']! as String),
      category: map['category']! as String,
      note: map['note'] as String?,
      amountCentavos: map['amount_centavos']! as int,
      spentAt: map['spent_at']! as String,
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  ExpenseModel copyWith({
    String? id,
    String? userId,
    String? cycleId,
    Object? bucketListItemId = _unset,
    ExpenseBucket? bucket,
    String? category,
    Object? note = _unset,
    int? amountCentavos,
    String? spentAt,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return ExpenseModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      cycleId: cycleId ?? this.cycleId,
      bucketListItemId: identical(bucketListItemId, _unset)
          ? this.bucketListItemId
          : bucketListItemId as String?,
      bucket: bucket ?? this.bucket,
      category: category ?? this.category,
      note: identical(note, _unset) ? this.note : note as String?,
      amountCentavos: amountCentavos ?? this.amountCentavos,
      spentAt: spentAt ?? this.spentAt,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}

class KeywordRuleModel {
  const KeywordRuleModel({
    required this.id,
    required this.userId,
    required this.keyword,
    required this.bucket,
    required this.category,
    this.hitCount = 1,
    required this.updatedAt,
    this.serverUpdatedAt,
    this.deletedAt,
    this.syncStatus = 'dirty',
  });

  final String id;
  final String userId;
  final String keyword;
  final ExpenseBucket bucket;
  final String category;
  final int hitCount;
  final String updatedAt;
  final String? serverUpdatedAt;
  final String? deletedAt;
  final String syncStatus;

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'user_id': userId,
        'keyword': keyword,
        'bucket': bucket.dbValue,
        'category': category,
        'hit_count': hitCount,
        'updated_at': updatedAt,
        'server_updated_at': serverUpdatedAt,
        'deleted_at': deletedAt,
        'sync_status': syncStatus,
      };

  factory KeywordRuleModel.fromMap(Map<String, Object?> map) {
    return KeywordRuleModel(
      id: map['id']! as String,
      userId: map['user_id']! as String,
      keyword: map['keyword']! as String,
      bucket: ExpenseBucket.fromDbValue(map['bucket']! as String),
      category: map['category']! as String,
      hitCount: (map['hit_count'] as int?) ?? 1,
      updatedAt: map['updated_at']! as String,
      serverUpdatedAt: map['server_updated_at'] as String?,
      deletedAt: map['deleted_at'] as String?,
      syncStatus: (map['sync_status'] as String?) ?? 'dirty',
    );
  }

  KeywordRuleModel copyWith({
    String? id,
    String? userId,
    String? keyword,
    ExpenseBucket? bucket,
    String? category,
    int? hitCount,
    String? updatedAt,
    Object? serverUpdatedAt = _unset,
    Object? deletedAt = _unset,
    String? syncStatus,
  }) {
    return KeywordRuleModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      keyword: keyword ?? this.keyword,
      bucket: bucket ?? this.bucket,
      category: category ?? this.category,
      hitCount: hitCount ?? this.hitCount,
      updatedAt: updatedAt ?? this.updatedAt,
      serverUpdatedAt: identical(serverUpdatedAt, _unset)
          ? this.serverUpdatedAt
          : serverUpdatedAt as String?,
      deletedAt:
          identical(deletedAt, _unset) ? this.deletedAt : deletedAt as String?,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }
}
