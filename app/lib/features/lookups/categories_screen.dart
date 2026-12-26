import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/geo/geo_models.dart' show localName;
import '../../core/lookups/lookups_models.dart';
import '../../core/lookups/lookups_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart' show languageOf;
import '../geography/geography_screen.dart' show runAndReport;
import 'lookup_dialogs.dart';
import '../../shared/ui.dart';
import '../../shared/layout.dart';

/// Categories (ADM-05): add, rename, reorder and switch off. Users with
/// category.read only see the list.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final canManage = ref
        .watch(permissionsProvider)
        .has(Permission.categoryManage);
    final categories = ref.watch(categoriesProvider(true));
    return PageScaffold(
      title: l10n.categoriesTitle,
      action: canManage
          ? PageAction(
              key: const Key('category-add'),
              icon: Icons.add,
              label: l10n.categoryAdd,
              onPressed: () => _add(context, ref),
            )
          : null,
      body: AsyncView(
        value: categories,
        onRetry: () => ref.invalidate(categoriesProvider(true)),
        builder: (all) => all.isEmpty
            ? EmptyState(icon: Icons.label_outline, text: l10n.categoriesEmpty)
            : ListPanel(
                child: _CategoryList(categories: all, canManage: canManage),
              ),
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final form = await showDialog<NameForm>(
      context: context,
      builder: (_) => NameDialog(title: l10n.categoryAdd),
    );
    if (form == null || !context.mounted) return;
    await runAndReport(context, () async {
      await ref
          .read(lookupsRepositoryProvider)
          .createCategory(name: form.name, nameGu: form.nameGu);
      ref.invalidate(categoriesProvider);
    }, l10n.saved);
  }
}

class _CategoryList extends ConsumerWidget {
  const _CategoryList({required this.categories, required this.canManage});

  final List<Category> categories;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final repo = ref.read(lookupsRepositoryProvider);

    Widget tile(Category c, int index) => ListTile(
      key: Key('category-${c.id}'),
      leading: canManage
          ? ReorderableDragStartListener(
              index: index,
              child: const Icon(Icons.drag_handle),
            )
          : null,
      title: Text(localName(c.name, c.nameGu, lang)),
      subtitle: c.isActive && c.devoteeCount == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (c.devoteeCount != null)
                  Text(l10n.categoryCount(c.devoteeCount!)),
                PillRow([if (!c.isActive) StatusPill(l10n.lookupSwitchedOff)]),
              ],
            ),
      trailing: canManage
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: Key('category-edit-${c.id}'),
                  tooltip: l10n.edit,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () async {
                    final form = await showDialog<NameForm>(
                      context: context,
                      builder: (_) => NameDialog(
                        title: l10n.edit,
                        name: c.name,
                        nameGu: c.nameGu,
                      ),
                    );
                    if (form == null || !context.mounted) return;
                    await runAndReport(context, () async {
                      await repo.updateCategory(
                        c.id,
                        name: form.name,
                        nameGu: form.nameGu,
                        isActive: c.isActive,
                      );
                      ref.invalidate(categoriesProvider);
                    }, l10n.saved);
                  },
                ),
                Switch(
                  key: Key('category-active-${c.id}'),
                  value: c.isActive,
                  onChanged: (v) => runAndReport(context, () async {
                    await repo.updateCategory(
                      c.id,
                      name: c.name,
                      nameGu: c.nameGu,
                      isActive: v,
                    );
                    ref.invalidate(categoriesProvider);
                  }, l10n.saved),
                ),
              ],
            )
          : null,
    );

    if (!canManage) {
      return ListView(
        children: [for (final (i, c) in categories.indexed) tile(c, i)],
      );
    }
    return Column(
      children: [
        ListCount(l10n.categoriesHint),
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 96),
            onReorderItem: (from, to) {
              final ids = [for (final c in categories) c.id];
              ids.insert(to, ids.removeAt(from));
              runAndReport(context, () async {
                await repo.reorderCategories(ids);
                ref.invalidate(categoriesProvider);
              }, l10n.saved);
            },
            children: [for (final (i, c) in categories.indexed) tile(c, i)],
          ),
        ),
      ],
    );
  }
}
