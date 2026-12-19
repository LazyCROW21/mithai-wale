import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_shell.dart';
import '../../../core/state/app_state_providers.dart';
import '../../../l10n/l10n.dart';
import '../widgets/language_selector_card.dart';
import '../widgets/sync_card.dart';

class SettingsMobileView extends ConsumerWidget {
  const SettingsMobileView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final themeModeAsync = ref.watch(themeModeProvider);
    final themeMode = themeModeAsync.valueOrNull ?? ThemeMode.system;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: MoreBackButton.of(context),
        title: Text(l10n.navSettings, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Language Settings Card
          Text(l10n.language, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const LanguageSelectorCard(),
          const SizedBox(height: 20),
          const SyncCard(),
          const SizedBox(height: 20),

          // Theme Settings
          Text(l10n.appearance, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            elevation: 1,
            shadowColor: Colors.black12,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: cs.outlineVariant)),
            child: RadioGroup<ThemeMode>(
              groupValue: themeMode,
              onChanged: (mode) {
                if (mode != null) ref.read(themeModeProvider.notifier).setThemeMode(mode);
              },
              child: Column(
                children: [
                  RadioListTile<ThemeMode>(
                    title: Text(l10n.themeSystem),
                    subtitle: Text(l10n.themeSystemDesc),
                    value: ThemeMode.system,
                  ),
                  const Divider(height: 1),
                  RadioListTile<ThemeMode>(
                    title: Text(l10n.themeLight),
                    subtitle: Text(l10n.themeLightDesc),
                    value: ThemeMode.light,
                  ),
                  const Divider(height: 1),
                  RadioListTile<ThemeMode>(
                    title: Text(l10n.themeDark),
                    subtitle: Text(l10n.themeDarkDesc),
                    value: ThemeMode.dark,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Store Info
          Text(l10n.storeInformation, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            elevation: 1,
            shadowColor: Colors.black12,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: cs.outlineVariant)),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.storefront),
                  title: Text(l10n.storeName),
                  subtitle: Text(l10n.appName),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.currency_rupee),
                  title: Text(l10n.currency),
                  subtitle: Text(l10n.currencyValue),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
