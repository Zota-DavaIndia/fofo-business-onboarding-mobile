import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/features/field/plan.dart';

void main() {
  test('a day plan stop carries a phone to call', () {
    final s = PlanStop.fromJson({
      'id': 1,
      'kind': 'store',
      'name': 'Royal Life Care',
      'status': 'planned',
      'partner_id': 4,
      'latitude': 24.58,
      'longitude': 73.71,
      'phone': '9876500001',
    });
    expect(s.phone, '9876500001');
    expect(s.hasPin, isTrue);
    expect(PlanStop.fromJson({'id': 2, 'kind': 'lead', 'name': 'Lead', 'status': 'planned'}).phone, isNull);
  });

  test('a store shows its email and a change waiting for HO', () {
    final s = StoreInfo.fromJson({
      'partner_id': 4,
      'name': 'Royal Life Care',
      'owner_mobile': '9876500001',
      'owner_email': 'old@store.test',
      'contact_change': {'id': 9, 'status': 'pending', 'mobile': '9876500003', 'email': null},
    });
    expect(s.ownerEmail, 'old@store.test');
    expect(s.contactChange?.mobile, '9876500003');
    expect(s.contactChange?.email, isNull);
    expect(StoreInfo.fromJson({'partner_id': 5, 'name': 'X'}).contactChange, isNull);
  });
}
