import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/models/menu_item_model.dart';
import '../../../core/database/models/order_model.dart';
import '../../../core/database/repositories/inventory_repository.dart';
import '../../../core/database/repositories/menu_repository.dart';
import '../../../core/database/repositories/orders_repository.dart';
import '../../../core/di/service_locator.dart';
import '../../../l10n/l10n.dart';

class _EditableOrderLine {
  _EditableOrderLine({
    required this.itemIndex,
    required this.original,
    required num initialQty,
  }) : controller = TextEditingController(text: _fmtQty(initialQty));

  final int itemIndex;
  final OrderItemDetail original;
  final TextEditingController controller;

  double get parsedQty => double.tryParse(controller.text.trim()) ?? 0.0;

  void dispose() => controller.dispose();
}

class _OrderGroup {
  _OrderGroup({required this.order, required this.lines});

  final OrderModel order;
  final List<_EditableOrderLine> lines;
}

String _fmtQty(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toString();

class SmartStockManageDialog extends ConsumerStatefulWidget {
  const SmartStockManageDialog({super.key, this.shopId});

  final String? shopId;

  @override
  ConsumerState<SmartStockManageDialog> createState() =>
      _SmartStockManageDialogState();
}

class _SmartStockManageDialogState
    extends ConsumerState<SmartStockManageDialog> {
  late DateTimeRange _range;
  late TextEditingController _reasonController;
  final _formKey = GlobalKey<FormState>();
  List<_OrderGroup> _groups = [];
  List<InventoryItem> _inventory = [];
  Map<String, MenuItem> _menuById = {};
  Map<String, MenuItem> _menuByTitle = {};
  bool _updateOrderQty = false;
  bool _saving = false;
  bool _reasonEdited = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _range = DateTimeRange(start: today, end: today);
    _reasonController = TextEditingController();
    _loadData();
    _loadMenu();
  }

  Future<void> _loadMenu() async {
    final items = await sl<IMenuRepository>().getAll();
    if (!mounted) return;
    setState(() {
      _menuById = {for (final m in items) m.id: m};
      _menuByTitle = {for (final m in items) m.title.toLowerCase().trim(): m};
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_reasonEdited && _reasonController.text.isEmpty) {
      _reasonController.text =
          context.l10n.inventoryDefaultSalesReason(_formatRange(context));
    }
  }

  @override
  void dispose() {
    for (final g in _groups) {
      for (final l in g.lines) {
        l.dispose();
      }
    }
    _reasonController.dispose();
    super.dispose();
  }

  void _disposeGroups() {
    for (final g in _groups) {
      for (final l in g.lines) {
        l.dispose();
      }
    }
    _groups = [];
  }

  void _loadData() {
    _disposeGroups();
    final orders = sl<IOrdersRepository>().getAllSync();
    _inventory = sl<InventoryRepository>().getAll(shopId: widget.shopId);

    final start = dayOf(_range.start);
    final end = dayOf(_range.end);

    final nextGroups = <_OrderGroup>[];
    for (final order in orders) {
      if (widget.shopId != null && order.shopId != widget.shopId) continue;

      final matching = <_EditableOrderLine>[];
      for (var i = 0; i < order.items.length; i++) {
        final item = order.items[i];
        if (OrderStatus.isClosed(item.status)) continue;
        final d = dayOf(item.deliveryDate);
        if (!d.isBefore(start) && !d.isAfter(end)) {
          matching.add(
            _EditableOrderLine(
              itemIndex: i,
              original: item,
              initialQty: item.quantity,
            ),
          );
        }
      }
      if (matching.isNotEmpty) {
        nextGroups.add(_OrderGroup(order: order, lines: matching));
      }
    }
    _groups = nextGroups;
  }

  String _formatRange(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final s = dayOf(_range.start);
    final e = dayOf(_range.end);
    final now = dayOf(DateTime.now());
    if (s == now && e == now) {
      return '${context.l10n.inventoryToday} (${loc.formatShortMonthDay(s)})';
    }
    if (s == e) return loc.formatMediumDate(s);
    return '${loc.formatShortMonthDay(s)} – ${loc.formatShortMonthDay(e)}';
  }

  InventoryItem? _matchInventory(String? shopId, String itemName) {
    final target = itemName.toLowerCase().trim();
    final menuItem = _menuByTitle[target];
    if (menuItem == null) return null;
    for (final inv in _inventory) {
      if (shopId != null && inv.shopId.isNotEmpty && inv.shopId != shopId) {
        continue;
      }
      if (inv.menuItemId == menuItem.id) return inv;
    }
    return null;
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _range = DateTimeRange(
        start: dayOf(picked.start),
        end: dayOf(picked.end),
      );
      _loadData();
      if (!_reasonEdited) {
        _reasonController.text =
            context.l10n.inventoryDefaultSalesReason(_formatRange(context));
      }
    });
  }

  void _resetToToday() {
    final now = dayOf(DateTime.now());
    setState(() {
      _range = DateTimeRange(start: now, end: now);
      _loadData();
      if (!_reasonEdited) {
        _reasonController.text =
            context.l10n.inventoryDefaultSalesReason(_formatRange(context));
      }
    });
  }

  Future<void> _apply() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = context.l10n;
    final reason = _reasonController.text.trim();

    // Aggregate total deductions per inventory item id.
    final deductions = <String, double>{};
    final invById = <String, InventoryItem>{};
    for (final group in _groups) {
      for (final line in group.lines) {
        final qty = line.parsedQty;
        if (qty <= 0) continue;
        final inv = _matchInventory(group.order.shopId, line.original.name);
        if (inv != null) {
          invById[inv.id] = inv;
          deductions[inv.id] = (deductions[inv.id] ?? 0) + qty;
        }
      }
    }

    // Validate sufficient stock before applying any changes.
    for (final entry in deductions.entries) {
      final inv = invById[entry.key]!;
      final itemName = _menuById[inv.menuItemId]?.title ?? inv.menuItemId;
      if (inv.quantity - entry.value < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.inventoryInsufficientStockFor(itemName)),
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      var updatedInvCount = 0;
      final invRepo = sl<InventoryRepository>();
      for (final entry in deductions.entries) {
        final ok = await invRepo.adjust(
          entry.key,
          -entry.value,
          reason: reason,
        );
        if (ok) updatedInvCount++;
      }

      if (_updateOrderQty) {
        final ordersRepo = sl<IOrdersRepository>();
        for (final group in _groups) {
          var changed = false;
          final items = List<OrderItemDetail>.from(group.order.items);
          for (final line in group.lines) {
            final newQty = line.parsedQty;
            if (newQty != line.original.quantity) {
              items[line.itemIndex] =
                  items[line.itemIndex].copyWith(quantity: newQty);
              changed = true;
            }
          }
          if (changed) {
            await ordersRepo.save(group.order.copyWith(items: items));
          }
        }
      }

      if (!mounted) return;
      Navigator.pop(context, updatedInvCount);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = dayOf(DateTime.now());
    final isToday = dayOf(_range.start) == now && dayOf(_range.end) == now;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Icon(Icons.auto_awesome, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.inventorySmartManage, style: tt.titleLarge),
                          Text(
                            l10n.inventorySmartManageSubtitle,
                            style: tt.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      elevation: 2,
                      shadowColor: Colors.black26,
                      shape: const CircleBorder(),
                      color: cs.surfaceContainerHigh,
                      child: IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: _saving ? null : () => Navigator.pop(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Date range selector bar
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _saving ? null : _pickDateRange,
                      icon: const Icon(Icons.date_range),
                      label: Text(
                        '${l10n.inventoryDateRange}: ${_formatRange(context)}',
                      ),
                    ),
                    if (!isToday)
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _resetToToday,
                        icon: const Icon(Icons.today),
                        label: Text(l10n.inventoryToday),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Sales items table grouped by order-id
                Expanded(
                  child: _groups.isEmpty
                      ? Center(
                          child: Text(
                            l10n.inventoryNoSalesInRange,
                            style: tt.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _groups.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final group = _groups[idx];
                            final order = group.order;
                            final headerId = order.token != null &&
                                    order.token!.isNotEmpty
                                ? '${order.token} (${order.id})'
                                : order.id;
                            return Card(
                              elevation: 1.5,
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.receipt_long_outlined,
                                          size: 18,
                                          color: cs.primary,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            l10n.inventoryOrderHeader(headerId),
                                            style: tt.titleSmall?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        if (order.customerName.isNotEmpty)
                                          Text(
                                            order.customerName,
                                            style: tt.bodySmall?.copyWith(
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const Divider(height: 16),
                                    Table(
                                      columnWidths: const {
                                        0: FlexColumnWidth(3),
                                        1: FlexColumnWidth(1.2),
                                        2: FlexColumnWidth(1.8),
                                        3: FlexColumnWidth(2),
                                      },
                                      defaultVerticalAlignment:
                                          TableCellVerticalAlignment.middle,
                                      children: [
                                        TableRow(
                                          decoration: BoxDecoration(
                                            color: cs.surfaceContainerHighest
                                                .withValues(alpha: 0.5),
                                          ),
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 6,
                                              ),
                                              child: Text(
                                                l10n.inventoryItemColumn,
                                                style: tt.labelMedium,
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 6,
                                              ),
                                              child: Text(
                                                l10n.inventoryUnitColumn,
                                                style: tt.labelMedium,
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 6,
                                              ),
                                              child: Text(
                                                l10n.inventoryQtyColumn,
                                                style: tt.labelMedium,
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 6,
                                              ),
                                              child: Text(
                                                l10n.inventoryStockColumn,
                                                style: tt.labelMedium,
                                              ),
                                            ),
                                          ],
                                        ),
                                        for (final line in group.lines)
                                          _buildItemRow(
                                            context,
                                            group.order.shopId,
                                            line,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),

                if (_groups.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _reasonController,
                    onChanged: (_) => _reasonEdited = true,
                    decoration: InputDecoration(
                      labelText: l10n.inventoryReason,
                      hintText: l10n.inventoryReasonHint,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? l10n.inventoryReasonRequired
                        : null,
                  ),
                  const SizedBox(height: 4),
                  CheckboxListTile(
                    value: _updateOrderQty,
                    onChanged: _saving
                        ? null
                        : (v) => setState(() => _updateOrderQty = v ?? false),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(l10n.inventoryUpdateOrderQty),
                  ),
                ],
                const SizedBox(height: 12),

                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ElevatedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: Text(l10n.actionCancel),
                    ),
                    if (_groups.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: _saving ? null : _apply,
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(l10n.inventoryApplyStockChanges),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TableRow _buildItemRow(
    BuildContext context,
    String? shopId,
    _EditableOrderLine line,
  ) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final inv = _matchInventory(shopId, line.original.name);

    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Text(line.original.name, style: tt.bodyMedium),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Text(line.original.unit, style: tt.bodySmall),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: TextFormField(
            controller: line.controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              border: OutlineInputBorder(),
            ),
            validator: (v) {
              final n = num.tryParse(v ?? '');
              return (n == null || n < 0) ? l10n.authFieldRequired : null;
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: inv == null
              ? Text(
                  l10n.inventoryNotInStock,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                )
              : Text(
                  '${_fmtQty(inv.quantity)} ${inv.unit}',
                  style: tt.bodySmall?.copyWith(
                    color: inv.isLow ? cs.error : cs.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ],
    );
  }
}
