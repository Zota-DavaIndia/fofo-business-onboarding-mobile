import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../config/env.dart';

/// Firebase settings for this build, from `--dart-define`s. Empty means push is off
/// and the app relies on the live alert check while it's open.
abstract final class PushConfig {
  /// Firebase makes one API key per platform, each locked to its app; this one is Android's.
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const iosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static String get appId => _ios ? iosAppId : androidAppId;

  static String get key => _ios && iosApiKey.isNotEmpty ? iosApiKey : apiKey;

  static bool get enabled => key.isNotEmpty && projectId.isNotEmpty && senderId.isNotEmpty && appId.isNotEmpty;

  static FirebaseOptions get options => FirebaseOptions(
    apiKey: key,
    appId: appId,
    messagingSenderId: senderId,
    projectId: projectId,
    iosBundleId: _ios ? 'com.gitcs.davaindia.ff' : null,
  );
}

/// The data part of a push: `{type, entity, entity_id, notification_id}` plus its title and body.
typedef PushMessage = ({String? type, String? entity, int? entityId, String? title, String? body});

PushMessage _parse(RemoteMessage m) => (
  type: m.data['type'] as String?,
  entity: (m.data['entity'] as String?)?.isEmpty ?? true ? null : m.data['entity'] as String?,
  entityId: int.tryParse('${m.data['entity_id'] ?? ''}'),
  title: m.notification?.title,
  body: m.notification?.body,
);

/// Who this phone gets pushes for, and what to do with them. Staff and customers register with different
/// endpoints; one phone belongs to one of them at a time.
class PushAccount {
  const PushAccount({required this.id, required this.register, required this.onArrived, required this.onTapped});

  /// Tells accounts apart, e.g. `staff-7` or `customer-LD-000018`.
  final String id;

  /// Sends the phone's details and push token to the CRM.
  final Future<void> Function(Map<String, Object?> phone) register;

  /// A push arrived while the app was on screen.
  final void Function(PushMessage message) onArrived;

  /// The user tapped a push (app in the background or closed).
  final void Function(PushMessage message) onTapped;
}

/// Registers this phone for the signed-in account's pushes and hands arriving ones to it.
/// Does nothing when the build has no Firebase settings.
class PushService {
  PushService(this._ref);

  final Ref _ref;
  PushAccount? _account;
  Future<void> _turn = Future.value();
  final _subs = <StreamSubscription<Object?>>[];

  /// Starts and stops run one after the other, so a quick sign-out and sign-in can't mix two accounts.
  Future<void> _inTurn(Future<void> Function() job) => _turn = _turn.then((_) => job()).catchError((_) {});

  /// Safe to call again: with the same account it only swaps the callbacks; another account takes the phone over.
  Future<void> start(PushAccount account) => _inTurn(() async {
    if (!PushConfig.enabled) return;
    if (_account?.id == account.id) {
      _account = account;
      return;
    }
    if (_account != null) await _close();
    try {
      await _open(account);
    } catch (_) {
      // No Play services, no APNs set up, or offline: the live check still covers the open app, and the next
      // start tries again.
      await _cancel();
      _account = null;
    }
  });

  Future<void> _open(PushAccount account) async {
    if (Firebase.apps.isEmpty) {
      try {
        await Firebase.initializeApp(options: PushConfig.options);
      } on FirebaseException catch (e) {
        // Android may already have set Firebase up from the build's resources (see android/app/build.gradle.kts).
        if (e.code != 'duplicate-app') rethrow;
      }
    }
    final fm = FirebaseMessaging.instance;
    await fm.requestPermission();
    _account = account;
    _subs
      // ignore: deprecated_member_use
      ..add(fm.onTokenRefresh.listen((t) => _register(t).ignore()))
      ..add(FirebaseMessaging.onMessage.listen((m) => _account?.onArrived(_parse(m))))
      ..add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _account?.onTapped(_parse(m))));
    // A tapped push that opened the app is handled even when registering fails below.
    final initial = await fm.getInitialMessage();
    if (initial != null) _account?.onTapped(_parse(initial));
    // The CRM sends to registration tokens (FCM HTTP v1 `message.token`); register()/onRegistered
    // give installation IDs for the newer direct-send API, so the token calls stay until the server moves.
    // ignore: deprecated_member_use
    final token = await fm.getToken();
    if (token != null) await _register(token);
  }

  Future<void> _register(String token) async {
    final store = _ref.read(secureStoreProvider);
    await _account?.register({
      'device_id': await store.deviceId(),
      'hardware_id': await store.hardwareId(),
      'fcm_token': token,
      'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      'app_version': Env.appVersion,
    });
  }

  /// On sign-out: stop listening and drop the token, so nothing for the old account reaches the next one.
  /// Only the account that is signing out can stop its own pushes. The CRM forgets the phone on sign-out too.
  Future<void> stop(String id) => _inTurn(() async {
    if (!PushConfig.enabled || (_account != null && _account!.id != id)) return;
    await _close();
  });

  Future<void> _close() async {
    await _cancel();
    _account = null;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  Future<void> _cancel() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }
}

final pushServiceProvider = Provider<PushService>((ref) => PushService(ref));
