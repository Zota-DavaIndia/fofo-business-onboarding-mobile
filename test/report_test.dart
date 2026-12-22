import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/features/reports/reports.dart';

void main() {
  test('the range defaults to this month so far and becomes the query', () {
    final r = ReportRange.thisMonth(DateTime(2026, 11, 25, 15));
    expect(r.query, {'from': '2026-11-01', 'to': '2026-11-25'});
    expect(r, ReportRange(DateTime(2026, 11, 1), DateTime(2026, 11, 25)));
  });

  test('a person row reads planned, unplanned and visited', () {
    final row = DayPlanRow.fromJson({
      'user': {'id': 6, 'name': 'Ravi Field', 'designation': 'RCM'},
      'days_worked': 14,
      'distance_km': 156.4,
      'planned': 26,
      'unplanned': 3,
      'visited': 22,
      'store_visits': 18,
      'lead_visits': 6,
    });
    expect(row.person.name, 'Ravi Field');
    expect((row.daysWorked, row.distanceKm, row.planned, row.unplanned, row.visited), (14, 156.4, 26, 3, 22));
  });

  test('a day lists its stops, with walk-ins marked not planned', () {
    final d = ReportDay.fromJson({
      'date': '2026-11-24',
      'started_at': '2026-11-24T09:12:00+05:30',
      'ended_at': null,
      'distance_km': 12.4,
      'with': ['Bina Boss'],
      'stops': [
        {
          'kind': 'store',
          'planned': true,
          'status': 'done',
          'name': 'Planned Store',
          'code': 'DI-1042',
          'geo_verified': true,
        },
        {'kind': 'lead', 'planned': true, 'status': 'planned', 'name': 'Deepika Chouhan', 'code': 'LD-000066'},
        {'kind': 'store', 'planned': false, 'status': 'done', 'name': 'Walk-in Store'},
      ],
    });
    expect(d.startedAt, isNotNull);
    expect(d.endedAt, isNull);
    expect(d.workingWith, ['Bina Boss']);
    expect(d.stops.map((s) => (s.isStore, s.planned, s.status)), [
      (true, true, 'done'),
      (false, true, 'planned'),
      (true, false, 'done'),
    ]);
  });
}
