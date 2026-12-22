import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/format.dart';
import '../../core/icons/app_icon.dart';
import '../../core/masters.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/lists_pending.dart';
import '../../core/widgets/month_grid.dart';
import '../../core/widgets/page.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/submit.dart';
import '../../core/widgets/widgets.dart';
import 'field.dart';

Tone _tone(LeaveStatus s) => switch (s) {
  LeaveStatus.pending => Tone.warning,
  LeaveStatus.approved => Tone.success,
  LeaveStatus.rejected => Tone.danger,
  LeaveStatus.cancelled => Tone.neutral,
};

String _range(Leave l) {
  final same = l.from.year == l.to.year && l.from.month == l.to.month && l.from.day == l.to.day;
  final dates = same ? formatShortDay(l.from) : '${formatShortDay(l.from)} – ${formatShortDay(l.to)}';
  final days = l.halfDay ? 'half day' : '${formatDays(l.days)} ${l.days == 1 ? 'day' : 'days'}';
  return '$dates · $days';
}

/// Leave taken this year, a month calendar with the leave days marked, the requests, and applying.
class LeaveScreen extends ConsumerStatefulWidget {
  const LeaveScreen({super.key});

  @override
  ConsumerState<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends ConsumerState<LeaveScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _day = DateTime.now();

  void _reload() {
    ref.invalidate(leavesProvider);
    ref.invalidate(leavesOfYearProvider);
  }

  Future<void> _apply() async {
    final saved = await pushForm<bool>(context, const ApplyLeaveScreen());
    if (saved == true) _reload();
  }

  AsyncValue<LeaveYear> _year(int year) =>
      ref.watch(year == DateTime.now().year ? leavesProvider : leavesOfYearProvider(year));

  /// The month's leave. Leave over New Year is listed under the year it starts in, so January looks at both.
  List<AsyncValue<LeaveYear>> get _shown => [_year(_month.year), if (_month.month == 1) _year(_month.year - 1)];

  static bool _covers(Leave l, DateTime d) =>
      isoDay(l.from).compareTo(isoDay(d)) <= 0 && isoDay(l.to).compareTo(isoDay(d)) >= 0;

