import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';
import '../../core/network/api_client.dart';
import '../../core/sync/live_refresh.dart';
import '../leads/lead.dart' show date, str;

/// `date()` from leads, under a name the `date` fields below don't shadow.
DateTime? _at(Object? v) => date(v);

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

// ── working day ──────────────────────────────────────────────────────────

enum DayState {
  notStarted,
  started,
  ended;

  static DayState parse(Object? v) => switch (v) {
    'started' => started,
    'ended' => ended,
    _ => notStarted,
  };
}

class WorkDay {
  const WorkDay({
    required this.id,
    required this.startedAt,
    this.endedAt,
    this.endedBySystem = false,
    this.distanceKm = 0,
    this.pings = 0,
    this.date,
    this.workingWith = const [],
  });

  final int id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final bool endedBySystem;
  final double distanceKm;
  final int pings;
  final DateTime? date;

  /// Colleagues picked under "Work with" when the day started.
  final List<Colleague> workingWith;

  factory WorkDay.fromJson(Map<String, dynamic> j) => WorkDay(
    id: (j['id'] as num).toInt(),
    startedAt: _at(j['started_at']) ?? DateTime.now(),
    endedAt: _at(j['ended_at']),
    endedBySystem: j['ended_by_system'] == true,
    distanceKm: _num(j['distance_km']),
    pings: (j['pings'] as num?)?.toInt() ?? 0,
    date: DateTime.tryParse('${j['date']}'),
    workingWith: [
      for (final c in (j['with'] as List?) ?? const [])
        if (c is Map<String, dynamic>) Colleague.fromJson(c),
    ],
  );
}

/// How a colleague relates to the signed-in user.
enum Relation {
  manager('Your manager'),
  peer('Your team'),
  report('Reports to you');

  const Relation(this.label);
  final String label;

  static Relation parse(Object? v) => switch (v) {
    'manager' => manager,
    'peer' => peer,
    _ => report,
  };
}

/// Someone the user can work with: from `/team`, or listed on a started day.
class Colleague {
  const Colleague({required this.id, required this.name, this.designation, this.relation});

  final int id;
  final String name;
  final String? designation;
  final Relation? relation;

  factory Colleague.fromJson(Map<String, dynamic> j) => Colleague(
    id: (j['id'] as num).toInt(),
    name: str(j['name']) ?? '',
    designation: str(j['designation']),
    relation: j['relation'] == null ? null : Relation.parse(j['relation']),
  );
}

/// Managers (direct first), colleagues under the same manager, then reports.
Future<List<Colleague>> fetchTeam(ApiClient api) async {
  final data = (await api.get<Object?>('/team')).data;
  return [
    for (final c in data is List ? data : const [])
      if (c is Map<String, dynamic>) Colleague.fromJson(c),
  ];
}

/// Let go with its screen, and loaded again for another user.
final teamProvider = FutureProvider.autoDispose<List<Colleague>>((ref) {
  ref.watch(staffAccountProvider);
  return fetchTeam(ref.watch(apiClientProvider));
});

typedef Today = ({DayState state, WorkDay? day});

Today parseToday(Object? data) {
  final j = data is Map ? data : const {};
  return (
    state: DayState.parse(j['state']),
    day: j['day'] is Map<String, dynamic> ? WorkDay.fromJson(j['day'] as Map<String, dynamic>) : null,
  );
}

/// Let go at sign-out, so the next user never starts from this one's day.
final todayProvider = FutureProvider.autoDispose<Today>((ref) async {
  ref.watch(staffAccountProvider);
  ref.watch(liveSignalProvider(LiveTopic.field));
  final res = await ref.watch(apiClientProvider).get<Object?>('/attendance/today');
  return parseToday(res.data);
});

// ── expenses ─────────────────────────────────────────────────────────────

enum ExpenseStatus {
  draft('To submit'),
  submitted('Submitted'),
  approved('Approved'),
  rejected('Rejected');

