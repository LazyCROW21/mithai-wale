import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_models.dart';
import '../../core/auth/auth_notifier.dart';
import '../../core/database/models/menu_item_model.dart';
import '../../core/database/repositories/inventory_repository.dart';
import '../../core/database/repositories/menu_repository.dart';
import '../../core/di/service_locator.dart';
import '../../core/state/shop_filter.dart';
import '../../core/widgets/admin_scaffold.dart';
import '../../l10n/l10n.dart';
import 'widgets/smart_stock_manage_dialog.dart';

/// Local, offline-first inventory list (updates live as sync writes to Hive),
/// narrowed by the global shop filter. Store-scoped users only ever have their
/// own shop's stock on the device (the server sends nothing else).
final inventoryProvider = StreamProvider.autoDispose<List<InventoryItem>>((
  ref,
) {
  final shopId = ref.watch(shopFilterProvider);
  return sl<InventoryRepository>().watch(shopId: shopId);
});

final _inventoryMenuProvider = StreamProvider.autoDispose<List<MenuItem>>((
  ref,
) =>
    sl<IMenuRepository>().watchAll());

String _fmt(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toString();

class InventoryPage extends ConsumerWidget {
  const InventoryPage({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final session = ref.read(sessionProvider);
    final menuItems = await sl<IMenuRepository>().getAll();
    if (!context.mounted) return;
    if (menuItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.inventoryNoMenuItems)),
      );
      return;
    }

    final unit = TextEditingController();
    final qty = TextEditingController(text: '0');
    final low = TextEditingController(text: '0');
    final reason = TextEditingController(text: l10n.inventoryReasonRestock);
    final formKey = GlobalKey<FormState>();

    // Store-scoped: own shop. Franchise admin: the filtered shop, else must pick.
    String? shopId = ref.read(defaultShopIdProvider);
    if (session.isStoreScoped && shopId == null) return;

    final existingAll = sl<InventoryRepository>().getAll();
    List<MenuItem> availableForShop(String? sId) {
      if (sId == null) return menuItems;
      final existing = existingAll.where((e) => e.shopId == sId).toList();
      return menuItems.where((m) {
        final alreadyAdded = existing.any((e) => e.menuItemId == m.id);
        return !alreadyAdded;
      }).toList();
    }

    var available = availableForShop(shopId);
    MenuItem? selectedMenu = available.isNotEmpty ? available.first : null;
    if (selectedMenu != null) unit.text = selectedMenu.unit;

    String? number(String? v) {
      final n = num.tryParse(v ?? '');
      return n == null || n < 0 ? l10n.authFieldRequired : null;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(l10n.inventoryAdd),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Only the franchise admin chooses a shop.
                  if (session.isFranchiseAdmin)
                    DropdownButtonFormField<String>(
                      initialValue: shopId,
                      decoration: InputDecoration(
                        labelText: l10n.inventoryShop,
                      ),
                      items: [
                        for (final s in session.shops)
                          DropdownMenuItem(value: s.id, child: Text(s.name)),
                      ],
                      validator: (v) =>
                          v == null ? l10n.orderShopRequired : null,
                      onChanged: (v) {
                        setState(() {
                          shopId = v ?? shopId;
                          available = availableForShop(shopId);
                          selectedMenu =
                              available.isNotEmpty ? available.first : null;
                          unit.text = selectedMenu?.unit ?? '';
                        });
                      },
                    ),
                  if (available.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        l10n.inventoryAllMenuAdded,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else ...[
                    DropdownButtonFormField<MenuItem>(
                      initialValue: selectedMenu,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.inventorySelectMenuItem,
                      ),
                      items: [
                        for (final m in available)
                          DropdownMenuItem(
                            value: m,
                            child: Text(
                              '${m.title} (${m.unit})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      validator: (v) =>
                          v == null ? l10n.authFieldRequired : null,
                      onChanged: (v) {
                        setState(() {
                          selectedMenu = v;
                          if (v != null) unit.text = v.unit;
                        });
                      },
                    ),
                    TextFormField(
                      controller: unit,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: l10n.inventoryUnit,
                        filled: true,
                      ),
                    ),
                    TextFormField(
                      controller: qty,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: l10n.inventoryQuantity,
                      ),
                      validator: number,
                    ),
                    TextFormField(
                      controller: low,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: l10n.inventoryLowStock,
                      ),
                      validator: number,
                    ),
                    TextFormField(
                      controller: reason,
                      decoration: InputDecoration(
                        labelText: l10n.inventoryReason,
                        hintText: l10n.inventoryReasonHint,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.actionCancel),
            ),
            if (available.isNotEmpty)
              FilledButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.pop(ctx, true);
                  }
                },
                child: Text(l10n.actionSave),
              ),
          ],
        ),
      ),
    );
    if (ok != true || selectedMenu == null) return;

    await sl<InventoryRepository>().add(
      shopId: shopId!,
      menuItemId: selectedMenu!.id,
      unit: selectedMenu!.unit,
      quantity: num.parse(qty.text),
      lowStockThreshold: num.parse(low.text),
      reason: reason.text.trim().isEmpty ? null : reason.text.trim(),
    );
  }

  Future<void> _adjust(
    BuildContext context,
    InventoryItem item,
    String itemName,
  ) async {
    final l10n = context.l10n;
    final delta = TextEditingController();
    final reason = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final quickReasons = [
      l10n.inventoryReasonRestock,
      l10n.inventoryReasonWastage,
      l10n.inventoryReasonCorrection,
      l10n.inventoryReasonProduction,
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n.inventoryAdjust}: $itemName'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: delta,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: l10n.inventoryAdjustBy,
                    helperText:
                        '${l10n.inventoryQuantity}: ${_fmt(item.quantity)} ${item.unit}',
                  ),
                  validator: (v) {
                    final n = num.tryParse(v ?? '');
                    if (n == null) return l10n.authFieldRequired;
                    return item.quantity + n < 0 ? l10n.inventoryLow : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: reason,
                  decoration: InputDecoration(
                    labelText: l10n.inventoryReason,
                    hintText: l10n.inventoryReasonHint,
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? l10n.inventoryReasonRequired
                      : null,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in quickReasons)
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => reason.text = r,
                        child: Text(r),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await sl<InventoryRepository>().adjust(
      item.id,
      num.parse(delta.text),
      reason: reason.text.trim(),
    );
  }

  Future<void> _openSmartManage(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final shopId =
        ref.read(shopFilterProvider) ?? ref.read(defaultShopIdProvider);
    final updatedCount = await showDialog<int>(
      context: context,
      builder: (_) => SmartStockManageDialog(shopId: shopId),
    );
    if (updatedCount != null && updatedCount > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.inventorySmartSuccess(updatedCount))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final session = ref.watch(sessionProvider);
    final items = ref.watch(inventoryProvider);
    final menuItems = ref.watch(_inventoryMenuProvider).valueOrNull ?? const [];
    final menuById = {for (final m in menuItems) m.id: m};
    final shopNames = {for (final s in session.shops) s.id: s.name};
    // Employees can view stock but not change it (server: owner/manager write).
    final canEdit = session.role != AppRole.employee;

    return AdminScaffold(
      title: l10n.navInventory,
      addLabel: l10n.inventoryAdd,
      onAdd: canEdit ? () => _add(context, ref) : null,
      actions: const [ShopFilterButton(), SizedBox(width: 8)],
      body: Column(
        children: [
          if (canEdit)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => _openSmartManage(context, ref),
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(l10n.inventorySmartManage),
                  ),
                ],
              ),
            ),
          Expanded(
            child: items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ErrorRetry(
                error: e,
                onRetry: () => ref.invalidate(inventoryProvider),
              ),
              data: (list) {
                final sorted = List<InventoryItem>.from(list)
                  ..sort((a, b) {
                    final nameA = menuById[a.menuItemId]?.title ?? a.menuItemId;
                    final nameB = menuById[b.menuItemId]?.title ?? b.menuItemId;
                    return nameA.toLowerCase().compareTo(nameB.toLowerCase());
                  });
                return sorted.isEmpty
                    ? Center(child: Text(l10n.inventoryEmpty))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        itemCount: sorted.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final it = sorted[i];
                          final itemName =
                              menuById[it.menuItemId]?.title ?? it.menuItemId;
                          final cs = Theme.of(context).colorScheme;
                          final subtitleParts = <String>[
                            if (session.isFranchiseAdmin &&
                                (shopNames[it.shopId] ?? '').isNotEmpty)
                              shopNames[it.shopId]!,
                            if (it.lastAdjustReason != null &&
                                it.lastAdjustReason!.isNotEmpty)
                              l10n.inventoryLastReason(it.lastAdjustReason!),
                          ];
                          return Card(
                            elevation: 1,
                            child: ListTile(
                              leading: Icon(
                                it.isLow
                                    ? Icons.warning_amber_rounded
                                    : Icons.inventory_2_outlined,
                                color: it.isLow ? cs.error : null,
                              ),
                              title: Text(itemName),
                              subtitle: subtitleParts.isNotEmpty
                                  ? Text(subtitleParts.join(' • '))
                                  : null,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (it.isLow)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Text(
                                        l10n.inventoryLow,
                                        style: TextStyle(color: cs.error),
                                      ),
                                    ),
                                  Text(
                                    '${_fmt(it.quantity)} ${it.unit}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  if (canEdit) ...[
                                    const SizedBox(width: 8),
                                    Material(
                                      elevation: 2,
                                      shadowColor: Colors.black26,
                                      shape: const CircleBorder(),
                                      color: cs.surfaceContainerHigh,
                                      child: IconButton(
                                        tooltip: l10n.inventoryAdjust,
                                        icon: const Icon(Icons.tune),
                                        onPressed: () =>
                                            _adjust(context, it, itemName),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      );
              },
            ),
          ),
        ],
      ),
    );
  }
}
