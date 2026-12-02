import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../l10n/l10n.dart';
import '../sync/sync_engine.dart';

/// Compact sync status for the desktop side bar: a spinner while syncing,
/// otherwise an icon for synced / pending / offline / error. The tooltip
/// shows the full status (pending + rejected changes, last sync); tapping
/// starts a sync.
class SyncStatusIndicator extends ConsumerWidget {
  const SyncStatusIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = ref.watch(syncStatusProvider);

    final (IconData icon, Color color, String label) = switch (s.phase) {
      SyncPhase.syncing ||
      SyncPhase.resyncing => (Icons.sync, cs.primary, l10n.syncStatusSyncing),
      SyncPhase.offline => (
        Icons.cloud_off_outlined,
        cs.outline,
        l10n.syncStatusOffline,
      ),
      SyncPhase.error => (
        Icons.error_outline,
        cs.error,
        l10n.syncStatusError(s.message ?? ''),
      ),
      SyncPhase.idle when s.failed > 0 => (
        Icons.error_outline,
        cs.error,
        l10n.syncFailed(s.failed),
      ),
      SyncPhase.idle when s.pending > 0 => (
        Icons.cloud_upload_outlined,
        cs.tertiary,
        l10n.syncPending(s.pending),
      ),
      SyncPhase.idle => (
        Icons.cloud_done_outlined,
        cs.primary,
        l10n.syncStatusSynced,
      ),
    };

    final last = s.lastSyncAt == null
        ? l10n.syncNever
        : l10n.syncLastSynced(
            DateFormat.yMMMd(
              Localizations.localeOf(context).toString(),
            ).add_jm().format(s.lastSyncAt!),
          );
    // A set drops the line already shown as [label].
    final tooltip = <String>{
      label,
      if (s.pending > 0) l10n.syncPending(s.pending),
      if (s.failed > 0) l10n.syncFailed(s.failed),
      last,
      if (!s.isBusy) l10n.syncNow,
    }.join('\n');

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: s.isBusy ? null : syncEngine.syncNow,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: s.isBusy
                    ? CircularProgressIndicator(strokeWidth: 2.5, color: color)
                    : Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