  const ExpenseStatus(this.label);

  final String label;

  static ExpenseStatus parse(Object? v) => values.where((s) => s.name == v).firstOrNull ?? draft;
}

class Expense {
  const Expense({
    required this.id,
    required this.date,
    required this.station,
    required this.stationLabel,
    required this.category,
    required this.categoryLabel,
    required this.amount,
    required this.status,
    this.travelMode,
    this.travelModeLabel,
    this.distanceKm,
    this.description,
    this.approvedAmount,
    this.reviewNote,
    this.claimNo,
    this.reportingPlace,
    this.rate,
    this.quantity,
    this.billReference,
    this.attachments = const [],
  });

  final int id;
  final DateTime date;
  final String station;
  final String stationLabel;
  final String category;
  final String categoryLabel;
  final double amount;
  final ExpenseStatus status;
  final String? travelMode;
  final String? travelModeLabel;
  final double? distanceKm;
  final String? description;
  final double? approvedAmount;
  final String? reviewNote;
  final String? claimNo;
  final String? reportingPlace;
  final double? rate;
  final double? quantity;
  final String? billReference;

  /// Bills, tickets or photos.
  final List<ExpenseAttachment> attachments;

  bool get canEdit => status == ExpenseStatus.draft;

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
    id: (j['id'] as num).toInt(),
    date: DateTime.tryParse('${j['date']}') ?? DateTime.now(),
    station: '${j['station']}',
    stationLabel: '${j['station_label'] ?? j['station']}',
    category: '${j['category']}',
    categoryLabel: '${j['category_label'] ?? j['category']}',
    amount: _num(j['amount']),
    status: ExpenseStatus.parse(j['status']),
    travelMode: str(j['travel_mode']),
    travelModeLabel: str(j['travel_mode_label']),
    distanceKm: j['distance_km'] == null ? null : _num(j['distance_km']),
    description: str(j['description']),
    approvedAmount: j['approved_amount'] == null ? null : _num(j['approved_amount']),
    reviewNote: str(j['review_note']),
    claimNo: str(j['claim_no']),
    reportingPlace: str(j['reporting_place']),
    rate: j['rate'] == null ? null : _num(j['rate']),
    quantity: j['quantity'] == null ? null : _num(j['quantity']),
    billReference: str(j['bill_reference']),
    attachments: [
      for (final a in (j['attachments'] as List? ?? const []))
        if (a is Map<String, dynamic>) ExpenseAttachment.fromJson(a),
    ],
  );
}

class ExpenseAttachment {
  const ExpenseAttachment({required this.id, required this.name, this.url});

  final int id;
  final String name;
  final String? url;

  bool get isPdf => name.toLowerCase().endsWith('.pdf');

  factory ExpenseAttachment.fromJson(Map<String, dynamic> j) =>
      ExpenseAttachment(id: (j['id'] as num).toInt(), name: str(j['name']) ?? 'Attachment', url: str(j['url']));
}

/// One day's claims: everything claimed (rejected left out) and what was approved.
typedef ExpenseDay = ({double claimed, double approved});

typedef ExpenseMonth = ({List<Expense> items, Map<ExpenseStatus, double> totals, Map<String, ExpenseDay> days});

/// The month shown on the Expenses screen, as `YYYY-MM`.
final expenseMonthProvider = NotifierProvider<ExpenseMonthNotifier, DateTime>(ExpenseMonthNotifier.new);

class ExpenseMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void shift(int months) => state = DateTime(state.year, state.month + months);
}

String monthKey(DateTime m) => '${m.year}-${m.month.toString().padLeft(2, '0')}';

