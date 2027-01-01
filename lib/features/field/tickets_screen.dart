import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/icons/app_icon.dart';
import '../../core/storage/list_pages.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/page.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/widgets.dart';
import 'plan.dart';

Tone ticketTone(String status) => switch (status) {
  'open' => Tone.warning,
  'in_progress' => Tone.info,
  'resolved' => Tone.success,
  _ => Tone.neutral,
};

/// Tickets raised for the user's stores (and, for managers, by their team): open or resolved, with filters for
/// the days raised, who raised them and the store.
class TicketsScreen extends ConsumerStatefulWidget {
  const TicketsScreen({super.key});

  @override
  ConsumerState<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends ConsumerState<TicketsScreen> {
  TicketQuery _q = const TicketQuery();

  Future<void> _filter(TicketPage? page) async {
    final picked = await showModalBottomSheet<TicketQuery>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.colors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet))),
      builder: (_) =>
          _TicketFilterSheet(current: _q, people: page?.people ?? const [], stores: page?.stores ?? const []),
    );
    if (picked != null) setState(() => _q = picked);
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(ticketPageProvider(_q));
    final c = context.colors;
    final summary = [
      ?_q.userName,
      ?_q.storeName,
      if (_q.from != null || _q.to != null)
        [
          if (_q.from != null) formatShortDay(_q.from!) else '…',
          if (_q.to != null) formatShortDay(_q.to!) else 'today',
        ].join(' – '),
    ].join(' · ');
    return PageBody(
      onRefresh: () => ref.refresh(ticketPageProvider(_q).future),
      header: PageHeader('Tickets', onBack: () => Navigator.of(context).maybePop()),
      children: [
        Row(
          children: [
            AppChip(label: 'Open', selected: _q.open, onTap: () => setState(() => _q = _q.withOpen(true))),
            const SizedBox(width: Space.xs),
            AppChip(label: 'Resolved', selected: !_q.open, onTap: () => setState(() => _q = _q.withOpen(false))),
            const Spacer(),
            Stack(
              clipBehavior: Clip.none,
              children: [
                IconTile(
                  AppIcons.filter,
                  semanticLabel: _q.filtered ? 'Filter tickets, filters on' : 'Filter tickets',
                  onTap: () => _filter(data.value),
                ),
                if (_q.filtered)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ],
        ),
        if (summary.isNotEmpty) Text(summary, style: context.text.label),
        ...data.when(
          skipLoadingOnReload: true,
          loading: () => [const SkeletonScope(label: 'Loading tickets', child: SkeletonRows(count: 4))],
          error: (_, _) => [
            MessageBlock(
              icon: AppIcons.alert,
              title: "Couldn't load tickets",
              body: 'Check your connection and pull down to try again.',
            ),
          ],
          data: (page) => page.items.isEmpty
              ? [
                  MessageBlock(
                    icon: AppIcons.alert,
                    title: _q.filtered ? 'No tickets match' : (_q.open ? 'No open tickets' : 'Nothing resolved yet'),
                    body: _q.filtered ? 'Try other days, or clear the filters.' : 'Raise a ticket from a store when it has a problem with products, billing, dispatch or accounts.',
                  ),
                ]
              : [
                  GroupedList(
                    children: [
                      for (final t in page.items)
                        ListRow(
                          title: t.subject,
                          subtitle: [
                            [t.number, ?t.storeName, t.categoryLabel, ?t.subTopic].join(' · '),
                            // managers see their team's tickets too, so say who raised each one
                            [
                              if (page.people.length > 1) ?t.raisedBy,
                              if (t.createdAt != null) formatShortDay(t.createdAt!),
                            ].join(' · '),
                          ].where((l) => l.isNotEmpty).join('\n'),
                          trailing: StatusBadge(
                            t.high && t.isOpen ? 'Urgent' : t.statusLabel,
                            tone: t.high && t.isOpen ? Tone.danger : ticketTone(t.status),
                          ),
                          onTap: () async {
                            await pushForm<void>(context, TicketScreen(id: t.id));
                            ref.invalidate(ticketPageProvider);
                            ref.invalidate(ticketsProvider);
                          },
                        ),
                    ],
                  ),
                  ...showMore(ref, _q.list),
                ],
        ),
      ],
    );
  }
}

/// "Filter tickets": the days raised, who raised them (when there's more than one person) and the store.
class _TicketFilterSheet extends StatefulWidget {
  const _TicketFilterSheet({required this.current, required this.people, required this.stores});

  final TicketQuery current;
  final List<(int, String)> people;
  final List<(int, String)> stores;

  @override
  State<_TicketFilterSheet> createState() => _TicketFilterSheetState();
}

class _TicketFilterSheetState extends State<_TicketFilterSheet> {
  late DateTime? _from = widget.current.from;
  late DateTime? _to = widget.current.to;
  late (int, String)? _person = widget.current.userId == null
      ? null
      : (widget.current.userId!, widget.current.userName ?? '');
  late (int, String)? _store = widget.current.partnerId == null
      ? null
      : (widget.current.partnerId!, widget.current.storeName ?? '');

