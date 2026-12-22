import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/format.dart';
import '../../core/icons/app_icon.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/page.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/widgets.dart';
import 'reports.dart';

/// The Reports menu. The sales vs purchase reports join it once the CRM gets the ERP's figures.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final teal = context.stats.tint(StatTone.teal);
    return PageBody(
      header: PageHeader('Reports', onBack: () => Navigator.of(context).maybePop()),
      children: [
        GroupedList(
          children: [
            ListRow(
              title: 'Day plan report',
              subtitle: 'Days, km, stops planned and visited, by person',
              leading: IconTile(AppIcons.route, color: teal.ink, background: teal.top),
              trailing: AppIcon(AppIcons.right, size: Sizes.iconSmall, color: c.textTertiary),
              onTap: () => pushForm<void>(context, const DayPlanReportScreen()),
            ),
          ],
        ),
        Text('Sales vs purchase reports join this list once the ERP link is ready.', style: context.text.label),
      ],
    );
  }
}

/// "1 Nov – 25 Nov 2026"
String _rangeLabel(ReportRange r) => '${formatShortDay(r.from)} – ${formatDay(r.to)}';

/// A chip showing the range; tapping it opens From and To.
class _RangeChip extends ConsumerWidget {
  const _RangeChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(reportRangeProvider);
    return Align(
      alignment: Alignment.centerLeft,
      child: AppChip(
        height: 36,
        label: _rangeLabel(range),
        selected: false,
        onTap: () async {
          final picked = await _pickRange(context, range);
          if (picked != null) ref.read(reportRangeProvider.notifier).set(picked);
        },
      ),
    );
  }
}

Future<ReportRange?> _pickRange(BuildContext context, ReportRange current) {
  return showModalBottomSheet<ReportRange>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: context.colors.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
    builder: (_) => _RangeSheet(current: current),
  );
}

class _RangeSheet extends StatefulWidget {
  const _RangeSheet({required this.current});

  final ReportRange current;

