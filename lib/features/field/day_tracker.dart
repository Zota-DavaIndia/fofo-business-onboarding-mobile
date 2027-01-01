import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/auth/permissions.dart';
import '../../core/auth/session.dart';
import '../../core/masters.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/phone_store.dart';
import 'field.dart';

/// Records the route while the working day runs: a position stream (kept
/// alive in the background by a foreground service on Android and background
/// location on iOS), batched to `POST /attendance/pings`. Pings wait in a file
/// when there's no network and go out with the next batch.
class DayTracker {
  DayTracker(this._ref);

  final Ref _ref;
  StreamSubscription<Position>? _sub;
  Timer? _flushTimer;
  final _pending = <Map<String, Object?>>[];
  Future<bool>? _sending;

  /// Whether it should be recording: a [stop] while [start] is still getting ready wins.
  bool _wanted = false;

  /// The position stream reported an error (say, location is off) and may never give another point.
  bool _broken = false;

  /// Whose points [_pending] holds; one user's route never goes out under another's sign-in.
  String? _account;
  Future<void> _loaded = Future.value();

  bool get running => _sub != null;

  PhoneStore get _phone => _ref.read(phoneStoreProvider);
  static const _key = 'pings';

  Future<void> _load() {
    final account = _ref.mounted ? _ref.read(staffAccountProvider) : null;
    if (account == null) return Future.value();
    if (account == _account) return _loaded;
    _account = account;
    _pending.clear();
    return _loaded = _read(account);
  }

  Future<void> _read(String account) async {
    final kept = (await _phone.read(account, PhoneStore.route, _key))?.data;
    if (_account != account) return;
    if (kept is List) _pending.addAll(kept.whereType<Map<String, Object?>>());
    // Before 1.4 the points were in one file for everybody.
    try {
      final old = File('${(await getApplicationSupportDirectory()).path}/pending_pings.json');
      if (old.existsSync()) {
        final list = jsonDecode(old.readAsStringSync());
        if (list is List) _pending.insertAll(0, list.whereType<Map<String, Object?>>());
        old.deleteSync();
      }
    } catch (_) {
      // A broken file only loses unsent pings; the day itself is on the server.
    }
  }

  bool get _mine => _ref.mounted && _account != null && _ref.read(staffAccountProvider) == _account;

  Future<void> _save() async {
    if (!_mine) return;
    try {
      await _phone.write(_account!, PhoneStore.route, _key, _pending);
    } catch (_) {}
  }

  /// Starts recording if it isn't already. Safe to call on every app start.
  Future<void> start() async {
    _wanted = true;
    await _load();
    if (_broken) await _cancel();
    if (!_wanted || _sub != null || !_mine) return;
    final settings = switch (defaultTargetPlatform) {
      TargetPlatform.android => AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 50,
        intervalDuration: const Duration(minutes: 1),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Your working day is running',
          notificationText: 'Davaindia Field Force is recording your route until you end the day.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      ),
      TargetPlatform.iOS => AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 50,
        activityType: ActivityType.otherNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      ),
      _ => const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 50),
    };
    try {
      _sub = Geolocator.getPositionStream(locationSettings: settings).listen(_add, onError: (_) => _broken = true);
    } catch (_) {
      _sub = null;
      return;
    }
    _flushTimer = Timer.periodic(const Duration(minutes: 2), (_) => flush());
  }

  /// Stops recording and sends what's left.
  Future<void> stop() async {
    _wanted = false;
    await _cancel();
    await flush();
  }

  Future<void> _cancel() async {
    final sub = _sub;
    _sub = null;
    _broken = false;
    _flushTimer?.cancel();
    _flushTimer = null;
    await sub?.cancel();
  }

  void _add(Position p) {
    _broken = false;
    if (!_mine) return;
    _pending.add({
      'latitude': p.latitude,
      'longitude': p.longitude,
      'accuracy_m': p.accuracy,
      'is_mock_location': p.isMocked,
      'captured_at': isoWithOffset(p.timestamp),
    });
    _save();
    if (_pending.length >= 10) flush();
  }

  /// Don't let points for a dead day grow the file forever.
  void _trim() {
    if (_pending.length > 5000) _pending.removeRange(0, _pending.length - 5000);
  }

  /// Sends every point that waits, in batches. False when some are still on the phone.
  Future<bool> flush() => _sending ??= _sendAll().whenComplete(() => _sending = null);

  Future<bool> _sendAll() async {
    await _load();
    final account = _account;
    var sent = false;
    while (_mine && _pending.isNotEmpty) {
      final batch = List<Map<String, Object?>>.of(_pending.take(500));
      try {
        await _ref.read(apiClientProvider).post<Object?>('/attendance/pings', body: {'pings': batch});
        sent = true;
      } on ApiException catch (e) {
        // 409 (the day is over) or 422 (points the server won't take) will fail the same way every time,
        // so drop the batch rather than resend it every two minutes.
        if (e.status != 409 && e.status != 422) {
          _trim();
          break;
        }
      } catch (_) {
        _trim(); // offline: keep them for the next try
        break;
      }
      if (_account != account) break; // someone else signed in meanwhile
      _pending.removeRange(0, batch.length);
      await _save();
    }
    if (sent && _ref.mounted) _ref.invalidate(todayProvider);
    return !_mine || _pending.isEmpty;
  }
}

final dayTrackerProvider = Provider<DayTracker>((ref) {
  final t = DayTracker(ref);
  ref.onDispose(() => t.stop());
  return t;
});

/// Keeps the tracker in step with the server's day: on while started, off otherwise. `FieldApp` listens to it.
final dayTrackingProvider = Provider<void>((ref) {
  final can = ref.watch(sessionProvider).value?.can(Perm.attendanceMark) ?? false;
  final tracker = ref.watch(dayTrackerProvider);
  if (!can) {
    tracker.stop();
    return;
  }
  final today = ref.watch(todayProvider).value;
  if (today?.state == DayState.started) {
    tracker.start();
  } else if (today != null) {
    tracker.stop();
  }
});
