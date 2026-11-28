import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:pointycastle/digests/sha256.dart';

import 'booking_assistant_store.dart';

String bookingReminderAccount(String account) => SHA256Digest()
    .process(Uint8List.fromList(utf8.encode('neu_booking_reminder:$account')))
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

class BookingReminderPlan {
  const BookingReminderPlan({
    required this.executeAt,
    required this.leadMinutes,
  });
  final DateTime executeAt;
  final int leadMinutes;
  DateTime get remindAt => executeAt.subtract(Duration(minutes: leadMinutes));
  String? validate(DateTime now) {
    if (leadMinutes < 1 || leadMinutes > 1440) return '提前时间须为 1–1440 分钟';
    if (!executeAt.isAfter(now)) return '执行时间已经过去，请调整执行日期与时间';
    return null;
  }

  Map<String, dynamic> toJson() => {
    'executeAt': executeAt.toUtc().toIso8601String(),
    'leadMinutes': leadMinutes,
  };
  factory BookingReminderPlan.fromJson(Map<String, dynamic> j) {
    final at = DateTime.parse(j['executeAt'] as String).toLocal();
    final lead = j['leadMinutes'] as int;
    if (lead < 1 || lead > 1440) {
      throw const FormatException('Invalid reminder lead');
    }
    return BookingReminderPlan(executeAt: at, leadMinutes: lead);
  }
}

abstract interface class BookingReminderPersistence {
  Future<BookingReminderPlan?> read();
  Future<void> write(BookingReminderPlan? plan);
}

class EncryptedBookingReminderStore implements BookingReminderPersistence {
  EncryptedBookingReminderStore(String account)
    : _store = BookingAssistantStore(account, namespace: 'booking_reminder.v1');
  final BookingAssistantStore _store;
  @override
  Future<BookingReminderPlan?> read() async {
    final raw = (await _store.read())?['plan'];
    return raw == null
        ? null
        : BookingReminderPlan.fromJson(Map<String, dynamic>.from(raw as Map));
  }

  @override
  Future<void> write(BookingReminderPlan? plan) =>
      _store.saveDraft({'remember': true, 'plan': plan?.toJson()});
}

class BookingReminderStatus {
  const BookingReminderStatus({
    this.notifications = false,
    this.exact = false,
    this.scheduledAt = 0,
    this.desktop = false,
  });
  final bool notifications, exact, desktop;
  final int scheduledAt;
  factory BookingReminderStatus.fromMap(Map<dynamic, dynamic>? j) =>
      BookingReminderStatus(
        notifications: j?['notifications'] == true,
        exact: j?['exact'] == true,
        scheduledAt: (j?['scheduledAt'] as num?)?.toInt() ?? 0,
      );
  String get description => desktop
      ? '仅在电脑应用运行时提醒'
      : !notifications
      ? '通知未开启，暂时无法提醒'
      : !exact
      ? '已使用系统非精确定时，提醒可能延迟'
      : '通知与精确定时权限已开启';
}

