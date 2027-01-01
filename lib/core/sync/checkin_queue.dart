import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../network/api_client.dart';
import '../storage/phone_store.dart';
import '../widgets/file_pick.dart';
import 'live_refresh.dart';

enum CheckinPlace { lead, store }

/// A check-in made without a network, kept on the phone until the CRM has it.
class WaitingCheckin {
  const WaitingCheckin({
    required this.id,
    required this.place,
    required this.recordId,
    required this.name,
    required this.body,
    required this.capturedAt,
    this.photo,
    this.uploadId,
    this.refusal,
  });

  /// The check-in's `client_uuid`: the CRM saves one visit however often it is sent.
  final String id;
  final CheckinPlace place;

  /// The lead's id, or the store's.
  final int recordId;
  final String name;

  /// What goes to the CRM, with the GPS point, `client_uuid` and `captured_at`.
  final Map<String, dynamic> body;
  final DateTime capturedAt;

  /// Name of the kept photo (see [PhoneStore.keepFile]).
  final String? photo;

  /// Set once the photo is uploaded, so it isn't sent twice.
  final String? uploadId;

  /// Why the CRM didn't accept it. Null while it waits.
  final String? refusal;

  bool get waiting => refusal == null;

  String get path => switch (place) {
    CheckinPlace.lead => '/leads/$recordId/visits',
    CheckinPlace.store => '/stores/$recordId/checkin',
  };

  WaitingCheckin _with({required String? uploadId, String? refusal}) => WaitingCheckin(
    id: id,
    place: place,
    recordId: recordId,
    name: name,
    body: body,
    capturedAt: capturedAt,
    photo: photo,
    uploadId: uploadId,
    refusal: refusal,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'place': place.name,
    'record_id': recordId,
    'name': name,
    'body': body,
    'captured_at': capturedAt.toIso8601String(),
    'photo': photo,
    'upload_id': uploadId,
    'refusal': refusal,
  };

  factory WaitingCheckin.fromJson(Map<String, dynamic> j) => WaitingCheckin(
    id: j['id'] as String,
    place: CheckinPlace.values.byName(j['place'] as String),
    recordId: (j['record_id'] as num).toInt(),
    name: '${j['name'] ?? ''}',
    body: j['body'] as Map<String, dynamic>,
    capturedAt: DateTime.parse(j['captured_at'] as String),
    photo: j['photo'] as String?,
    uploadId: j['upload_id'] as String?,
    refusal: j['refusal'] as String?,
  );
}

/// Check-ins waiting for a network, oldest first. [send] runs when the app opens or comes back, when the
/// network returns, and from "Send now". One the CRM refuses stays, with the reason, until the user
/// tries it again or discards it.
class CheckinQueue extends Notifier<List<WaitingCheckin>> {
  String? _account;
  Future<void> _loaded = Future.value();
  Future<void>? _sending;

  PhoneStore get _phone => ref.read(phoneStoreProvider);

  bool get sending => _sending != null;

  /// Still the same user: a sign-out while something was being sent must not bring anything back.
  bool _still(String account) => ref.mounted && ref.read(staffAccountProvider) == account;

  @override
  List<WaitingCheckin> build() {
    final account = _account = ref.watch(staffAccountProvider);
    _loaded = account == null ? Future.value() : _load(account);
    return const [];
  }

  Future<void> _load(String account) async {
    final kept = <WaitingCheckin>[];
    for (final s in await _phone.all(account, PhoneStore.queue)) {
      try {
        kept.add(WaitingCheckin.fromJson(s.data as Map<String, dynamic>));
      } catch (_) {}
    }
    if (!ref.mounted || _account != account || kept.isEmpty) return;
    state = [...kept, ...state]..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  }

  /// The list once what was kept from before has been read.
  Future<List<WaitingCheckin>> get ready async {
    await _loaded;
    return state;
  }

  /// Keeps a check-in the CRM couldn't be reached for. Throws an [ApiException] when the phone can't keep it.
  Future<WaitingCheckin> add({
    required String id,
    required CheckinPlace place,
    required int recordId,
    required String name,
    required Map<String, dynamic> body,
    required DateTime capturedAt,
    String? photoPath,
    String? uploadId,
  }) async {
    await _loaded;
    final account = ref.read(staffAccountProvider);
    try {
      if (account == null) throw StateError('signed out');
      final photo = photoPath == null ? null : await _phone.keepFile(account, photoPath, prefix: 'checkin-$id');
      final item = WaitingCheckin(
        id: id,
        place: place,
        recordId: recordId,
        name: name,
        body: body,
        capturedAt: capturedAt,
        photo: PhoneStore.keptName(photo),
        uploadId: uploadId,
      );
      await _put(account, item);
      return item;
    } catch (_) {
      throw ApiException(
        "There's no network, and the phone couldn't save this check-in. Free some space and try again.",
      );
    }
  }

