import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_editor.dart';
void main() {
  testWidgets('320 wide editor keeps explicit date and rejects reversed times', (tester) async {
    tester.view.physicalSize=const Size(320,800); tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:AgendaEventEditor(document:AgendaDocument(),initialDate:DateTime(2027,1,1)))));
    expect(find.text('2027-01-01'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.enterText(find.byKey(const Key('event-title')),'night');
    await tester.tap(find.text('全天')); await tester.pump();
    await tester.enterText(find.byKey(const Key('event-start')),'23:30');
    await tester.enterText(find.byKey(const Key('event-end')),'00:30');
    await tester.ensureVisible(find.text('保存日程')); await tester.tap(find.text('保存日程')); await tester.pump();
    expect(find.textContaining('结束时间必须晚于开始'),findsOneWidget);
  });
}