  List<Widget> _calendar() {
    final c = context.colors;
    final shown = _shown;
    final leaves = [
      for (final y in shown)
        for (final l in y.value?.items ?? const <Leave>[])
          if (l.status != LeaveStatus.cancelled) l,
    ];
    final daysIn = DateTime(_month.year, _month.month + 1, 0).day;
    final colors = {LeaveStatus.approved: c.success, LeaveStatus.pending: c.warning, LeaveStatus.rejected: c.danger};
    final marks = <String, List<DayMark>>{};
    for (var n = 1; n <= daysIn; n++) {
      final d = DateTime(_month.year, _month.month, n);
      final on = [
        for (final l in leaves)
          if (_covers(l, d)) (color: colors[l.status]!, label: '${l.typeLabel} leave, ${l.status.label}'),
      ];
      if (on.isNotEmpty) marks[isoDay(d)] = on;
    }
    final day = [
      for (final l in leaves)
        if (_covers(l, _day)) l,
    ];
    return [
      MonthGrid(
        month: _month,
        selected: _day,
        marks: marks,
        onMonth: (m) => setState(() {
          _month = m;
          final now = DateTime.now();
          _day = m.year == now.year && m.month == now.month ? now : m;
        }),
        onDay: (d) => setState(() => _day = d),
      ),
      Wrap(
        spacing: Space.lg,
        runSpacing: Space.xs,
        children: [
          for (final MapEntry(key: status, value: color) in colors.entries)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MarkDot(color, size: 8),
                const SizedBox(width: Space.xs),
                Text(status.label, style: context.text.label),
              ],
            ),
        ],
      ),
      SectionLabel(isoDay(_day) == isoDay(DateTime.now()) ? 'Today' : formatShortDay(_day)),
      if (shown.any((y) => y.hasError && !y.hasValue))
        AppCard(child: Text("Couldn't load this month's leave. Pull down to try again.", style: context.text.secondary))
      else if (shown.any((y) => !y.hasValue))
        const SkeletonScope(
          label: 'Loading leave',
          child: SkeletonRows(count: 1, lead: BoneLead.none),
        )
      else if (day.isEmpty)
        AppCard(child: Text('No leave on this day.', style: context.text.secondary))
      else
        GroupedList(children: [for (final l in day) _row(l)]),
    ];
  }

  Widget _row(Leave l) => ListRow(
    title: _range(l),
    subtitle: [l.typeLabel, l.reason, if (l.reviewNote != null) l.reviewNote!].join(' · '),
    trailing: StatusBadge(l.status.label, tone: _tone(l.status)),
    onTap: l.canCancel ? () => _tap(l) : null,
  );

  Future<void> _tap(Leave l) async {
    if (!l.canCancel) return;
    final pick = await showChoiceSheet<bool>(
      context,
      title: '${l.typeLabel} leave · ${_range(l)}',
      options: const [(true, 'Cancel this leave'), (false, 'Keep it')],
    );
    if (pick != true || !mounted) return;
    try {
      await ref.read(apiClientProvider).post<Object?>('/leaves/${l.id}/cancel');
      if (!mounted) return;
      _reload();
      showSaved(context, 'Leave cancelled');
    } on ApiException catch (e) {
      if (mounted) showSaveError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(leavesProvider);
    return PageBody(
      onRefresh: () {
        _reload();
        return ref.read(leavesProvider.future);
      },
      header: PageHeader(
        'Leave',
        onBack: () => Navigator.of(context).maybePop(),
        trailing: IconTile(
          AppIcons.plus,
          semanticLabel: 'Apply for leave',
          color: context.colors.accent,
          background: context.colors.accentTint,
          alignment: Alignment.centerRight,
          onTap: _apply,
        ),
      ),
      children: data.when(
        skipLoadingOnReload: true,
        loading: () => [
          const SkeletonScope(
            label: 'Loading leave',
            child: Column(
              children: [
                SkeletonChips(widths: [70, 70, 70, 70]),
                SizedBox(height: Space.md),
                SkeletonRows(count: 3, lead: BoneLead.none),
              ],
            ),
          ),
        ],
        error: (_, _) => [
          MessageBlock(
            icon: AppIcons.alert,
            title: "Couldn't load your leave",
            body: 'Check your connection and pull down to try again.',
            action: AppButton(
              label: 'Try again',
              kind: ButtonKind.secondary,
              onPressed: () => ref.invalidate(leavesProvider),
            ),
          ),
        ],
        data: (y) => [
          SectionLabel('Taken in ${DateTime.now().year}'),
          Row(
            children: [
              for (var i = 0; i < y.taken.length; i++) ...[
                if (i > 0) const SizedBox(width: Space.sm),
                Expanded(
                  child: AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(formatDays(y.taken[i].days), style: context.text.bodyStrong),
                        Text(y.taken[i].label, style: context.text.label, maxLines: 1),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SectionLabel('Calendar'),
          ..._calendar(),
          const SectionLabel('Requests'),
          if (y.items.isEmpty)
            MessageBlock(
              icon: AppIcons.leave,
              title: 'No leave this year',
              body: 'Apply here; your manager approves it in the CRM and you get an alert.',
              action: AppButton(label: 'Apply for leave', onPressed: _apply),
            )
          else
            GroupedList(children: [for (final l in y.items) _row(l)]),
        ],
      ),
    );
  }
}

class ApplyLeaveScreen extends ConsumerStatefulWidget {
  const ApplyLeaveScreen({super.key});

  @override
  ConsumerState<ApplyLeaveScreen> createState() => _ApplyLeaveScreenState();
}

class _ApplyLeaveScreenState extends ConsumerState<ApplyLeaveScreen> with FormSubmit {
  /// Null until the user picks: the first of HO's types then.
  String? _type;
  DateTime? _from;
  DateTime? _to;
  bool _half = false;
  final _reason = TextEditingController();
  final _clientId = newClientId();
  final _err = <String, String>{};

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? _e(String k) => _err[k] ?? fieldError(k);

  bool get _oneDay => _from != null && _to != null && isoDay(_from!) == isoDay(_to!);

  double get _days {
    if (_from == null || _to == null) return 0;
    if (_oneDay && _half) return 0.5;
    return (DateTime(
              _to!.year,
              _to!.month,
              _to!.day,
            ).difference(DateTime(_from!.year, _from!.month, _from!.day)).inDays +
            1)
        .toDouble();
  }

  void _save(String? type) {
    setState(() {
      _err.clear();
      if (type == null) _err['type'] = 'Choose the type.';
      if (_from == null) _err['from_date'] = 'Choose the first day.';
      if (_to == null) _err['to_date'] = 'Choose the last day.';
      if (_reason.text.trim().length < 3) _err['reason'] = 'Say why you need leave.';
    });
    if (_err.isNotEmpty) return;
    submit(
      (api) => api.post<Object?>(
        '/leaves',
        body: {
          'client_uuid': _clientId,
          'type': type,
          'from_date': isoDay(_from!),
          'to_date': isoDay(_to!),
          'half_day': _oneDay && _half,
          'reason': _reason.text.trim(),
        },
      ),
      done: 'Leave requested',
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final types = config.value?.field.leaveTypes ?? const [];
    final type = pickedOrFirst(_type, types);
    final now = DateTime.now();
    final first = now.subtract(const Duration(days: 7));
    return FormPage(
      title: 'Apply for leave',
      submitLabel: _days > 0 ? 'Apply · ${formatDays(_days)} ${_days == 1 ? 'day' : 'days'}' : 'Apply',
      submitting: submitting,
      onSubmit: types.isEmpty ? null : () => _save(type),
      children: [
        if (types.isEmpty)
          ListsPending(config, onRetry: () => ref.invalidate(appConfigProvider))
        else
          ChoiceGroup<String>(
            label: 'Type',
            options: types,
            value: type,
            onChanged: (v) => setState(() => _type = v ?? _type),
            errorText: _e('type'),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: PickerField(
                label: 'From',
                value: _from == null ? null : formatShortDay(_from!),
                hint: 'First day',
                icon: AppIcons.calendar,
                errorText: _e('from_date'),
                onTap: () async {
                  final d = await pickDate(
                    context,
                    initial: _from ?? now,
                    first: first,
                    last: now.add(const Duration(days: 365)),
                  );
                  if (d == null) return;
                  setState(() {
                    _from = d;
                    if (_to == null || _to!.isBefore(d)) _to = d;
                  });
                },
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: PickerField(
                label: 'To',
                value: _to == null ? null : formatShortDay(_to!),
                hint: 'Last day',
                icon: AppIcons.calendar,
                errorText: _e('to_date'),
                onTap: () async {
                  final start = _from ?? now;
                  final d = await pickDate(
                    context,
                    initial: _to ?? start,
                    first: start,
                    last: now.add(const Duration(days: 365)),
                  );
                  if (d != null) setState(() => _to = d);
                },
              ),
            ),
          ],
        ),
        if (_oneDay)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _half = !_half),
            child: Row(
              children: [
                Expanded(child: Text('Half day', style: context.text.body)),
                Switch(
                  value: _half,
                  onChanged: (v) => setState(() => _half = v),
                  activeTrackColor: context.colors.accent,
                ),
              ],
            ),
          ),
        AppField(
          controller: _reason,
          label: 'Reason',
          hint: 'Family function, doctor…',
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          errorText: _e('reason'),
        ),
      ],
    );
  }
}
