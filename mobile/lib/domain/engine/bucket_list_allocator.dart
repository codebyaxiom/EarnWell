import 'dart:math';

import '../../core/utils/time_manila.dart';
import '../models/budget_models.dart';

class BucketListGrant {
  const BucketListGrant({
    required this.itemId,
    required this.title,
    required this.amountCentavos,
    required this.previousFundedCentavos,
    required this.newFundedCentavos,
    required this.reachedReady,
  });

  final String itemId;
  final String title;
  final int amountCentavos;
  final int previousFundedCentavos;
  final int newFundedCentavos;
  final bool reachedReady;
}

class BucketListAllocationResult {
  const BucketListAllocationResult({
    required this.totalRequestedCentavos,
    required this.grants,
    required this.overflowCentavos,
    required this.totalAllocatedCentavos,
  });

  final int totalRequestedCentavos;
  final List<BucketListGrant> grants;
  final int overflowCentavos;
  final int totalAllocatedCentavos;
}

/// Priority waterfall allocator and cooling-off helper for Bucket List items.
abstract final class BucketListAllocator {
  /// Allocates [amountCentavos] sequentially to active unfunded items ordered by
  /// `priority ASC, id ASC`. Unspent funds return as [overflowCentavos].
  static BucketListAllocationResult allocate({
    required int amountCentavos,
    required List<BucketListItemModel> items,
  }) {
    if (amountCentavos < 0) {
      throw ArgumentError.value(
        amountCentavos,
        'amountCentavos',
        'Cannot allocate negative bucket list amount.',
      );
    }
    if (amountCentavos == 0) {
      return const BucketListAllocationResult(
        totalRequestedCentavos: 0,
        grants: <BucketListGrant>[],
        overflowCentavos: 0,
        totalAllocatedCentavos: 0,
      );
    }

    final eligible = items
        .where(
          (item) =>
              item.deletedAt == null &&
              item.status == BucketItemStatus.active &&
              item.fundedCentavos < item.targetCentavos,
        )
        .toList()
      ..sort((a, b) {
        final prioCmp = a.priority.compareTo(b.priority);
        return prioCmp != 0 ? prioCmp : a.id.compareTo(b.id);
      });

    var remaining = amountCentavos;
    var totalAllocated = 0;
    final grants = <BucketListGrant>[];

    for (final item in eligible) {
      if (remaining <= 0) break;
      final needed = item.targetCentavos - item.fundedCentavos;
      final grant = min(remaining, needed);
      if (grant <= 0) continue;

      final newFunded = item.fundedCentavos + grant;
      grants.add(
        BucketListGrant(
          itemId: item.id,
          title: item.title,
          amountCentavos: grant,
          previousFundedCentavos: item.fundedCentavos,
          newFundedCentavos: newFunded,
          reachedReady: newFunded >= item.targetCentavos,
        ),
      );

      remaining -= grant;
      totalAllocated += grant;
    }

    return BucketListAllocationResult(
      totalRequestedCentavos: amountCentavos,
      grants: grants,
      overflowCentavos: remaining,
      totalAllocatedCentavos: totalAllocated,
    );
  }

  /// Returns positive cooling-off days remaining relative to [todayYmd], or 0.
  static int coolingOffDaysRemaining(
    BucketListItemModel item, {
    required String todayYmd,
  }) {
    final until = item.coolingOffUntil;
    if (until == null || until.trim().isEmpty) {
      return 0;
    }
    final days = TimeManila.daysBetweenYmd(todayYmd, until);
    return days > 0 ? days : 0;
  }

  /// True while [item] is still inside its cooling-off period on [todayYmd].
  static bool isInCoolingOff(
    BucketListItemModel item, {
    required String todayYmd,
  }) {
    return coolingOffDaysRemaining(item, todayYmd: todayYmd) > 0;
  }
}
