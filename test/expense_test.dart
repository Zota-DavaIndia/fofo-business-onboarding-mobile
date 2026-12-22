import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/features/field/field.dart';

void main() {
  test('a claim carries its number, place, rate × quantity, bill and attachments', () {
    final e = Expense.fromJson({
      'id': 31,
      'claim_no': 'CLM-2611-00031',
      'date': '2026-11-24',
      'station': 'outstation',
      'station_label': 'Outstation',
      'category': 'food',
      'category_label': 'Food',
      'reporting_place': 'Ahmedabad',
      'rate': 275,
      'quantity': 2,
      'amount': 550,
      'bill_reference': 'INV-4471',
      'status': 'draft',
      'attachments': [
        {'id': 1, 'name': 'bill.jpg', 'url': 'https://crm.test/files/expense/1'},
        {'id': 2, 'name': 'ticket.pdf', 'url': 'https://crm.test/files/expense/2'},
      ],
    });
    expect(e.claimNo, 'CLM-2611-00031');
    expect(e.reportingPlace, 'Ahmedabad');
    expect((e.rate, e.quantity, e.amount), (275.0, 2.0, 550.0));
    expect(e.billReference, 'INV-4471');
    expect(e.attachments.map((a) => a.isPdf), [false, true]);
    expect(e.canEdit, isTrue);
  });

  test('a claim from before these fields still reads', () {
    final e = Expense.fromJson({
      'id': 3,
      'date': '2026-11-14',
      'station': 'hq',
      'category': 'travel',
      'amount': 320,
      'status': 'approved',
      'approved_amount': 300,
    });
    expect(e.rate, isNull);
    expect(e.attachments, isEmpty);
    expect(e.canEdit, isFalse);
  });
}
