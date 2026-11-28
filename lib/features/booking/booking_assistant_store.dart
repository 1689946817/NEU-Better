import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/storage/account_scope.dart';
import '../../core/storage/windows_dpapi_file.dart';

/// Explicit account key; never persist an armed task or its one-time consent.
class BookingAssistantStore {
  BookingAssistantStore(
    String account, {
    String namespace = 'booking_assistant.v1',
  }) : key = AccountScope.scopedName(namespace, account: account);
  final String key;
  static const _secure = FlutterSecureStorage();
  Future<Map<String, dynamic>?> read() async {
    final raw = Platform.isWindows
        ? await WindowsDpapiFile('$key.dat').read()
        : await _secure.read(key: key).timeout(const Duration(seconds: 3));
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  static final _revisions = <String, int>{};
  static final _pending = <String, Future<void>>{};
  Future<void> saveDraft(Map<String, dynamic> draft) {
    final revision = (_revisions[key] ?? 0) + 1;
    _revisions[key] = revision;
    final value = jsonEncode(draft);
    final previous = _pending[key] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) async {
      if (_revisions[key] != revision) return;
      if (draft['remember'] != true) {
        await clear();
        return;
      }
      if (Platform.isWindows) {
        await WindowsDpapiFile('$key.dat').save(value);
        if (await WindowsDpapiFile('$key.dat').read() != value) {
          throw StateError('Draft save failed');
        }
      } else {
        await _secure
            .write(key: key, value: value)
            .timeout(const Duration(seconds: 3));
      }
    });
    _pending[key] = next;
    return next;
  }

  Future<void> clear() async {
    if (Platform.isWindows) {
      await WindowsDpapiFile('$key.dat').clear();
      if (await WindowsDpapiFile('$key.dat').read() != null) {
        throw StateError('Draft clear failed');
      }
    } else {
      await _secure.delete(key: key).timeout(const Duration(seconds: 3));
    }
  }
}
