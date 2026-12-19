import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/admin_scaffold.dart';
import '../../../l10n/l10n.dart';
import '../audit_providers.dart';
import '../widgets/audit_shared_widgets.dart';

class AuditDesktopView extends ConsumerWidget {
  const AuditDesktopView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AdminScaffold(
      title: l10n.navAudit,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Material(
            elevation: 1.5,
            shape: const CircleBorder(),
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: IconButton(
              tooltip: l10n.actionRetry,
              onPressed: () => ref.read(auditViewModelProvider.notifier).refresh(),
              icon: const Icon(Icons.refresh),
            ),
          ),
        ),
      ],
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            Row(
              children: [
                Expanded(flex: 3, child: AuditSearchField()),
                SizedBox(width: 12),
                Expanded(flex: 2, child: AuditFeatureDropdown()),
                SizedBox(width: 12),
                Expanded(flex: 2, child: AuditActorDropdown()),
                SizedBox(width: 12),
                AuditDateTimeRangeButton(),
                SizedBox(width: 8),
                AuditClearFiltersButton(),
              ],
            ),
            SizedBox(height: 16),
            Expanded(child: AuditResultsList(useTableOnWide: true)),
          ],
        ),
      ),
    );
  }
}