  Future<void> _pickDay(bool from) async {
    final now = DateTime.now();
    final d = await pickDate(
      context,
      initial: (from ? _from : _to) ?? now,
      first: from ? null : _from,
      last: from ? (_to ?? now) : now,
    );
    if (d != null) setState(() => from ? _from = d : _to = d);
  }

  Future<void> _pickFrom(
    String title,
    List<(int, String)> options,
    (int, String)? current,
    String any,
    void Function((int, String)?) set,
  ) async {
    final id = await showChoiceSheet<int>(
      context,
      title: title,
      options: [(0, any), for (final o in options) (o.$1, o.$2)],
      selected: current?.$1 ?? 0,
    );
    if (id != null) setState(() => set(id == 0 ? null : options.firstWhere((o) => o.$1 == id)));
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: 'Filter tickets',
      footer: Padding(
        padding: const EdgeInsets.only(top: Space.md),
        child: Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Clear',
                kind: ButtonKind.secondary,
                onPressed: () => Navigator.of(context).pop(TicketQuery(open: widget.current.open)),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              flex: 2,
              child: AppButton(
                label: 'Apply',
                onPressed: () => Navigator.of(context).pop(
                  TicketQuery(
                    open: widget.current.open,
                    from: _from,
                    to: _to,
                    userId: _person?.$1,
                    userName: _person?.$2,
                    partnerId: _store?.$1,
                    storeName: _store?.$2,
                  ),
                ),
              ),
            ),
          ],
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
                      value: _from == null ? null : formatDay(_from!),
                      hint: 'Any day',
                      icon: AppIcons.calendar,
                      onTap: () => _pickDay(true),
                      onClear: () => setState(() => _from = null),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: PickerField(
                      label: 'To',
                      value: _to == null ? null : formatDay(_to!),
                      hint: 'Today',
                      icon: AppIcons.calendar,
                      onTap: () => _pickDay(false),
                      onClear: () => setState(() => _to = null),
                    ),
                  ),
                ],
              ),
              if (widget.people.length > 1) ...[
                const SizedBox(height: Space.md),
                PickerField(
                  label: 'Raised by',
                  value: _person?.$2,
                  hint: 'Anyone',
                  onTap: () => _pickFrom('Raised by', widget.people, _person, 'Anyone', (v) => _person = v),
                  onClear: () => setState(() => _person = null),
                ),
              ],
              if (widget.stores.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                PickerField(
                  label: 'Store',
                  value: _store?.$2,
                  hint: 'Any store',
                  onTap: () => _pickFrom('Store', widget.stores, _store, 'Any store', (v) => _store = v),
                  onClear: () => setState(() => _store = null),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class TicketScreen extends ConsumerWidget {
  const TicketScreen({super.key, required this.id});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(ticketProvider(id));
    return PageBody(
      onRefresh: () => ref.refresh(ticketProvider(id).future),
      header: PageHeader('Ticket', onBack: () => Navigator.of(context).maybePop()),
      children: t.when(
        skipLoadingOnReload: true,
        loading: () => [const SkeletonScope(child: SkeletonCard(lines: 4))],
        error: (_, _) => [
          MessageBlock(icon: AppIcons.alert, title: "Couldn't load this ticket", body: 'Pull down to try again.'),
        ],
        data: (t) => [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.subject, style: context.text.heading),
                    Text(
                      [t.number, t.categoryLabel, ?t.subTopic, if (t.high) 'Urgent'].join(' · '),
                      style: context.text.label,
                    ),
                  ],
                ),
              ),
              StatusBadge(t.statusLabel, tone: ticketTone(t.status)),
            ],
          ),
          GroupedList(
            children: [
              if (t.storeName != null) ListRow(title: t.storeName!, subtitle: 'Store'),
              if (t.raisedBy != null)
                ListRow(
                  title: t.raisedBy!,
                  subtitle: t.createdAt == null ? 'Raised by' : 'Raised ${formatDate(t.createdAt!)}',
                ),
            ],
          ),
          if (t.description != null) AppCard(child: Text(t.description!, style: context.text.body)),
          if (t.photoUrl != null)
            AppButton(
              label: 'View photo',
              icon: AppIcons.eye,
              kind: ButtonKind.secondary,
              onPressed: () => launchUrl(Uri.parse(t.photoUrl!), mode: LaunchMode.externalApplication),
            ),
          if (t.updates.isNotEmpty) ...[
            const SectionLabel('Updates'),
            GroupedList(
              children: [
                for (final u in t.updates)
                  ListRow(
                    title: [?u.statusLabel, ?u.note].join(' · '),
                    subtitle: [?u.by, if (u.at != null) formatDate(u.at!)].join(' · '),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