final expensesProvider = FutureProvider.autoDispose.family<ExpenseMonth, String>((ref, month) async {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final res = await ref.watch(apiClientProvider).get<List<dynamic>>('/expenses', query: {'month': month});
  final t = (res.meta?['totals'] as Map?) ?? const {};
  return (
    items: [
      for (final e in res.data)
        if (e is Map<String, dynamic>) Expense.fromJson(e),
    ],
    totals: {for (final s in ExpenseStatus.values) s: _num(t[s.name])},
    days: {
      for (final d in (res.meta?['days'] as List? ?? const []))
        if (d is Map) '${d['date']}': (claimed: _num(d['claimed']), approved: _num(d['approved'])),
    },
  );
});

// ── leave ────────────────────────────────────────────────────────────────

enum LeaveStatus {
  pending('Pending'),
  approved('Approved'),
  rejected('Rejected'),
  cancelled('Cancelled');

  const LeaveStatus(this.label);

  final String label;

  static LeaveStatus parse(Object? v) => values.where((s) => s.name == v).firstOrNull ?? pending;
}

class Leave {
  const Leave({
    required this.id,
    required this.type,
    required this.typeLabel,
    required this.from,
    required this.to,
    required this.days,
    required this.reason,
    required this.status,
    this.halfDay = false,
    this.reviewNote,
    this.canCancel = false,
  });

  final int id;
  final String type;
  final String typeLabel;
  final DateTime from;
  final DateTime to;
  final double days;
  final String reason;
  final LeaveStatus status;
  final bool halfDay;
  final String? reviewNote;
  final bool canCancel;

  factory Leave.fromJson(Map<String, dynamic> j) => Leave(
    id: (j['id'] as num).toInt(),
    type: '${j['type']}',
    typeLabel: '${j['type_label'] ?? j['type']}',
    from: DateTime.tryParse('${j['from_date']}') ?? DateTime.now(),
    to: DateTime.tryParse('${j['to_date']}') ?? DateTime.now(),
    days: _num(j['days']),
    reason: '${j['reason'] ?? ''}',
    status: LeaveStatus.parse(j['status']),
    halfDay: j['half_day'] == true,
    reviewNote: str(j['review_note']),
    canCancel: j['can_cancel'] == true,
  );
}

typedef LeaveYear = ({List<Leave> items, List<({String type, String label, double days})> taken, int pending});

/// This year's leave, for the Home tile and the Leave screen.
final leavesProvider = FutureProvider.autoDispose<LeaveYear>((ref) => _leaves(ref));

/// Another year's, when the leave calendar is moved there.
final leavesOfYearProvider = FutureProvider.autoDispose.family<LeaveYear, int>((ref, year) => _leaves(ref, year));

Future<LeaveYear> _leaves(Ref ref, [int? year]) async {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final res = await ref.watch(apiClientProvider).get<List<dynamic>>('/leaves', query: {'year': ?year});
  final meta = res.meta ?? const {};
  return (
    items: [
      for (final l in res.data)
        if (l is Map<String, dynamic>) Leave.fromJson(l),
    ],
    taken: [
      for (final t in (meta['taken'] as List? ?? const []))
        if (t is Map) (type: '${t['type']}', label: '${t['label'] ?? t['type']}', days: _num(t['days'])),
    ],
    pending: (meta['pending'] as num?)?.toInt() ?? 0,
  );
}

/// "1", "0.5", "2.5" days.
String formatDays(double d) => d == d.roundToDouble() ? '${d.toInt()}' : d.toStringAsFixed(1);

/// "₹1,180" (no paise when whole).
String formatRupees(double v) {
  final whole = v == v.roundToDouble();
  final parts = (whole ? v.toInt().toString() : v.toStringAsFixed(2)).split('.');
  final digits = parts.first;
  // Indian grouping: last three, then pairs.
  final buf = StringBuffer();
  final n = digits.length;
  for (var i = 0; i < n; i++) {
    buf.write(digits[i]);
    final left = n - i - 1;
    if (left > 0 && (left == 3 || (left > 3 && (left - 3) % 2 == 0))) buf.write(',');
  }
  return '₹$buf${parts.length > 1 ? '.${parts[1]}' : ''}';
}
