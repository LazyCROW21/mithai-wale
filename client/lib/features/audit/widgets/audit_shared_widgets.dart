import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/admin_scaffold.dart';
import '../../../l10n/l10n.dart';
import '../audit_models.dart';
import '../audit_providers.dart';

final DateFormat _dateTimeFmt = DateFormat('dd MMM yyyy, hh:mm a');
final DateFormat _shortDateTimeFmt = DateFormat('dd MMM HH:mm');

class AuditSearchField extends ConsumerStatefulWidget {
  const AuditSearchField({super.key});

  @override
  ConsumerState<AuditSearchField> createState() => _AuditSearchFieldState();
}

class _AuditSearchFieldState extends ConsumerState<AuditSearchField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(auditViewModelProvider).searchQuery,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(auditViewModelProvider.select((s) => s.searchQuery));
    if (query.isEmpty && _controller.text.isNotEmpty) {
      _controller.clear();
    }

    return TextField(
      controller: _controller,
      onChanged: (v) => ref.read(auditViewModelProvider.notifier).setSearchQuery(v),
      decoration: InputDecoration(
        hintText: context.l10n.auditSearchHint,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: query.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.all(6),
                child: Material(
                  elevation: 1.5,
                  shape: const CircleBorder(),
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: IconButton(
                    iconSize: 18,
                    tooltip: context.l10n.actionClear,
                    onPressed: () {
                      _controller.clear();
                      ref.read(auditViewModelProvider.notifier).setSearchQuery('');
                    },
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }
}

class AuditFeatureDropdown extends ConsumerWidget {
  const AuditFeatureDropdown({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selected = ref.watch(auditViewModelProvider.select((s) => s.selectedFeature));

    return DropdownButtonFormField<AuditFeature?>(
      initialValue: selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l10n.auditFilterFeature,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        DropdownMenuItem<AuditFeature?>(
          value: null,
          child: Text(l10n.auditFilterAllFeatures, overflow: TextOverflow.ellipsis),
        ),
        for (final feature in AuditFeature.values)
          DropdownMenuItem<AuditFeature?>(
            value: feature,
            child: Text(feature.label(l10n), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) => ref.read(auditViewModelProvider.notifier).setFeature(value),
    );
  }
}

class AuditActorDropdown extends ConsumerWidget {
  const AuditActorDropdown({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final selected = ref.watch(auditViewModelProvider.select((s) => s.selectedActorId));
    final actors = ref.watch(auditViewModelProvider.select((s) => s.actors));
    final validSelected =
        selected != null && actors.any((a) => a.actorId == selected) ? selected : null;

    return DropdownButtonFormField<String?>(
      initialValue: validSelected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l10n.auditFilterActor,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: Text(l10n.auditFilterAllActors, overflow: TextOverflow.ellipsis),
        ),
        for (final actor in actors)
          DropdownMenuItem<String?>(
            value: actor.actorId,
            child: Text(
              '${actor.actorName} (${actor.actorRole})',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => ref.read(auditViewModelProvider.notifier).setActorId(value),
    );
  }
}

class AuditDateTimeRangeButton extends ConsumerWidget {
  const AuditDateTimeRangeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final from = ref.watch(auditViewModelProvider.select((s) => s.fromDateTime));
    final to = ref.watch(auditViewModelProvider.select((s) => s.toDateTime));

    String label = l10n.auditFilterDateTime;
    if (from != null && to != null) {
      label = '${_shortDateTimeFmt.format(from)} – ${_shortDateTimeFmt.format(to)}';
    } else if (from != null) {
      label = '${l10n.auditFilterFrom}: ${_shortDateTimeFmt.format(from)}';
    } else if (to != null) {
      label = '${l10n.auditFilterTo}: ${_shortDateTimeFmt.format(to)}';
    }

    final hasRange = from != null || to != null;
    final cs = Theme.of(context).colorScheme;

    return OutlinedButton.icon(
      onPressed: () => showAuditDateTimeRangeDialog(context, ref),
      icon: const Icon(Icons.date_range_outlined, size: 18),
      label: Text(label, overflow: TextOverflow.ellipsis),
      style: OutlinedButton.styleFrom(
        elevation: 1.5,
        backgroundColor: hasRange ? cs.primaryContainer.withValues(alpha: 0.45) : null,
        foregroundColor: hasRange ? cs.onPrimaryContainer : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    );
  }
}

class AuditClearFiltersButton extends ConsumerWidget {
  const AuditClearFiltersButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasFilters = ref.watch(auditViewModelProvider.select((s) => s.hasActiveFilters));
    if (!hasFilters) return const SizedBox.shrink();

    return OutlinedButton.icon(
      onPressed: () => ref.read(auditViewModelProvider.notifier).clearFilters(),
      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
      label: Text(context.l10n.auditFilterClear),
      style: OutlinedButton.styleFrom(
        elevation: 1.5,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    );
  }
}

Future<void> showAuditDateTimeRangeDialog(BuildContext context, WidgetRef ref) async {
  final state = ref.read(auditViewModelProvider);
  DateTime? from = state.fromDateTime;
  DateTime? to = state.toDateTime;

  final result = await showDialog<({bool applied, DateTime? from, DateTime? to})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final l10n = ctx.l10n;

        Future<DateTime?> pickDateTime(DateTime? current, {required bool isEnd}) async {
          final initial = current ?? DateTime.now();
          final pickedDate = await showDatePicker(
            context: ctx,
            initialDate: initial,
            firstDate: DateTime(2020),
            lastDate: DateTime.now().add(const Duration(days: 365)),
          );
          if (pickedDate == null || !ctx.mounted) return null;
          final pickedTime = await showTimePicker(
            context: ctx,
            initialTime: current != null
                ? TimeOfDay.fromDateTime(current)
                : TimeOfDay(hour: isEnd ? 23 : 0, minute: isEnd ? 59 : 0),
          );
          if (pickedTime == null) {
            return DateTime(
              pickedDate.year,
              pickedDate.month,
              pickedDate.day,
              isEnd ? 23 : 0,
              isEnd ? 59 : 0,
            );
          }
          return DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        }

        return AlertDialog(
          title: Text(l10n.auditFilterDateTime),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.auditFilterFrom, style: Theme.of(ctx).textTheme.labelMedium),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await pickDateTime(from, isEnd: false);
                        if (picked != null) setState(() => from = picked);
                      },
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text(
                        from != null ? _dateTimeFmt.format(from!) : l10n.auditSelectDate,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (from != null) ...[
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => setState(() => from = null),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(40, 40),
                        padding: const EdgeInsets.all(8),
                      ),
                      child: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text(l10n.auditFilterTo, style: Theme.of(ctx).textTheme.labelMedium),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await pickDateTime(to, isEnd: true);
                        if (picked != null) setState(() => to = picked);
                      },
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text(
                        to != null ? _dateTimeFmt.format(to!) : l10n.auditSelectDate,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (to != null) ...[
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => setState(() => to = null),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(40, 40),
                        padding: const EdgeInsets.all(8),
                      ),
                      child: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ],
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, (applied: false, from: null, to: null)),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, (applied: true, from: from, to: to)),
              child: Text(l10n.auditFilterApply),
            ),
          ],
        );
      },
    ),
  );

  if (result != null && result.applied) {
    ref.read(auditViewModelProvider.notifier).setDateRange(result.from, result.to);
  }
}

