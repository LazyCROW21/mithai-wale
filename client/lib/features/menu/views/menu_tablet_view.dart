import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/auth/auth_notifier.dart';
import '../../../core/database/models/category_model.dart';
import '../../../l10n/l10n.dart';
import '../menu_providers.dart';
import '../widgets/add_edit_menu_item_dialog.dart';
import '../widgets/manage_categories_dialog.dart';
import '../widgets/menu_item_card.dart';

class MenuTabletView extends ConsumerWidget {
  const MenuTabletView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final state = ref.watch(menuViewModelProvider);
    final vm = ref.read(menuViewModelProvider.notifier);
    // Employees can view the catalog but not change it (server: owner/manager write).
    final canEdit = ref.watch(sessionProvider).role != AppRole.employee;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          context.l10n.navMenu,
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (canEdit)
            OutlinedButton.icon(
              onPressed: () => showManageCategoriesModal(context),
              icon: const Icon(Icons.category_outlined),
              label: const Text('Categories'),
            ),
          const SizedBox(width: 8),
          if (canEdit)
            FilledButton.icon(
              onPressed: () => showAddEditMenuItemDialog(context),
              icon: const Icon(Icons.add),
              label: const Text('Add Item'),
            ),
          const SizedBox(width: 8),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                // Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: SearchBar(
                        hintText: context.l10n.menuSearchItems,
                        leading: const Icon(Icons.search),
                        onChanged: vm.setSearchQuery,
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 16),
                        ),
                      ),
                    ),
                  ),
                ),

                // Category Filter Bar
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: cs.outlineVariant),
                    ),
                  ),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Center(
                        child: FilterChip(
                          label: const Text('All Categories'),
                          selected: state.selectedCategoryFilter == 'All',
                          onSelected: (_) => vm.setCategoryFilter('All'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ...state.categories.map(
                        (c) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Center(
                            child: FilterChip(
                              label: Text(c.name),
                              selected: state.selectedCategoryFilter == c.name,
                              onSelected: (_) => vm.setCategoryFilter(c.name),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Main Grid
                Expanded(
                  child: state.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : state.filteredItems.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.restaurant_menu,
                                size: 56,
                                color: cs.outline,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No items found',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 8),
                              if (canEdit)
                                FilledButton.icon(
                                  onPressed: () =>
                                      showAddEditMenuItemDialog(context),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add Menu Item'),
                                ),
                            ],
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(16),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 1.25,
                              ),
                          itemCount: state.filteredItems.length,
                          itemBuilder: (context, i) {
                            final item = state.filteredItems[i];
                            final Category? category = state.categories
                                .cast<Category?>()
                                .firstWhere(
                                  (c) => c?.id == item.categoryId,
                                  orElse: () => null,
                                );

                            return MenuItemCard(
                              product: item,
                              category: category,
                              onEdit: () => showAddEditMenuItemDialog(
                                context,
                                itemToEdit: item,
                              ),
                              onDelete: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Delete Item?'),
                                    content: Text(
                                      'Are you sure you want to delete "${item.title}"?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await vm.deleteMenuItem(item.id);
                                }
                              },
                              onToggleAvailability: (_) =>
                                  vm.toggleAvailability(item),
                              readOnly: !canEdit,
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
