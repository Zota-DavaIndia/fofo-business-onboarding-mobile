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
  bool _flushing = false;

  /// Whose points [_pending] holds; one user's route never goes out under another's sign-in.
  String? _account;

  bool get running => _sub != null;

  PhoneStore get _phone => _ref.read(phoneStoreProvider);
  static const _key = 'pings';

  Future<void> _load() async {
    final account = _ref.read(staffAccountProvider);
    if (account == null || account == _account) return;
    _account = account;
    _pending.clear();
    final kept = (await _phone.read(account, PhoneStore.route, _key))?.data;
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

  bool get _mine => _account != null && _ref.read(staffAccountProvider) == _account;

  Future<void> _save() async {
    if (!_mine) return;
    try {
      await _phone.write(_account!, PhoneStore.route, _key, _pending);
    } catch (_) {}
  }

  /// Starts recording if it isn't already. Safe to call on every app start.
  Future<void> start() async {
    await _load();
    if (_sub != null) return;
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
      _sub = Geolocator.getPositionStream(locationSettings: settings).listen(_add, onError: (_) {});
    } catch (_) {
      _sub = null;
      return;
    }
    _flushTimer = Timer.periodic(const Duration(minutes: 2), (_) => flush());
  }

  /// Stops recording and sends what's left.
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush();
  }

  void _add(Position p) {
    if (!_ref.mounted || !_mine) return;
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

  Future<void> flush() async {
    if (!_ref.mounted || _flushing || _pending.isEmpty || !_mine) return;
    _flushing = true;
    final batch = List<Map<String, Object?>>.of(_pending.take(500));
    try {
      await _ref.read(apiClientProvider).post<Object?>('/attendance/pings', body: {'pings': batch});
      _pending.removeRange(0, batch.length);
      await _save();
      _ref.invalidate(todayProvider);
    } on ApiException catch (e) {
      // 409 (the day is over) or 422 (points the server won't take) will fail the same way every time,
      // so drop the batch rather than resend it every two minutes.
      if (e.status == 409 || e.status == 422) {
        _pending.removeRange(0, batch.length);
        await _save();
      } else {
        _trim();
      }
    } catch (_) {
      _trim(); // offline: keep them for the next try
    } finally {
      _flushing = false;
    }
  }
}

final dayTrackerProvider = Provider<DayTracker>((ref) {
  final t = DayTracker(ref);
  ref.onDispose(() => t.stop());
  return t;
});

/// Keeps the tracker in step with the server's day: on while started, off otherwise.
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
