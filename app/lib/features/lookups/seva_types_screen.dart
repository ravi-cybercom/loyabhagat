import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geo/geo_models.dart' show localName;
import '../../core/lookups/lookups_providers.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../shared/async_view.dart';
import '../geography/geo_widgets.dart' show languageOf;
import '../geography/geography_screen.dart' show runAndReport;
import 'lookup_dialogs.dart';
import '../../shared/ui.dart';

/// Seva types (ADM-04): add, rename and switch off.
class SevaTypesScreen extends ConsumerWidget {
  const SevaTypesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lang = languageOf(context);
    final repo = ref.read(lookupsRepositoryProvider);
    final types = ref.watch(sevaTypesProvider(true));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.sevaTypesTitle)),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('seva-type-add'),
        icon: const Icon(Icons.add),
        label: Text(l10n.sevaTypeAdd),
        onPressed: () async {
          final form = await showDialog<NameForm>(
            context: context,
            builder: (_) => NameDialog(title: l10n.sevaTypeAdd),
          );
          if (form == null || !context.mounted) return;
          await runAndReport(context, () async {
            await repo.createSevaType(name: form.name, nameGu: form.nameGu);
            ref.invalidate(sevaTypesProvider);
          }, l10n.saved);
        },
      ),
      body: AsyncView(
        value: types,
        onRetry: () => ref.invalidate(sevaTypesProvider(true)),
        builder: (all) => all.isEmpty
            ? EmptyState(
                icon: Icons.volunteer_activism_outlined,
                text: l10n.sevaTypesEmpty,
              )
            : ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 96),
                children: [
                  for (final t in all)
                    ListTile(
                      key: Key('seva-type-${t.id}'),
                      title: Text(localName(t.name, t.nameGu, lang)),
                      leading: const IconDisc(
                        Icons.volunteer_activism_outlined,
                      ),
                      subtitle: t.isActive
                          ? null
                          : PillRow([StatusPill(l10n.lookupSwitchedOff)]),
                      onTap: () async {
                        final form = await showDialog<NameForm>(
                          context: context,
                          builder: (_) => NameDialog(
                            title: l10n.edit,
                            name: t.name,
                            nameGu: t.nameGu,
                          ),
                        );
                        if (form == null || !context.mounted) return;
                        await runAndReport(context, () async {
                          await repo.updateSevaType(
                            t.id,
                            name: form.name,
                            nameGu: form.nameGu,
                            isActive: t.isActive,
                          );
                          ref.invalidate(sevaTypesProvider);
                        }, l10n.saved);
                      },
                      trailing: Switch(
                        key: Key('seva-type-active-${t.id}'),
                        value: t.isActive,
                        onChanged: (v) => runAndReport(context, () async {
                          await repo.updateSevaType(
                            t.id,
                            name: t.name,
                            nameGu: t.nameGu,
                            isActive: v,
                          );
                          ref.invalidate(sevaTypesProvider);
                        }, l10n.saved),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
