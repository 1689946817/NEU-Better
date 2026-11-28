import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_assistant_settings.dart';

void main() {
  testWidgets('old court defaults become any court and slot order restores', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BookingAssistantSettings(
          owner: '20260002',
          saved: {
            'courts': [1, 2, 3],
            'slots': [
              {'start': '10:00', 'end': '12:00'},
              {'start': '10:00', 'end': '11:00'},
            ],
          },
        ),
      ),
    );
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, '不限场地'))
          .value,
      isTrue,
    );
    expect(find.text('场地优先顺序'), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('slot-0-end')))
          .child,
      isA<Text>().having((t) => t.data, 'label', '结束 12:00'),
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('slot-1-end')))
          .child,
      isA<Text>().having((t) => t.data, 'label', '结束 11:00'),
    );
  });
  testWidgets('ten alternatives fit narrow width', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const MaterialApp(home: BookingAssistantSettings(owner: '20260002')),
    );
    for (var i = 0; i < 9; i++) {
      await tester.scrollUntilVisible(
        find.text('添加备选时段'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('添加备选时段'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('添加备选时段'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加备选时段'));
      await tester.pumpAndSettle();
    }
    expect(find.text('备选 10'), findsOneWidget);
    expect(find.text('添加备选时段'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 1100.0]) {
    testWidgets(
      'settings fit width $width and never default to automatic creation',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          const MaterialApp(home: BookingAssistantSettings(owner: '20260002')),
        );
        expect(find.text('预约助手'), findsOneWidget);
        expect(find.text('同行人 1'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('自动创建预约'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        final tile = tester.widget<CheckboxListTile>(
          find.widgetWithText(CheckboxListTile, '自动创建预约'),
        );
        expect(tile.value, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('defaults to any court and supports ordered alternatives', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BookingAssistantSettings(owner: '20260002')),
    );
    expect(find.text('不限场地'), findsOneWidget);
    expect(find.text('场地优先顺序'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('添加备选时段'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('添加备选时段'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加备选时段'));
    await tester.pump();
    expect(find.text('第一优先'), findsOneWidget);
    expect(find.text('备选 2'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('提高时段优先级'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('提高时段优先级'));
    await tester.pump();
    expect(find.byKey(const ValueKey('slot-0-start')), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('slot-0-start')))
          .child,
      isA<Text>().having((t) => t.data, 'label', '开始 09:00'),
    );
    await tester.ensureVisible(find.byTooltip('删除时段').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('删除时段').first);
    await tester.pump();
    expect(find.text('备选 2'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('party limited to five and incomplete form does not start', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: BookingAssistantSettings(owner: '20260002')),
    );
    for (var i = 0; i < 4; i++) {
      await tester.scrollUntilVisible(
        find.text('添加同行人'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('添加同行人'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加同行人'));
      await tester.pumpAndSettle();
    }
    expect(find.text('添加同行人'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('确认配置，开始等待'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('确认配置，开始等待'));
    await tester.pump();
    expect(find.text('请填写完整的姓名和账号／证件号'), findsOneWidget);
  });
  for (final deletion in [false, true]) {
    testWidgets(
      'selected preset values restore and delete selects remaining values $deletion',
      (tester) async {
        final entries = [
          for (final name in ['A', 'B'])
            {
              'id': name,
              'name': name,
              'preferences': {
                'companions': [
                  {'name': 'person$name', 'no': ''},
                ],
                'slots': [
                  {'start': '10:00', 'end': '11:00'},
                ],
                'executionClock': '12:30',
              },
            },
        ];
        await tester.pumpWidget(
          MaterialApp(
            home: BookingAssistantSettings(
              owner: 'owner',
              saved: {
                'presets': entries,
                'selectedPreset': 'B',
                if (deletion)
                  'companions': [
                    {'name': 'personB', 'no': ''},
                  ],
              },
            ),
          ),
        );
        if (deletion) {
          await tester.tap(find.text('删除预设'));
          await tester.pumpAndSettle();
        }
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == '姓名',
        );
        await tester.scrollUntilVisible(
          field,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          tester.widget<TextField>(field).controller!.text,
          deletion ? 'personA' : 'personB',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
