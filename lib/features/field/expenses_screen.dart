import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/session.dart';
import '../../core/format.dart';
import '../../core/icons/app_icon.dart';
import '../../core/masters.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/file_pick.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/form_draft.dart';
import '../../core/widgets/lists_pending.dart';
import '../../core/widgets/page.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/submit.dart';
import '../../core/widgets/widgets.dart';
import 'field.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

Tone _tone(ExpenseStatus s) => switch (s) {
  ExpenseStatus.draft => Tone.neutral,
  ExpenseStatus.submitted => Tone.info,
  ExpenseStatus.approved => Tone.success,
  ExpenseStatus.rejected => Tone.danger,
};

void _changed(WidgetRef ref) {
  ref.invalidate(expensesProvider);
}

/// The month's claims with totals; drafts can be edited, deleted and submitted.
class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  bool _submitting = false;

  Future<void> _submitDrafts(List<Expense> drafts) async {
    final total = drafts.fold<double>(0, (s, e) => s + e.amount);
    final ok = await showChoiceSheet<bool>(
      context,
      title: 'Submit ${drafts.length} ${drafts.length == 1 ? 'claim' : 'claims'} for ${formatRupees(total)}?',
      options: const [(true, 'Submit for approval'), (false, 'Not yet')],
    );
    if (ok != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(apiClientProvider)
          .post<Object?>(
            '/expenses/submit',
            body: {
              'ids': [for (final e in drafts) e.id],
            },
          );
      _changed(ref);
      if (mounted) showSaved(context, 'Sent for approval');
    } on ApiException catch (e) {
      if (mounted) showSaveError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(expenseMonthProvider);
    final now = DateTime.now();
    final isThisMonth = month.year == now.year && month.month == now.month;
    final data = ref.watch(expensesProvider(monthKey(month)));
    final drafts = data.value?.items.where((e) => e.canEdit).toList() ?? const <Expense>[];
    return PageBody(
      onRefresh: () => ref.refresh(expensesProvider(monthKey(month)).future),
      header: PageHeader(
        'Expenses',
        onBack: () => Navigator.of(context).maybePop(),
        trailing: IconTile(
          AppIcons.plus,
          semanticLabel: 'Add an expense',
          color: context.colors.accent,
          background: context.colors.accentTint,
          alignment: Alignment.centerRight,
          onTap: () async {
            final saved = await pushForm<bool>(context, const ExpenseFormScreen());
            if (saved == true) _changed(ref);
          },
        ),
      ),
      bottom: drafts.isEmpty
          ? null
          : ActionBar(
              children: [
                AppButton(
                  label:
                      'Submit ${drafts.length} ${drafts.length == 1 ? 'claim' : 'claims'} · '
                      '${formatRupees(drafts.fold<double>(0, (s, e) => s + e.amount))}',
                  loading: _submitting,
                  onPressed: _submitting ? null : () => _submitDrafts(drafts),
                ),
              ],
            ),
      children: [
        Row(
          children: [
            IconTile(
              AppIcons.left,
              semanticLabel: 'Previous month',
              onTap: () => ref.read(expenseMonthProvider.notifier).shift(-1),
            ),
            Expanded(
              child: Text(
                '${_monthNames[month.month - 1]} ${month.year}',
                textAlign: TextAlign.center,
                style: context.text.bodyStrong,
              ),
            ),
            IconTile(
              AppIcons.right,
              semanticLabel: 'Next month',
              color: isThisMonth ? context.colors.textTertiary : null,
              onTap: isThisMonth ? null : () => ref.read(expenseMonthProvider.notifier).shift(1),
            ),
          ],
        ),
        ...data.when(
          skipLoadingOnReload: true,
          loading: () => [
            const SkeletonScope(
              label: 'Loading expenses',
              child: Column(
                children: [
                  SkeletonChips(widths: [100, 100, 100]),
                  SizedBox(height: Space.md),
                  SkeletonRows(count: 4),
                ],
              ),
            ),
          ],
          error: (_, _) => [
            MessageBlock(
              icon: AppIcons.alert,
              title: "Couldn't load expenses",
              body: 'Check your connection and pull down to try again.',
              action: AppButton(
                label: 'Try again',
                kind: ButtonKind.secondary,
                onPressed: () => ref.invalidate(expensesProvider),
              ),
            ),
          ],
          data: (m) => [
            Row(
              children: [
                _Total(label: 'To submit', value: m.totals[ExpenseStatus.draft] ?? 0),
                const SizedBox(width: Space.sm),
                _Total(label: 'Submitted', value: m.totals[ExpenseStatus.submitted] ?? 0),
                const SizedBox(width: Space.sm),
                _Total(label: 'Approved', value: m.totals[ExpenseStatus.approved] ?? 0, good: true),
              ],
            ),
            if (m.items.isEmpty)
              const MessageBlock(
                icon: AppIcons.receipt,
                title: 'No claims this month',
                body: 'Add travel, food, lodging and other work costs here, then submit them for approval.',
              )
            else
              for (final day in _byDay(m.items)) ...[
                _DayHeader(date: day.first.date, totals: m.days[isoDay(day.first.date)]),
                GroupedList(
                  children: [
                    for (final e in day)
                      ListRow(
                        title: '${e.categoryLabel} · ${formatRupees(e.amount)}',
                        subtitle: [
                          [
                            ?e.claimNo,
                            ?e.reportingPlace,
                            if (e.travelModeLabel != null)
                              [
                                e.travelModeLabel!,
                                if (e.distanceKm != null) '${formatDays(e.distanceKm!)} km',
                              ].join(' '),
                            e.stationLabel,
                          ].join(' · '),
                          if (e.rate != null || e.attachments.isNotEmpty)
                            [
                              if (e.rate != null && e.quantity != null)
                                '${formatRupees(e.rate!)} × ${formatDays(e.quantity!)}',
                              if (e.attachments.isNotEmpty)
                                '${e.attachments.length} ${e.attachments.length == 1 ? 'file' : 'files'}',
                            ].join(' · '),
                          if (e.status == ExpenseStatus.rejected && e.reviewNote != null) e.reviewNote!,
                        ].join('\n'),
                        leading: IconTile(
                          AppIcons.receipt,
                          color: context.colors.accent,
                          background: context.colors.accentTint,
                          size: 36,
                          iconSize: 18,
                        ),
                        trailing: StatusBadge(
                          e.status == ExpenseStatus.approved && (e.approvedAmount ?? e.amount) < e.amount
                              ? '${formatRupees(e.approvedAmount!)} OK'
                              : e.status.label,
                          tone: _tone(e.status),
                        ),
                        onTap: () => _open(e),
                      ),
                  ],
                ),
              ],
          ],
        ),
      ],
    );
  }

  /// Claims grouped by day, newest day first (the server sends them newest first).
  static List<List<Expense>> _byDay(List<Expense> items) {
    final out = <List<Expense>>[];
    for (final e in items) {
      if (out.isNotEmpty && isoDay(out.last.first.date) == isoDay(e.date)) {
        out.last.add(e);
      } else {
        out.add([e]);
      }
    }
    return out;
  }

  Future<void> _open(Expense e) async {
    if (e.canEdit) {
      final saved = await pushForm<bool>(context, ExpenseFormScreen(expense: e));
      if (saved == true) _changed(ref);
      return;
    }
    final files = [
      for (final a in e.attachments)
        if (a.url != null) a,
    ];
    if (files.isEmpty) return;
    final pick = await showChoiceSheet<String>(
      context,
      title: [?e.claimNo, '${e.categoryLabel} · ${formatRupees(e.amount)}'].join(' · '),
      options: [for (final a in files) (a.url!, 'View ${a.name}')],
    );
    if (pick != null) await launchUrl(Uri.parse(pick), mode: LaunchMode.externalApplication);
  }
}

