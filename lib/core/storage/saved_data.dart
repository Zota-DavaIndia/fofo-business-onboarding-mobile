import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import '../format.dart';
import '../icons/app_icon.dart';
import '../network/api_client.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../widgets/widgets.dart';
import 'phone_store.dart';

/// When the data shown under a name was saved, if it came from the phone. Null when it is fresh from the CRM.
class SavedAt extends Notifier<DateTime?> {
  SavedAt(this.name);

  final String name;

  @override
  DateTime? build() => null;

  void set(DateTime? at) => state = at;
}

final savedAtProvider = NotifierProvider.family<SavedAt, DateTime?, String>(SavedAt.new);

/// Loads from the CRM and keeps a copy on the phone; when the CRM can't be reached, gives the last copy and
/// notes its time under [name] for [savedNote]. [key] tells copies of one name apart (say, per filter).
/// [orElse] is asked when there is no copy. With nothing at all the error goes to the screen as before.
/// [account] is whose data it is: the staff user unless given.
Future<T> loadOrSaved<T>(
  Ref ref, {
  required String name,
  String? key,
  required Future<ApiResponse<Object?>> Function() load,
  required T Function(Object? data, Map<String, dynamic>? meta) parse,
  Future<({T value, DateTime at})?> Function(PhoneStore store, String account)? orElse,
  String? Function(Ref ref)? account,
  bool keep = true,
}) async {
  ref.watch(reloadSignalProvider);
  String? who() => account == null ? ref.read(staffAccountProvider) : account(ref);
  final store = ref.read(phoneStoreProvider);
  final id = who();
  final file = key ?? name;
  try {
    final res = await load();
    final value = parse(res.data, res.meta);
    if (ref.mounted) {
      ref.read(savedAtProvider(name).notifier).set(null);
      // Signed out meanwhile: don't bring back what sign-out just cleared.
      if (keep && id != null && who() == id) {
        try {
          await store.write(id, PhoneStore.saved, file, {'data': res.data, 'meta': res.meta});
        } catch (_) {
          // No room on the phone: the screen still has its data.
        }
      }
    }
    return value;
  } on ApiException catch (e) {
    if (id == null) rethrow;
    // Moved to someone else, or gone: it isn't this user's to keep either.
    if (e.isNoAccess && e.code != 'password_change_required') await store.remove(id, PhoneStore.saved, file);
    if (!e.isUnreachable) rethrow;
    final copy = await store.read(id, PhoneStore.saved, file);
    ({T value, DateTime at})? found;
    if (copy?.data case final Map<String, dynamic> d) {
      try {
        found = (value: parse(d['data'], d['meta'] as Map<String, dynamic>?), at: copy!.at);
      } catch (_) {
        // Kept by an older version of the app in another shape.
      }
    }
    found ??= await orElse?.call(store, id);
    if (found == null) rethrow;
    if (ref.mounted) ref.read(savedAtProvider(name).notifier).set(found.at);
    return found.value;
  }
}

/// The rows of one list kept by [loadOrSaved], for another one's `orElse`. Null when it was never kept.
Future<({List<Map<String, dynamic>> rows, DateTime at})?> savedList(
  PhoneStore store,
  String account,
  String key,
) async {
  final copy = await store.read(account, PhoneStore.saved, key);
  return copy == null ? null : (rows: _rows(copy), at: copy.at);
}

/// The newest saved row, in any list, that [test] picks.
Future<({Map<String, dynamic> row, DateTime at})?> savedRow(
  PhoneStore store,
  String account,
  bool Function(Map<String, dynamic> row) test,
) async {
  for (final copy in (await store.all(account, PhoneStore.saved)).reversed) {
    final row = _rows(copy).where(test).firstOrNull;
    if (row != null) return (row: row, at: copy.at);
  }
  return null;
}

List<Map<String, dynamic>> _rows(Saved copy) => switch (copy.data) {
  {'data': final List<dynamic> rows} => rows.whereType<Map<String, dynamic>>().toList(),
  _ => const [],
};

/// Says that what's on screen is saved data and from when, for the oldest of [names]; empty when all is fresh.
List<Widget> savedNote(WidgetRef ref, List<String> names) {
  final at = <DateTime>[for (final n in names) ?ref.watch(savedAtProvider(n))]..sort();
  return at.isEmpty ? const [] : [SavedNote(at: at.first)];
}

class SavedNote extends ConsumerWidget {
  const SavedNote({super.key, required this.at});

  final DateTime at;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    return AppCard(
      color: c.tintOf(c.warning),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: Row(
        children: [
          AppIcon(AppIcons.clock, size: Sizes.iconSmall, color: c.warning),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              "Can't reach the CRM. Saved data from ${formatWhen(at)}.",
              style: context.text.label.copyWith(color: c.textPrimary),
            ),
          ),
          const SizedBox(width: Space.sm),
          TextLink(label: 'Try again', onTap: () => ref.read(reloadSignalProvider.notifier).bump()),
        ],
      ),
    );
  }
}
