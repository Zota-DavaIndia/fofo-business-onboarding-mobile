import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/core/auth/permissions.dart';
import 'package:fofo_onboarding/core/auth/user.dart';

void main() {
  test('permissions from the backend win over the role', () {
    final u = AppUser.fromJson({
      'id': 7,
      'name': 'Arjun Kumar',
      'email': 'arjun@example.com',
      'role': 'rcm',
      'role_label': 'RCM',
      'permissions': ['leads.view'],
    });
    expect(u.permissions, {Perm.leadsView});
    expect(u.can(Perm.paymentsRecord), isFalse);
    expect(u.designation, 'RCM');
    expect(u.firstName, 'Arjun');
  });

  test('no permissions sent means none, whatever the role', () {
    final u = AppUser.fromJson({'id': 1, 'name': 'A', 'email': 'a@example.com', 'role': 'rcm'});
    expect(u.permissions, isEmpty);
    expect(u.can(Perm.visitsManage), isFalse);
  });

  test('a password set by head office has to be changed', () {
    final j = {'id': 1, 'name': 'A', 'email': 'a@example.com', 'role': 'rcm'};
    expect(AppUser.fromJson(j).mustChangePassword, isFalse);
    expect(AppUser.fromJson({...j, 'must_change_password': true}).mustChangePassword, isTrue);
  });

  test('designation prefers the designation field', () {
    final u = AppUser.fromJson({
      'id': 1,
      'name': 'A',
      'email': 'a@example.com',
      'role': 'asm',
      'designation': 'Area Sales Manager',
      'role_label': 'ASM',
      'permissions': [],
      'territories': [
        {'id': 3, 'name': 'Bengaluru South'},
      ],
    });
    expect(u.designation, 'Area Sales Manager');
    expect(u.territories.single.name, 'Bengaluru South');
  });
}
