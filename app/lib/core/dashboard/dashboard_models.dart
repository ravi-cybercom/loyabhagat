/// Dashboard counts as returned by public.dashboard_stats
/// (supabase/migrations/20261218140000_m13_dashboard.sql).
library;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// One bar of a chart that names a record (a branch, city, category, seva or
/// Sant).
class DashboardRow {
  const DashboardRow({
    required this.id,
    required this.name,
    this.nameGu,
    required this.count,
  });

  factory DashboardRow.fromJson(Map<String, dynamic> j) => DashboardRow(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    nameGu: j['name_gu'] as String?,
    count: _int(j['count']),
  );

  final String id;
  final String name;
  final String? nameGu;
  final int count;
}

/// One bar of a chart keyed by a code, such as a home ownership value.
class DashboardBucket {
  const DashboardBucket({required this.key, required this.count});

  factory DashboardBucket.fromJson(Map<String, dynamic> j) =>
      DashboardBucket(key: j['key'] as String, count: _int(j['count']));

  final String key;
  final int count;
}

/// One age group. [min] and [max] are null for devotees without a date of
/// birth.
class AgeGroup {
  const AgeGroup({required this.key, this.min, this.max, required this.count});

  factory AgeGroup.fromJson(Map<String, dynamic> j) => AgeGroup(
    key: j['key'] as String,
    min: (j['min'] as num?)?.toInt(),
    max: (j['max'] as num?)?.toInt(),
    count: _int(j['count']),
  );

  final String key;
  final int? min;
  final int? max;
  final int count;

  bool get isUnknown => min == null && max == null;

  /// The open-ended top group (61 and over) has no upper limit in a filter.
  bool get isOpenEnded => max != null && max! >= 130;
}

/// Devotees added in one month, for the registration trend.
class TrendPoint {
  const TrendPoint({required this.month, required this.count});

  factory TrendPoint.fromJson(Map<String, dynamic> j) {
    final parts = (j['month'] as String).split('-');
    return TrendPoint(
      month: DateTime(int.parse(parts[0]), int.parse(parts[1])),
      count: _int(j['count']),
    );
  }

  final DateTime month;
  final int count;
}

/// Association totals, which count living devotees only.
class AssociationTotals {
  const AssociationTotals({
    required this.active,
    required this.inactive,
    required this.temporarilyAway,
    required this.underReview,
  });

  factory AssociationTotals.fromJson(Map<String, dynamic> j) =>
      AssociationTotals(
        active: _int(j['active']),
        inactive: _int(j['inactive']),
        temporarilyAway: _int(j['temporarily_away']),
        underReview: _int(j['under_review']),
      );

  final int active;
  final int inactive;
  final int temporarilyAway;
  final int underReview;
}

/// Everything the dashboard shows for one set of filters. Parts the user may
/// not see ([association], [pendingRegistrations], [byCategory]) are null.
class DashboardStats {
  const DashboardStats({
    required this.total,
    required this.male,
    required this.female,
    required this.deceased,
    required this.families,
    required this.branches,
    required this.cities,
    required this.countries,
    required this.owned,
    required this.rented,
    required this.outsideHomeCity,
    required this.temporaryAddress,
    this.association,
    this.pendingRegistrations,
    this.ageGroups = const [],
    this.byBranch = const [],
    this.byCity = const [],
    this.byCategory,
    this.bySeva = const [],
    this.bySant = const [],
    this.byOwnership = const [],
    this.trend = const [],
  });

  factory DashboardStats.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String k, T Function(Map<String, dynamic>) f) => [
      for (final r in j[k] as List? ?? const [])
        f(Map<String, dynamic>.from(r as Map)),
    ];
    final assoc = j['association'];
    return DashboardStats(
      total: _int(j['total']),
      male: _int(j['male']),
      female: _int(j['female']),
      deceased: _int(j['deceased']),
      families: _int(j['families']),
      branches: _int(j['branches']),
      cities: _int(j['cities']),
      countries: _int(j['countries']),
      owned: _int(j['owned']),
      rented: _int(j['rented']),
      outsideHomeCity: _int(j['outside_home_city']),
      temporaryAddress: _int(j['temporary_address']),
      association: assoc == null
          ? null
          : AssociationTotals.fromJson(Map<String, dynamic>.from(assoc as Map)),
      pendingRegistrations: (j['pending_registrations'] as num?)?.toInt(),
      ageGroups: list('age_groups', AgeGroup.fromJson),
      byBranch: list('by_branch', DashboardRow.fromJson),
      byCity: list('by_city', DashboardRow.fromJson),
      byCategory: j['by_category'] == null
          ? null
          : list('by_category', DashboardRow.fromJson),
      bySeva: list('by_seva', DashboardRow.fromJson),
      bySant: list('by_sant', DashboardRow.fromJson),
      byOwnership: list('by_ownership', DashboardBucket.fromJson),
      trend: list('trend', TrendPoint.fromJson),
    );
  }

  final int total;
  final int male;
  final int female;
  final int deceased;
  final int families;
  final int branches;
  final int cities;
  final int countries;
  final int owned;
  final int rented;
  final int outsideHomeCity;
  final int temporaryAddress;
  final AssociationTotals? association;
  final int? pendingRegistrations;
  final List<AgeGroup> ageGroups;
  final List<DashboardRow> byBranch;
  final List<DashboardRow> byCity;
  final List<DashboardRow>? byCategory;
  final List<DashboardRow> bySeva;
  final List<DashboardRow> bySant;
  final List<DashboardBucket> byOwnership;
  final List<TrendPoint> trend;
}
