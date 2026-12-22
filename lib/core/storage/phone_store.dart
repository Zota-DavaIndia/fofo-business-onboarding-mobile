import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Something kept on the phone, and when it was kept.
typedef Saved = ({DateTime at, Object? data});

/// What the app keeps on the phone for working without a network: the last loaded data, check-ins waiting
/// to be sent and unfinished forms. Plain JSON files in the app's private folder, one folder per account,
/// so two people signing in on one phone never see each other's. Tokens stay in the secure store; passwords,
/// codes and ID numbers are never written here.
class PhoneStore {
  PhoneStore([Future<Directory> Function()? base]) : _base = base ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _base;
  String? _root;

  static const saved = 'saved';
  static const drafts = 'drafts';
  static const queue = 'queue';
  static const route = 'route';
  static const _files = 'files';

  /// How many loaded lists and records are kept per account; the oldest go first.
  static const maxSaved = 300;

  Future<String> _folder(String account, String area) async {
    final root = _root ??= '${(await _base()).path}/accounts';
    return '$root/${Uri.encodeComponent(account)}/$area';
  }

  static String _name(String key) => '${Uri.encodeComponent(key)}.json';

  /// Null when there is nothing, or it can't be read.
  Future<Saved?> read(String account, String area, String key) async {
    try {
      return _decode(File('${await _folder(account, area)}/${_name(key)}'));
    } catch (_) {
      return null;
    }
  }

  static Saved? _decode(File f) {
    if (!f.existsSync()) return null;
    final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    return (at: DateTime.parse('${j['at']}').toLocal(), data: j['data']);
  }

  /// Everything in one area, oldest first. A broken file is skipped.
  Future<List<Saved>> all(String account, String area) async {
    try {
      final dir = Directory(await _folder(account, area));
      if (!dir.existsSync()) return const [];
      final out = <Saved>[];
      for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
        try {
          if (_decode(f) case final s?) out.add(s);
        } catch (_) {}
      }
      return out..sort((a, b) => a.at.compareTo(b.at));
    } catch (_) {
      return const [];
    }
  }

  /// Throws when the phone can't keep it (full, or no storage).
  Future<void> write(String account, String area, String key, Object? data) async {
    final folder = await _folder(account, area);
    Directory(folder).createSync(recursive: true);
    final f = File('$folder/${_name(key)}');
    // Written beside the old copy and swapped in, so the app being closed halfway never leaves half a file.
    File('${f.path}.new')
      ..writeAsStringSync(jsonEncode({'at': clock.now().toUtc().toIso8601String(), 'data': data}), flush: true)
      ..renameSync(f.path);
    if (area == saved) _trim(Directory(folder));
  }

  static void _trim(Directory dir) {
    final files = dir.listSync().whereType<File>().toList();
    if (files.length <= maxSaved) return;
    files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
    for (final f in files.take(files.length - maxSaved)) {
      f.deleteSync();
    }
  }

  Future<void> remove(String account, String area, String key) async {
    try {
      final f = File('${await _folder(account, area)}/${_name(key)}');
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  /// Copies a photo or PDF in, since the camera's own copy can be cleared by the phone. Returns its new path.
  Future<String> keepFile(String account, String path, {required String prefix}) async {
    final folder = await _folder(account, _files);
    Directory(folder).createSync(recursive: true);
    final dot = path.lastIndexOf('.');
    final ext = dot > path.lastIndexOf('/') ? path.substring(dot) : '';
    final to = '$folder/${Uri.encodeComponent(prefix)}-${clock.now().microsecondsSinceEpoch}$ext';
    File(path).copySync(to);
    return to;
  }

  /// The name to remember a kept file by (the folder's own path can change when the app is updated).
  /// Null for a file that isn't kept here.
  static String? keptName(String? path) {
    if (path == null || !path.contains('/accounts/') || !path.contains('/$_files/')) return null;
    return path.split('/').last;
  }

  /// The path of a kept file, or null when it's gone.
  Future<String?> keptPath(String account, String name) async {
    try {
      final path = '${await _folder(account, _files)}/$name';
      return File(path).existsSync() ? path : null;
    } catch (_) {
      return null;
    }
  }

  /// Drops the kept files saved under [prefix].
  Future<void> removeFiles(String account, {required String prefix}) async {
    try {
      final dir = Directory(await _folder(account, _files));
      if (!dir.existsSync()) return;
      final start = '${Uri.encodeComponent(prefix)}-';
      for (final f in dir.listSync().whereType<File>()) {
        if (f.path.split('/').last.startsWith(start)) f.deleteSync();
      }
    } catch (_) {}
  }

  /// Sign-out: removes everything kept for the account.
  Future<void> clear(String account) async {
    for (final area in const [saved, drafts, queue, route, _files]) {
      await clearArea(account, area);
    }
  }

  Future<void> clearArea(String account, String area) async {
    try {
      final dir = Directory(await _folder(account, area));
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } catch (_) {}
  }
}

final phoneStoreProvider = Provider<PhoneStore>((ref) => PhoneStore());

/// Bumped when the network is back: everything loaded through `loadOrSaved` loads again.
class ReloadSignal extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final reloadSignalProvider = NotifierProvider<ReloadSignal, int>(ReloadSignal.new);
