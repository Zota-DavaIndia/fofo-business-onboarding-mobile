import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_client.dart';
import '../../core/auth/permissions.dart';
import '../../core/auth/session.dart';
import '../../core/format.dart';
import '../../core/icons/app_icon.dart';
import '../../core/storage/saved_data.dart';
import '../../core/sync/checkin_queue.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/map_view.dart';
import '../../core/widgets/page.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/widgets.dart';
import '../visits/visit.dart';
import '../visits/visit_forms.dart';
import '../visits/waiting_checkins.dart';
import 'lead.dart';
import 'lead_actions.dart';
import 'lead_status.dart';
import '../onboarding/onboarding_detail_screen.dart';
import '../../core/widgets/toast.dart';

class LeadDetailScreen extends ConsumerWidget {
  const LeadDetailScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lead = ref.watch(leadProvider(id));
    final back = PageHeader('Lead', onBack: () => context.canPop() ? context.pop() : context.go('/leads'));
    return lead.when(
      skipLoadingOnReload: true,
      loading: () => PageBody(children: [back, const _LeadSkeleton()]),
      error: (e, _) => PageBody(
        children: [
          back,
          const SizedBox(height: Space.xl),
          // Moved to someone else (or gone): say so, with nothing to retry.
          if (e is ApiException && e.isNoAccess)
            MessageBlock(icon: AppIcons.alert, title: "This lead isn't yours to open", body: e.message)
          else
            MessageBlock(
              icon: AppIcons.alert,
              title: "Couldn't load this lead",
              body: 'Check your connection and try again.',
              action: AppButton(
                label: 'Try again',
                kind: ButtonKind.secondary,
                onPressed: () => ref.invalidate(leadProvider(id)),
              ),
            ),
        ],
      ),
      data: (l) {
        final visits = ref.watch(leadVisitsProvider(id)).value ?? const <Visit>[];
        final open = visits.where((v) => v.isOpen).firstOrNull;
        final next = visits.where((v) => v.isScheduled).firstOrNull;
        return PageBody(
          onRefresh: () async {
            ref.invalidate(leadActivitiesProvider(id));
            ref.invalidate(leadVisitsProvider(id));
            ref.invalidate(leadProvider(id));
            await ref.read(leadProvider(id).future);
          },
          bottom: _LeadActionBar(lead: l, open: open),
          children: [
            back,
            ...savedNote(ref, ['lead/$id', 'lead/$id/visits', 'lead/$id/activities']),
            ...waitingCheckins(ref, place: CheckinPlace.lead, recordId: id),
            ..._content(context, ref, l, open: open, next: next),
          ],
        );
      },
    );
  }

  List<Widget> _content(BuildContext context, WidgetRef ref, Lead l, {Visit? open, Visit? next}) {
    final details = <(String, String)>[
      if (l.sourceLabel != null) ('Source', [l.sourceLabel!, ?l.campaign].join(' · ')),
      if (l.assignedTo != null) ('RCM', [l.assignedTo!, ?l.territory].join(' · ')),
      if (l.callAttempts != null)
        ('Calls', l.maxCallAttempts == null ? '${l.callAttempts}' : '${l.callAttempts} of ${l.maxCallAttempts}'),
      if (l.consent != null) ('Consent', l.consent! ? 'Yes' : 'No'),
      if (l.enquiryAt != null) ('Enquired', formatDate(l.enquiryAt!)),
      if (l.pincode != null || l.city != null || l.state != null)
        ('Location', [l.city, l.state, l.pincode].whereType<String>().where((s) => s.isNotEmpty).join(', ')),
      if (l.address != null) ('Address', l.address!),
      if (l.storeLocation?.summary case final store? when store.isNotEmpty) ('Proposed store', store),
      if (l.shopOwnership != null || l.shopAreaSqft != null)
        (
          'Shop',
          [
            if (l.shopOwnership != null) _cap(l.shopOwnership!),
            if (l.shopAreaSqft != null) '${l.shopAreaSqft} sq ft',
          ].join(' · '),
        ),
      if (l.investmentReady != null) ('Investment ready', _cap(l.investmentReady!)),
      if (l.timeline != null) ('Timeline', _cap(l.timeline!.replaceAll('_', ' '))),
      if (l.closeReason != null) ('Close reason', _cap(l.closeReason!.replaceAll('_', ' '))),
      if (l.nextVisitAt != null) ('Next visit', formatDate(l.nextVisitAt!)),
      if (l.nextCallAt != null) ('Next call', formatDate(l.nextCallAt!)),
    ];
    return [
      Row(
        children: [
          Initials(l.name, size: 52),
          const SizedBox(width: Space.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.name, style: context.text.heading),
                Text(l.subtitle, style: context.text.label),
                if (l.stage != null || l.statusChangedAt != null)
                  Text(
                    [
                      if (l.stage != null) 'Stage ${l.stage.toString().padLeft(2, '0')}',
                      if (l.statusChangedAt != null) 'since ${formatDate(l.statusChangedAt!)}',
                    ].join(' · '),
                    style: context.text.label,
                  ),
              ],
            ),
          ),
          StatusBadge(l.statusLabel, tone: toneForStatus(l.status)),
        ],
      ),
      if (open != null || next != null) ...[
        const SectionLabel('Visit'),
        if (open != null) _OpenVisitCard(visit: open) else _NextVisitCard(lead: l, visit: next!),
      ],
      if (l.mobile != null || l.email != null) ...[
        const SectionLabel('Contact'),
        GroupedList(
          children: [
            if (l.mobile != null) _CopyRow(value: l.mobile!, label: 'Mobile', icon: AppIcons.phone),
            if (l.email != null) _CopyRow(value: l.email!, label: 'Email', icon: AppIcons.chat),
          ],
        ),
      ],
      if (l.lastCall?.summary != null) ...[
        const SectionLabel('From the call centre'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.lastCall!.summary!, style: context.text.body),
              const SizedBox(height: Space.xs),
              Text(
                [
                  if (l.lastCall!.disposition != null) _cap(l.lastCall!.disposition!.replaceAll('_', ' ')),
                  if (l.lastCall!.at != null) formatDate(l.lastCall!.at!),
                ].join(' · '),
                style: context.text.label,
              ),
            ],
          ),
        ),
      ],
      if (details.isNotEmpty) ...[
        const SectionLabel('Details'),
        GroupedList(
          children: [for (final (k, v) in details) _InfoRow(label: k, value: v)],
        ),
      ],
      if (_pins(l) case final pins when pins.isNotEmpty) ...[const SectionLabel('On the map'), MapCard(pins: pins)],
      if (l.notes != null) ...[
        const SectionLabel('Notes'),
        AppCard(child: Text(l.notes!, style: context.text.secondary)),
      ],
      if (l.sources.isNotEmpty) ...[
        SectionLabel(l.sources.length == 1 ? 'Source' : 'Sources (${l.sources.length})'),
        GroupedList(
          children: [
            for (final s in l.sources)
              ListRow(title: s.label, subtitle: [?s.campaign, if (s.at != null) formatDate(s.at!)].join(' · ')),
          ],
        ),
      ],
      if (l.onboarding case final o?) ...[
        SectionLabel(
          'Onboarding',
          action: TextLink(
            label: 'Open',
            onTap: () => pushForm<void>(context, OnboardingDetailScreen(id: o.id)),
          ),
        ),
        GroupedList(
          children: [
            if (o.number != null) _InfoRow(label: 'Number', value: o.number!),
            if (o.status != null) _InfoRow(label: 'Status', value: _cap(o.status!.replaceAll('_', ' ').toLowerCase())),
            if (o.waitingFor != null) _InfoRow(label: 'Waiting for', value: _cap(o.waitingFor!)),
          ],
        ),
      ],
      const SectionLabel('Timeline'),
      _Timeline(id: id),
    ];
  }
}

