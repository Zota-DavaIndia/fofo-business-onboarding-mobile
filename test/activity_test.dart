import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/core/masters.dart';
import 'package:fofo_onboarding/features/field/plan.dart';

void main() {
  test('activity types come from the CRM, with no list built into the app', () {
    expect(const FieldOptions().activityTypes, isEmpty);
    final f = FieldOptions.fromJson({
      'activity_types': ['Call', 'Meeting'],
    });
    expect(f.activityTypes, ['Call', 'Meeting']);
  });

  test('a calendar activity carries its type and who it is for or from', () {
    final mine = CalendarItem.fromJson({
      'date': '2026-11-26',
      'at': '2026-11-26T11:00:00+05:30',
      'type': 'activity',
      'title': 'Check the DL copy',
      'activity_id': 4,
      'activity_type': 'Document checking',
      'assigned_by': {'id': 2, 'name': 'Bina Boss'},
      'can_complete': true,
    });
    expect(mine.kind, CalendarKind.activity);
    expect(mine.activityType, 'Document checking');
    expect(mine.assignedBy, 'Bina Boss');
    expect(mine.assignedTo, isNull);
    expect(mine.canComplete, isTrue);

    final theirs = CalendarItem.fromJson({
      'date': '2026-11-26',
      'type': 'activity',
      'title': 'Check the DL copy',
      'activity_id': 4,
      'assigned_to': {'id': 6, 'name': 'Ravi Field'},
    });
    expect(theirs.assignedTo, 'Ravi Field');
    expect(theirs.canComplete, isFalse);
  });
}
