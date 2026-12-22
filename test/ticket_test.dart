import 'package:flutter_test/flutter_test.dart';
import 'package:fofo_onboarding/core/masters.dart';
import 'package:fofo_onboarding/features/field/plan.dart';

void main() {
  test('sub-topics come per topic from the CRM', () {
    final f = FieldOptions.fromJson({
      'ticket_sub_topics': {
        'accounts': ['Credit/debit issue', 'Invoice mismatch'],
        'other': <String>[],
      },
    });
    expect(f.ticketSubTopics['accounts'], ['Credit/debit issue', 'Invoice mismatch']);
    expect(f.ticketSubTopics['other'], isEmpty);
    expect(const FieldOptions().ticketSubTopics, isEmpty);
  });

  test('the filters become the CRM query', () {
    expect(const TicketQuery().query, {'status': 'open'});
    expect(const TicketQuery().filtered, isFalse);
    final q = TicketQuery(
      open: false,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 24),
      userId: 7,
      partnerId: 12,
    );
    expect(q.query, {'status': 'closed', 'from': '2026-11-01', 'to': '2026-11-24', 'user_id': 7, 'partner_id': 12});
    expect(q.filtered, isTrue);
    expect(q.withOpen(true).query['status'], 'open');
    expect(q.withOpen(true).userId, 7);
  });

  test('a ticket in a list shows its sub-topic and who raised it', () {
    final t = TicketInfo.fromJson({
      'id': 209,
      'ticket_no': 'TK-000209',
      'status': 'open',
      'category': 'accounts',
      'category_label': 'Accounts',
      'sub_topic': 'Credit/debit issue',
      'subject': 'Credit note not received',
      'raised_by_name': 'Ravi Field',
    });
    expect(t.subTopic, 'Credit/debit issue');
    expect(t.raisedBy, 'Ravi Field');
  });
}
