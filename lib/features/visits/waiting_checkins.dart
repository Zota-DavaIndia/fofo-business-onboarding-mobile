import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/checkin_queue.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/toast.dart';
import '../../core/widgets/widgets.dart';
import '../field/store_screen.dart';
import '../leads/lead_detail_screen.dart';
import '../update/update_screen.dart';

/// Shown after a check-in made without a network.
const checkinKeptMessage = "Saved on this phone. It will be sent when you're back online.";

/// Shown when the CRM takes no check-ins from this version of the app.
const updateToSendMessage = 'Your check-in is on this phone. Update the app to send it.';

/// Why a check-out can't be kept for later: the CRM needs the visit it closes, and decides what comes next.
const checkoutNeedsNetwork = "Check-out needs the network. What you wrote is kept; try again when you're back online.";

/// Sends the check-ins that wait and says how it went. On its own ([byHand] false) it stays quiet when there
/// is still no network.
Future<void> sendWaitingCheckins(BuildContext context, WidgetRef ref, {bool byHand = false}) async {
  final queue = ref.read(checkinQueueProvider.notifier);
  if (queue.sending) return;
  final before = {
    for (final i in await queue.ready)
      if (i.waiting) i.id: i,
  };
  if (before.isEmpty || !context.mounted) return;
  final told = ref.read(updateToSendProvider);
  await queue.send();
  final after = await queue.ready;
  if (!context.mounted) return;
  // On its own it says so once, not every time it tries.
  final outdated = ref.read(updateToSendProvider) && (byHand || !told);
  _tell(context, before, after, byHand: byHand, outdated: outdated);
}

void _tell(
  BuildContext context,
  Map<String, WaitingCheckin> before,
  List<WaitingCheckin> after, {
  required bool byHand,
  required bool outdated,
}) {
  final left = {for (final i in after) i.id: i};
  final refused = [for (final id in before.keys) ?left[id]].where((i) => !i.waiting).toList();
  final sent = [
    for (final i in before.values)
      if (!left.containsKey(i.id)) i,
  ];
  if (refused.isNotEmpty) {
    final i = refused.first;
    showToast(context, "Your check-in at ${i.name} wasn't accepted. ${i.refusal}", kind: ToastKind.error);
  } else if (sent.isNotEmpty) {
    showSaved(context, sent.length == 1 ? 'Check-in at ${sent.first.name} sent' : '${sent.length} check-ins sent');
  } else if (outdated) {
    showToast(context, updateToSendMessage, kind: ToastKind.error);
  } else if (byHand) {
    showToast(context, "Couldn't send it yet. It will be sent when you're back online.");
  }
}

/// The check-ins still on this phone, or only those of one lead or store.
List<Widget> waitingCheckins(WidgetRef ref, {CheckinPlace? place, int? recordId}) => [
  for (final i in ref.watch(checkinQueueProvider))
    if (recordId == null || (i.place == place && i.recordId == recordId))
      _WaitingCard(key: ValueKey(i.id), item: i, canOpen: recordId == null),
];

class _WaitingCard extends ConsumerStatefulWidget {
  const _WaitingCard({super.key, required this.item, required this.canOpen});

  final WaitingCheckin item;

  /// Off on the lead's or store's own screen.
  final bool canOpen;

  @override
  ConsumerState<_WaitingCard> createState() => _WaitingCardState();
}

class _WaitingCardState extends ConsumerState<_WaitingCard> {
  bool _busy = false;

  Future<void> _send() async {
    setState(() => _busy = true);
    final item = widget.item;
    if (item.waiting) {
      await sendWaitingCheckins(context, ref, byHand: true);
    } else {
      final queue = ref.read(checkinQueueProvider.notifier);
      await queue.retry(item.id);
      final after = await queue.ready;
      if (mounted) {
        _tell(context, {item.id: item}, after, byHand: true, outdated: ref.read(updateToSendProvider));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _discard() async {
    final queue = ref.read(checkinQueueProvider.notifier);
    final ok = await showChoiceSheet<bool>(
      context,
      title: 'Delete this check-in? The CRM will never get it.',
      options: const [(true, 'Delete it'), (false, 'Keep it')],
    );
    if (ok == true) await queue.discard(widget.item.id);
  }

  void _open() {
    final i = widget.item;
    pushForm<void>(context, switch (i.place) {
      CheckinPlace.lead => LeadDetailScreen(id: i.recordId),
      CheckinPlace.store => StoreScreen(id: i.recordId),
    });
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.item;
    final outdated = i.waiting && ref.watch(updateToSendProvider);
    final when = 'Checked in ${formatWhen(i.capturedAt.toLocal())}.';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(i.name, style: context.text.bodyStrong)),
              const SizedBox(width: Space.sm),
              i.waiting
                  ? const StatusBadge('Waiting to send', tone: Tone.warning)
                  : const StatusBadge('Not accepted', tone: Tone.danger),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            outdated
                ? '$when $updateToSendMessage'
                : i.waiting
                ? "$when It's on this phone and will be sent when you're back online. You can check out after that."
                : '$when ${i.refusal}',
            style: context.text.label,
          ),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.xl,
            runSpacing: Space.xs,
            children: [
              TextLink(
                label: _busy ? 'Sending…' : (i.waiting ? 'Send now' : 'Try again'),
                onTap: _busy ? () {} : _send,
              ),
              if (outdated)
                TextLink(label: 'Update the app', onTap: () => pushForm<void>(context, const UpdateScreen())),
              if (widget.canOpen) TextLink(label: 'Open', onTap: _open),
              if (!_busy) TextLink(label: 'Delete', onTap: _discard),
            ],
          ),
        ],
      ),
    );
  }
}
