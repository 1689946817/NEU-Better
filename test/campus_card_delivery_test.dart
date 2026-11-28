import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/dorm/campus_card_alert.dart';
import 'package:neu_better_pro/features/dorm/campus_card_card.dart';
import 'package:neu_better_pro/features/dorm/campus_card_service.dart';
import 'package:neu_better_pro/features/dorm/campus_card_storage.dart';
import 'campus_card_ui_test.dart' show account, reading, StubClient;
void main() {
  tearDown(CampusCardAlerts.deactivate);
  testWidgets('deferred foreground reminder appears after resumed daily check skips query', (tester) async {
    String? raw;
    var queries = 0;
    final service = CampusCardService(session: account('A'), store: CampusCardStorage('A', readValue: () async => raw, writeValue: (v) async => raw = v),
      client: StubClient(() async { queries++; return reading(5); }));
    late BuildContext home;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {home=context; return const Text('home');}))));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    service.onWarning = (balance) => CampusCardAlerts.present(home, service, balance, test:true);
    await service.dailyCheck();
    expect(queries, 1);
    expect(find.text('校园卡测试提醒'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final delivery = CampusCardAlerts.checkForeground(home, service);
    await tester.pumpAndSettle();
    expect(find.text('校园卡测试提醒'), findsOneWidget);
    expect(queries, 1);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    await delivery;
  });
  testWidgets('card view request survives destination mount and repeated scroll', (tester) async {
    String? raw;
    final session = account('A');
    final service = CampusCardService(session: session, store: CampusCardStorage('A', readValue: () async => raw, writeValue: (v) async => raw=v), client: StubClient(() async => reading(40)));
    CampusCardAlerts.requestCardView('A');
    expect(CampusCardAlerts.cardViewRequested('B'), isFalse);
    final controller = ScrollController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(controller: controller, child: Column(children: [const SizedBox(height:1000), CampusCardBalancePanel(session:session, service:service)])))));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(500));
    expect(CampusCardAlerts.cardViewRequested('A'), isFalse);
    controller.jumpTo(0);
    CampusCardAlerts.requestCardView('A');
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(500));
  });
}
