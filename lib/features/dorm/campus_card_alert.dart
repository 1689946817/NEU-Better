import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:pointycastle/digests/sha256.dart';

import '../../core/network/campus_card_client.dart';
import 'campus_card_service.dart';

String campusCardOwner(String account) => SHA256Digest()
    .process(Uint8List.fromList(utf8.encode('neu_campus_card:$account')))
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

abstract final class CampusCardAlerts {
  static const channel = MethodChannel('neu_better/campus_card_alerts');
  static final ValueNotifier<int> openSignal = ValueNotifier(0);
  static final ValueNotifier<int> cardViewSignal = ValueNotifier(0);
  static String? _cardViewOwner;
  static void requestCardView(String account) {
    _cardViewOwner = campusCardOwner(account);
    cardViewSignal.value++;
  }
  static bool cardViewRequested(String account) =>
      _cardViewOwner == campusCardOwner(account);
  static void acknowledgeCardView(String account) {
    if (cardViewRequested(account)) _cardViewOwner = null;
  }
  static Future<void> checkForeground(BuildContext context, CampusCardService service,
      {VoidCallback? onView}) async {
    await service.dailyCheck();
    if (context.mounted && service.active) {
      await showPending(context, service, onView: onView);
    }
  }
  static String? _pending;
  static bool _installed = false;
  static CampusCardBalance? pendingInApp;
  static String? _pendingOwner;
  static bool _pendingTest = false;
  static String? _active;
  static int _generation = 0;
  static Future<void> _tail = Future<void>.value();
  static Future<void> _activateNative(String owner, int generation) {
    final next = _tail.catchError((_) {}).then((_) async {
      if (generation != _generation) return;
      if (Platform.isAndroid) await channel.invokeMethod('activate', owner);
    });
    _tail = next;
    return next;
  }

  static Future<void> activate(String account) async {
    final owner = campusCardOwner(account);
    _active = owner;
    final generation = ++_generation;
    if (!_installed) {
      _installed = true;
      channel.setMethodCallHandler((call) async {
        if (call.method == 'open') {
          _pending = call.arguments as String?;
          openSignal.value++;
        }
      });
    }
    await _activateNative(owner, generation);
  }

  static void deactivate() {
    pendingInApp = null;
    _pendingOwner = null;
    _cardViewOwner = null;
    _pending = null;
    _active = null;
    final generation = ++_generation;
    _activateNative('', generation).catchError((_) {});
  }

  static Future<bool> consume(String account) async {
    final pending = Platform.isAndroid
        ? await channel.invokeMethod<String>('consume')
        : _pending;
    _pending = null;
    return pending == campusCardOwner(account) && _active == pending;
  }

  static Future<String> status() async {
    if (Platform.isAndroid) {
      try {
        return await channel.invokeMethod<bool>('status') == true
            ? '系统通知已开启'
            : '系统通知未开启，应用内仍会提醒';
      } catch (_) {
        return '无法读取系统通知权限';
      }
    }
    return Platform.isWindows ? '电脑应用运行时可提醒' : '仅支持应用内提醒';
  }

  static Future<void> settings() async {
    if (Platform.isAndroid) await channel.invokeMethod('settings');
  }

  static Future<void> present(
    BuildContext context,
    CampusCardService service,
    CampusCardBalance reading, {
    bool test = false,
    VoidCallback? onView,
  }) async {
    if (!service.active || !service.notificationsEnabled()) return;
    final owner = campusCardOwner(service.session.studentId);
    pendingInApp = reading;
    _pendingOwner = owner;
    _pendingTest = test;
    final body = test
        ? '这是一条校园卡余额测试通知'
        : '可消费余额 ¥${reading.balance.toStringAsFixed(2)}，请及时充值（不含待领取金额）';
    try {
      if (Platform.isAndroid) {
        await channel.invokeMethod('show', {
          'owner': owner,
          'body': body,
          'test': test,
        });
      } else if (Platform.isWindows) {
        final notification = LocalNotification(
          title: test ? '校园卡测试提醒' : '校园卡余额不足',
          body: body,
        );
        notification.onClick = () {
          if (service.active) {
            _pending = owner;
            openSignal.value++;
          }
        };
        await notification.show();
      }
    } catch (_) {
      /* Keep the in-app reminder pending if OS delivery is unavailable. */
    }
    if (!context.mounted ||
        !service.active ||
        !service.notificationsEnabled()) {
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    await showPending(context, service, onView: onView, test: test);
  }

  static Future<void> showPending(
    BuildContext context,
    CampusCardService service, {
    VoidCallback? onView,
    bool test = false,
  }) async {
    var reading = pendingInApp;
    final capturedReading = reading;
    test = _pendingTest;
    if (reading == null ||
        _pendingOwner != campusCardOwner(service.session.studentId) ||
        !service.active ||
        !service.notificationsEnabled() ||
        !context.mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (!test) {
      CampusCardAlertPrefs prefs;
      try {
        prefs = await service.loadPrefs();
      } catch (_) {
        return; // Keep pending until current preferences can be checked safely.
      }
      if (!context.mounted || !service.active ||
          !service.notificationsEnabled() ||
          _pendingOwner != campusCardOwner(service.session.studentId) ||
          !identical(pendingInApp, capturedReading) || _pendingTest != test ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      reading = service.fresh ?? reading;
      if (!prefs.enabled || reading.balance > prefs.thresholdCents / 100) {
        pendingInApp = null;
        _pendingOwner = null;
        return;
      }
    }
    pendingInApp = null;
    _pendingOwner = null;
    final displayReading = reading;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(test ? '校园卡测试提醒' : '校园卡余额不足'),
        content: Text(
          '可消费余额 ¥${displayReading.balance.toStringAsFixed(2)}\n待领取金额不计入可消费余额。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('知道了'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialog);
              onView?.call();
            },
            child: const Text('查看校园卡'),
          ),
        ],
      ),
    );
  }
}
