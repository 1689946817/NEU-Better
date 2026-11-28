import '../../core/auth/service_account_guard.dart';

import 'dart:async';

import '../../core/auth/service_connection.dart';
import '../auth/service_connection_notice.dart';
import 'campus_card_payment_navigation.dart';

import 'package:flutter/services.dart';

import 'campus_card_service.dart';
import 'campus_card_alert.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/auth/auth_session.dart';
import '../../core/network/campus_card_client.dart';
import '../auth/auth_controller.dart';
import '../booking/booking_web_session.dart';
import 'campus_card_storage.dart';

class CampusCardBalanceCard extends ConsumerWidget {
  const CampusCardBalanceCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth is! AuthAuthenticated) return const SizedBox.shrink();
    final container = ProviderScope.containerOf(context, listen: false);
    return CampusCardBalancePanel(
      key: ValueKey(auth.session.studentId),
      session: auth.session,
      service: CampusCardService.shared(
        auth.session,
        isCurrent: () {
          final current = container.read(authControllerProvider);
          return current is AuthAuthenticated &&
              identical(current.session, auth.session);
        },
      ),
    );
  }
}

class CampusCardBalancePanel extends StatefulWidget {
  const CampusCardBalancePanel({
    super.key,
    required this.session,
    this.client,
    this.store,
    this.service,
  });
  final AuthSession session;
  final CampusCardClient? client;
  final CampusCardStorage? store;
  final CampusCardService? service;
  @override
  State<CampusCardBalancePanel> createState() => _CampusCardPanelState();
}

