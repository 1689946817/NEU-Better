import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/storage/windows_dpapi_file.dart';

Future<void> _webSessionQueue = Future<void>.value();
Future<void> prepareBookingWebSession({
  required String account,
  required Future<String?> Function() readOwner,
  required Future<void> Function(String?) writeOwner,
  required Future<void> Function() clear,
  required Future<void> Function() seed,
  bool Function()? isCurrent,
  bool reseedCurrent = false,
  Future<void> Function()? onAccountReset,
}) {
  if (account.isEmpty) throw ArgumentError('Account required');
  void check() {
    if (!(isCurrent?.call() ?? true)) {
      throw StateError('Web session account changed');
    }
  }

  final task = _webSessionQueue.then((_) async {
    check();
    final same = await readOwner() == account;
    check();
    if (same && !reseedCurrent) return;
    await writeOwner(null);
    check();
    if (!same) {
      await clear();
      check();
      await onAccountReset?.call();
      check();
    }
    await seed();
    check();
    await writeOwner(account);
    if (!(isCurrent?.call() ?? true)) {
      await writeOwner(null);
      throw StateError('Web session account changed');
    }
  });
  _webSessionQueue = task.catchError((Object _) {});
  return task;
}

class BookingWebSessionStorage {
  static const _key = 'booking.webview_owner.v1';
  static const _secure = FlutterSecureStorage();
  static const _desktop = WindowsDpapiFile('booking_webview_owner.dat');
  static const _identityKey = 'booking.identity_unconfirmed.v1';
  static const _identityDesktop = WindowsDpapiFile(
    'booking_identity_guard.dat',
  );
  static Future<String?> readIdentity() => Platform.isWindows
      ? _identityDesktop.read()
      : _secure.read(key: _identityKey).timeout(const Duration(seconds: 3));
  // Called only inside the serialized account-reset transaction.
  static Future<void> resetIdentity() => Platform.isWindows
      ? _identityDesktop.clear()
      : _secure.delete(key: _identityKey).timeout(const Duration(seconds: 3));
  static Future<void> writeIdentity(
    String? account, {
    required bool Function() isCurrent,
  }) {
    final task = _webSessionQueue.then((_) async {
      if (!isCurrent()) throw StateError('Account changed');
      if (account == null) {
        await resetIdentity();
      } else if (Platform.isWindows) {
        await _identityDesktop.save(account);
      } else {
        await _secure
            .write(key: _identityKey, value: account)
            .timeout(const Duration(seconds: 3));
      }
      if (!isCurrent()) throw StateError('Account changed');
    });
    _webSessionQueue = task.catchError((Object _) {});
    return task;
  }

  static Future<String?> read() => Platform.isWindows
      ? _desktop.read()
      : _secure.read(key: _key).timeout(const Duration(seconds: 3));
  static Future<void> write(String? value) async {
    if (Platform.isWindows) {
      if (value == null) {
        await _desktop.clear();
      } else {
        await _desktop.save(value);
      }
    } else {
      if (value == null) {
        await _secure.delete(key: _key).timeout(const Duration(seconds: 3));
      } else {
        await _secure
            .write(key: _key, value: value)
            .timeout(const Duration(seconds: 3));
      }
    }
    if (await read() != value) {
      throw StateError('Web session owner could not be verified');
    }
  }
}
