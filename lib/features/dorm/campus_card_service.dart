import '../../core/auth/service_connection.dart';

import 'package:flutter/foundation.dart';
import 'package:cookie_jar/cookie_jar.dart';

import '../../core/auth/auth_session.dart';
import '../../core/network/campus_card_client.dart';
import 'campus_card_storage.dart';

class CampusCardAlertPrefs {
  const CampusCardAlertPrefs({
    this.enabled = true,
    this.thresholdCents = 2000,
    this.checkedDay,
    this.warnedDay,
  });
  final bool enabled;
  final int thresholdCents;
  final String? checkedDay, warnedDay;
  static int parseCents(String value) {
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(value.trim())) {
      throw const FormatException('请输入非负金额，最多两位小数');
    }
    final parts = value.trim().split('.');
    final cents = int.tryParse(parts[0]);
    if (cents == null || cents > 1000000000) {
      throw const FormatException('金额过大');
    }
    return cents * 100 +
        (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
  }

  factory CampusCardAlertPrefs.fromMap(dynamic raw) {
    if (raw is! Map) return const CampusCardAlertPrefs();
    final cents = raw['thresholdCents'];
    return CampusCardAlertPrefs(
      enabled: raw['enabled'] != false,
      thresholdCents: cents is int && cents >= 0 ? cents : 2000,
      checkedDay: raw['checkedDay'] as String?,
      warnedDay: raw['warnedDay'] as String?,
    );
  }
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'thresholdCents': thresholdCents,
    'checkedDay': checkedDay,
    'warnedDay': warnedDay,
  };
}

/// One instance per authenticated session, never reused across logout/login.
class CampusCardService {
  CampusCardService({
    required this.session,
    CampusCardStorage? store,
    CampusCardClient? client,
    DateTime Function()? clock,
    bool Function()? isCurrent,
    this.onWarning,
  }) : store = store ?? CampusCardStorage(session.studentId),
       _clock = clock ?? DateTime.now,
       _current = isCurrent ?? (() => true) {
    _customClient = client != null;
    this.client =
        client ?? CampusCardClient(jar: PersistCookieJar(storage: this.store));
  }
  static CampusCardService? _shared;
  static CampusCardService shared(
    AuthSession session, {
    required bool Function() isCurrent,
  }) {
    if (!identical(_shared?.session, session)) {
      _shared?.invalidate();
      _shared = CampusCardService(session: session, isCurrent: isCurrent);
    }
    _shared!._current = isCurrent;
    return _shared!;
  }

  static void deactivate() {
    _shared?.invalidate();
    _shared = null;
  }

  final AuthSession session;
  ServiceConnections get connections => ServiceConnections.forSession(session);
  final CampusCardStorage store;
  late CampusCardClient client;
  late final bool _customClient;
  void reloadCookies() {
    if (!_customClient && _flight == null) {
      store.reload();
      client = CampusCardClient(jar: PersistCookieJar(storage: store));
    }
  }

  final DateTime Function() _clock;
  bool Function() _current;
  final ValueNotifier<int> _changed = ValueNotifier(0);
  ValueListenable<int> get changed => _changed;
  Future<void> Function(CampusCardBalance)? onWarning;
  bool Function() notificationsEnabled = () => true;
  Future<CampusCardBalance>? _flight;
  bool _valid = true;
  int _prefsRevision = 0;
  Object? persistenceError;
  CampusCardBalance? fresh;
  bool get active => _valid && _current();
  void invalidate() {
    _valid = false;
    onWarning = null;
  }

  void _check() {
    if (!active) throw StateError('登录账号已变化');
  }

  String get today {
    final n = _clock().toLocal();
    return '${n.year}-${n.month}-${n.day}';
  }

  Future<CampusCardAlertPrefs> loadPrefs() async {
    store.reload();
    return CampusCardAlertPrefs.fromMap((await store.load())['alert']);
  }

  Future<void> savePrefs(CampusCardAlertPrefs prefs) async {
    _check();
    _prefsRevision++;
    await store.mutate((data) {
      _check();
      final old = CampusCardAlertPrefs.fromMap(data['alert']);
      data['alert'] = CampusCardAlertPrefs(
        enabled: prefs.enabled,
        thresholdCents: prefs.thresholdCents,
        checkedDay: old.checkedDay,
        warnedDay: old.warnedDay,
      ).toJson();
    });
    _check();
    _changed.value++;
    if (prefs.enabled) {
      final existing = _flight;
      if (existing != null) {
        try {
          await existing;
        } catch (_) {}
      }
      _check();
      // Saving preferences succeeded independently of connectivity.
      try {
        await queryNow();
      } catch (_) {}
    }
  }

  Future<CampusCardBalance> queryNow({bool retryConnection = false}) {
    _check();
    if (_flight != null) return _flight!;
    if (!retryConnection &&
        connections[ConnectedService.campusCard].phase ==
            ConnectionPhase.loginRequired) {
      return Future.error(
        const CampusCardException('请完成校园卡官方登录', loginRequired: true),
      );
    }
    final attempt = connections.begin(ConnectedService.campusCard);
    return _flight ??= _query(attempt)
        .catchError((Object error) {
          if (active) fresh = null;
          if (active) {
            connections.updateIfCurrent(
              ConnectedService.campusCard,
              attempt,
              error is CampusCardException && error.loginRequired
                  ? ConnectionPhase.loginRequired
                  : ConnectionPhase.unavailable,
              detail: error is CampusCardException && error.accountMismatch
                  ? '请使用当前学校账号登录官方校园卡；未保存其他账号数据。'
                  : error is CampusCardException && error.loginRequired
                  ? '官方校园卡需要重新确认登录。已有余额和提醒设置已保留。'
                  : '请检查网络后重试；不会清除上次余额。',
            );
          }
          throw error;
        })
        .whenComplete(() => _flight = null);
  }

  Future<CampusCardBalance> queryAfterLogin() async {
    final pending = _flight;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
    }
    _check();
    reloadCookies();
    return queryNow(retryConnection: true);
  }

  Future<CampusCardBalance> _query(int attempt) async {
    final revision = _prefsRevision;
    final result = await client.query(session);
    _check();
    if (!result.balance.isFinite) throw const FormatException('校园卡余额格式无法识别');
    connections.updateIfCurrent(
      ConnectedService.campusCard,
      attempt,
      ConnectionPhase.connected,
    );
    fresh = result;
    persistenceError = null;
    bool warn = false;
    try {
      await store.mutate((data) {
        _check();
        final prefs = CampusCardAlertPrefs.fromMap(data['alert']);
        warn =
            revision == _prefsRevision &&
            onWarning != null &&
            prefs.enabled &&
            notificationsEnabled() &&
            result.balance <= prefs.thresholdCents / 100 &&
            prefs.warnedDay != today;
        data['reading'] = result.toJson();
        data['alert'] = CampusCardAlertPrefs(
          enabled: prefs.enabled,
          thresholdCents: prefs.thresholdCents,
          checkedDay: today,
          warnedDay: warn ? today : prefs.warnedDay,
        ).toJson();
      });
    } catch (e) {
      persistenceError = e;
      warn = false;
    }
    _check();
    _changed.value++;
    if (warn) {
      try {
        await onWarning?.call(result);
      } catch (_) {
        /* Presentation cannot turn a successful fresh query into failure. */
      }
    }
    return result;
  }

  Future<void> dailyCheck() async {
    try {
      _check();
      final prefs = await loadPrefs();
      _check();
      if (prefs.checkedDay != today) await queryNow();
    } catch (_) {
      /* A failed check remains retryable on a later open/manual refresh. */
    }
  }
}