class _CampusCardPanelState extends State<CampusCardBalancePanel>
    with WidgetsBindingObserver {
  late CampusCardStorage store;
  late CampusCardService service;
  CampusCardAlertPrefs prefs = const CampusCardAlertPrefs();
  String permission = '正在读取通知状态';
  VoidCallback? refreshSettingsSheet;
  int generation = 0;
  late CampusCardClient client;
  CampusCardBalance? value;
  String? error;
  bool busy = false;
  bool stale = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initialize();
  }

  void initialize() {
    final captured = widget.session;
    store =
        widget.store ??
        widget.service?.store ??
        CampusCardStorage(captured.studentId);
    client =
        widget.client ??
        CampusCardClient(jar: PersistCookieJar(storage: store));
    service =
        widget.service ??
        CampusCardService(
          session: captured,
          store: store,
          client: widget.client,
          isCurrent: () => mounted && identical(widget.session, captured),
        );
    service.changed.addListener(changed);
    service.connections.addListener(connectionChanged);
    CampusCardAlerts.cardViewSignal.addListener(scrollToCard);
    scrollToCard();
    _load();
    CampusCardAlerts.status().then((v) {
      if (mounted && identical(widget.session, captured)) {
        setState(() => permission = v);
        refreshSettingsSheet?.call();
      }
    });
  }

  void scrollToCard() {
    final captured = widget.session;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted &&
          widget.service != null &&
          service.active &&
          identical(widget.session, captured) &&
          CampusCardAlerts.cardViewRequested(captured.studentId) &&
          ModalRoute.of(context)?.isCurrent == true) {
        await Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 250),
          alignment: 0,
        );
        if (mounted && service.active && identical(widget.session, captured)) {
          CampusCardAlerts.acknowledgeCardView(captured.studentId);
        }
      }
    });
  }

  void connectionChanged() {
    if (mounted) {
      setState(() {});
      refreshSettingsSheet?.call();
    }
  }

  void changed() {
    if (!mounted) return;
    final fresh = service.fresh;
    if (fresh != null) setState(() => value = fresh);
    loadPrefs().catchError((_) {});
  }

  Future<void> loadPrefs() async {
    final g = generation;
    final loaded = await service.loadPrefs();
    if (mounted && g == generation) setState(() => prefs = loaded);
  }

  @override
  void didUpdateWidget(covariant CampusCardBalancePanel old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) {
      generation++;
      service.changed.removeListener(changed);
      service.connections.removeListener(connectionChanged);
      CampusCardAlerts.cardViewSignal.removeListener(scrollToCard);
      value = null;
      error = null;
      busy = false;
      initialize();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      scrollToCard();
      final g = generation;
      CampusCardAlerts.status().then((v) {
        if (mounted && g == generation) setState(() => permission = v);
        refreshSettingsSheet?.call();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    generation++;
    service.changed.removeListener(changed);
    service.connections.removeListener(connectionChanged);
    CampusCardAlerts.cardViewSignal.removeListener(scrollToCard);
    super.dispose();
  }

  Future<void> _load() async {
    final g = generation;
    try {
      await loadPrefs();
    } catch (_) {
      if (mounted && g == generation) setState(() => error = '无法读取提醒设置');
    }
    store.reload();
    final cached = await store.reading();
    if (!mounted || g != generation) return;
    setState(() => value = service.fresh ?? cached);
    if (service.fresh == null || prefs.checkedDay != service.today) {
      await refresh();
    } else if (widget.service != null && mounted) {
      await CampusCardAlerts.showPending(context, service);
    }
  }

  Future<void> refresh({
    bool retryConnection = false,
    bool afterLogin = false,
  }) async {
    if (busy) return;
    final g = generation;
    setState(() {
      busy = true;
      error = null;
      stale = false;
    });
    try {
      final result = afterLogin
          ? await service.queryAfterLogin()
          : await service.queryNow(retryConnection: retryConnection);
      if (!mounted || g != generation) return;
      setState(() {
        value = result;
        if (service.persistenceError != null) error = '余额已更新，但未能保存本地缓存';
      });
      if (widget.service != null) {
        await CampusCardAlerts.showPending(context, service);
      }
    } catch (e) {
      if (g != generation) return;
      stale = true;
      if (mounted) {
        setState(() => error = null);
      }
    } finally {
      if (mounted && g == generation) setState(() => busy = false);
    }
  }

  Future<void> open(bool recharge, {bool connectOnly = false}) async {
    final captured = widget.session;
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CampusCardOfficialPage(
          session: widget.session,
          recharge: recharge,
          returnAfterConnection: connectOnly,
        ),
      ),
    );
    if (!mounted || !identical(captured, widget.session)) return;
    if (connectOnly && verified != true) return;
    store.reload();
    service.reloadCookies();
    final cached = await store.reading();
    if (mounted) {
      setState(() => value = cached ?? value);
      if (verified != true) await refresh(retryConnection: !recharge);
    }
  }

  Future<void> editAlert() async {
    final text = TextEditingController(
      text: (prefs.thresholdCents / 100).toStringAsFixed(2),
    );
    String? validation;
    final amount = await showDialog<int>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('校园卡提醒金额'),
          content: TextField(
            controller: text,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '余额不高于此金额时提醒（元）',
              errorText: validation,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                try {
                  Navigator.pop(
                    dialog,
                    CampusCardAlertPrefs.parseCents(text.text),
                  );
                } on FormatException catch (e) {
                  update(() => validation = e.message);
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    // Dialog route removal finishes asynchronously; controller stays alive until then.
    if (amount != null) {
      await saveAlert(
        CampusCardAlertPrefs(enabled: prefs.enabled, thresholdCents: amount),
      );
    }
  }

  Future<void> saveAlert(CampusCardAlertPrefs next) async {
    if (!mounted || savingAlert) return;
    setState(() => savingAlert = true);
    try {
      await service.savePrefs(next);
      await loadPrefs();
      if (mounted) setState(() => error = null);
    } catch (_) {
      if (mounted) setState(() => error = '提醒设置保存失败，请重试');
    } finally {
      if (mounted) setState(() => savingAlert = false);
    }
  }

  bool savingAlert = false;

  Future<void> showAlertSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheetContext, update) {
          refreshSettingsSheet = () {
            if (sheetContext.mounted && mounted) update(() {});
          };
          Future<void> run(Future<void> Function() action) async {
            if (!mounted) return;
            final pending = action();
            if (sheetContext.mounted) update(() {});
            await pending;
            if (sheetContext.mounted && mounted) update(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '校园卡提醒设置',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('余额不足提醒'),
                      subtitle: Text(
                        '每天最多一次 · ≤ ¥${(prefs.thresholdCents / 100).toStringAsFixed(2)}（可消费余额）',
                      ),
                      value: prefs.enabled,
                      onChanged: savingAlert
                          ? null
                          : (enabled) => run(
                              () => saveAlert(
                                CampusCardAlertPrefs(
                                  enabled: enabled,
                                  thresholdCents: prefs.thresholdCents,
                                ),
                              ),
                            ),
                    ),
                  ),
                  Text(
                    permission,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: savingAlert ? null : () => run(editAlert),
                        child: const Text('修改金额'),
                      ),
                      TextButton(
                        onPressed: savingAlert
                            ? null
                            : () => run(() async {
                                try {
                                  await CampusCardAlerts.settings();
                                  final status =
                                      await CampusCardAlerts.status();
                                  if (mounted) {
                                    setState(() => permission = status);
                                  }
                                } catch (_) {
                                  if (mounted) {
                                    setState(() => error = '无法打开通知设置');
                                  }
                                }
                              }),
                        child: const Text('系统通知设置'),
                      ),
                      TextButton(
                        onPressed: savingAlert
                            ? null
                            : () => run(() async {
                                if (!service.notificationsEnabled()) {
                                  setState(
                                    () => error = '请先在设置 → 通知中开启校园卡余额提醒',
                                  );
                                  return;
                                }
                                await CampusCardAlerts.present(
                                  context,
                                  service,
                                  value ??
                                      CampusCardBalance(
                                        0,
                                        '测试',
                                        null,
                                        DateTime.now(),
                                      ),
                                  test: true,
                                );
                              }),
                        child: const Text('测试通知'),
                      ),
                    ],
                  ),

                  if (error != null)
                    Text(error!, style: TextStyle(color: AppColors.danger)),
                  const SizedBox(height: 8),
                  Text(
                    '按可消费余额判断，每天最多提醒一次。测试通知只用于检查提醒效果。',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    refreshSettingsSheet = null;
  }

  @override
  Widget build(BuildContext context) {
    final reading = value;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.campusBlue.withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.credit_card_outlined,
                    color: AppColors.campusBlue,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    '校园卡',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  tooltip: '刷新校园卡余额',
                  onPressed: busy ? null : () => refresh(retryConnection: true),
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                ),
              ],
            ),
            Text(
              reading == null
                  ? (busy ? '正在查询' : '连接后查看余额')
                  : '¥${reading.balance.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: reading == null ? 20 : 28,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            if (reading != null)
              Text(
                '${reading.walletName} · ${stale || service.connections[ConnectedService.campusCard].phase != ConnectionPhase.connected ? '上次查询' : '更新于'} ${reading.updatedAt.toLocal().toString().substring(0, 16)}',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            if (reading?.pending != null && reading!.pending! > 0)
              Text('待领取 ¥${reading.pending!.toStringAsFixed(2)}（不计入可消费余额）'),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${value == null || !stale ? '' : '上次余额已保留。'}$error',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 8),
            ServiceConnectionNotice(
              connection: service.connections[ConnectedService.campusCard],
              name: '校园卡',
              onConnect: busy
                  ? null
                  : () {
                      if (service
                              .connections[ConnectedService.campusCard]
                              .phase ==
                          ConnectionPhase.loginRequired) {
                        open(false, connectOnly: true);
                      } else {
                        refresh(retryConnection: true);
                      }
                    },
              onDetails: () => showConnectionDetails(
                context,
                '校园卡',
                service.connections[ConnectedService.campusCard],
              ),
            ),
            const Divider(),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: showAlertSettings,
                borderRadius: BorderRadius.circular(8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Icon(
                        Icons.notifications_none,
                        size: 20,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '余额提醒 · ≤¥${(prefs.thresholdCents / 100).toStringAsFixed(2)} · ${prefs.enabled ? '已开启' : '已关闭'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '校园卡提醒设置',
                        onPressed: showAlertSettings,
                        icon: const Icon(Icons.chevron_right, size: 20),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => open(false),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                  child: const Text('官方校园卡'),
                ),
                FilledButton.tonal(
                  onPressed: () => open(true),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  child: const Text('去充值（微信）'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The official page owns amount entry and payment confirmation. Returning
/// only refreshes the read-only balance query, never submits an order.
class CampusCardOfficialPage extends ConsumerStatefulWidget {
  const CampusCardOfficialPage({
    super.key,
    required this.session,
    this.recharge = false,
    this.returnAfterConnection = false,
  });
  final AuthSession session;
  final bool recharge;
  final bool returnAfterConnection;
  @override
  ConsumerState<CampusCardOfficialPage> createState() =>
      _CampusCardOfficialPageState();
}

class _CampusCardOfficialPageState
    extends ConsumerState<CampusCardOfficialPage> {
  bool get active {
    if (!mounted) return false;
    final auth = ref.read(authControllerProvider);
    return auth is AuthAuthenticated && identical(auth.session, widget.session);
  }

  void checkActive() {
    if (!active) throw StateError('Account changed');
  }

  final payment = CampusCardPaymentNavigation();
  static const paymentChannel = MethodChannel('neu_better/payment');
  WebViewController? controller;
  String? error;
  int navigationGeneration = 0;
  int? bridgeGeneration;
  String? bridgeNonce;
  String? _accountGuardNonce;
  bool _returnedConnection = false;
  late ServiceConnection _initialConnection;
  int? _connectionAttempt;
  ConnectedService get connectionService =>
      widget.recharge ? ConnectedService.recharge : ConnectedService.campusCard;
  @override
  void dispose() {
    final attempt = _connectionAttempt;
    final previous = _initialConnection;
    final state = connections;
    final service = connectionService;
    if (attempt != null) {
      scheduleMicrotask(
        () => state.restoreIfCurrent(service, attempt, previous),
      );
    }
    super.dispose();
  }

  ServiceConnections get connections =>
      ServiceConnections.forSession(widget.session);
  @override
  void initState() {
    super.initState();
    _initialConnection = connections[connectionService];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (active) initialize();
    });
  }

  Future<void> initialize() async {
    if (Platform.isWindows) {
      setState(() => error = '请在手机端打开官方校园卡与充值页面');
      return;
    }
    try {
      if (!active) return;
      _connectionAttempt = connections.begin(connectionService);
      final manager = WebViewCookieManager();
      // WebView's shared cookie store must not retain another account's login.
      final raw =
          widget.session.cookies['pass.neu.edu.cn'] ??
          widget.session.cookies['.pass.neu.edu.cn'] ??
          '';
      Future<void> seedCas() async {
        for (final part in raw.split(';')) {
          checkActive();
          final i = part.indexOf('=');
          if (i <= 0) continue;
          await manager.setCookie(
            WebViewCookie(
              name: part.substring(0, i).trim(),
              value: part.substring(i + 1).trim(),
              domain: 'pass.neu.edu.cn',
              path: '/',
            ),
          );
        }
      }

      await prepareBookingWebSession(
        account: widget.session.studentId,
        readOwner: BookingWebSessionStorage.read,
        writeOwner: BookingWebSessionStorage.write,
        onAccountReset: () async {
          await BookingWebSessionStorage.resetIdentity();
          if (active) connections.bookingIdentityUnconfirmed = false;
        },
        clear: manager.clearCookies,
        seed: seedCas,
        isCurrent: () => active,
        reseedCurrent: true,
      );
      checkActive();
      final web = WebViewController();
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.addJavaScriptChannel(
        'ServiceAccountGuard',
        onMessageReceived: (message) {
          if (!active || _accountGuardNonce == null) return;
          try {
            final data = jsonDecode(message.message);
            if (data is! Map || data['nonce'] != _accountGuardNonce) return;
            if (data['status'] != 'matched') {
              setState(() => error = '请使用与 NEU-Better 相同的学校账号登录；未发送其他账号的登录请求。');
            } else {
              setState(() => error = null);
            }
          } catch (_) {}
        },
      );
      await web.addJavaScriptChannel(
        'CampusCardReading',
        onMessageReceived: (message) async {
          try {
            final generation = bridgeGeneration;
            if (generation == null ||
                generation != navigationGeneration ||
                !active) {
              return;
            }
            final current = Uri.tryParse(await web.currentUrl() ?? '');
            if (!active ||
                generation != navigationGeneration ||
                !CampusCardClient.isBalancePage(current)) {
              return;
            }
            final data = jsonDecode(message.message);
            if (data is! Map || data['nonce'] != bridgeNonce) return;
            if (data['error'] == true) {
              if (active) {
                connections.update(
                  ConnectedService.campusCard,
                  ConnectionPhase.unavailable,
                  detail: '官方余额暂未能读取，请稍后重试。',
                );
                setState(() => error = '官方余额暂未能读取，请稍后重新打开；上次余额已保留。');
              }
              return;
            }
            if (data['info'] is! Map || data['balance'] is! Map) return;
            CampusCardClient.verifyAccount(
              data['info'] as Map,
              widget.session.studentId,
            );
            final value = CampusCardBalance.parse(
              data['info'] as Map,
              data['balance'] as Map,
              DateTime.now(),
            );
            final storage = CampusCardStorage(widget.session.studentId);
            await storage.saveReading(value);
            if (Platform.isAndroid && active) {
              final captured = await captureCampusCardServiceCookies(
                storage,
                isCurrent: () =>
                    active &&
                    generation == navigationGeneration &&
                    data['nonce'] == bridgeNonce,
              );
              if (!captured) {
                if (active) {
                  connections.update(
                    ConnectedService.campusCard,
                    ConnectionPhase.unavailable,
                    detail: '官方页面可用，但登录会话暂未保存。请留在官方页面重试。',
                  );
                  setState(() => error = '登录会话暂未保存，请稍后重新打开；官方页面仍可使用。');
                }
                return;
              }
            }
            if (mounted && active && generation == navigationGeneration) {
              if (widget.returnAfterConnection) {
                final container = ProviderScope.containerOf(
                  context,
                  listen: false,
                );
                final session = widget.session;
                final service = CampusCardService.shared(
                  session,
                  isCurrent: () {
                    final auth = container.read(authControllerProvider);
                    return auth is AuthAuthenticated &&
                        identical(auth.session, session);
                  },
                );
                await service.queryAfterLogin();
                if (!mounted || !active || generation != navigationGeneration) {
                  return;
                }
              } else {
                connections.update(
                  ConnectedService.campusCard,
                  ConnectionPhase.connected,
                );
              }
              if (widget.returnAfterConnection && !_returnedConnection) {
                if (!mounted) return;
                _returnedConnection = true;
                Navigator.of(context).pop(true);
              }
            }
          } on CampusCardException catch (failure) {
            if (active && failure.accountMismatch) {
              connections.update(
                ConnectedService.campusCard,
                ConnectionPhase.unavailable,
                detail: '请使用当前学校账号登录；未保存其他账号数据。',
              );
              setState(() => error = '请使用与 NEU-Better 相同的学校账号登录校园卡。');
            } else if (active && widget.returnAfterConnection) {
              setState(() => error = '官方页面可用，本机连接暂未验证成功。请稍后重试；页面不会自动关闭。');
            }
          } catch (_) {
            /* Failed official queries never erase the last reading. */
          }
        },
      );
      await web.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            payment.observePage(url);
            navigationGeneration++;
            bridgeGeneration = null;
            bridgeNonce = null;
          },
          onWebResourceError: (failure) {
            if (failure.isForMainFrame == true && active) {
              connections.update(
                connectionService,
                ConnectionPhase.unavailable,
                detail: '官方页面暂时无法加载，请稍后重试。',
              );
            }
          },
          onPageFinished: (url) async {
            final uri = Uri.tryParse(url);
            final epoch = navigationGeneration;
            if (uri != null &&
                CampusCardClient.allowed(uri) &&
                uri.host == 'pass.neu.edu.cn') {
              try {
                final login = await web.runJavaScriptReturningResult(
                  'Boolean(document.querySelector(\'input[type="password"]\'))',
                );
                if (active &&
                    epoch == navigationGeneration &&
                    (login == true || login == 'true')) {
                  final guard = await serviceAccountGuard(
                    widget.session.studentId,
                  );
                  if (!active || epoch != navigationGeneration) return;
                  _accountGuardNonce = guard.nonce;
                  await web.runJavaScript(guard.source);
                  if (!active || epoch != navigationGeneration) return;
                  connections.update(
                    connectionService,
                    ConnectionPhase.loginRequired,
                    detail: '请在官方页面完成认证；取消不会清除本机设置。',
                  );
                }
              } catch (_) {}
            }
            if (!active || epoch != navigationGeneration) return;
            if (widget.recharge &&
                uri?.scheme == 'https' &&
                uri?.host == 'pay.neu.edu.cn' &&
                uri?.port == 443) {
              // Do not infer a reusable recharge session from a payment URL.
              connections.update(
                ConnectedService.recharge,
                ConnectionPhase.unverified,
                detail: '充值登录由官方页面确认，与校园卡余额连接分别验证。',
              );
            }
            if (!CampusCardClient.isBalancePage(uri)) return;
            bridgeGeneration = navigationGeneration;
            final nonce = List.generate(
              24,
              (_) => Random.secure()
                  .nextInt(256)
                  .toRadixString(16)
                  .padLeft(2, '0'),
            ).join();
            bridgeNonce = nonce;
            await web.runJavaScript(
              r'''(async function(){
          if (location.origin !== 'https://ecardh5.17wanxiao.com') return;
          async function query(name){
            const r=await fetch('/ecardh5/bootcallback',{method:'POST',credentials:'same-origin',headers:{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8'},body:'gotowhere='+name});
            const e=await r.json();
            if(!r.ok || !(e.code_===0 || e.success===true || e.result_===true) || !e.data) throw Error('query');
            return e.data;
          }
          try { const info=await query('userInfo');const balance=await query('XYK_BASE_INFO');
            CampusCardReading.postMessage(JSON.stringify({nonce:"__NONCE__",info:{stu_no:info.stu_no,moneyShowMode:info.moneyShowMode,walletNameMap:info.walletNameMap},balance:{my_fare:balance.my_fare,main_fare:balance.main_fare,subsidy_fare:balance.subsidy_fare,fund_fare:balance.fund_fare}}));
          } catch(e) {CampusCardReading.postMessage(JSON.stringify({nonce:"__NONCE__",error:true}));}
        })();'''
                  .replaceAll('__NONCE__', nonce),
            );
          },
          onNavigationRequest: (request) async {
            if (!active) return NavigationDecision.prevent;
            final uri = Uri.tryParse(request.url);
            final school =
                uri != null &&
                uri.scheme == 'https' &&
                uri.port == 443 &&
                uri.userInfo.isEmpty &&
                (CampusCardClient.hosts.contains(uri.host) ||
                    uri.host == 'pay.neu.edu.cn');
            if (school) return NavigationDecision.navigate;
            if (request.isMainFrame) {
              final headers = payment.takeWeChatHeaders(request.url);
              if (headers != null) {
                await web.loadRequest(uri!, headers: headers);
                return NavigationDecision.prevent;
              }
              if (payment.allowWeChatHttps(request.url) ||
                  payment.allowAliHttps(request.url)) {
                // Preserve the school's signed auto-submitted Alipay POST body.
                return NavigationDecision.navigate;
              }
              final target = payment.takeNativeTarget(request.url);
              if (target != null) {
                try {
                  await paymentChannel.invokeMethod<void>('openCampusCardPay', {
                    'target': target,
                    'url': request.url,
                  });
                  if (active) {
                    setState(() => error = '已打开支付应用。取消或返回后可查看订单；付款结果以官方记录为准。');
                  }
                } catch (_) {
                  if (active) {
                    setState(
                      () =>
                          error = '无法打开支付应用，请确认已安装微信或支付宝。订单保留，请在官方页面查看，勿重复付款。',
                    );
                  }
                }
                return NavigationDecision.prevent;
              }
            }
            if (active) {
              final location = uri == null ? '未知地址' : uri.host;
              setState(() => error = '暂不支持此支付跳转（$location）。订单保留，请返回官方页面查看结果。');
            }
            return NavigationDecision.prevent;
          },
        ),
      );
      checkActive();
      await web.loadRequest(
        Uri.parse(
          widget.recharge
              ? 'https://pay.neu.edu.cn/drCasLogin'
              : CampusCardClient.entry,
        ),
      );
      if (active) setState(() => controller = web);
    } catch (_) {
      if (active) {
        connections.update(
          connectionService,
          ConnectionPhase.unavailable,
          detail: '官方页面暂时无法打开，请重试。',
        );
      }
      if (mounted) setState(() => error = '官方页面暂时无法打开');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.recharge ? '校园卡官方充值' : '官方校园卡')),
    body: Column(
      children: [
        if (error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
        if (widget.recharge)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              '请在学校官方页面填写金额并确认支付。微信支付跳转已验证；支付宝暂未适配，请选择微信。返回后仅刷新余额，付款结果以官方记录为准，请勿重复付款。',
            ),
          ),
        Expanded(
          child: controller == null
              ? (error == null
                    ? const Center(child: CircularProgressIndicator())
                    : const SizedBox.shrink())
              : WebViewWidget(controller: controller!),
        ),
      ],
    ),
  );
}
