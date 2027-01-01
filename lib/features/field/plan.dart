import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';
import '../../core/masters.dart' show isoDay;
import '../../core/storage/list_pages.dart';
import '../../core/storage/saved_data.dart';
import '../../core/sync/live_refresh.dart';
import '../leads/lead.dart' show date, str;

DateTime? _at(Object? v) => date(v);
double? _dbl(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

// ── day plan ─────────────────────────────────────────────────────────────

enum StopStatus {
  planned('Planned'),
  checkedIn('Checked in'),
  done('Visited');

  const StopStatus(this.label);

  final String label;

  static StopStatus parse(Object? v) => switch (v) {
    'checked_in' => checkedIn,
    'done' => done,
    _ => planned,
  };
}

class StoreVisitInfo {
  const StoreVisitInfo({
    required this.id,
    required this.checkedInAt,
    this.checkedOutAt,
    this.geoVerified = false,
    this.distanceM,
    this.summary,
    this.by,
  });

  final int id;
  final DateTime checkedInAt;
  final DateTime? checkedOutAt;
  final bool geoVerified;
  final int? distanceM;
  final String? summary;
  final String? by;

  bool get isOpen => checkedOutAt == null;

  factory StoreVisitInfo.fromJson(Map<String, dynamic> j) => StoreVisitInfo(
    id: (j['id'] as num).toInt(),
    checkedInAt: _at(j['checked_in_at']) ?? DateTime.now(),
    checkedOutAt: _at(j['checked_out_at']),
    geoVerified: j['geo_verified'] == true,
    distanceM: _int(j['distance_m']),
    summary: str(j['summary']),
    by: str(j['by']),
  );
}

/// One stop on the day plan: a live store or a lead.
class PlanStop {
  const PlanStop({
    required this.id,
    required this.isStore,
    required this.name,
    required this.status,
    this.partnerId,
    this.leadId,
    this.subtitle,
    this.address,
    this.latitude,
    this.longitude,
    this.visit,
    this.phone,
  });

  final int id;
  final bool isStore;
  final String name;
  final StopStatus status;
  final int? partnerId;
  final int? leadId;
  final String? subtitle;
  final String? address;
  final double? latitude;
  final double? longitude;
  final StoreVisitInfo? visit;

  /// The store owner's or the lead's mobile, to call from the plan.
  final String? phone;

  bool get hasPin => latitude != null && longitude != null;

  factory PlanStop.fromJson(Map<String, dynamic> j) => PlanStop(
    id: (j['id'] as num).toInt(),
    isStore: j['kind'] == 'store',
    name: '${j['name'] ?? ''}',
    status: StopStatus.parse(j['status']),
    partnerId: _int(j['partner_id']),
    leadId: _int(j['lead_id']),
    subtitle: str(j['subtitle']),
    address: str(j['address']),
    latitude: _dbl(j['latitude']),
    longitude: _dbl(j['longitude']),
    visit: j['visit'] is Map<String, dynamic> ? StoreVisitInfo.fromJson(j['visit'] as Map<String, dynamic>) : null,
    phone: str(j['phone']),
  );
}

/// Day plan shown as tiles (true) or as a list with the map (false), remembered on the phone.
class DayPlanTilesNotifier extends Notifier<bool> {
  static const _key = 'day_plan_view';

  @override
  bool build() {
    _load();
    return false;
  }

  Future<void> _load() async {
    final v = await ref.read(secureStoreProvider).pref(_key);
    if (v == 'tiles' && ref.mounted) state = true;
  }

  void set(bool tiles) {
    state = tiles;
    ref.read(secureStoreProvider).savePref(_key, tiles ? 'tiles' : 'list').ignore();
  }
}

final dayPlanTilesProvider = NotifierProvider<DayPlanTilesNotifier, bool>(DayPlanTilesNotifier.new);

final dayPlanProvider = FutureProvider.autoDispose<List<PlanStop>>((ref) {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final api = ref.watch(apiClientProvider);
  return loadOrSaved(
    ref,
    name: 'day-plan',
    // Yesterday's plan isn't today's.
    key: 'day-plan/${isoDay(DateTime.now())}',
    load: () => api.get('/day-plan'),
    parse: (data, _) => [
      for (final s in data as List)
        if (s is Map<String, dynamic>) PlanStop.fromJson(s),
    ],
  );
});

/// A store or lead that can be added to the plan.
class PlanCandidate {
  const PlanCandidate({
    required this.id,
    required this.isStore,
    required this.name,
    required this.planned,
    this.subtitle,
    this.address,
  });

  final int id;
  final bool isStore;
  final String name;
  final bool planned;
  final String? subtitle;
  final String? address;
}

final planCandidatesProvider = FutureProvider.autoDispose
    .family<({List<PlanCandidate> stores, List<PlanCandidate> leads}), String>((ref, q) async {
      final res = await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/day-plan/candidates', query: {'q': q});
      List<PlanCandidate> list(String key, bool store) => [
        for (final c in (res.data[key] as List? ?? const []))
          if (c is Map)
            PlanCandidate(
              id: _int(store ? c['partner_id'] : c['lead_id']) ?? 0,
              isStore: store,
              name: '${c['name'] ?? ''}',
              planned: c['planned'] == true,
              subtitle: store
                  ? str(c['subtitle'])
                  : [str(c['lead_no']), str(c['status_label'])].whereType<String>().join(' · '),
              address: str(c['address']),
            ),
      ];
      return (stores: list('stores', true), leads: list('leads', false));
    });

// ── stores ───────────────────────────────────────────────────────────────

class StoreInfo {
  const StoreInfo({
    required this.id,
    required this.name,
    this.code,
    this.address,
    this.latitude,
    this.longitude,
    this.ownerName,
    this.ownerMobile,
    this.ownerEmail,
    this.contactChange,
    this.openVisit,
    this.recentVisits = const [],
    this.tickets = const [],
  });

  final int id;
  final String name;
  final String? code;
  final String? address;
  final double? latitude;
  final double? longitude;
  final String? ownerName;
  final String? ownerMobile;
  final String? ownerEmail;

  /// A phone or email change this store is waiting on HO for.
  final ({String? mobile, String? email})? contactChange;
  final StoreVisitInfo? openVisit;
  final List<StoreVisitInfo> recentVisits;
  final List<TicketInfo> tickets;

  factory StoreInfo.fromJson(Map<String, dynamic> j) => StoreInfo(
    id: (j['partner_id'] as num).toInt(),
    name: '${j['name'] ?? ''}',
    code: str(j['store_code']),
    address: str(j['address']),
    latitude: _dbl(j['latitude']),
    longitude: _dbl(j['longitude']),
    ownerName: str(j['owner_name']),
    ownerMobile: str(j['owner_mobile']),
    ownerEmail: str(j['owner_email']),
    contactChange: j['contact_change'] is Map
        ? (mobile: str((j['contact_change'] as Map)['mobile']), email: str((j['contact_change'] as Map)['email']))
        : null,
    openVisit: j['open_visit'] is Map<String, dynamic>
        ? StoreVisitInfo.fromJson(j['open_visit'] as Map<String, dynamic>)
        : null,
    recentVisits: [
      for (final v in (j['recent_visits'] as List? ?? const []))
        if (v is Map<String, dynamic>) StoreVisitInfo.fromJson(v),
    ],
    tickets: [
      for (final t in (j['tickets'] as List? ?? const []))
        if (t is Map<String, dynamic>) TicketInfo.fromJson(t),
    ],
  );
}

final storeProvider = FutureProvider.autoDispose.family<StoreInfo, int>((ref, id) {
  final api = ref.watch(apiClientProvider);
  return loadOrSaved(
    ref,
    name: 'store/$id',
    load: () => api.get('/stores/$id'),
    parse: (data, _) => StoreInfo.fromJson(data as Map<String, dynamic>),
    // Never opened with a network: the day plan has its name, address, pin and phone.
    orElse: (store, account) async {
      final found = await savedRow(store, account, (r) => r['kind'] == 'store' && r['partner_id'] == id);
      if (found == null) return null;
      final s = PlanStop.fromJson(found.row);
      final v = s.visit;
      return (
        value: StoreInfo(
          id: id,
          name: s.name,
          address: s.address,
          latitude: s.latitude,
          longitude: s.longitude,
          ownerMobile: s.phone,
          openVisit: v != null && v.isOpen ? v : null,
        ),
        at: found.at,
      );
    },
  );
});

// ── tickets ──────────────────────────────────────────────────────────────

class TicketUpdateInfo {
  const TicketUpdateInfo({this.statusLabel, this.note, this.by, this.at});

  final String? statusLabel;
  final String? note;
  final String? by;
  final DateTime? at;
}

class TicketInfo {
  const TicketInfo({
    required this.id,
    required this.number,
    required this.status,
    required this.statusLabel,
    required this.categoryLabel,
    required this.subject,
    this.subTopic,
    this.storeName,
    this.partnerId,
    this.high = false,
    this.description,
    this.photoUrl,
    this.raisedBy,
    this.createdAt,
    this.updates = const [],
  });

  final int id;
  final String number;
  final String status;
  final String statusLabel;
  final String categoryLabel;
  final String subject;
  final String? subTopic;
  final String? storeName;
  final int? partnerId;
  final bool high;
  final String? description;
  final String? photoUrl;
  final String? raisedBy;
  final DateTime? createdAt;
  final List<TicketUpdateInfo> updates;

  bool get isOpen => status == 'open' || status == 'in_progress';

  factory TicketInfo.fromJson(Map<String, dynamic> j) => TicketInfo(
    id: (j['id'] as num).toInt(),
    number: '${j['ticket_no'] ?? '#${j['id']}'}',
    status: '${j['status']}',
    statusLabel: '${j['status_label'] ?? j['status']}',
    categoryLabel: '${j['category_label'] ?? j['category']}',
    subject: '${j['subject'] ?? ''}',
    subTopic: str(j['sub_topic']),
    storeName: str(j['store_name']),
    partnerId: _int(j['partner_id']),
    high: j['priority'] == 'high',
    description: str(j['description']),
    photoUrl: str(j['photo_url']),
    raisedBy: str(j['raised_by']) ?? str(j['raised_by_name']),
    createdAt: _at(j['created_at']),
    updates: [
      for (final u in (j['updates'] as List? ?? const []))
        if (u is Map)
          TicketUpdateInfo(
            statusLabel: str(u['status_label']),
            note: str(u['note']),
            by: str(u['by']),
            at: _at(u['at']),
          ),
    ],
  );
}

final ticketsProvider = FutureProvider.autoDispose.family<List<TicketInfo>, bool>((ref, open) async {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final res = await ref.watch(apiClientProvider).getPages('/tickets', query: {'status': open ? 'open' : 'closed'});
  return [
    for (final t in res.data as List)
      if (t is Map<String, dynamic>) TicketInfo.fromJson(t),
  ];
});

/// The Tickets screen's filters: open or resolved, raised between two days, by one person, at one store.
class TicketQuery {
  const TicketQuery({this.open = true, this.from, this.to, this.userId, this.userName, this.partnerId, this.storeName});

  final bool open;
  final DateTime? from;
  final DateTime? to;
  final int? userId;
  final String? userName;
  final int? partnerId;
  final String? storeName;

  bool get filtered => from != null || to != null || userId != null || partnerId != null;

  TicketQuery withOpen(bool v) => TicketQuery(
    open: v,
    from: from,
    to: to,
    userId: userId,
    userName: userName,
    partnerId: partnerId,
    storeName: storeName,
  );

  Map<String, Object> get query => {
    'status': open ? 'open' : 'closed',
    if (from != null) 'from': isoDay(from!),
    if (to != null) 'to': isoDay(to!),
    'user_id': ?userId,
    'partner_id': ?partnerId,
  };

  /// The name its pages go by, for `showMore`.
  String get list => 'tickets/${Uri(queryParameters: query.map((k, v) => MapEntry(k, '$v'))).query}';

  @override
  bool operator ==(Object other) =>
      other is TicketQuery &&
      other.open == open &&
      other.from == from &&
      other.to == to &&
      other.userId == userId &&
      other.partnerId == partnerId;

  @override
  int get hashCode => Object.hash(open, from, to, userId, partnerId);
}

/// The tickets loaded so far, with the people and stores that have tickets (for the filter pickers).
class TicketPage {
  const TicketPage(this.items, {this.people = const [], this.stores = const []});

  final List<TicketInfo> items;
  final List<(int, String)> people;
  final List<(int, String)> stores;
}

final ticketPageProvider = FutureProvider.autoDispose.family<TicketPage, TicketQuery>((ref, q) async {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final pages = pagesOf(ref, q.list);
  final res = await ref.watch(apiClientProvider).getPages('/tickets', query: q.query, pages: pages);
  pagesLoaded(ref, q.list, res.meta);
  final f = (res.meta?['filters'] as Map?) ?? const {};
  List<(int, String)> pairs(Object? raw) => [
    for (final r in (raw is List ? raw : const []))
      if (r is Map && r['id'] is num) ((r['id'] as num).toInt(), '${r['name'] ?? ''}'),
  ];
  return TicketPage(
    [
      for (final t in res.data as List)
        if (t is Map<String, dynamic>) TicketInfo.fromJson(t),
    ],
    people: pairs(f['people']),
    stores: pairs(f['stores']),
  );
});

final ticketProvider = FutureProvider.autoDispose.family<TicketInfo, int>((ref, id) async {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final res = await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/tickets/$id');
  return TicketInfo.fromJson(res.data);
});

// ── calendar ─────────────────────────────────────────────────────────────

enum CalendarKind { visit, callback, followUp, activity, plan, leave }

class CalendarItem {
  const CalendarItem({
    required this.day,
    required this.kind,
    required this.title,
    this.at,
    this.subtitle,
    this.leadId,
    this.partnerId,
    this.activityId,
    this.done = false,
    this.activityType,
    this.assignedTo,
    this.assignedBy,
    this.canComplete = false,
  });

  /// The local day, `YYYY-MM-DD`.
  final String day;
  final CalendarKind kind;
  final String title;
  final DateTime? at;
  final String? subtitle;
  final int? leadId;
  final int? partnerId;
  final int? activityId;
  final bool done;

  /// An activity's kind, from HO's list.
  final String? activityType;

  /// Someone in the user's team doing an activity the user scheduled for them.
  final String? assignedTo;

  /// The manager who scheduled the user's activity.
  final String? assignedBy;

  /// Only the person doing an activity marks it done.
  final bool canComplete;

  factory CalendarItem.fromJson(Map<String, dynamic> j) => CalendarItem(
    day: '${j['date']}',
    kind: switch (j['type']) {
      'visit' => CalendarKind.visit,
      'callback' => CalendarKind.callback,
      'follow_up' => CalendarKind.followUp,
      'plan' => CalendarKind.plan,
      'leave' => CalendarKind.leave,
      _ => CalendarKind.activity,
    },
    title: '${j['title'] ?? ''}',
    at: _at(j['at']),
    subtitle: str(j['subtitle']),
    leadId: _int(j['lead_id']),
    partnerId: _int(j['partner_id']),
    activityId: _int(j['activity_id']),
    done: j['done'] == true,
    activityType: str(j['activity_type']),
    assignedTo: j['assigned_to'] is Map ? str((j['assigned_to'] as Map)['name']) : null,
    assignedBy: j['assigned_by'] is Map ? str((j['assigned_by'] as Map)['name']) : null,
    canComplete: j['can_complete'] == true,
  );
}

final calendarProvider = FutureProvider.autoDispose.family<List<CalendarItem>, String>((ref, month) async {
  ref.watch(liveSignalProvider(LiveTopic.field));
  final res = await ref.watch(apiClientProvider).get<List<dynamic>>('/calendar', query: {'month': month});
  return [
    for (final i in res.data)
      if (i is Map<String, dynamic>) CalendarItem.fromJson(i),
  ];
});
