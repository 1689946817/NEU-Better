import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:neu_better_pro/core/auth/auth_session.dart';
import 'package:neu_better_pro/core/auth/service_connection.dart';
import 'package:neu_better_pro/features/auth/auth_controller.dart';
import 'package:neu_better_pro/features/auth/service_connections_page.dart';

class StaticAuth extends AuthController {
  StaticAuth(this.session);
  final AuthSession session;
  @override
  AuthState build() => AuthAuthenticated(session);
}

void main() {
  testWidgets(
    'hub is passive, separates recharge and balance, and observes shared state',
    (tester) async {
      final session = AuthSession(
        studentId: 'UI',
        cookies: const {},
        createdAt: DateTime(2026),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => StaticAuth(session)),
          ],
          child: MaterialApp(home: ServiceConnectionsPage(session: session)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('账号与服务连接'), findsOneWidget);
      expect(find.text('尚未验证'), findsNWidgets(3));
      final state = ServiceConnections.forSession(session);
      state.update(ConnectedService.campusCard, ConnectionPhase.loginRequired);
      state.update(ConnectedService.booking, ConnectionPhase.connected);
      await tester.pumpAndSettle();
      expect(find.text('需要登录'), findsOneWidget);
      expect(find.text('尚未验证'), findsOneWidget);
      expect(find.text('已连接'), findsOneWidget);
      expect(find.text('羽毛球与班车共用'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'service management entry remains usable with narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = AuthSession(
        studentId: 'NARROW',
        cookies: const {},
        createdAt: DateTime(2026),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => StaticAuth(session)),
          ],
          child: MaterialApp(
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(c)
                  .copyWith(textScaler: TextScaler.linear(1.8)),
              child: w!,
            ),
            home: const Scaffold(body: ServiceConnectionsEntry()),
          ),
        ),
      );
      await tester.tap(find.text('账号与服务连接'));
      await tester.pumpAndSettle();
      expect(find.text('学校账号'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