  Future<void> _put(String account, WaitingCheckin item) async {
    if (!_still(account)) return;
    await _phone.write(account, PhoneStore.queue, item.id, item.toJson());
    if (!_still(account)) return;
    state = [
      for (final i in state)
        if (i.id != item.id) i,
      item,
    ]..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  }

  Future<void> _drop(String account, String id) async {
    await _phone.remove(account, PhoneStore.queue, id);
    await _phone.removeFiles(account, prefix: 'checkin-$id');
    if (!_still(account)) return;
    state = [
      for (final i in state)
        if (i.id != id) i,
    ];
  }

  Future<void> discard(String id) async {
    if (_account case final account?) await _drop(account, id);
  }

  /// Sends a refused check-in once more, for example after checking out of another store.
  Future<void> retry(String id) async {
    final account = _account;
    final item = state.where((i) => i.id == id).firstOrNull;
    if (account == null || item == null) return;
    await _put(account, item._with(uploadId: item.uploadId));
    await send();
  }

  /// Sends what is waiting, one at a time. A second call while it runs joins the first.
  Future<void> send() => _sending ??= _sendAll().whenComplete(() => _sending = null);

  Future<void> _sendAll() async {
    await _loaded;
    final account = _account;
    if (account == null) return;
    final tried = <String>{};
    while (_still(account)) {
      final next = state.where((i) => i.waiting && !tried.contains(i.id)).firstOrNull;
      if (next == null) return;
      tried.add(next.id);
      bool goOn;
      try {
        goOn = await _sendOne(account, next);
      } catch (_) {
        goOn = true; // the phone couldn't read or write its copy: it stays, and the next round tries again
      }
      if (!goOn) return;
    }
  }

  /// False when there is no point in trying the rest now.
  Future<bool> _sendOne(String account, WaitingCheckin first) async {
    final api = ref.read(apiClientProvider);
    var item = first;
    for (var uploadedAgain = false; ; uploadedAgain = true) {
      try {
        if (item.photo case final photo? when item.uploadId == null) {
          final path = await _phone.keptPath(account, photo);
          if (path != null) {
            item = item._with(uploadId: await uploadFile(api, PickedFile(path, photo), 'visit_photo'));
            await _put(account, item);
          }
        }
        if (!_still(account)) return false;
        await api.post<Object?>(item.path, body: {...item.body, 'photo_upload_id': ?item.uploadId});
        await _drop(account, item.id);
        if (_still(account)) {
          ref.read(updateToSendProvider.notifier).set(false);
          for (final t in const [LiveTopic.leads, LiveTopic.visits, LiveTopic.field, LiveTopic.dashboard]) {
            ref.read(liveSignalProvider(t).notifier).bump();
          }
        }
        return true;
      } on ApiException catch (e) {
        // Nothing was decided about the check-in itself: no network, signed out, or a new password is due.
        if (!_still(account) || e.isOffline || e.isUnauthorized) return false;
        // Too old an app: it waits for the update, not for the user to try again.
        if (e.isOutdated) {
          ref.read(updateToSendProvider.notifier).set(true);
          return false;
        }
        if (e.status == 429 || _accountCodes.contains(e.code)) return false;
        if (e.isUnreachable || e.status == 408) return true;
        // The CRM deletes an upload nobody used within a day; send the photo again, once.
        if (!uploadedAgain && item.uploadId != null && e.fieldErrors.containsKey('photo_upload_id')) {
          item = item._with(uploadId: null);
          continue;
        }
        final reasons = {for (final m in e.fieldErrors.values) ...m};
        await _put(
          account,
          item._with(uploadId: item.uploadId, refusal: reasons.isEmpty ? e.message : reasons.join(' ')),
        );
        return true;
      }
    }
  }

  static const _accountCodes = {'account_blocked', 'device_blocked', 'device_not_approved', 'password_change_required'};
}

/// True once the CRM refused to take waiting check-ins from this version of the app.
class UpdateToSend extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool v) => state = v;
}

final updateToSendProvider = NotifierProvider<UpdateToSend, bool>(UpdateToSend.new);

final checkinQueueProvider = NotifierProvider<CheckinQueue, List<WaitingCheckin>>(CheckinQueue.new);
