import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';
import '../../core/format.dart';
import '../../core/storage/list_pages.dart';
import '../../core/storage/saved_data.dart';
import '../../core/sync/live_refresh.dart';

/// A lead from `/leads` or `/leads/{id}`. Labels come from the server.
class Lead {
  const Lead({
    required this.id,
    required this.leadNo,
    required this.name,
    required this.status,
    required this.statusLabel,
    this.mobile,
    this.email,
    this.model,
    this.pincode,
    this.city,
    this.address,
    this.sourceLabel,
    this.enquiryAt,
    this.shopOwnership,
    this.shopAreaSqft,
    this.investmentReady,
    this.notes,
    this.lastCall,
    this.nextVisitAt,
    this.nextCallAt,
    this.onboarding,
    this.allowedActions = const [],
    this.state,
    this.source,
    this.campaign,
    this.adSet,
    this.utmSource,
    this.utmMedium,
    this.utmCampaign,
    this.consent,
    this.timeline,
    this.nextStatuses = const [],
    this.latitude,
    this.longitude,
    this.assignedTo,
    this.storeLocation,
    this.stage,
    this.statusChangedAt,
    this.callAttempts,
    this.maxCallAttempts,
    this.territory,
    this.closeReason,
    this.sources = const [],
    this.lastVisit,
    this.isNew = false,
    this.progress,
    this.lastUpdateBy,
    this.lastUpdateAt,
  });

  final int id;
  final String leadNo;
  final String name;
  final String status;
  final String statusLabel;
  final String? mobile;
  final String? email;
  final String? model;
  final String? pincode;
  final String? city;
  final String? address;
  final String? sourceLabel;
  final DateTime? enquiryAt;
  final String? shopOwnership;
  final int? shopAreaSqft;
  final String? investmentReady;
  final String? notes;
  final LastCall? lastCall;
  final DateTime? nextVisitAt;
  final DateTime? nextCallAt;
  final OnboardingSummary? onboarding;
  final List<String> allowedActions;
  final String? state;
  final String? source;
  final String? campaign;
  final String? adSet;
  final String? utmSource;
  final String? utmMedium;
  final String? utmCampaign;
  final bool? consent;
  final String? timeline;
  final List<String> nextStatuses;
  final double? latitude;
  final double? longitude;
  final String? assignedTo;

  /// Where the store is proposed to open, from the site visit.
  final StoreLocation? storeLocation;

  /// Lead-to-billing stage number (1–3 for leads).
  final int? stage;
  final DateTime? statusChangedAt;
  final int? callAttempts;
  final int? maxCallAttempts;
  final String? territory;
  final String? closeReason;

  /// Every enquiry that reached this lead, newest first.
  final List<LeadSource> sources;
  final LastVisit? lastVisit;

  /// Not worked on yet: never called, or assigned with no visit.
  final bool isNew;

  /// 0–100: how far along the funnel, or through onboarding once qualified. Null for closed leads.
  final int? progress;
  final String? lastUpdateBy;
  final DateTime? lastUpdateAt;

  bool allows(String action) => allowedActions.contains(action);

  bool get hasLocation => latitude != null && longitude != null;

  /// "LD-000029 · FOFO · 313001"
  String get subtitle => [leadNo, model, pincode].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

