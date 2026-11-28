import '../../core/auth/service_account_guard.dart';
import '../../core/auth/service_connection.dart';
import '../auth/service_connection_notice.dart';
import 'booking_retry.dart';
import 'booking_reminder.dart';

import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';

import '../../app/theme/app_theme.dart';
import 'booking_assistant_model.dart';
import 'booking_assistant_store.dart';
import 'booking_draft_cache.dart';
import 'booking_assistant_settings.dart';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_windows/webview_flutter_windows.dart'
    as desktop;

import '../../core/auth/auth_session.dart';
import 'booking_config.dart';
import 'booking_web_session.dart';
import 'payment_navigation.dart';

/// Availability, companion validation and submission belong to the official form.
class BookingPage extends ConsumerStatefulWidget {
  const BookingPage({
    super.key,
    required this.session,
    this.service = BookingService.badminton,
    this.connectOnly = false,
  });
  final AuthSession session;
  final BookingService service;
  final bool connectOnly;
  @override
  ConsumerState<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends ConsumerState<BookingPage>
    with WidgetsBindingObserver {
  bool get active {
    if (!mounted) return false;
    final auth = ref.read(authControllerProvider);
    return auth is AuthAuthenticated && identical(auth.session, widget.session);
  }

  void checkActive() {
    if (!active) throw StateError('Booking account changed');
  }

  final _payment = PaymentNavigation();
  static const _paymentChannel = MethodChannel('neu_better/payment');
  void _paymentProblem(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Uri get _entry => widget.service.entry;
  bool get _isShuttle => widget.service == BookingService.shuttle;
  WebViewController? _mobile;
  desktop.WebviewController? _windows;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  bool _loading = true;
  bool _initializing = false;
  String? _error;
  Timer? _timeout;
  int _connectionEpoch = 0;
  String? _desktopUrl;
  bool _returnToEntryAfterLogin = false;
  bool get _manualLoginNeedsIdentity => connections.bookingIdentityUnconfirmed;
  set _manualLoginNeedsIdentity(bool value) =>
      connections.bookingIdentityUnconfirmed = value;
  bool _matchedIdentity = false;
  Future<void> _resetIdentity() async {
    await BookingWebSessionStorage.resetIdentity();
    if (active) _manualLoginNeedsIdentity = false;
  }

  Future<void> _restoreIdentity() async {
    try {
      final blocked = await BookingWebSessionStorage.readIdentity();
      if (active && blocked == widget.session.studentId) {
        _manualLoginNeedsIdentity = true;
      }
    } catch (_) {
      if (active) _manualLoginNeedsIdentity = true;
      rethrow;
    }
  }

  String? _accountGuardNonce;
  void _accountGuardMessage(String raw) {
    if (!active || _accountGuardNonce == null) return;
    try {
      final data = jsonDecode(raw);
      if (data is! Map || data['nonce'] != _accountGuardNonce) return;
      _manualLoginNeedsIdentity = data['status'] != 'matched';
      _matchedIdentity = !_manualLoginNeedsIdentity;
      if (_manualLoginNeedsIdentity) {
        if (_armed) _stopAssistant('请使用当前学校账号完成官方登录后重新开启助手');
        _paymentProblem('请使用与 NEU-Better 相同的学校账号登录；未发送其他账号的登录请求。');
      }
    } catch (_) {}
  }

  late ServiceConnection _initialConnection;
  int? _connectionAttempt;
  ServiceConnections get connections =>
      ServiceConnections.forSession(widget.session);
  void _connectionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _observeConnection(String url) async {
    if (!isBookingConnectionUrl(url)) return;
    final epoch = _connectionEpoch;
    try {
      const probe =
          r'''JSON.stringify({login:!!document.querySelector('input[type="password"]'),business: !!(Array.isArray(window.deviceList) && typeof window.submitOrder === 'function') || !!document.getElementById('select_list') || !!document.getElementById('user_name')})''';
      dynamic raw = Platform.isWindows
          ? await _windows?.executeScript(probe)
          : await _mobile?.runJavaScriptReturningResult(probe);
      if (!active || epoch != _connectionEpoch) return;
      final current = Platform.isWindows
          ? _desktopUrl
          : await _mobile?.currentUrl();
      if (!active || epoch != _connectionEpoch || current != url) return;
      if (raw is String) raw = jsonDecode(raw);
      if (raw is String) raw = jsonDecode(raw);
      if (raw is! Map) return;
      var phase = bookingPagePhase(
        url,
        loginForm: raw['login'] == true,
        businessContent: raw['business'] == true,
      );
      if (phase == null) {
        if (connections[ConnectedService.booking].phase ==
            ConnectionPhase.connecting) {
          connections.update(
            ConnectedService.booking,
            ConnectionPhase.unverified,
            detail: '官方页面已打开，尚未确认连接。未开放或页面变化时请以官方页面为准。',
          );
        }
        return;
      }
      if (phase == ConnectionPhase.loginRequired) {
        _manualLoginNeedsIdentity = true;
        _matchedIdentity = false;
        await BookingWebSessionStorage.writeIdentity(
          widget.session.studentId,
          isCurrent: () => active && epoch == _connectionEpoch,
        );
        final guard = await serviceAccountGuard(widget.session.studentId);
        if (!active || epoch != _connectionEpoch) return;
        _accountGuardNonce = guard.nonce;
        if (Platform.isWindows) {
          await _windows?.executeScript(guard.source);
        } else {
          await _mobile?.runJavaScript(guard.source);
        }
      } else if (phase == ConnectionPhase.connected &&
          _manualLoginNeedsIdentity) {
        phase = ConnectionPhase.unavailable;
      }
      if (phase == ConnectionPhase.connected && _matchedIdentity) {
        _manualLoginNeedsIdentity = true;
        await BookingWebSessionStorage.writeIdentity(
          null,
          isCurrent: () => active && epoch == _connectionEpoch,
        );
        if (!active || epoch != _connectionEpoch) return;
        _manualLoginNeedsIdentity = false;
        _matchedIdentity = false;
      }
      connections.update(
        ConnectedService.booking,
        phase,
        detail: phase == ConnectionPhase.loginRequired
            ? '请使用当前学校账号完成官方登录。人员、预设与提醒计划已保留。'
            : _manualLoginNeedsIdentity
            ? '官方账号尚未核对。请在设置中退出并重新登录当前学校账号，再打开预约；已保存设置不会删除。'
            : null,
      );
      if (phase == ConnectionPhase.loginRequired) {
        _returnToEntryAfterLogin = true;
        if (_armed) _stopAssistant('请完成官方登录，随后手动重新开启助手');
      } else if (phase == ConnectionPhase.connected) {
        if (widget.connectOnly) {
          if (!mounted) return;
          Navigator.of(context).pop(true);
          return;
        }
        if (_returnToEntryAfterLogin) {
          _returnToEntryAfterLogin = false;
          if (Uri.tryParse(url)?.path != _entry.path) await _open(_entry);
        }
      }
    } catch (_) {
      // An unreadable page is not evidence of expired authentication.
    }
  }

  BookingPlan? _plan;
  BookingAttemptGate? _gate;
  Timer? _assistantTimer;
  DateTime? _nextRefresh, _deadline;
  String _assistantText = '';
  String _token = '';
  bool _waitingForPage = false, _submitted = false, _fillOnly = false;
  int _refreshes = 0;
  static const _screen = MethodChannel('neu_better/booking_screen');

  bool _configuring = false;
  bool _foreground = true;

  bool get _armed => _gate?.active == true;

  Future<void> _keepAwake(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _screen.invokeMethod<void>('keepAwake', enabled);
    } catch (_) {
      if (enabled) _stopAssistant('无法保持屏幕常亮，请重新打开应用后重试');
    }
  }

  Future<void> _configureAssistant() async {
    if (!widget.service.supportsAssistant || _configuring || _armed) return;
    setState(() => _configuring = true);
    try {
      await _openAssistantSettings();
    } finally {
      if (mounted) setState(() => _configuring = false);
    }
  }

  Future<void> _openAssistantSettings() async {
    if (!Platform.isAndroid && !Platform.isWindows) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('定时助手首版支持 Android，电脑端仍可使用官方预约页')),
      );
      return;
    }
    final draftGeneration = BookingDraftCache.generation;
    final store = BookingAssistantStore(widget.session.studentId);
    bool draftReadFailed = false;
    Map<String, dynamic>? saved;
    try {
      saved = await store.read();
    } catch (_) {
      draftReadFailed = true;
    }
    if (!mounted) return;
    final result = await Navigator.push<({BookingPlan plan, bool remember})>(
      context,
      MaterialPageRoute(
        builder: (_) => BookingAssistantSettings(
          owner: widget.session.studentId,
          reminders: BookingReminders.instance,
          storageWarning: draftReadFailed
              ? '本机草稿暂时无法读取。本次只保留内存草稿，不覆盖原有保存；请稍后重新进入重试。'
              : null,
          saved: BookingDraftCache.read(widget.session.studentId) ?? saved,
          onDraftChanged: (draft) {
            if (draftGeneration != BookingDraftCache.generation) return;
            BookingDraftCache.put(widget.session.studentId, draft);
            if (draftReadFailed) return;
            unawaited(
              store.saveDraft(draft).catchError((_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('草稿仅保留在本次会话；本机保存或清除失败，请重试')),
                  );
                }
              }),
            );
          },
        ),
      ),
    );
    if (result == null || !mounted) return;
    if (!_foreground ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      setState(() => _assistantText = '配置已保留；请回到前台后重新确认开始');
      return;
    }
    final error = result.plan.validate(
      DateTime.now(),
      owner: widget.session.studentId,
    );
    if (error != null) {
      setState(() => _assistantText = error);
      return;
    }
    if (!Platform.isAndroid) {
      if (mounted) setState(() => _assistantText = '计划已保存；电脑端请使用官方页面手动预约');
      return;
    }
    if (_manualLoginNeedsIdentity ||
        connections[ConnectedService.booking].phase ==
            ConnectionPhase.loginRequired) {
      setState(() => _assistantText = '配置已保留，请使用当前学校账号完成官方登录后重新开启助手');
      return;
    }
    _plan = result.plan;
    _gate = BookingAttemptGate();
    _token = List.generate(
      24,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    _submitted = false;
    _fillOnly = false;
    _refreshes = 0;
    _waitingForPage = false;
    _deadline = null;
    _nextRefresh = null;
    await _keepAwake(true);
    if (!mounted || !_armed) return;
    _assistantTimer?.cancel();
    _assistantTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _assistantTick(),
    );
    _assistantTick();
  }

  void _stopAssistant(String message) {
    _gate?.stop();
    _assistantTimer?.cancel();
    _waitingForPage = false;
    unawaited(_keepAwake(false));
    if (mounted) setState(() => _assistantText = message);
  }

  void _assistantTick() {
    if (!_armed || !mounted) return;
    final now = DateTime.now(), plan = _plan!;
    if (now.isBefore(plan.executeAt)) {
      final seconds = plan.executeAt.difference(now).inSeconds;
      setState(
        () => _assistantText =
            '等待执行 · ${seconds ~/ 60}分${seconds % 60}秒 · ${plan.autoCreate ? '自动创建' : '填表校验'}',
      );
      return;
    }
    if (_deadline != null && now.isAfter(_deadline!)) {
      _stopAssistant(_submitted ? '提交结果未确认，请先检查我的预约，勿重复提交' : '本次等待已结束，请检查官方页面');
      return;
    }
    if (_fillOnly || _submitted) return;
    if (_nextRefresh != null && now.isBefore(_nextRefresh!)) return;
    if (_waitingForPage || _loading) return;
    if (_refreshes >= 20) {
      _stopAssistant('未找到指定场次，本次已停止');
      return;
    }
    _refreshes++;
    _waitingForPage = true;
    _deadline ??= now.add(const Duration(minutes: 2));
    _nextRefresh = now.add(const Duration(seconds: 3));
    setState(() => _assistantText = '正在检查指定场次 · 第 $_refreshes 次');
    unawaited(_open(_entry));
  }

  Future<void> _assistantPageFinished(String url) async {
    if (!_armed || !_waitingForPage) return;
    if (!isBookingFormUrl(url)) {
      _stopAssistant('当前不是南湖馆预约页，请返回南湖馆后手动重新开启助手');
      return;
    }
    final token = _token;
    try {
      final source = await rootBundle.loadString('assets/booking_assistant.js');
      if (!_armed || token != _token) return;
      final payload = {..._plan!.toJson(), 'token': token};
      await _mobile!.runJavaScript(source);
      if (!_armed || token != _token) return;
      await _mobile!.runJavaScript(
        'window.NeuBookingAssistant.prepare(${jsonEncode(payload)})',
      );
    } catch (_) {
      _stopAssistant('预约页面结构无法识别，请使用官方页面');
    }
  }

  void _assistantMessage(String raw) {
    if (!_armed) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['token'] != _token) return;
      final state = data['state'];
      if (state == 'unavailable') {
        _waitingForPage = false;
        _nextRefresh = DateTime.now().add(
          bookingRetryDelay(_refreshes) ?? const Duration(seconds: 10),
        );
        setState(() => _assistantText = '指定时段暂未放出，稍后检查（$_refreshes/20）');
      } else if (state == 'validating') {
        if (!(_gate?.claimValidation() ?? false)) {
          _stopAssistant('检测到重复校验，已停止');
          return;
        }
        _fillOnly = true;
        _deadline = DateTime.now().add(const Duration(seconds: 30));
        setState(
          () => _assistantText =
              '已填写 ${data['court']} · ${data['slot']} · 官方正在校验同行人',
        );
      } else if (state == 'validated') {
        if (!_plan!.autoCreate) {
          _stopAssistant('填表与人员校验完成，请在官方页面核对并继续');
          return;
        }
        if (!(_gate?.claimSubmission() ?? false)) return;
        _submitted = true;
        _deadline = DateTime.now().add(const Duration(seconds: 30));
        setState(() => _assistantText = '校验通过，正在创建一次预约');
        unawaited(
          _mobile!
              .runJavaScript('window.NeuBookingAssistant.submit()')
              .catchError((_) {
                _stopAssistant('提交结果不明，请先检查我的预约');
              }),
        );
      } else if (state == 'created') {
        _stopAssistant('官方已返回创建成功，请核对订单；如需付款请手动完成');
      } else if (state == 'wrongDate') {
        _stopAssistant('官方页面日期与目标日期不一致，已停止');
      } else if (state == 'rejected') {
        _stopAssistant('官方校验或提交未通过，请查看页面提示');
      } else if (state == 'unknown') {
        _stopAssistant('请求结果不明，已停止；请先检查我的预约，勿重复提交');
      } else if (state == 'unsupported' || state == 'invalid') {
        _stopAssistant('页面或配置无法识别，已停止，请使用官方页面');
      }
    } catch (_) {
      _stopAssistant('预约状态无法确认，请先检查我的预约');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_armed && state != AppLifecycleState.resumed) {
      _stopAssistant(
        _submitted ? '应用已离开前台，提交结果待核对，请先检查我的预约' : '应用已离开前台，任务已停止；返回后请重新启动',
      );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialConnection = connections[ConnectedService.booking];
    connections.addListener(_connectionChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (active) unawaited(_initialize());
    });
  }

  void _progress(bool loading) {
    if (!mounted) return;
    _timeout?.cancel();
    setState(() => _loading = loading);
    if (loading) {
      _timeout = Timer(const Duration(seconds: 30), () {
        if (mounted) {
          _failed();
        }
      });
    }
  }

  Future<void> _initialize() async {
    if (_initializing) return;
    _initializing = true;
    if (active) {
      _connectionAttempt = connections.begin(ConnectedService.booking);
    }
    if (mounted) setState(() => _error = null);
    _progress(true);
    try {
      final cookies = bookingCookies(widget.session.cookies);
      if (Platform.isWindows) {
        final controller = desktop.WebviewController();
        _windows = controller;
        await controller.initialize();
        if (!mounted) return;
        _subscriptions.add(
          controller.loadingState.listen((s) {
            _progress(s != desktop.LoadingState.navigationCompleted);
            if (s == desktop.LoadingState.loading) _connectionEpoch++;
            if (s == desktop.LoadingState.navigationCompleted &&
                _desktopUrl != null) {
              unawaited(_observeConnection(_desktopUrl!));
            }
          }),
        );
        _subscriptions.add(controller.onLoadError.listen((_) => _failed()));
        _subscriptions.add(controller.url.listen((url) => _desktopUrl = url));
        _subscriptions.add(
          controller.webMessage.listen((message) {
            if (message is Map && message['neuServiceAccountGuard'] is String) {
              _accountGuardMessage(message['neuServiceAccountGuard'] as String);
            }
          }),
        );
        await prepareBookingWebSession(
          account: widget.session.studentId,
          isCurrent: () => active,
          readOwner: BookingWebSessionStorage.read,
          writeOwner: BookingWebSessionStorage.write,
          onAccountReset: _resetIdentity,
          clear: () => controller.clearCookies(),
          seed: () async {
            for (final cookie in cookies) {
              checkActive();
              await controller.setCookie(
                desktop.WebviewCookie(
                  name: cookie.name,
                  value: cookie.value,
                  domain: cookie.domain,
                  path: '/',
                  isSecure: true,
                  isHttpOnly: true,
                ),
              );
            }
          },
        );
        checkActive();
        await _restoreIdentity();
        checkActive();
        await controller.loadUrl(_entry.toString());
      } else {
        final controller = WebViewController();
        _mobile = controller;
        await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
        await controller.addJavaScriptChannel(
          'ServiceAccountGuard',
          onMessageReceived: (message) => _accountGuardMessage(message.message),
        );
        await controller.setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (url) {
              _connectionEpoch++;
              _payment.observePage(url);
              _progress(true);
            },
            onPageFinished: (url) {
              _progress(false);
              unawaited(
                _observeConnection(url).then((_) {
                  if (active) return _assistantPageFinished(url);
                }),
              );
            },
            onHttpError: (error) {
              if (error.request != null &&
                  isBookingFormUrl(error.request!.uri.toString()) &&
                  error.response?.statusCode == 504) {
                _failed();
              }
            },
            onWebResourceError: (e) {
              if (e.isForMainFrame == true) _failed();
            },
            onNavigationRequest: (request) async {
              if (PaymentNavigation.isWeChatH5(request.url)) {
                if (!request.isMainFrame) return NavigationDecision.prevent;
                final headers = _payment.takeHeaders(request.url);
                if (headers == null) {
                  _paymentProblem('支付来源无法确认或链接已处理，请从我的预约重新进入支付');
                } else {
                  try {
                    await controller.loadRequest(
                      Uri.parse(request.url),
                      headers: headers,
                    );
                  } catch (_) {
                    _paymentProblem('支付页面打开失败，请从我的预约重试');
                  }
                }
                return NavigationDecision.prevent;
              }
              if (request.url.startsWith('weixin:')) {
                if (request.isMainFrame &&
                    _payment.canLaunchWeChat(request.url)) {
                  try {
                    await _paymentChannel.invokeMethod<void>(
                      'openWeChatPay',
                      request.url,
                    );
                  } catch (_) {
                    _paymentProblem('无法打开微信，请确认已安装微信，或返回官方订单重试');
                  }
                } else {
                  _paymentProblem('已阻止来源不明的微信跳转，请从官方订单重新进入支付');
                }
                return NavigationDecision.prevent;
              }
              final uri = Uri.tryParse(request.url);
              return uri != null &&
                      (uri.scheme == 'http' ||
                          uri.scheme == 'https' ||
                          request.url == 'about:blank')
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent;
            },
          ),
        );
        await controller.addJavaScriptChannel(
          'BookingAssistant',
          onMessageReceived: (message) => _assistantMessage(message.message),
        );
        await controller.setOnJavaScriptAlertDialog((request) async {
          if (_armed) _stopAssistant('官方页面有提示，请处理后重新启动助手');
          if (!mounted) return;
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('官方预约提示'),
              content: Text(request.message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('知道了'),
                ),
              ],
            ),
          );
        });
        final manager = WebViewCookieManager();
        await prepareBookingWebSession(
          account: widget.session.studentId,
          isCurrent: () => active,
          readOwner: BookingWebSessionStorage.read,
          writeOwner: BookingWebSessionStorage.write,
          onAccountReset: _resetIdentity,
          clear: () async {
            await manager.clearCookies();
          },
          seed: () async {
            for (final cookie in cookies) {
              checkActive();
              await manager.setCookie(
                WebViewCookie(
                  name: cookie.name,
                  value: cookie.value,
                  domain: cookie.domain,
                  path: '/',
                ),
              );
            }
          },
        );
        checkActive();
        await _restoreIdentity();
        checkActive();
        await controller.loadRequest(_entry);
      }
      if (mounted) setState(() {});
    } catch (_) {
      final failedController = _windows;
      _windows = null;
      _mobile = null;
      for (final subscription in _subscriptions) {
        await subscription.cancel();
      }
      _subscriptions.clear();
      if (failedController != null) await failedController.dispose();
      _failed();
    } finally {
      _initializing = false;
    }
  }

  void _failed() {
    if (active &&
        connections[ConnectedService.booking].phase !=
            ConnectionPhase.loginRequired) {
      connections.update(
        ConnectedService.booking,
        ConnectionPhase.unavailable,
        detail: '官方页面暂时无法加载，请检查网络或稍后重试。',
      );
    }
    if (_armed &&
        !_fillOnly &&
        !_submitted &&
        _refreshes < 20 &&
        (_deadline == null || DateTime.now().isBefore(_deadline!))) {
      _timeout?.cancel();
      _waitingForPage = false;
      _nextRefresh = DateTime.now().add(bookingRetryDelay(_refreshes)!);
      if (mounted) {
        setState(() {
          _loading = false;
          _error = null;
          _assistantText = '读取场次暂时失败，稍后重试（$_refreshes/20）';
        });
      }
      return;
    }
    if (_armed) {
      _stopAssistant(_submitted ? '页面加载失败，提交结果未知，请检查我的预约' : '页面加载失败，助手已停止');
    }
    _timeout?.cancel();
    if (mounted) {
      setState(() {
        _loading = false;
        _error = '预约页面加载失败，请检查网络后重试';
      });
    }
  }

  Future<void> _open(Uri uri) async {
    if (_initializing) return;
    if (_mobile == null && _windows == null) {
      await _initialize();
      return;
    }
    setState(() => _error = null);
    _progress(true);
    try {
      if (Platform.isWindows) {
        await _windows!.loadUrl(uri.toString());
      } else {
        await _mobile!.loadRequest(uri);
      }
    } catch (_) {
      _failed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    connections.removeListener(_connectionChanged);
    final attempt = _connectionAttempt;
    final previous = _initialConnection;
    final state = connections;
    if (attempt != null) {
      scheduleMicrotask(
        () =>
            state.restoreIfCurrent(ConnectedService.booking, attempt, previous),
      );
    }
    _gate?.stop();
    _assistantTimer?.cancel();
    unawaited(_keepAwake(false));
    _timeout?.cancel();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    unawaited(_windows?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.service.title),
      actions: [
        IconButton(
          tooltip: _isShuttle ? '重新打开线路选择' : '重新打开南湖馆',
          icon: const Icon(Icons.refresh),
          onPressed: _armed ? null : () => _open(_entry),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: ServiceConnectionNotice(
            connection: connections[ConnectedService.booking],
            name: '官方预约',
            onConnect: _armed ? null : () => _open(_entry),
            onDetails: () => showConnectionDetails(
              context,
              '官方预约',
              connections[ConnectedService.booking],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Wrap(
            spacing: 12,
            children: [
              if (widget.service.supportsAssistant)
                TextButton.icon(
                  onPressed: (_armed || _configuring)
                      ? null
                      : _configureAssistant,
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text('预约助手'),
                ),
              TextButton.icon(
                onPressed: _armed ? null : () => _open(_entry),
                icon: Icon(
                  _isShuttle
                      ? Icons.directions_bus_outlined
                      : Icons.sports_tennis,
                ),
                label: Text(_isShuttle ? '线路选择' : '南湖羽毛球馆'),
              ),
              TextButton.icon(
                onPressed: () {
                  if (_armed) _stopAssistant('已打开我的预约，任务停止');
                  unawaited(_open(bookingOrders));
                },
                icon: const Icon(Icons.receipt_long),
                label: const Text('我的预约'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            _isShuttle
                ? '官方班车服务 · 班次与规则以页面为准，预约和付款请手动确认。我的预约包含其他类型订单。'
                : '官方预约服务 · 可用预约助手提前配置。付款请在官方页面手动完成。',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        if (_assistantText.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _assistantText,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (_armed)
                  TextButton(
                    onPressed: () => _stopAssistant('已停止；如刚提交过，请先检查我的预约'),
                    child: const Text('停止'),
                  ),
              ],
            ),
          ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          MaterialBanner(
            content: Text(_error!),
            actions: [
              TextButton(
                onPressed: _armed ? null : () => _open(_entry),
                child: const Text('重试'),
              ),
            ],
          ),
        Expanded(
          child: AbsorbPointer(
            absorbing: _armed,
            child: Platform.isWindows
                ? (_windows?.value.isInitialized == true
                      ? desktop.Webview(_windows!)
                      : const SizedBox.shrink())
                : (_mobile != null
                      ? WebViewWidget(controller: _mobile!)
                      : const SizedBox.shrink()),
          ),
        ),
      ],
    ),
  );
}
