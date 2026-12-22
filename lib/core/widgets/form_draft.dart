import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import '../format.dart';
import '../storage/phone_store.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'file_pick.dart';
import 'submit.dart';
import 'widgets.dart';

/// Keeps what's typed in a form on the phone, and offers it back when the same form is opened again. It goes
/// away once the form is sent. Put `...draftOffer()` first in the form's children.
///
/// Forms leave out of [draftText] and [draftChoices] anything that mustn't sit on the phone unencrypted (PAN,
/// Aadhaar, account and document numbers, and photos of documents) and say so in [draftLeavesOut].
mixin FormDraft<T extends ConsumerStatefulWidget> on FormSubmit<T> {
  /// One draft per form and record, e.g. `checkin-18`.
  String get draftKey;

  /// Text fields by name.
  Map<String, TextEditingController> get draftText;

  /// Picked values by name; anything JSON can hold.
  Map<String, Object?> draftChoices() => const {};

  /// Puts [draftChoices] back. Runs inside `setState`.
  void restoreChoices(Map<String, dynamic> saved) {}

  /// What the user has to add again, e.g. "ID numbers and files". Null when the draft has everything.
  String? get draftLeavesOut => null;

  /// Whose draft it is. Customer forms use the customer's account.
  String? get draftAccount => ref.read(staffAccountProvider);

  // Read once: `ref` can't be used while the form closes, and that is when the last save happens.
  late final PhoneStore _phone;
  late final String? _account;
  late final String _draftKey;
  late final AppLifecycleListener _life;

  /// The form as it opened; only a form that differs from it is worth keeping.
  late String _blank;
  String? _kept;
  Saved? _offer;

  /// Nothing is saved until the old draft has been looked for and the user has answered the offer, so a
  /// new form never silently replaces it.
  bool _open = false;
  bool _sent = false;
  Timer? _soon;

  String _now() => jsonEncode({
    'text': {for (final e in draftText.entries) e.key: e.value.text},
    'choices': draftChoices(),
  });

  @override
  void initState() {
    super.initState();
    _phone = ref.read(phoneStoreProvider);
    _account = draftAccount;
    _draftKey = draftKey;
    _blank = _now();
    for (final c in draftText.values) {
      c.addListener(_later);
    }
    _life = AppLifecycleListener(onHide: _save);
    _look();
  }

  Future<void> _look() async {
    final account = _account;
    if (account == null) return;
    final found = await _phone.read(account, PhoneStore.drafts, _draftKey);
    if (!mounted) return;
    if (found?.data is Map<String, dynamic>) {
      setState(() => _offer = found);
    } else {
      _open = true;
      _later();
    }
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _later();
  }

  void _later() {
    if (!_open || _sent || !mounted) return;
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 600), _save);
  }

  Future<void> _save() async {
    _soon?.cancel();
    final account = _account;
    if (!_open || _sent || account == null) return;
    final now = _now();
    if (now == (_kept ?? _blank)) return;
    _kept = now;
    try {
      now == _blank ? await _clear() : await _phone.write(account, PhoneStore.drafts, _draftKey, jsonDecode(now));
    } catch (_) {
      // No room on the phone: the form still works, it just can't be offered back.
    }
  }

  Future<void> _clear() async {
    final account = _account;
    if (account == null) return;
    await _phone.remove(account, PhoneStore.drafts, _draftKey);
    await _phone.removeFiles(account, prefix: 'draft-$_draftKey');
  }

  /// Fills fields by itself (say, from GPS) without that counting as something the user typed.
  void fillByItself(VoidCallback fill) {
    final untouched = _now() == _blank;
    fill();
    if (untouched) _blank = _now();
  }

  /// A photo or PDF for the draft: a copy the phone won't clear. The file itself when it can't be copied.
  Future<PickedFile> keepForDraft(PickedFile f) async {
    final account = _account;
    if (account == null) return f;
    try {
      return PickedFile(await _phone.keepFile(account, f.path, prefix: 'draft-$_draftKey'), f.name);
    } catch (_) {
      return f;
    }
  }

  /// A kept file as [draftChoices] saves it.
  static Map<String, String>? fileJson(PickedFile? f) => switch (PhoneStore.keptName(f?.path)) {
    null => null,
    final kept => {'file': kept, 'name': f!.name},
  };

  Future<void> _restore() async {
    final data = _offer!.data! as Map<String, dynamic>;
    final choices = await _withPaths(data['choices']) as Map<String, dynamic>? ?? const {};
    if (!mounted) return;
    _open = true;
    setState(() {
      _offer = null;
      final text = data['text'] as Map<String, dynamic>? ?? const {};
      for (final e in draftText.entries) {
        if (text[e.key] case final String v) e.value.text = v;
      }
      restoreChoices(choices);
    });
  }

  /// Turns saved [fileJson]s back into [PickedFile]s; a file that is gone becomes null.
  Future<Object?> _withPaths(Object? v) async {
    if (v is List) return [for (final x in v) await _withPaths(x)];
    if (v is! Map<String, dynamic>) return v;
    if (v case {'file': final String file, 'name': final String name}) {
      final path = await _phone.keptPath(_account!, file);
      return path == null ? null : PickedFile(path, name);
    }
    return <String, dynamic>{for (final e in v.entries) e.key: await _withPaths(e.value)};
  }

  Future<void> _startAgain() async {
    await _clear();
    if (!mounted) return;
    _open = true;
    setState(() => _offer = null);
  }

  /// The card offering the unfinished form back; empty when there is none.
  List<Widget> draftOffer() {
    final at = _offer?.at;
    if (at == null) return const [];
    final c = context.colors;
    return [
      AppCard(
        color: c.accentTint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("You didn't finish this form", style: context.text.bodyStrong),
            Text(
              [
                'What you filled in is saved from ${formatWhen(at)}.',
                if (draftLeavesOut case final left?) "$left aren't kept, so add them again.",
              ].join(' '),
              style: context.text.label,
            ),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                TextLink(label: 'Carry on', onTap: _restore),
                const SizedBox(width: Space.xl),
                TextLink(label: 'Start again', onTap: _startAgain),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  @override
  Future<void> onSaved() async {
    _sent = true;
    _soon?.cancel();
    await _clear();
  }

  @override
  void dispose() {
    _life.dispose();
    _save();
    super.dispose();
  }
}

/// A date in a draft, back from its ISO text.
DateTime? draftDate(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
