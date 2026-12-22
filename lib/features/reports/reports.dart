import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';
import '../../core/masters.dart' show isoDay;
import '../leads/lead.dart' show date, str;

int _n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

/// `date()` from leads, under a name the `date` field below doesn't shadow.
DateTime? _at(Object? v) => date(v);

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// A report's days, both included. Defaults to this month so far.
class ReportRange {
  const ReportRange(this.from, this.to);

  factory ReportRange.thisMonth([DateTime? now]) {
    final n = now ?? DateTime.now();
    return ReportRange(DateTime(n.year, n.month), DateTime(n.year, n.month, n.day));
  }

  final DateTime from;
  final DateTime to;

  Map<String, String> get query => {'from': isoDay(from), 'to': isoDay(to)};

  @override
  bool operator ==(Object other) =>
      other is ReportRange && isoDay(other.from) == isoDay(from) && isoDay(other.to) == isoDay(to);

  @override
  int get hashCode => Object.hash(isoDay(from), isoDay(to));
}

/// The range the report screens share, so the person view opens on the same days.
class ReportRangeNotifier extends Notifier<ReportRange> {
  @override
  ReportRange build() => ReportRange.thisMonth();

  void set(ReportRange r) => state = r;
}

final reportRangeProvider = NotifierProvider<ReportRangeNotifier, ReportRange>(ReportRangeNotifier.new);

/// Someone on the Day plan report.
typedef ReportPerson = ({int id, String name, String? designation});

ReportPerson _person(Object? j) {
  final m = j is Map ? j : const {};
  return (id: _n(m['id']), name: '${m['name'] ?? ''}', designation: str(m['designation']));
}

/// One person's figures on the Day plan report.
class DayPlanRow {
  const DayPlanRow({
    required this.person,
    this.daysWorked = 0,
    this.distanceKm = 0,
    this.planned = 0,
    this.unplanned = 0,
    this.visited = 0,
    this.storeVisits = 0,
    this.leadVisits = 0,
  });

  final ReportPerson person;
  final int daysWorked;
  final double distanceKm;

  /// Stops planned ahead.
  final int planned;

  /// Stores visited without planning them (they join the plan at check-in).
  final int unplanned;

  /// Stops visited, planned or not.
  final int visited;
  final int storeVisits;
  final int leadVisits;

  factory DayPlanRow.fromJson(Map<String, dynamic> j) => DayPlanRow(
    person: _person(j['user']),
    daysWorked: _n(j['days_worked']),
    distanceKm: _d(j['distance_km']),
    planned: _n(j['planned']),
    unplanned: _n(j['unplanned']),
    visited: _n(j['visited']),
    storeVisits: _n(j['store_visits']),
    leadVisits: _n(j['lead_visits']),
  );
}

class DayPlanReport {
  const DayPlanReport(this.rows, this.totals);

  final List<DayPlanRow> rows;
  final DayPlanRow totals;
}

final dayPlanReportProvider = FutureProvider.autoDispose.family<DayPlanReport, ReportRange>((ref, range) async {
  final res = await ref.watch(apiClientProvider).get<List<dynamic>>('/reports/day-plan', query: range.query);
  final t = (res.meta?['totals'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
  return DayPlanReport(
    [
      for (final r in res.data)
        if (r is Map<String, dynamic>) DayPlanRow.fromJson(r),
    ],
    DayPlanRow.fromJson({
      ...t,
      'user': const {'id': 0, 'name': 'Total'},
    }),
  );
});

/// One stop on one person's day.
class ReportStop {
  const ReportStop({
    required this.isStore,
    required this.name,
    required this.status,
    this.code,
    this.planned = true,
    this.checkedInAt,
    this.checkedOutAt,
    this.geoVerified,
  });

  final bool isStore;
  final String name;
  final String? code;

  /// `planned` (not visited), `checked_in` or `done`.
  final String status;
  final bool planned;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final bool? geoVerified;

  factory ReportStop.fromJson(Map<String, dynamic> j) => ReportStop(
    isStore: j['kind'] == 'store',
    name: '${j['name'] ?? ''}',
    code: str(j['code']),
    status: '${j['status'] ?? 'planned'}',
    planned: j['planned'] != false,
    checkedInAt: _at(j['checked_in_at']),
    checkedOutAt: _at(j['checked_out_at']),
    geoVerified: j['geo_verified'] is bool ? j['geo_verified'] as bool : null,
  );
}

class ReportDay {
  const ReportDay({
    required this.date,
    this.startedAt,
    this.endedAt,
    this.distanceKm,
    this.workingWith = const [],
    this.stops = const [],
  });

  final DateTime date;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final double? distanceKm;
  final List<String> workingWith;
  final List<ReportStop> stops;

  factory ReportDay.fromJson(Map<String, dynamic> j) => ReportDay(
    date: DateTime.tryParse('${j['date']}') ?? DateTime.now(),
    startedAt: _at(j['started_at']),
    endedAt: _at(j['ended_at']),
    distanceKm: j['distance_km'] == null ? null : _d(j['distance_km']),
    workingWith: [for (final w in (j['with'] as List? ?? const [])) '$w'],
    stops: [
      for (final s in (j['stops'] as List? ?? const []))
        if (s is Map<String, dynamic>) ReportStop.fromJson(s),
    ],
  );
}

final personDaysProvider = FutureProvider.autoDispose.family<List<ReportDay>, (int, ReportRange)>((ref, key) async {
  final res = await ref.watch(apiClientProvider).get<List<dynamic>>('/reports/day-plan/${key.$1}', query: key.$2.query);
  return [
    for (final d in res.data)
      if (d is Map<String, dynamic>) ReportDay.fromJson(d),
  ];
});
