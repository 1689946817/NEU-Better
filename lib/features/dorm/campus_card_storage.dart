import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';

import '../../core/network/campus_card_client.dart';
import '../../core/storage/windows_dpapi_file.dart';

/// One captured account per instance: asynchronous writes cannot follow an
/// account switch into another account's storage.
class CampusCardStorage implements Storage {
  CampusCardStorage(String account, {this.readValue, this.writeValue})
    : account = account {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(account)) {
      throw ArgumentError('Invalid account');
    }
  }
  final String account;
  final Future<String?> Function()? readValue;
  final Future<void> Function(String)? writeValue;
  static const secure = FlutterSecureStorage();
  String get key => 'campus_card.v1.$account';
  WindowsDpapiFile get desktop => WindowsDpapiFile('campus_card_$account.dat');
  Map<String, dynamic>? _data;
  static final Map<String, Future<void>> _writes = {};
  Future<void> mutate(void Function(Map<String, dynamic>) update) async {
    final previous = _writes[account] ?? Future<void>.value();
    final task = previous.catchError((Object _) {}).then((_) async {
      reload();
      update(await load());
      await flush();
    });
    _writes[account] = task;
    try {
      await task;
    } finally {
      if (identical(_writes[account], task)) _writes.remove(account);
    }
  }

  Future<Map<String, dynamic>> load() async {
    if (_data != null) return _data!;
    final raw = readValue != null
        ? await readValue!()
        : Platform.isWindows
        ? await desktop.read()
        : await secure.read(key: key);
    if (raw != null) {
      try {
        final value = jsonDecode(raw);
        if (value is Map &&
            value['owner'] == account &&
            value['cookies'] is Map) {
          return _data = Map<String, dynamic>.from(value);
        }
      } catch (_) {}
    }
    return _data = {'owner': account, 'cookies': <String, dynamic>{}};
  }

  Future<void> flush() async {
    final raw = jsonEncode(await load());
    if (writeValue != null) {
      await writeValue!(raw);
    } else if (Platform.isWindows) {
      await desktop.save(raw);
      if (await desktop.read() != raw) {
        throw StateError('Encrypted campus card storage could not be verified');
      }
    } else {
      await secure.write(key: key, value: raw);
    }
  }

  void reload() {
    _data = null;
  }

  Future<CampusCardBalance?> reading() async {
    try {
      final value = (await load())['reading'];
      return value is Map ? CampusCardBalance.fromJson(value) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveReading(CampusCardBalance reading) async {
    await mutate((data) => data['reading'] = reading.toJson());
  }

  @override
  Future<void> init(bool persistSession, bool ignoreExpires) async {
    await load();
  }

  @override
  Future<String?> read(String key) async =>
      (await load())['cookies'][key] as String?;
  @override
  Future<void> write(String key, String value) async {
    await mutate((data) => data['cookies'][key] = value);
  }

  @override
  Future<void> delete(String key) async {
    await mutate((data) => data['cookies'].remove(key));
  }

  @override
  Future<void> deleteAll(List<String> keys) async {
    await mutate((data) {
      for (final key in keys) {
        data['cookies'].remove(key);
      }
    });
  }
}

/// Android exposes only this fixed third-party query origin; no arbitrary URL,
/// CAS cookies, or account credentials can be requested through the channel.
Future<bool> captureCampusCardServiceCookies(
  CampusCardStorage storage, {
  bool Function()? isCurrent,
}) async {
  final raw = await const MethodChannel('neu_better/campus_card')
      .invokeMethod<String>('readServiceCookies');
  if (!(isCurrent?.call() ?? true)) return false;
  final cookies = <Cookie>[];
  for (final part in (raw ?? '').split(';')) {
    final index = part.indexOf('=');
    if (index <= 0) continue;
    final name = part.substring(0, index).trim();
    if (name == 'CASTGC' ||
        name == 'CASPRIVACY' ||
        part.substring(index + 1).trim().isEmpty) {
      continue;
    }
    cookies.add(
      Cookie(name, part.substring(index + 1).trim())
        ..path = '/ecardh5'
        ..secure = true
        ..httpOnly = true,
    );
  }
  if (cookies.isNotEmpty && (isCurrent?.call() ?? true)) {
    await PersistCookieJar(storage: storage).saveFromResponse(
      Uri.parse('https://ecardh5.17wanxiao.com/ecardh5/bootcallback'),
      cookies,
    );
    return isCurrent?.call() ?? true;
  }
  return false;
}
