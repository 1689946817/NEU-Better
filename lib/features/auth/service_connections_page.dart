import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import '../../core/auth/auth_session.dart';
import '../../core/auth/service_connection.dart';
import '../booking/booking_page.dart';
import '../dorm/campus_card_card.dart';
import '../dorm/campus_card_service.dart';
import 'auth_controller.dart';
import 'service_connection_notice.dart';

class ServiceConnectionsEntry extends ConsumerWidget {
  const ServiceConnectionsEntry({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.line),
      ),
      child: ListTile(
        leading: Icon(
          Icons.manage_accounts_outlined,
          color: AppColors.campusBlue,
        ),
        title: const Text('账号与服务连接'),
        subtitle: const Text('校园卡、羽毛球与班车的登录管理'),
        trailing: const Icon(Icons.chevron_right),
        onTap: auth is AuthAuthenticated
            ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ServiceConnectionsPage(session: auth.session),
                ),
              )
            : null,
      ),
    );
  }
}

class ServiceConnectionsPage extends ConsumerStatefulWidget {
  const ServiceConnectionsPage({super.key, required this.session});
  final AuthSession session;
  @override
  ConsumerState<ServiceConnectionsPage> createState() =>
      _ConnectionsPageState();
}

class _ConnectionsPageState extends ConsumerState<ServiceConnectionsPage> {
  bool busy = false;
  bool get active {
    if (!mounted) return false;
    final auth = ref.read(authControllerProvider);
    return auth is AuthAuthenticated && identical(auth.session, widget.session);
  }

  ServiceConnections get connections =>
      ServiceConnections.forSession(widget.session);
  Future<void> open(ConnectedService service) async {
    if (busy || !active) return;
    setState(() => busy = true);
    final connectOnly = connections[service].phase != ConnectionPhase.connected;
    try {
      if (service == ConnectedService.booking) {
        await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) =>
                BookingPage(session: widget.session, connectOnly: connectOnly),
          ),
        );
      } else {
        final recharge = service == ConnectedService.recharge;
        final verified = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => CampusCardOfficialPage(
              session: widget.session,
              recharge: recharge,
              returnAfterConnection: !recharge && connectOnly,
            ),
          ),
        );
        if (mounted &&
            active &&
            verified != true &&
            (recharge || !connectOnly)) {
          final container = ProviderScope.containerOf(context, listen: false);
          final session = widget.session;
          final card = CampusCardService.shared(
            session,
            isCurrent: () {
              final auth = container.read(authControllerProvider);
              return auth is AuthAuthenticated &&
                  identical(auth.session, session);
            },
          );
          try {
            if (!recharge) {
              await card.queryAfterLogin();
            } else {
              await card.queryNow();
            }
          } catch (_) {
            /* Shared status carries retry/login guidance. */
          }
        }
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('账号与服务连接')),
      backgroundColor: AppColors.canvas,
      body: !active
          ? const Center(child: Text('账号已变化，请返回设置'))
          : ListenableBuilder(
              listenable: connections,
              builder: (context, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '学校账号',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Text('${widget.session.studentId} · 已登录'),
                          const SizedBox(height: 6),
                          const Text(
                            '学校账号与各服务的登录有效期不同。退出或切换账号请使用设置中的“退出登录”。',
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '仅在使用或主动连接时验证，不会轮询所有服务。',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  for (final service in ConnectedService.values) _card(service),
                ],
              ),
            ),
    );
  }

  Widget _card(ConnectedService service) {
    final state = connections[service];
    final title = switch (service) {
      ConnectedService.campusCard => '校园卡余额',
      ConnectedService.booking => '官方预约',
      ConnectedService.recharge => '校园卡官方充值',
    };
    final subtitle = switch (service) {
      ConnectedService.campusCard => '余额查询与余额提醒',
      ConnectedService.booking => '羽毛球与班车共用',
      ConnectedService.recharge => '充值认证与余额查询分别验证',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Text(state.label),
          if (state.checkedAt != null)
            Text(
              '最近确认：${state.checkedAt!.toLocal().toString().substring(0, 16)}',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          if (service == ConnectedService.recharge)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '是否需要登录由官方充值页确认；不代表已支付或已到账。',
                style: TextStyle(fontSize: 12),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: busy ? null : () => open(service),
                child: Text(
                  service == ConnectedService.recharge
                      ? '打开官方充值'
                      : state.phase == ConnectionPhase.loginRequired
                      ? '去登录'
                      : state.phase == ConnectionPhase.connected
                      ? '打开服务'
                      : '连接服务',
                ),
              ),
              TextButton(
                onPressed: () => showConnectionDetails(context, title, state),
                child: const Text('连接详情'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
