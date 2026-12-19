import 'package:flutter/foundation.dart';

import '../../sync/ids.dart';
import '../../sync/sync_store.dart';

@immutable
class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.shopId,
    required this.menuItemId,
    required this.unit,
    required this.quantity,
    required this.lowStockThreshold,
    this.lastAdjustReason,
    required this.createdAt,
  });

  final String id;
  final String shopId;
  final String menuItemId;
  final String unit;
  final num quantity;
  final num lowStockThreshold;
  final String? lastAdjustReason;
  final DateTime createdAt;

  bool get isLow => quantity <= lowStockThreshold;

  factory InventoryItem.fromMap(Map<dynamic, dynamic> m) => InventoryItem(
    id: m['id'] as String,
    shopId: m['shopId'] as String? ?? '',
    menuItemId: m['menuItemId'] as String? ?? '',
    unit: m['unit'] as String? ?? '',
    quantity: m['quantity'] as num? ?? 0,
    lowStockThreshold: m['lowStockThreshold'] as num? ?? 0,
    lastAdjustReason: m['lastAdjustReason'] as String?,
    createdAt: DateTime.tryParse('${m['createdAt']}') ?? DateTime.now(),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'shopId': shopId,
    'menuItemId': menuItemId,
    'unit': unit,
    'quantity': quantity,
    'lowStockThreshold': lowStockThreshold,
    if (lastAdjustReason != null) 'lastAdjustReason': lastAdjustReason,
    'createdAt': createdAt.toIso8601String(),
  };
}

/// Offline-first inventory. Stock changes are queued as deltas.
class InventoryRepository {
  InventoryRepository(this._store);

  final SyncStore _store;
  static const _c = SyncCollections.inventoryItems;

  List<InventoryItem> getAll({String? shopId}) {
    final list = <InventoryItem>[];
    for (final m in _store.box(_c).values) {
      try {
        final item = InventoryItem.fromMap(m);
        if (shopId == null || item.shopId == shopId) list.add(item);
      } catch (_) {}
    }
    list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  }

  Stream<List<InventoryItem>> watch({String? shopId}) async* {
    yield getAll(shopId: shopId);
    yield* _store.box(_c).watch().map((_) => getAll(shopId: shopId));
  }

  Future<void> add({
    required String shopId,
    required String menuItemId,
    required String unit,
    required num quantity,
    required num lowStockThreshold,
    String? reason,
  }) async {
    final item = InventoryItem(
      id: uuidV4(),
      shopId: shopId,
      menuItemId: menuItemId,
      unit: unit,
      quantity: quantity,
      lowStockThreshold: lowStockThreshold,
      lastAdjustReason: reason,
      createdAt: DateTime.now(),
    );
    final record = item.toMap();
    await _store.box(_c).put(item.id, record);
    await _store.enqueueCreate(_c, item.id, record, shopId: shopId);
  }

  /// Applies [delta] locally right away; the server re-checks stock on push.
  Future<bool> adjust(String id, num delta, {String? reason}) async {
    final m = _store.box(_c).get(id);
    if (m == null) return false;
    final next = ((m['quantity'] as num?) ?? 0) + delta;
    if (next < 0) return false;
    await _store.box(_c).put(id, {
      ...m,
      'quantity': next,
      if (reason != null && reason.isNotEmpty) 'lastAdjustReason': reason,
    });
    await _store.enqueueAdjust(_c, id, delta, reason: reason);
    return true;
  }
}