  factory Lead.fromJson(Map<String, dynamic> j) => Lead(
    id: (j['id'] as num).toInt(),
    leadNo: '${j['lead_no'] ?? ''}',
    name: '${j['name'] ?? ''}',
    status: '${j['status'] ?? ''}',
    statusLabel: '${j['status_label'] ?? j['status'] ?? ''}',
    mobile: str(j['mobile']),
    email: str(j['email']),
    model: str(j['model']),
    pincode: str(j['pincode']),
    city: str(j['city']),
    address: str(j['address']),
    sourceLabel: str(j['source_label']) ?? str(j['source']),
    enquiryAt: date(j['enquiry_at']),
    shopOwnership: str(j['shop_ownership']),
    shopAreaSqft: (j['shop_area_sqft'] as num?)?.toInt(),
    investmentReady: str(j['investment_ready']),
    notes: str(j['notes']),
    lastCall: j['last_call'] is Map<String, dynamic> ? LastCall.fromJson(j['last_call'] as Map<String, dynamic>) : null,
    nextVisitAt: date(j['next_visit_at']),
    nextCallAt: date(j['next_call_at']),
    onboarding: j['onboarding'] is Map<String, dynamic>
        ? OnboardingSummary.fromJson(j['onboarding'] as Map<String, dynamic>)
        : null,
    allowedActions: [for (final a in (j['allowed_actions'] as List? ?? const [])) '$a'],
    state: str(j['state']),
    source: str(j['source']),
    campaign: str(j['campaign']),
    adSet: str(j['ad_set']),
    utmSource: str(_utm(j, 'source')),
    utmMedium: str(_utm(j, 'medium')),
    utmCampaign: str(_utm(j, 'campaign')),
    consent: j['consent'] is bool ? j['consent'] as bool : null,
    timeline: str(j['timeline']),
    nextStatuses: [for (final n in (j['next_statuses'] as List? ?? const [])) '$n'],
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
    assignedTo: j['rcm'] is Map ? str((j['rcm'] as Map)['name']) : null,
    storeLocation: j['store_location'] is Map<String, dynamic>
        ? StoreLocation.fromJson(j['store_location'] as Map<String, dynamic>)
        : null,
    stage: (j['stage'] as num?)?.toInt(),
    statusChangedAt: date(j['status_changed_at']),
    callAttempts: (j['call_attempts'] as num?)?.toInt(),
    maxCallAttempts: (j['max_call_attempts'] as num?)?.toInt(),
    territory: j['territory'] is Map ? str((j['territory'] as Map)['name']) : null,
    closeReason: str(j['close_reason']),
    sources: [
      for (final s in (j['sources'] as List? ?? const []))
        if (s is Map<String, dynamic>) LeadSource.fromJson(s),
    ],
    lastVisit: j['last_visit'] is Map<String, dynamic>
        ? LastVisit.fromJson(j['last_visit'] as Map<String, dynamic>)
        : null,
    isNew: j['is_new'] == true,
    progress: (j['progress'] as num?)?.toInt(),
    lastUpdateBy: j['last_update'] is Map && (j['last_update'] as Map)['by'] is Map
        ? str(((j['last_update'] as Map)['by'] as Map)['name'])
        : null,
    lastUpdateAt: j['last_update'] is Map ? date((j['last_update'] as Map)['at']) : null,
  );
}

/// One enquiry that reached the lead (a known mobile adds a source instead of a new lead).
class LeadSource {
  const LeadSource({required this.label, this.campaign, this.at});

  final String label;
  final String? campaign;
  final DateTime? at;

  factory LeadSource.fromJson(Map<String, dynamic> j) => LeadSource(
    label: str(j['source_label']) ?? str(j['source']) ?? 'Unknown',
    campaign: str(j['campaign']),
    at: date(j['captured_at']),
  );
}

class LastVisit {
  const LastVisit({required this.status, this.geoVerified = false, this.distanceM, this.outcome, this.at});

  final String status;
  final bool geoVerified;
  final int? distanceM;
  final String? outcome;
  final DateTime? at;

  factory LastVisit.fromJson(Map<String, dynamic> j) => LastVisit(
    status: '${j['status'] ?? ''}',
    geoVerified: j['geo_verified'] == true,
    distanceM: (j['distance_m'] as num?)?.toInt(),
    outcome: str(j['outcome']),
    at: date(j['scheduled_at']) ?? date(j['created_at']),
  );
}

class StoreLocation {
  const StoreLocation({this.address, this.landmark, this.pincode, this.latitude, this.longitude});

  final String? address;
  final String? landmark;
  final String? pincode;
  final double? latitude;
  final double? longitude;

  /// "Shop 4, Hiran Magri · near City Hospital · 313002"
  String get summary => [address, if (landmark != null) 'near $landmark', pincode].whereType<String>().join(' · ');

  factory StoreLocation.fromJson(Map<String, dynamic> j) => StoreLocation(
    address: str(j['address']),
    landmark: str(j['landmark']),
    pincode: str(j['pincode']),
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
  );
}

/// UTM values come either nested (`utm.source`) or flat (`utm_source`).
Object? _utm(Map<String, dynamic> j, String key) => (j['utm'] is Map ? (j['utm'] as Map)[key] : null) ?? j['utm_$key'];

