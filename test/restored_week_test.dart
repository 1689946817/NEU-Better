import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/timetable/timetable_page.dart';

void main() {
  testWidgets('phone restores twelve period grid and original break bands', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: TimetablePage(mobile: true, compact: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('午休'), findsOneWidget);
    expect(find.text('晚休'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(tester.getBottomRight(find.text('12')).dy, lessThanOrEqualTo(740));
    await tester.fling(find.text('12'), const Offset(-220, 0), 1500);
    await tester.pumpAndSettle();
    expect(find.text('第 2 周'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
