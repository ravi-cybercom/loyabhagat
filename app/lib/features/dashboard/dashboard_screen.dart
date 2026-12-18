import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/auth/permissions.dart';
import '../../core/dashboard/dashboard_models.dart';
import '../../core/dashboard/dashboard_providers.dart';
import '../../core/devotee/devotee_search.dart';
import '../../core/lifecycle/lifecycle_models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../addresses/address_labels.dart';
import '../../core/address/address_models.dart';
import '../devotees/devotee_filter_screen.dart';
import '../lifecycle/lifecycle_labels.dart';
import 'dashboard_charts.dart';
import '../../app/theme.dart';

/// Opens the devotee list behind a count (DASH-03).
void openDrill(BuildContext context, DevoteeFilters filters, String title) =>
    context.push('/home/devotees', extra: DashboardDrill(filters, title));

/// DASH-01 and DASH-02: counts and charts for the devotees in the user's
/// areas, with the same filters as the devotee list.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  DevoteeFilters _filters = const DevoteeFilters();

  Future<void> _openFilters() async {
    final f = await showDevoteeFilters(context, _filters);
    if (f != null && mounted) setState(() => _filters = f);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(profileProvider).value;
    final permissions = ref.watch(permissionsProvider);
    final canDrill = permissions.has(Permission.devoteeRead);
    final key = dashboardKey(_filters);
    final stats = ref.watch(dashboardStatsProvider(key));
    final name = profile?.displayName;
    final count =
        _filters.screenCount +
        (_filters.query.trim().isEmpty ? 0 : 1) +
        (_filters.life == LifeFilter.alive ? 0 : 1) +
        (_filters.archived ? 1 : 0);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navHome)),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(dashboardStatsProvider(key).future),
        child: ListView(
          key: const Key('dashboard'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              name == null ? l10n.homeWelcomeNoName : l10n.homeWelcome(name),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ActionChip(
                  key: const Key('dash-filters'),
                  avatar: const Icon(Icons.tune, size: 18),
                  label: Text(
                    count == 0
                        ? l10n.searchFilters
                        : '${l10n.searchFilters} ($count)',
                  ),
                  onPressed: _openFilters,
                ),
                if (count > 0)
                  ActionChip(
                    key: const Key('dash-clear'),
                    avatar: const Icon(Icons.close, size: 18),
                    label: Text(l10n.searchClear),
                    onPressed: () =>
                        setState(() => _filters = const DevoteeFilters()),
                  ),
              ],
            ),
            ...stats.when(
              skipLoadingOnRefresh: true,
              loading: () => const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (e, _) => [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Text('$e', textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        key: const Key('dash-retry'),
                        onPressed: () =>
                            ref.invalidate(dashboardStatsProvider(key)),
                        child: Text(l10n.retry),
                      ),
                    ],
                  ),
                ),
              ],
              data: (s) => _content(context, s, canDrill),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, DashboardStats s, bool canDrill) {
    final l10n = AppLocalizations.of(context);
    final f = _filters;
    // Association totals count the living only, so their lists do too.
    final alive = f.life == LifeFilter.any ? LifeFilter.alive : f.life;

    _Stat stat(
      String key,
      String label,
      int value, [
      DevoteeFilters? drill,
      VoidCallback? onTap,
    ]) => _Stat(
      key,
      label,
      value,
      onTap ??
          (drill == null || !canDrill
              ? null
              : () => openDrill(context, drill, label)),
    );

    final a = s.association;
    return [
      _Section(
        l10n.dashDevotees,
        lead: stat('total', l10n.dashTotal, s.total, f),
        split: (s.male, s.female),
        [
          stat('male', l10n.genderMale, s.male, f.copyWith(gender: 'male')),
          stat(
            'female',
            l10n.genderFemale,
            s.female,
            f.copyWith(gender: 'female'),
          ),
          stat('families', l10n.dashFamilies, s.families),
          stat('branches', l10n.dashBranches, s.branches),
          stat('cities', l10n.dashCities, s.cities),
          stat('countries', l10n.dashCountries, s.countries),
          stat(
            'deceased',
            l10n.dashDeceased,
            s.deceased,
            f.copyWith(life: LifeFilter.deceased),
          ),
          if (s.pendingRegistrations != null)
            stat(
              'pending',
              l10n.dashPending,
              s.pendingRegistrations!,
              null,
              () => context.push('/menu/registrations'),
            ),
        ],
      ),
      if (a != null)
        _Section(l10n.dashAssociation, [
          for (final (status, value) in [
            (AssociationStatus.active, a.active),
            (AssociationStatus.inactive, a.inactive),
            (AssociationStatus.temporarilyAway, a.temporarilyAway),
            (AssociationStatus.underReview, a.underReview),
          ])
            stat(
              status.code,
              associationLabel(l10n, status),
              value,
              f.copyWith(association: {status.code}, life: alive),
            ),
        ]),
      _Section(l10n.dashHomes, [
        stat(
          'owned',
          ownershipLabel(l10n, HouseOwnership.owned),
          s.owned,
          f.copyWith(ownership: {'owned'}),
        ),
        stat(
          'rented',
          ownershipLabel(l10n, HouseOwnership.rented),
          s.rented,
          f.copyWith(ownership: {'rented'}),
        ),
        stat(
          'outside',
          l10n.dashOutsideHomeCity,
          s.outsideHomeCity,
          f.copyWith(outsideHomeCity: true),
        ),
        stat(
          'temporary',
          l10n.dashTemporary,
          s.temporaryAddress,
          f.copyWith(livingAway: true),
        ),
      ]),
      for (final c in DashboardChart.values)
        if (chartAvailable(c, s)) _ChartCard(c, s, f, canDrill: canDrill),
    ];
  }
}