/// Values of `allowed_actions` on a lead.
abstract final class LeadAction {
  static const scheduleVisit = 'schedule_visit';
  static const checkin = 'checkin';
  static const checkout = 'checkout';
  static const addNote = 'add_note';
  static const changeStatus = 'change_status';
  static const reassign = 'reassign';
  static const openOnboarding = 'open_onboarding';
}

class LastCall {
  const LastCall({this.summary, this.disposition, this.at});

  final String? summary;
  final String? disposition;
  final DateTime? at;

  factory LastCall.fromJson(Map<String, dynamic> j) =>
      LastCall(summary: str(j['summary']), disposition: str(j['disposition']), at: date(j['created_at']));
}

class OnboardingSummary {
  const OnboardingSummary({
    required this.id,
    this.number,
    this.status,
    this.statusLabel,
    this.waitingFor,
    this.progress,
  });

  final int id;
  final String? number;
  final String? status;
  final String? statusLabel;
  final String? waitingFor;
  final int? progress;

  factory OnboardingSummary.fromJson(Map<String, dynamic> j) => OnboardingSummary(
    id: (j['id'] as num).toInt(),
    number: str(j['onboarding_no']),
    status: str(j['status']),
    statusLabel: str(j['status_label']),
    waitingFor: str(j['waiting_for']),
    progress: (j['progress'] as num?)?.toInt(),
  );
}

/// One entry of a lead's timeline, from `/leads/{id}/activities`.
class Activity {
  const Activity({required this.id, required this.type, required this.title, this.notes, this.by, this.at});

  final int id;
  final String type;
  final String title;
  final String? notes;
  final String? by;
  final DateTime? at;

  factory Activity.fromJson(Map<String, dynamic> j) => Activity(
    id: (j['id'] as num).toInt(),
    type: '${j['type'] ?? ''}',
    title: '${j['title'] ?? ''}',
    notes: str(j['notes']),
    by: j['user'] is Map ? str((j['user'] as Map)['name']) : null,
    at: date(j['created_at']),
  );
}

String? str(Object? v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

DateTime? date(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// The filter sheet: enquiry dates and one status.
class LeadRefine {
  const LeadRefine({this.from, this.to, this.status});

  final DateTime? from;
  final DateTime? to;
  final String? status;

  bool get isEmpty => from == null && to == null && status == null;

  Map<String, String> get query => {
    if (from != null) 'from': apiDate(from!),
    if (to != null) 'to': apiDate(to!),
    'status': ?status,
  };
}

class LeadRefineNotifier extends Notifier<LeadRefine> {
  @override
  LeadRefine build() => const LeadRefine();

  void set(LeadRefine refine) => state = refine;
}

final leadRefineProvider = NotifierProvider<LeadRefineNotifier, LeadRefine>(LeadRefineNotifier.new);

/// The two tabs of the Leads screen. Opportunities are qualified leads, on their way through onboarding.
enum LeadTab {
  leads('lead', 'Leads'),
  opportunities('opportunity', 'Opportunities');

  const LeadTab(this.query, this.label);

  final String query;
  final String label;
}

class LeadTabNotifier extends Notifier<LeadTab> {
  @override
  LeadTab build() => LeadTab.leads;

  void set(LeadTab tab) => state = tab;
}

final leadTabProvider = NotifierProvider<LeadTabNotifier, LeadTab>(LeadTabNotifier.new);

/// Quick filters on the Leads tab.
enum LeadFilter {
  all('All', {}),
  todayCalls("Today's calls", {'queue': 'today_calls'}),
  fresh('New', {'queue': 'new'}),
  archived('Archived', {'queue': 'closed'});

  const LeadFilter(this.label, this.query);

  final String label;
  final Map<String, String> query;
}

class LeadFilterNotifier extends Notifier<LeadFilter> {
  @override
  LeadFilter build() => LeadFilter.all;

  void set(LeadFilter filter) => state = filter;
}

final leadFilterProvider = NotifierProvider<LeadFilterNotifier, LeadFilter>(LeadFilterNotifier.new);

class LeadSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String text) => state = text.trim();
}

final leadSearchProvider = NotifierProvider<LeadSearchNotifier, String>(LeadSearchNotifier.new);

/// A server queue the Leads list is showing instead of a status filter,
/// opened from a Home "Needs attention" row.
typedef LeadQueue = ({String queue, String label});

class LeadQueueNotifier extends Notifier<LeadQueue?> {
  @override
  LeadQueue? build() => null;