/// Placeholder in the shape of the lead page.
class _LeadSkeleton extends StatelessWidget {
  const _LeadSkeleton();

  @override
  Widget build(BuildContext context) {
    return SkeletonScope(
      label: 'Loading lead',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Bone.circle(52),
              SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Bone(width: 160, height: 16),
                    SizedBox(height: Space.sm),
                    Bone(width: 120, height: 10),
                  ],
                ),
              ),
              Bone(width: 64, height: 18),
            ],
          ),
          const SizedBox(height: Space.md),
          const SkeletonLabel(width: 56),
          const SkeletonRows(count: 1, lead: BoneLead.tile, badge: false),
          const SizedBox(height: Space.md),
          const SkeletonLabel(width: 120),
          const SkeletonCard(lines: 2),
          const SizedBox(height: Space.md),
          const SkeletonLabel(width: 56),
          const SkeletonRows(count: 4, lead: BoneLead.none, badge: false),
        ],
      ),
    );
  }
}

/// Pushes a form and reloads the lead when it saves.
Future<void> _open(BuildContext context, WidgetRef ref, Widget form) async {
  final saved = await pushForm<bool>(context, form);
  if (saved == true) leadChanged(ref);
}

class _LeadActionBar extends ConsumerWidget {
  const _LeadActionBar({required this.lead, this.open});