/// One current dated plan per account. Only generic alarm metadata reaches native code.
class BookingReminders {
  BookingReminders({
    this.channel = const MethodChannel('neu_better/booking_reminders'),
    bool? android,
    bool? windows,
    DateTime Function()? clock,
    BookingReminderPersistence Function(String)? repositoryFor,
  }) : _android = android ?? Platform.isAndroid,
       _windows = windows ?? Platform.isWindows,
       _clock = clock ?? DateTime.now,
       _repositoryFor = repositoryFor ?? EncryptedBookingReminderStore.new {
    if (_android) {
      channel.setMethodCallHandler((call) async {
        if (call.method == 'openReminder') openSignal.value++;
      });
    }
  }
  static final instance = BookingReminders();
  final MethodChannel channel;
  final bool _android, _windows;
  final DateTime Function() _clock;
  final BookingReminderPersistence Function(String) _repositoryFor;
  final openSignal = ValueNotifier<int>(0);
  String? _active, _desktopPending;
  int _generation = 0;
  Timer? _timer;
  DateTime? _timerAt;
  Future<void> _tail = Future<void>.value();
  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _tail.catchError((_) {}).then((_) => action());
    _tail = next.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return next;
  }

  Future<BookingReminderPlan?> read(String account) =>
      _repositoryFor(account).read();
  Future<void> activate(String account) {
    final generation = ++_generation;
    _active = account;
    _timer?.cancel();
    _timerAt = null;
    return _serial(() async {
      if (generation != _generation) return;
      if (_android) {
        await channel.invokeMethod('activate', bookingReminderAccount(account));
      }
      final plan = await read(account);
      if (generation != _generation) return;
      if (plan != null && plan.validate(_clock()) == null) {
        await _schedule(account, plan);
      } else if (_android) {
        await channel.invokeMethod('cancel');
      }
    });
  }

  Future<void> deactivate() {
    ++_generation;
    _active = null;
    _timer?.cancel();
    _timerAt = null;
    _desktopPending = null;
    return _android
        ? channel.invokeMethod<void>('activate', '')
        : Future<void>.value();
  }

  Future<BookingReminderStatus> save(String account, BookingReminderPlan plan) {
    final generation = _generation;
    final error = plan.validate(_clock());
    if (error != null) return Future.error(ArgumentError(error));
    return _serial(() async {
      if (_active != account || generation != _generation) {
        throw StateError('登录账号已变化，请重新打开');
      }
      final repository = _repositoryFor(account);
      final previous = await repository.read();
      // The platform registers the replacement before retiring the old alarm.
      await _schedule(account, plan);
      try {
        if (_active != account || generation != _generation) {
          throw StateError('登录账号已变化，请重新打开');
        }
        await repository.write(plan);
      } catch (_) {
        if (_active == account && generation == _generation) {
          if (previous != null && previous.validate(_clock()) == null) {
            await _schedule(account, previous);
          } else if (_android) {
            await channel.invokeMethod('cancel');
          } else {
            _timer?.cancel();
            _timerAt = null;
          }
        }
        rethrow;
      }
      return status();
    });
  }

  Future<void> _schedule(String account, BookingReminderPlan plan) async {
    if (!plan.remindAt.isAfter(_clock())) {
      if (_android) await channel.invokeMethod('cancel');
      _timer?.cancel();
      _timerAt = null;
      return;
    }
    if (_android) {
      await channel.invokeMethod('schedule', {
        'account': bookingReminderAccount(account),
        'at': plan.remindAt.millisecondsSinceEpoch,
      });
    } else if (_windows) {
      _timer?.cancel();
      _timerAt = plan.remindAt;
      _timer = Timer(plan.remindAt.difference(_clock()), () async {
        _timerAt = null;
        if (_active != account) return;
        final notification = LocalNotification(
          title: '预约准备提醒',
          body: '请打开预约页，确认计划并开启助手等待。',
        );
        notification.onClick = () {
          _desktopPending = bookingReminderAccount(account);
          openSignal.value++;
        };
        try {
          await notification.show();
        } catch (_) {
          /* Application UI also shows plan status. */
        }
      });
    }
  }

  Future<void> cancel(String account) => _serial(() async {
    await _repositoryFor(account).write(null);
    if (_active == account) {
      _timer?.cancel();
      _timerAt = null;
      if (_android) await channel.invokeMethod('cancel');
    }
  });
  Future<BookingReminderStatus> status() async {
    if (_android) {
      return BookingReminderStatus.fromMap(
        await channel.invokeMapMethod('status'),
      );
    }
    return BookingReminderStatus(
      notifications: _windows,
      exact: false,
      desktop: _windows,
      scheduledAt: _timerAt?.millisecondsSinceEpoch ?? 0,
    );
  }

  Future<void> settings({bool exact = false}) async {
    if (_android) {
      await channel.invokeMethod(
        exact ? 'exactSettings' : 'notificationSettings',
      );
    }
  }

  Future<bool> consumeFor(String account) async {
    final String? pending;
    if (_android) {
      pending = await channel.invokeMethod<String>('consume');
    } else {
      pending = _desktopPending;
      _desktopPending = null;
    }
    return pending != null &&
        pending == bookingReminderAccount(account) &&
        _active == account;
  }
}
