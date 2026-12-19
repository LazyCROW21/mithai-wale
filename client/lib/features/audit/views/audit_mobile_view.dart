import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/admin_scaffold.dart';
import '../../../l10n/l10n.dart';
import '../audit_providers.dart';
import '../widgets/audit_shared_widgets.dart';

class AuditMobileView extends ConsumerWidget {
  const AuditMobileView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AdminScaffold(
      title: l10n.navAudit,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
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
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            AuditSearchField(),
            SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: AuditFeatureDropdown()),
                SizedBox(width: 8),
                Expanded(child: AuditActorDropdown()),
              ],
            ),
            SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AuditDateTimeRangeButton(),
                AuditClearFiltersButton(),
              ],
            ),
            SizedBox(height: 12),
            Expanded(child: AuditResultsList()),
          ],
        ),
      ),
    );
  }
}