  final Lead lead;
  final Visit? open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canVisit = ref.watch(sessionProvider).value?.can(Perm.visitsManage) ?? false;
    // One check-in at a time: the one made without a network goes first.
    final waiting = ref.watch(
      checkinQueueProvider.select((q) => q.any((i) => i.place == CheckinPlace.lead && i.recordId == lead.id)),
    );
    final (String, AppIconData, Widget)? main = switch (open) {
      final v? when canVisit => ('Check out', AppIcons.check, CheckOutScreen(visit: v)),
      _ when waiting => null,
      _ when canVisit && lead.allows(LeadAction.checkin) => ('Check in', AppIcons.locate, CheckInScreen(lead: lead)),
      _ when canVisit && lead.allows(LeadAction.scheduleVisit) => (
        'Schedule visit',
        AppIcons.calendar,
        ScheduleVisitScreen(lead: lead),
      ),
      _ => null,
    };
    return ActionBar(
      children: [
        Row(
          children: [
            if (lead.mobile != null) ...[
              _SquareButton(
                icon: AppIcons.phone,
                label: 'Call ${lead.name}',
                onTap: () => launchUrl(Uri(scheme: 'tel', path: lead.mobile)),
              ),
              const SizedBox(width: Space.sm),
            ],
            _SquareButton(icon: AppIcons.more, label: 'More actions', onTap: () => showLeadActions(context, ref, lead)),
            if (main case (final label, final icon, final form)) ...[
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppButton(label: label, icon: icon, onPressed: () => _open(context, ref, form)),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.icon, required this.label, required this.onTap});

  final AppIconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: Sizes.button,
          height: Sizes.button,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: context.fieldFill, borderRadius: BorderRadius.circular(Radii.control)),
          child: AppIcon(icon, size: Sizes.icon, color: context.colors.textPrimary),
        ),
      ),
    );
  }
}

class _OpenVisitCard extends StatelessWidget {
  const _OpenVisitCard({required this.visit});

  final Visit visit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final at = visit.checkedInAt;
    return AppCard(
      child: Row(
        children: [
          IconTile(AppIcons.locate, color: c.info, background: c.tintOf(c.info)),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(at == null ? 'Checked in' : 'Checked in at ${formatTime(at)}', style: context.text.bodyStrong),
                Text(visit.checkResult, style: context.text.label),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NextVisitCard extends ConsumerWidget {
  const _NextVisitCard({required this.lead, required this.visit});

  final Lead lead;
  final Visit visit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final at = visit.scheduledAt;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        final pick = await showChoiceSheet<String>(
          context,
          title: at == null ? 'Visit' : 'Visit ${formatPicked(at)}',
          options: const [('move', 'Reschedule'), ('cancel', 'Cancel visit')],
        );
        if (!context.mounted || pick == null) return;
        await _open(
          context,
          ref,
          pick == 'move' ? ScheduleVisitScreen(lead: lead, visit: visit) : CancelVisitScreen(visit: visit),
        );
      },
      child: AppCard(
        child: Row(
          children: [
            IconTile(AppIcons.calendar, color: c.accent, background: c.accentTint),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(at == null ? 'Visit scheduled' : 'Visit ${formatPicked(at)}', style: context.text.bodyStrong),
                  Text(visit.notes ?? lead.address ?? 'Tap to reschedule or cancel', style: context.text.label),
                ],
              ),
            ),
            AppIcon(AppIcons.right, size: Sizes.iconSmall, color: c.textTertiary),
          ],
        ),
      ),
    );
  }
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The lead's own pin (from the enquiry or the first check-in) and the proposed store.
List<MapPin> _pins(Lead l) {
  final store = l.storeLocation;
  return [
    if (l.latitude != null && l.longitude != null)
      MapPin(l.latitude!, l.longitude!, label: 'Lead location', note: l.address),
    if (store?.latitude != null && store?.longitude != null)
      MapPin(
        store!.latitude!,
        store.longitude!,
        label: 'Proposed store',
        note: store.summary.isEmpty ? null : store.summary,
        tone: PinTone.info,
      ),
  ];
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: Text(label, style: context.text.secondary),
            ),
          ),
          Expanded(child: Text(value, style: context.text.body)),
        ],
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.value, required this.label, required this.icon});

  final String value;
  final String label;
  final AppIconData icon;

  @override
  Widget build(BuildContext context) {
    return ListRow(
      title: value,
      subtitle: label,
      leading: IconTile(icon, color: context.colors.accent, background: context.colors.accentTint),
      trailing: IconTile(
        AppIcons.copy,
        semanticLabel: 'Copy $label',
        onTap: () {
          Clipboard.setData(ClipboardData(text: value));
          showToast(context, '$label copied', kind: ToastKind.success);
        },
      ),
    );
  }
}

class _Timeline extends ConsumerWidget {
  const _Timeline({required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(leadActivitiesProvider(id));
    return items.when(
      skipLoadingOnReload: true,
      loading: () => const SkeletonScope(
        label: 'Loading timeline',
        child: SkeletonRows(count: 3, lead: BoneLead.none, badge: false),
      ),
      error: (_, _) => AppCard(child: Text("Couldn't load the timeline.", style: context.text.secondary)),
      data: (list) => list.isEmpty
          ? AppCard(child: Text('Nothing has happened on this lead yet.', style: context.text.secondary))
          : GroupedList(
              children: [
                for (final a in list)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.title, style: context.text.body),
                        if (a.notes != null) Text(a.notes!, style: context.text.secondary),
                        Text(
                          [if (a.by != null) a.by!, if (a.at != null) formatDate(a.at!)].join(' · '),
                          style: context.text.label,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