  void set(LeadQueue? queue) => state = queue;
}

final leadQueueProvider = NotifierProvider<LeadQueueNotifier, LeadQueue?>(LeadQueueNotifier.new);

/// What the Leads screen shows: the rows loaded so far, and how many leads and opportunities match the search and dates.
class LeadPage {
  const LeadPage(this.items, {this.counts = const {}, this.list = 'leads', this.total});

  final List<Lead> items;

  /// The name its pages go by, for `showMore`.
  final String list;

  /// How many match in all; null when the CRM didn't say.
  final int? total;
  final Map<LeadTab, int> counts;
}

/// The user's leads for the current tab, filters and search. The server only
/// returns leads in the user's scope.
final leadsProvider = FutureProvider.autoDispose<LeadPage>((ref) {
  ref.watch(liveSignalProvider(LiveTopic.leads));
  final tab = ref.watch(leadTabProvider);
  final filter = ref.watch(leadFilterProvider);
  final queue = ref.watch(leadQueueProvider);
  final refine = ref.watch(leadRefineProvider);
  final search = ref.watch(leadSearchProvider);
  final api = ref.watch(apiClientProvider);
  final query = {
    'tab': tab.query,
    if (queue != null) 'queue': queue.queue else if (tab == LeadTab.leads) ...filter.query,
    ...refine.query,
  };
  final list = 'leads/${Uri(queryParameters: query).query}';
  final name = search.isEmpty ? list : '$list&q=$search';
  final pages = pagesOf(ref, name);
  return loadOrSaved(
    ref,
    name: 'leads',
    key: name,
    keep: search.isEmpty,
    load: () => api.getPages('/leads', query: {...query, if (search.isNotEmpty) 'q': search}, pages: pages),
    parse: (data, meta) {
      pagesLoaded(ref, name, meta);
      return _page(data, meta, name);
    },
    // Searching without a network looks through the saved copy of the list on screen.
    orElse: (store, account) async {
      final all = search.isEmpty ? null : await savedList(store, account, list);
      if (all == null) return null;
      final q = search.toLowerCase();
      return (
        value: _page(
          [
            for (final r in all.rows)
              if ([r['name'], r['mobile'], r['lead_no']].any((v) => '${v ?? ''}'.toLowerCase().contains(q))) r,
          ],
          null,
          name,
        ),
        at: all.at,
      );
    },
  );
});

LeadPage _page(Object? data, Map<String, dynamic>? meta, String list) {
  final counts = meta?['tab_counts'];
  return LeadPage(
    [for (final l in data as List) Lead.fromJson(l as Map<String, dynamic>)],
    list: list,
    total: (meta?['total'] as num?)?.toInt(),
    counts: {
      if (counts is Map)
        for (final t in LeadTab.values)
          if (counts[t.query] is num) t: (counts[t.query] as num).toInt(),
    },
  );
}

final leadProvider = FutureProvider.autoDispose.family<Lead, int>((ref, id) {
  cacheFor(ref, const Duration(minutes: 1));
  ref.watch(liveSignalProvider(LiveTopic.leads));
  final api = ref.watch(apiClientProvider);
  return loadOrSaved(
    ref,
    name: 'lead/$id',
    load: () => api.get('/leads/$id'),
    parse: (data, _) => Lead.fromJson(data as Map<String, dynamic>),
    // Never opened with a network: its row in a saved list says most of it.
    orElse: (store, account) async {
      final found = await savedRow(store, account, (r) => r['id'] == id && r['lead_no'] != null && r['status'] != null);
      return found == null ? null : (value: Lead.fromJson(found.row), at: found.at);
    },
  );
});

/// After a change to a lead or its visits: reload the lead, its timeline,
/// visits and every list that shows them.
void leadChanged(WidgetRef ref) => refreshTopics(ref, const [LiveTopic.leads, LiveTopic.visits, LiveTopic.dashboard]);

final leadActivitiesProvider = FutureProvider.autoDispose.family<List<Activity>, int>((ref, id) {
  ref.watch(liveSignalProvider(LiveTopic.leads));
  final api = ref.watch(apiClientProvider);
  return loadOrSaved(
    ref,
    name: 'lead/$id/activities',
    load: () => api.get('/leads/$id/activities'),
    parse: (data, _) => [for (final a in data as List) Activity.fromJson(a as Map<String, dynamic>)],
  );
});