/// "Tue, 24 Nov" with the day's claimed and approved totals.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.totals});

  final DateTime date;
  final ExpenseDay? totals;

  @override
  Widget build(BuildContext context) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final t = totals;
    return Row(
      children: [
        Expanded(child: Text('${days[date.weekday - 1]}, ${formatShortDay(date)}', style: context.text.label)),
        if (t != null)
          Text.rich(
            TextSpan(
              style: context.text.label,
              children: [
                TextSpan(text: 'Claimed ${formatRupees(t.claimed)} · Approved '),
                TextSpan(
                  text: formatRupees(t.approved),
                  style: t.approved > 0 ? TextStyle(color: context.colors.success) : null,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value, this.good = false});

  final String label;
  final double value;
  final bool good;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: context.text.label, maxLines: 1),
            Text(
              formatRupees(value),
              maxLines: 1,
              style: context.text.bodyStrong.copyWith(color: good && value > 0 ? context.colors.success : null),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add or edit a draft claim.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, this.expense});

  final Expense? expense;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> with FormSubmit, FormDraft {
  late DateTime _date = widget.expense?.date ?? DateTime.now();
  // Null until the user picks: the first of HO's options then.
  late String? _station = widget.expense?.station;
  late String? _category = widget.expense?.category;
  late String? _mode = widget.expense?.travelMode;
  late final _km = TextEditingController(
    text: widget.expense?.distanceKm == null ? '' : formatDays(widget.expense!.distanceKm!),
  );
  late final _place = TextEditingController(text: widget.expense?.reportingPlace ?? '');
  // A claim from before rate and quantity existed opens as its amount × 1.
  late final _rate = TextEditingController(
    text: switch (widget.expense) {
      null => '',
      final e => formatDays(e.rate ?? e.amount),
    },
  );
  late final _qty = TextEditingController(
    text: switch (widget.expense) {
      null => '1',
      final e => formatDays(e.quantity ?? 1),
    },
  );
  late final _bill = TextEditingController(text: widget.expense?.billReference ?? '');
  late final _note = TextEditingController(text: widget.expense?.description ?? '');

  /// Files already on the claim that stay; removing one drops it on save.
  late final List<ExpenseAttachment> _kept = [...?widget.expense?.attachments];
  final List<PickedFile> _added = [];
  String _clientId = newClientId();
  final _err = <String, String>{};

  @override
  String get draftKey => 'expense-${widget.expense?.id ?? 'new'}';

  @override
  Map<String, TextEditingController> get draftText => {
    'km': _km,
    'place': _place,
    'rate': _rate,
    'quantity': _qty,
    'bill': _bill,
    'note': _note,
  };

  @override
  Map<String, Object?> draftChoices() => {
    'client_id': _clientId,
    'date': _date.toIso8601String(),
    'station': _station,
    'category': _category,
    'mode': _mode,
    'kept': [for (final a in _kept) a.id],
    'files': [for (final f in _added) ?FormDraft.fileJson(f)],
  };

  @override
  void restoreChoices(Map<String, dynamic> saved) {
    _clientId = saved['client_id'] as String? ?? _clientId;
    _date = draftDate(saved['date']) ?? _date;
    _station = saved['station'] as String?;
    _category = saved['category'] as String?;
    _mode = saved['mode'] as String?;
    if (saved['kept'] case final List<dynamic> ids) _kept.removeWhere((a) => !ids.contains(a.id));
    _added
      ..clear()
      ..addAll([...?saved['files'] as List?].whereType<PickedFile>());
  }

  @override
  void initState() {
    super.initState();
    _rate.addListener(_recount);
    _qty.addListener(_recount);
  }

  void _recount() => setState(() {});

  @override
  void dispose() {
    _km.dispose();
    _place.dispose();
    _rate.dispose();
    _qty.dispose();
    _bill.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _e(String k) => _err[k] ?? fieldError(k);

  double? get _total {
    final r = double.tryParse(_rate.text.trim());
    final q = double.tryParse(_qty.text.trim());
    return r == null || q == null ? null : (r * q * 100).roundToDouble() / 100;
  }

  int get _fileCount => _kept.length + _added.length;

  Future<void> _addFile() async {
    final f = await pickFile(context);
    if (f == null || !mounted) return;
    final kept = await keepForDraft(f);
    if (mounted) setState(() => _added.add(kept));
  }

  void _save(FieldOptions opts) {
    final rate = double.tryParse(_rate.text.trim());
    final qty = double.tryParse(_qty.text.trim());
    final total = _total;
    final station = pickedOrFirst(_station, opts.stations);
    final category = pickedOrFirst(_category, opts.categories);
    final mode = listed(_mode, opts.travelModes);
    setState(() {
      _err.clear();
      if (station == null) _err['station'] = 'Choose the station.';
      if (category == null) _err['category'] = 'Choose the type.';
      if (_place.text.trim().isEmpty) _err['reporting_place'] = 'Say where you reported from.';
      if (rate == null || rate <= 0) _err['rate'] = 'Enter the rate.';
      if (qty == null || qty <= 0) _err['quantity'] = 'Enter the quantity.';
      if (category == 'travel' && mode == null) _err['travel_mode'] = 'Choose how you travelled.';
      if (opts.receiptOver case final over? when total != null && total > over && _fileCount == 0) {
        _err['attachments'] = 'Attach a bill or receipt for claims above ${formatRupees(over)}.';
      }
    });
    if (_err.isNotEmpty) return;
    String? text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final fields = <String, Object?>{
      if (widget.expense == null) 'client_uuid': _clientId,
      'date': isoDay(_date),
      'station': station,
      'category': category,
      'reporting_place': text(_place),
      if (category == 'travel') 'travel_mode': mode,
      if (category == 'travel' && _km.text.trim().isNotEmpty) 'distance_km': _km.text.trim(),
      'rate': rate,
      'quantity': qty,
      'bill_reference': text(_bill),
      'description': text(_note),
      if (widget.expense != null) 'attachment_ids': [for (final a in _kept) a.id],
    };
    submit((api) async {
      final ids = [for (final f in _added) await uploadFile(api, f, 'expense_receipt')];
      final body = {...fields, if (ids.isNotEmpty) 'attachment_upload_ids': ids};
      return widget.expense == null
          ? api.post<Object?>('/expenses', body: body)
          : api.patch<Object?>('/expenses/${widget.expense!.id}', body: body);
    }, done: widget.expense == null ? 'Expense saved' : 'Expense updated');
  }

  Future<void> _delete() async {
    final ok = await showChoiceSheet<bool>(
      context,
      title: 'Delete this claim?',
      options: const [(true, 'Delete'), (false, 'Keep')],
    );
    if (ok != true || !mounted) return;
    submit((api) => api.delete<Object?>('/expenses/${widget.expense!.id}'), done: 'Expense deleted');
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(appConfigProvider);
    final opts = config.value?.field ?? const FieldOptions();
    final category = pickedOrFirst(_category, opts.categories);
    final now = DateTime.now();
    final c = context.colors;
    final total = _total;
    return FormPage(
      title: widget.expense == null ? 'Add expense' : 'Edit expense',
      submitLabel: 'Save claim',
      submitting: submitting,
      onSubmit: opts.canClaim ? () => _save(opts) : null,
      children: [
        ...draftOffer(),
        if (widget.expense?.claimNo case final no?) Text(no, style: context.text.label),
        PickerField(
          label: 'Date',
          value: formatShortDay(_date),
          hint: 'Choose a date',
          icon: AppIcons.calendar,
          onTap: () async {
            final d = await pickDate(context, initial: _date, first: now.subtract(const Duration(days: 60)), last: now);
            if (d != null) setState(() => _date = d);
          },
          errorText: fieldError('date'),
        ),
        if (!opts.canClaim)
          ListsPending(config, onRetry: () => ref.invalidate(appConfigProvider))
        else ...[
          ChoiceGroup<String>(
            label: 'Station',
            options: opts.stations,
            value: pickedOrFirst(_station, opts.stations),
            onChanged: (v) => setState(() => _station = v ?? _station),
            errorText: _e('station'),
          ),
          ChoiceGroup<String>(
            label: 'Type',
            options: opts.categories,
            value: category,
            onChanged: (v) => setState(() => _category = v ?? _category),
            errorText: _e('category'),
          ),
        ],
        AppField(
          controller: _place,
          label: 'Reporting place',
          hint: 'Ahmedabad',
          maxLength: 120,
          textCapitalization: TextCapitalization.words,
          errorText: _e('reporting_place'),
        ),
        if (category == 'travel') ...[
          ChoiceGroup<String>(
            label: 'Travelled by',
            options: opts.travelModes,
            value: listed(_mode, opts.travelModes),
            onChanged: (v) => setState(() => _mode = v),
            errorText: _e('travel_mode'),
          ),
          AppField(
            controller: _km,
            label: 'Distance, km',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorText: fieldError('distance_km'),
          ),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppField(
                controller: _rate,
                label: 'Rate, ₹',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                errorText: _e('rate') ?? fieldError('amount'),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: AppField(
                controller: _qty,
                label: 'Quantity',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                errorText: _e('quantity'),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(child: Text('Total', style: context.text.secondary)),
            Text(total == null ? '—' : formatRupees(total), style: context.text.bodyStrong),
          ],
        ),
        AppField(
          controller: _bill,
          label: 'Bill reference',
          hint: 'Bill or ticket number, if any',
          maxLength: 60,
          errorText: fieldError('bill_reference'),
        ),
        AppField(
          controller: _note,
          label: 'Note',
          hint: 'Where and why',
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          textCapitalization: TextCapitalization.sentences,
          errorText: fieldError('description'),
        ),
        SectionLabel(
          [
            'Attachments',
            'up to ${opts.maxFiles}',
            if (opts.receiptOver case final over? when over > 0) 'needed above ${formatRupees(over)}',
          ].join(' · '),
        ),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final a in _kept)
              _FileTile(name: a.name, pdf: a.isPdf, onRemove: () => setState(() => _kept.remove(a))),
            for (final f in _added)
              _FileTile(name: f.name, pdf: f.isPdf, path: f.path, onRemove: () => setState(() => _added.remove(f))),
            if (_fileCount < opts.maxFiles)
              Semantics(
                button: true,
                label: 'Add an attachment',
                child: GestureDetector(
                  onTap: _addFile,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: context.fieldFill,
                      borderRadius: BorderRadius.circular(Radii.tile),
                      border: Border.all(color: c.textTertiary.withValues(alpha: 0.5)),
                    ),
                    child: Center(
                      child: AppIcon(AppIcons.plus, size: Sizes.icon, color: c.accent),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (_e('attachments') ?? fieldError('attachment_upload_ids') case final err?)
          Text(err, style: context.text.label.copyWith(color: c.danger)),
        if (widget.expense != null) ...[
          const SizedBox(height: Space.md),
          AppButton(label: 'Delete this claim', icon: AppIcons.close, kind: ButtonKind.danger, onPressed: _delete),
        ],
      ],
    );
  }
}

/// One attachment on the form: a photo thumbnail, or a document tile, with a remove button.
class _FileTile extends StatelessWidget {
  const _FileTile({required this.name, required this.pdf, required this.onRemove, this.path});

  final String name;
  final bool pdf;

  /// A file picked on this phone, shown as a thumbnail; files already on the server show a tile.
  final String? path;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.tile),
              child: path != null && !pdf
                  ? Image.file(File(path!), fit: BoxFit.cover)
                  : Container(
                      color: context.fieldFill,
                      padding: const EdgeInsets.all(Space.xs),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AppIcon(pdf ? AppIcons.doc : AppIcons.camera, size: Sizes.iconSmall, color: c.textSecondary),
                          const SizedBox(height: 2),
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.caption.copyWith(fontSize: 9),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: Semantics(
              button: true,
              label: 'Remove $name',
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: c.textPrimary, shape: BoxShape.circle),
                  child: Center(child: AppIcon(AppIcons.close, size: 12, color: c.card)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