  @override
  State<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<_RangeSheet> {
  late DateTime _from = widget.current.from;
  late DateTime _to = widget.current.to;
  String? _error;

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final d = await pickDate(
      context,
      initial: from ? _from : _to,
      first: from ? DateTime(now.year - 1) : _from,
      last: from ? _to : now,
    );
    if (d != null) setState(() => from ? _from = d : _to = d);
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: 'Dates',
      footer: Padding(
        padding: const EdgeInsets.only(top: Space.md),
        child: AppButton(
          label: 'Show',
          onPressed: () {
            if (_to.difference(_from).inDays > 92) {
              setState(() => _error = 'Pick at most 92 days.');
              return;
            }
            Navigator.of(context).pop(ReportRange(_from, _to));
          },
        ),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.sm, bottom: Space.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: PickerField(
                      label: 'From',
                      value: formatDay(_from),
                      hint: 'From',
                      icon: AppIcons.calendar,
                      onTap: () => _pick(true),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: PickerField(
                      label: 'To',
                      value: formatDay(_to),
                      hint: 'To',
                      icon: AppIcons.calendar,
                      onTap: () => _pick(false),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: Space.xs),
                Text(_error!, style: context.text.label.copyWith(color: context.colors.danger)),
              ],
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                children: [
                  AppChip(
                    label: 'This month',
                    selected: false,
                    onTap: () => Navigator.of(context).pop(ReportRange.thisMonth()),
                  ),
                  AppChip(
                    label: 'Last 7 days',
                    selected: false,
                    onTap: () {
                      final now = DateTime.now();
                      final to = DateTime(now.year, now.month, now.day);
                      Navigator.of(context).pop(ReportRange(to.subtract(const Duration(days: 6)), to));
                    },
                  ),
                  AppChip(
                    label: 'Last month',
                    selected: false,
                    onTap: () {
                      final now = DateTime.now();
                      Navigator.of(context)
                          .pop(ReportRange(DateTime(now.year, now.month - 1), DateTime(now.year, now.month, 0)));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.of});

  final String label;
  final String value;

  /// "/ 70" after the value.
  final String? of;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: context.text.label),
            Text.rich(
              TextSpan(
                text: value,
                style: context.text.title,
                children: [if (of != null) TextSpan(text: ' $of', style: context.text.label)],
              ),
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }
}

String _km(double km) => '${km == km.roundToDouble() ? km.toStringAsFixed(0) : km.toStringAsFixed(1)} km';

/// Days worked, distance and stops for each person: the user first, then their team.
class DayPlanReportScreen extends ConsumerWidget {
  const DayPlanReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(reportRangeProvider);
    final data = ref.watch(dayPlanReportProvider(range));
    final me = ref.watch(sessionProvider).value?.id;
    final c = context.colors;
    return PageBody(
      onRefresh: () => ref.refresh(dayPlanReportProvider(range).future),
      header: PageHeader('Day plan report', onBack: () => Navigator.of(context).maybePop()),
      children: [
        const _RangeChip(),
        ...data.when(
          skipLoadingOnReload: true,
          loading: () => [const SkeletonScope(label: 'Loading the report', child: SkeletonRows(count: 4))],
          error: (_, _) => [
            MessageBlock(
              icon: AppIcons.alert,
              title: "Couldn't load the report",
              body: 'Check your connection and pull down to try again.',
              action: AppButton(
                label: 'Try again',
                kind: ButtonKind.secondary,
                onPressed: () => ref.invalidate(dayPlanReportProvider(range)),
              ),
            ),
          ],
          data: (r) => [
            Row(
              children: [
                _Figure(label: 'Days worked', value: '${r.totals.daysWorked}'),
                const SizedBox(width: Space.sm),
                _Figure(label: 'Distance', value: _km(r.totals.distanceKm)),
                const SizedBox(width: Space.sm),
                _Figure(
                  label: 'Visited',
                  value: '${r.totals.visited}',
                  of: '/ ${r.totals.planned + r.totals.unplanned}',
                ),
              ],
            ),
            if (r.rows.length > 1)
              SectionLabel(
                '${r.rows.length} people',
                action: Text('Planned · unplanned · visited', style: context.text.label),
              ),
            GroupedList(
              children: [
                for (final row in r.rows)
                  ListRow(
                    title: row.person.id == me ? '${row.person.name} · You' : row.person.name,
                    subtitle: [
                      [
                        ?row.person.designation,
                        '${row.daysWorked} ${row.daysWorked == 1 ? 'day' : 'days'}',
                        _km(row.distanceKm),
                      ].join(' · '),
                      '${row.planned} planned · ${row.unplanned} unplanned · ${row.visited} visited',
                    ].join('\n'),
                    trailing: AppIcon(AppIcons.right, size: Sizes.iconSmall, color: c.textTertiary),
                    onTap: () => pushForm<void>(context, PersonDaysScreen(person: row.person)),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// One person's days in the range, newest first: hours, km, who they worked with, and each stop.
class PersonDaysScreen extends ConsumerWidget {
  const PersonDaysScreen({super.key, required this.person});

  final ReportPerson person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(reportRangeProvider);
    final data = ref.watch(personDaysProvider((person.id, range)));
    final c = context.colors;
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return PageBody(
      onRefresh: () => ref.refresh(personDaysProvider((person.id, range)).future),
      header: PageHeader(person.name, onBack: () => Navigator.of(context).maybePop()),
      children: [
        Text([?person.designation, _rangeLabel(range)].join(' · '), style: context.text.label),
        ...data.when(
          skipLoadingOnReload: true,
          loading: () => [const SkeletonScope(label: 'Loading days', child: SkeletonRows(count: 4))],
          error: (_, _) => [
            MessageBlock(icon: AppIcons.alert, title: "Couldn't load these days", body: 'Pull down to try again.'),
          ],
          data: (days) => days.isEmpty
              ? [
                  MessageBlock(
                    icon: AppIcons.route,
                    title: 'Nothing in these days',
                    body: 'No working day, plan or visit between these dates.',
                  ),
                ]
              : [
                  for (final d in days) ...[
                    SectionLabel(
                      '${weekdays[d.date.weekday - 1]}, ${formatShortDay(d.date)}',
                      action: Text(
                        [
                          if (d.startedAt != null)
                            '${formatTime(d.startedAt!)} – ${d.endedAt == null ? 'working' : formatTime(d.endedAt!)}',
                          if (d.distanceKm != null) _km(d.distanceKm!),
                          if (d.startedAt == null) 'Day not started',
                        ].join(' · '),
                        style: context.text.label,
                      ),
                    ),
                    if (d.workingWith.isNotEmpty) Text('With ${joinNames(d.workingWith)}', style: context.text.label),
                    if (d.stops.isEmpty)
                      AppCard(child: Text('No stops planned.', style: context.text.secondary))
                    else
                      GroupedList(
                        children: [
                          for (final s in d.stops)
                            ListRow(
                              title: s.name,
                              subtitle: [
                                ?s.code,
                                if (!s.isStore) 'lead',
                                if (s.checkedInAt != null)
                                  '${formatTime(s.checkedInAt!)}${s.checkedOutAt == null ? '' : ' – ${formatTime(s.checkedOutAt!)}'}',
                                if (s.geoVerified == true) 'at the store',
                                if (!s.planned) 'Not planned',
                              ].join(' · '),
                              leading: IconTile(
                                s.isStore ? AppIcons.store : AppIcons.user,
                                size: 36,
                                iconSize: 18,
                                color: s.isStore ? c.info : c.accent,
                                background: c.tintOf(s.isStore ? c.info : c.accent),
                              ),
                              trailing: switch (s.status) {
                                'done' => StatusBadge(s.isStore ? 'Done' : 'Visited', tone: Tone.success),
                                'checked_in' => const StatusBadge('Checked in', tone: Tone.info),
                                _ => const StatusBadge('Not visited', tone: Tone.neutral),
                              },
                            ),
                        ],
                      ),
                  ],
                ],
        ),
      ],
    );
  }
}