class AuditFeatureBadge extends StatelessWidget {
  const AuditFeatureBadge({super.key, required this.feature});

  final AuditFeature feature;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (bg, fg, icon) = switch (feature) {
      AuditFeature.order => (cs.primaryContainer, cs.onPrimaryContainer, Icons.receipt_long),
      AuditFeature.paymentLedger => (
          cs.tertiaryContainer,
          cs.onTertiaryContainer,
          Icons.account_balance_wallet,
        ),
      AuditFeature.menuItem => (
          cs.secondaryContainer,
          cs.onSecondaryContainer,
          Icons.restaurant_menu,
        ),
      AuditFeature.inventory => (
          cs.surfaceContainerHighest,
          cs.onSurface,
          Icons.inventory_2,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            feature.label(context.l10n),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class AuditActionBadge extends StatelessWidget {
  const AuditActionBadge({super.key, required this.action});

  final AuditAction action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (bg, fg) = switch (action) {
      AuditAction.create => (Colors.green.withValues(alpha: 0.14), Colors.green.shade800),
      AuditAction.update => (cs.primary.withValues(alpha: 0.12), cs.primary),
      AuditAction.delete => (cs.errorContainer, cs.onErrorContainer),
      AuditAction.adjust => (Colors.orange.withValues(alpha: 0.16), Colors.orange.shade900),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        action.label(context.l10n),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class AuditLogCard extends StatelessWidget {
  const AuditLogCard({super.key, required this.entry});

  final AuditLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      elevation: 1.5,
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showAuditLogDetailDialog(context, entry),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AuditFeatureBadge(feature: entry.feature),
                  const SizedBox(width: 8),
                  AuditActionBadge(action: entry.action),
                  const Spacer(),
                  Text(
                    _dateTimeFmt.format(entry.createdAt),
                    style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (entry.entityLabel != null && entry.entityLabel!.isNotEmpty) ...[
                Text(
                  entry.entityLabel!,
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                entry.summary,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.person_outline, size: 15, color: cs.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${entry.actorName} (${entry.actorRole})',
                      style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void showAuditLogDetailDialog(BuildContext context, AuditLogEntry entry) {
  final l10n = context.l10n;
  final theme = Theme.of(context);
  final encoder = const JsonEncoder.withIndent('  ');

  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.auditDetailsTitle),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _DetailRow(label: l10n.auditFieldFeature, value: entry.feature.label(l10n)),
              _DetailRow(label: l10n.auditFieldAction, value: entry.action.label(l10n)),
              _DetailRow(
                label: l10n.auditFieldActor,
                value: '${entry.actorName} (${entry.actorRole})',
              ),
              _DetailRow(
                label: l10n.auditFieldEntity,
                value: entry.entityLabel ?? entry.entityId,
              ),
              _DetailRow(
                label: l10n.auditFieldTimestamp,
                value: _dateTimeFmt.format(entry.createdAt),
              ),
              _DetailRow(label: l10n.auditFieldSummary, value: entry.summary),
              if (entry.deviceId != null && entry.deviceId!.isNotEmpty)
                _DetailRow(label: l10n.auditFieldDevice, value: entry.deviceId!),
              if (entry.details != null && entry.details!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.auditFieldDetails,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    encoder.convert(entry.details),
                    style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.actionClose),
        ),
      ],
    ),
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(value, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class AuditResultsList extends ConsumerWidget {
  const AuditResultsList({super.key, this.useTableOnWide = false});

  final bool useTableOnWide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(auditViewModelProvider);
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return ErrorRetry(
        error: state.error!,
        onRetry: () => ref.read(auditViewModelProvider.notifier).refresh(),
      );
    }

    if (state.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_outlined, size: 56, color: cs.outline),
              const SizedBox(height: 12),
              Text(l10n.auditEmptyTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                l10n.auditEmptyBody,
                style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              if (state.hasActiveFilters) ...[
                const SizedBox(height: 16),
                const AuditClearFiltersButton(),
              ],
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(auditViewModelProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              l10n.auditResultsCount(state.items.length, state.total),
              style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          if (useTableOnWide)
            _AuditDesktopTable(items: state.items)
          else
            for (final entry in state.items) AuditLogCard(entry: entry),
          if (state.hasMore) ...[
            const SizedBox(height: 16),
            Center(
              child: ElevatedButton.icon(
                onPressed: state.isLoadingMore
                    ? null
                    : () => ref.read(auditViewModelProvider.notifier).loadMore(),
                icon: state.isLoadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.expand_more),
                label: Text(l10n.auditLoadMore),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AuditDesktopTable extends StatelessWidget {
  const _AuditDesktopTable({required this.items});

  final List<AuditLogEntry> items;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      elevation: 1.5,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          columns: [
            DataColumn(label: Text(l10n.auditFieldTimestamp)),
            DataColumn(label: Text(l10n.auditFieldFeature)),
            DataColumn(label: Text(l10n.auditFieldAction)),
            DataColumn(label: Text(l10n.auditFieldEntity)),
            DataColumn(label: Text(l10n.auditFieldSummary)),
            DataColumn(label: Text(l10n.auditFieldActor)),
          ],
          rows: [
            for (final entry in items)
              DataRow(
                onSelectChanged: (_) => showAuditLogDetailDialog(context, entry),
                cells: [
                  DataCell(Text(_dateTimeFmt.format(entry.createdAt))),
                  DataCell(AuditFeatureBadge(feature: entry.feature)),
                  DataCell(AuditActionBadge(action: entry.action)),
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(
                        entry.entityLabel ?? entry.entityId,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  DataCell(
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(
                        entry.summary,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  DataCell(Text('${entry.actorName} (${entry.actorRole})')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

