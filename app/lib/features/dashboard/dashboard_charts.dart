import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dashboard/dashboard_models.dart';
import '../../core/devotee/devotee_search.dart';
import '../../core/geo/geo_models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../geography/geo_widgets.dart';
import '../../app/theme.dart';

/// The charts the dashboard shows (DASH-01), each of which also opens full
/// screen (DASH-03).
enum DashboardChart {
  gender,
  age,
  branch,
  city,
  category,
  seva,
  sant,
  trend;

  static DashboardChart? fromName(String? n) =>
      values.where((c) => c.name == n).firstOrNull;
}

/// What the devotee list opens with when a count is tapped.
class DashboardDrill {
  const DashboardDrill(this.filters, this.title);

  final DevoteeFilters filters;
  final String title;
}

/// One bar. [drill] is null when the bar cannot open a list (the trend, or
/// devotees without a date of birth).
class ChartBar {
  const ChartBar(this.key, this.label, this.count, {this.drill});

  final String key;
  final String label;
  final int count;
  final DevoteeFilters? drill;
}

String chartTitle(AppLocalizations l10n, DashboardChart c) => switch (c) {
  DashboardChart.gender => l10n.dashChartGender,
  DashboardChart.age => l10n.dashChartAge,
  DashboardChart.branch => l10n.dashChartBranch,
  DashboardChart.city => l10n.dashChartCity,
  DashboardChart.category => l10n.dashChartCategory,
  DashboardChart.seva => l10n.dashChartSeva,
  DashboardChart.sant => l10n.dashChartSant,
  DashboardChart.trend => l10n.dashChartTrend,
};

/// Whether [c] has anything to show for the user. The category chart is
/// null for users who may not see categories.
bool chartAvailable(DashboardChart c, DashboardStats s) =>
    c != DashboardChart.category || s.byCategory != null;

/// The bars of [c] for the counts [s] taken with filters [f]. Each bar's
/// drill keeps [f] and narrows it to that bar, so the list shows the same
/// number.
List<ChartBar> chartBars(
  BuildContext context,
  DashboardChart c,
  DashboardStats s,
  DevoteeFilters f,
) {
  final l10n = AppLocalizations.of(context);
  final lang = languageOf(context);
  List<ChartBar> rows(
    List<DashboardRow> list,
    DevoteeFilters Function(DashboardRow r) drill,
  ) => [
    for (final r in list)
      ChartBar(
        r.id,
        localName(r.name, r.nameGu, lang),
        r.count,
        drill: drill(r),
      ),
  ];

  switch (c) {
    case DashboardChart.gender:
      return [
        ChartBar(
          'male',
          l10n.genderMale,
          s.male,
          drill: f.copyWith(gender: 'male'),
        ),
        ChartBar(
          'female',
          l10n.genderFemale,
          s.female,
          drill: f.copyWith(gender: 'female'),
        ),
      ];
    case DashboardChart.age:
      return [
        for (final g in s.ageGroups)
          ChartBar(
            g.key,
            g.isUnknown ? l10n.dashAgeUnknown : g.key,
            g.count,
            drill: g.isUnknown
                ? null
                : f.copyWith(
                    ageMin: g.min,
                    ageMax: g.isOpenEnded ? null : g.max,
                  ),
          ),
      ];
    case DashboardChart.branch:
      return rows(s.byBranch, (r) => f.copyWith(branchIds: {r.id}));
    case DashboardChart.city:
      return rows(
        s.byCity,
        (r) => f.copyWith(
          placeId: r.id,
          placeName: localName(r.name, r.nameGu, lang),
          addressTypes: const {'current_residential'},
        ),
      );
    case DashboardChart.category:
      return rows(
        s.byCategory ?? const [],
        (r) => f.copyWith(categoryIds: {r.id}),
      );
    case DashboardChart.seva:
      return rows(s.bySeva, (r) => f.copyWith(sevaTypeIds: {r.id}));
    case DashboardChart.sant:
      return rows(s.bySant, (r) => f.copyWith(santIds: {r.id}));
    case DashboardChart.trend:
      final fmt = DateFormat.yMMM(Localizations.localeOf(context).toString());
      return [
        for (final p in s.trend)
          ChartBar(
            '${p.month.year}-${p.month.month}',
            fmt.format(p.month),
            p.count,
          ),
      ];
  }
}

/// Horizontal bars with their numbers. Bars with a drill open it through
/// [onDrill]; [limit] shows only the first bars.
class BarList extends StatelessWidget {
  const BarList({
    required this.chart,
    required this.bars,
    this.limit,
    this.onDrill,
    super.key,
  });

  final DashboardChart chart;
  final List<ChartBar> bars;
  final int? limit;
  final void Function(ChartBar bar)? onDrill;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final shown = limit == null ? bars : bars.take(limit!).toList();
    final top = bars.fold<int>(0, (m, b) => b.count > m ? b.count : m);
    if (bars.isEmpty || top == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(l10n.dashNothing, style: theme.textTheme.bodySmall),
      );
    }
    final number = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    );
    final colors = AppColors.of(context);
    return Column(
      children: [
        for (final b in shown)
          InkWell(
            key: Key('bar-${chart.name}-${b.key}'),
            onTap: b.drill == null || onDrill == null
                ? null
                : () => onDrill!(b),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          b.label,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ),
                      Text(
                        number.format(b.count),
                        style: theme.textTheme.titleSmall!.copyWith(
                          fontFeatures: AppType.figures,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // Neutral bars; only the largest takes the accent.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: b.count / top,
                      minHeight: 6,
                      color: b.count == top ? colors.accent : colors.muted,
                      backgroundColor: colors.raised,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
