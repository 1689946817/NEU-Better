import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/dorm/campus_card_alert.dart';
import 'package:neu_better_pro/features/dorm/campus_card_service.dart';
import 'package:neu_better_pro/features/dorm/campus_card_storage.dart';
import 'campus_card_ui_test.dart' show account, reading, StubClient;
void main() {
  tearDown(CampusCardAlerts.deactivate);
  for (final scenario in ['recovered', 'disabled', 'still low']) {
    testWidgets('deferred real warning revalidates $scenario state', (tester) async {
      String? raw;
      var amount = 10.0;
      final service = CampusCardService(session: account('A'), store: CampusCardStorage('A', readValue: () async => raw, writeValue: (v) async => raw=v), client: StubClient(() async => reading(amount)));
      late BuildContext home;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {home=context; return const Text('home');}))));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await CampusCardAlerts.present(home, service, reading(10));
      if (scenario == 'disabled') {
        await service.savePrefs(const CampusCardAlertPrefs(enabled:false));
      } else {
        amount = scenario == 'recovered' ? 100 : 15;
        await service.queryNow();
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final delivery = CampusCardAlerts.showPending(home, service);
      await tester.pumpAndSettle();
      if (scenario == 'still low') {
        expect(find.textContaining('可消费余额 ¥15.00'), findsOneWidget);
        await tester.tap(find.text('知道了'));
        await tester.pumpAndSettle();
      } else {
        expect(find.text('校园卡余额不足'), findsNothing);
      }
      expect(CampusCardAlerts.pendingInApp, isNull);
      await delivery;
    });
  }
}