class _Stat {
  const _Stat(this.key, this.label, this.value, this.onTap);

  final String key;
  final String label;
  final int value;
  final VoidCallback? onTap;
}

/// A heading and one surface of rows: label on the left, the number on the
/// right in tabular figures, a chevron where the number opens a list. The
/// devotee total leads its section as the one large figure on the screen.
class _Section extends StatelessWidget {
  const _Section(this.title, this.stats, {this.lead, this.split});

  final String title;
  final List<_Stat> stats;
  final _Stat? lead;

  /// Male and female, drawn as one bar under the lead figure.
  final (int, int)? split;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final number = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toString(),
    );
    final l = lead;
    final rows = <Widget>[
      for (final s in stats)
        InkWell(
          key: Key('stat-${s.key}'),
          onTap: s.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 8, s.onTap == null ? 16 : 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(s.label, style: theme.textTheme.bodyLarge),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    number.format(s.value),
                    key: Key('stat-${s.key}-value'),
                    style: theme.textTheme.titleMedium!.copyWith(
                      fontFeatures: AppType.figures,
                    ),
                  ),
                  if (s.onTap != null)
                    Icon(Icons.chevron_right, size: 20, color: c.muted)
                  else
                    const SizedBox(width: 0),
                ],
              ),
            ),
          ),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTheme.sectionStyle(context)),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (l != null)
                  InkWell(
                    key: Key('stat-${l.key}'),
                    onTap: l.onTap,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.label, style: theme.textTheme.bodySmall),
                          Text(
                            number.format(l.value),
                            key: Key('stat-${l.key}-value'),
                            style: theme.textTheme.displayLarge!.copyWith(
                              fontSize: 44,
                              height: 52 / 44,
                              letterSpacing: -0.4,
                              fontFeatures: AppType.figures,
                            ),
                          ),
                          if (split case (final a, final b) when a + b > 0) ...[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: SizedBox(
                                height: 6,
                                child: Row(
                                  children: [
                                    if (a > 0)
                                      Expanded(
                                        flex: a,
                                        child: ColoredBox(color: c.text2),
                                      ),
                                    if (a > 0 && b > 0)
                                      const SizedBox(width: 2),
                                    if (b > 0)
                                      Expanded(
                                        flex: b,
                                        child: ColoredBox(
                                          color: c.hairlineStrong,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ...rows,
                if (rows.isNotEmpty) const SizedBox(height: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One chart on the dashboard: its first bars and a way to the full report.
class _ChartCard extends StatelessWidget {
  const _ChartCard(
    this.chart,
    this.stats,
    this.filters, {
    required this.canDrill,
  });

  static const shown = 5;

  final DashboardChart chart;
  final DashboardStats stats;
  final DevoteeFilters filters;
  final bool canDrill;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bars = chartBars(context, chart, stats, filters);
    // Gender, age groups and the trend are short, fixed sets: all bars show.
    final all = const {
      DashboardChart.gender,
      DashboardChart.age,
      DashboardChart.trend,
    }.contains(chart);
    final more = !all && bars.length > shown;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Card(
        key: Key('chart-${chart.name}'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      chartTitle(l10n, chart),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: Key('chart-${chart.name}-open'),
                    icon: const Icon(Icons.open_in_full),
                    tooltip: l10n.dashSeeAll,
                    onPressed: () => context.push(
                      '/home/report/${chart.name}',
                      extra: filters,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: BarList(
                  chart: chart,
                  bars: bars,
                  limit: all ? null : shown,
                  onDrill: canDrill
                      ? (b) => openDrill(context, b.drill!, b.label)
                      : null,
                ),
              ),
              if (more)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    key: Key('chart-${chart.name}-more'),
                    onPressed: () => context.push(
                      '/home/report/${chart.name}',
                      extra: filters,
                    ),
                    child: Text(l10n.dashSeeAll),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// DASH-03: one chart full screen with all its numbers. A bar opens the
/// devotee list behind it.
class DashboardReportScreen extends ConsumerWidget {
  const DashboardReportScreen({
    required this.chart,
    required this.filters,
    super.key,
  });

  final DashboardChart chart;
  final DevoteeFilters filters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final canDrill = ref.watch(permissionsProvider).has(Permission.devoteeRead);
    final stats = ref.watch(dashboardStatsProvider(dashboardKey(filters)));
    return Scaffold(
      appBar: AppBar(title: Text(chartTitle(l10n, chart))),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('$e', textAlign: TextAlign.center),
          ),
        ),
        data: (s) => ListView(
          key: const Key('dash-report'),
          padding: const EdgeInsets.all(16),
          children: [
            if (chart == DashboardChart.city)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l10n.dashCityLimit),
              ),
            if (!chartAvailable(chart, s))
              Text(l10n.dashNothing)
            else
              BarList(
                chart: chart,
                bars: chartBars(context, chart, s, filters),
                onDrill: canDrill
                    ? (b) => openDrill(context, b.drill!, b.label)
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
