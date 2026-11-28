import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../core/auth/service_connection.dart';

class ServiceConnectionNotice extends StatelessWidget {
  const ServiceConnectionNotice({
    super.key,
    required this.connection,
    required this.name,
    required this.onConnect,
    this.onDetails,
  });
  final ServiceConnection connection;
  final String name;
  final VoidCallback? onConnect, onDetails;
  @override
  Widget build(BuildContext context) {
    final phase = connection.phase;
    final message = switch (phase) {
      ConnectionPhase.loginRequired =>
        name == '校园卡' ? '连接校园卡后可刷新余额' : '完成官方登录后继续',
      ConnectionPhase.connecting => '正在连接$name',
      ConnectionPhase.connected => '$name已连接',
      ConnectionPhase.unavailable => '$name暂时无法连接',
      ConnectionPhase.unverified => '$name · 尚未验证连接',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            phase == ConnectionPhase.connected
                ? Icons.check_circle_outline
                : Icons.link_outlined,
            size: 18,
            color: AppColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
          if (phase != ConnectionPhase.connected &&
              phase != ConnectionPhase.connecting)
            TextButton(
              onPressed: onConnect,
              child: Text(
                phase == ConnectionPhase.loginRequired ? '去登录' : '重试',
              ),
            ),
          if (onDetails != null)
            IconButton(
              tooltip: '连接详情',
              onPressed: onDetails,
              icon: const Icon(Icons.info_outline, size: 18),
            ),
        ],
      ),
    );
  }
}

Future<void> showConnectionDetails(
  BuildContext context,
  String name,
  ServiceConnection connection,
) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text('$name连接'),
    content: Text(
      [
        connection.label,
        if (connection.checkedAt != null)
          '最近确认：${connection.checkedAt!.toLocal().toString().substring(0, 16)}',
        if (connection.detail != null) connection.detail!,
      ].join('\n'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('关闭'),
      ),
    ],
  ),
);
