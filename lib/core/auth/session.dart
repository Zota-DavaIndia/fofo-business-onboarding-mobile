import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/env.dart';
import '../network/api_client.dart';
import '../push/push.dart';
import '../storage/phone_store.dart';
import 'login_id.dart';
import 'secure_store.dart';
import 'user.dart';

final secureStoreProvider = Provider<SecureStore>((ref) => SecureStore());

final apiClientProvider = Provider<ApiClient>((ref) {
  final store = ref.watch(secureStoreProvider);
  return ApiClient(
    token: store.token,
    onUnauthorized: () => ref.read(sessionProvider.notifier).signedOut(),
    onPasswordChange: () => ref.read(sessionProvider.notifier).passwordChangeNeeded(),
  );
});

/// The signed-in user, or null when signed out.
final sessionProvider = AsyncNotifierProvider<SessionController, AppUser?>(SessionController.new);

/// Whose data is kept on this phone (see [PhoneStore]). Null when no staff user is signed in.
final staffAccountProvider = Provider<String?>((ref) {
  final id = ref.watch(sessionProvider.select((s) => s.value?.id));
  return id == null ? null : _staffAccount(id);
});

String _staffAccount(int userId) => 'staff-$userId';

class SessionController extends AsyncNotifier<AppUser?> {
  SecureStore get _store => ref.read(secureStoreProvider);
  ApiClient get _api => ref.read(apiClientProvider);

  @override
  Future<AppUser?> build() async {
    if (await _store.token() == null) return null;
    try {
      final res = await _api.get<Map<String, dynamic>>('/auth/me');
      await _store.saveUser(jsonEncode(res.data));
      return AppUser.fromJson(res.data);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await _dropSession();
        return null;
      }
      // Offline or server down: open with the last known user.
      final cached = await _store.user();
      if (cached != null) return AppUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      rethrow;
    }
  }

  /// Throws [ApiException] on failure so the login form can show it.
  Future<void> login({required LoginId id, required String password}) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/login',
      body: {
        id.field: id.value,
        'password': password,
        'device_id': await _store.deviceId(),
        'hardware_id': await _store.hardwareId(),
        'device_name': '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'.trim(),
        'platform': Platform.operatingSystem,
        'app_version': Env.appVersion,
      },
    );
    final user = res.data['user'] as Map<String, dynamic>;
    await _store.saveToken('${res.data['token']}');
    await _store.saveUser(jsonEncode(user));
    state = AsyncData(AppUser.fromJson(user));
    // HO's lists load again, and are kept under this user.
    ref.read(reloadSignalProvider.notifier).bump();
  }

  /// The user signs out: everything kept on the phone for them goes too.
  Future<void> logout() async {
    final account = await _account();
    try {
      await _api.post<dynamic>('/auth/logout');
    } on ApiException {
      // Signing out locally is enough if the server can't be reached.
    }
    await _store.clearSession();
    state = const AsyncData(null);
    if (account == null) return;
    ref.read(pushServiceProvider).stop(account).ignore();
    await ref.read(phoneStoreProvider).clear(account);
  }

  /// The CRM ended the session (expired, or the account or phone was blocked). Loaded data goes, but
  /// check-ins still waiting and unfinished forms stay, so the same user finds them after signing in again.
  Future<void> signedOut() async {
    await _dropSession();
    state = const AsyncData(null);
  }

  Future<void> _dropSession() async {
    final account = await _account();
    await _store.clearSession();
    if (account == null) return;
    ref.read(pushServiceProvider).stop(account).ignore();
    await ref.read(phoneStoreProvider).clearArea(account, PhoneStore.saved);
  }

  Future<String?> _account() async {
    final cached = await _store.user();
    if (cached == null) return null;
    final id = (jsonDecode(cached) as Map<String, dynamic>)['id'];
    return id is num ? _staffAccount(id.toInt()) : null;
  }

  /// The CRM answered `password_change_required`: the router shows the new-password screen.
  void passwordChangeNeeded() {
    final user = state.value;
    if (user == null || user.mustChangePassword) return;
    state = AsyncData(user.withMustChangePassword(true));
  }

  /// The user chose their own password: open the app, with a fresh copy of the user when it can be had.
  Future<void> passwordChanged() async {
    final user = state.value;
    if (user == null) return;
    var next = user.withMustChangePassword(false);
    try {
      final res = await _api.get<Map<String, dynamic>>('/auth/me');
      await _store.saveUser(jsonEncode(res.data));
      next = AppUser.fromJson(res.data);
    } on ApiException {
      // The change itself went through; the user reloads on the next start.
    }
    if (state.value?.id != user.id) return;
    state = AsyncData(next);
    // Lists asked for meanwhile were refused.
    ref.read(reloadSignalProvider.notifier).bump();
  }
}
