import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_grid.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'narrow week keeps crowded events accessible with large text dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final day = DateTime(2026, 11, 23);
        var opened = '';
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: AgendaMinuteGrid(
                  startDate: day,
                  items: [
                    AgendaGridItem(id: 'all', title: '全天事项', date: day),
                    AgendaGridItem(
                      id: 'early',
                      title: '清晨事项',
                      date: day,
                      start: 360,
                      end: 420,
                    ),
                    AgendaGridItem(
                      id: 'night',
                      title: '夜间事项',
                      date: day,
                      start: 1380,
                      end: 1400,
                    ),
                    for (var n = 0; n < 3; n++)
                      AgendaGridItem(
                        id: 'crowd$n',
                        title: '重叠事项$n',
                        date: day,
                        start: 540,
                        end: 600,
                        onTap: () => opened = '$n',
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('左右滑动查看其他日期'), findsNothing);
        await tester.tap(find.text('+1'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(ListTile, '重叠事项2'), findsOneWidget);
        await tester.tap(find.widgetWithText(ListTile, '重叠事项2'));
        await tester.pumpAndSettle();
        expect(opened, '2');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('compressed short events have individual accessible actions', (
    tester,
  ) async {
    final date = DateTime(2026, 11, 23);
    var opened = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AgendaMinuteGrid(
              startDate: date,
              items: [
                for (var n = 0; n < 3; n++)
                  AgendaGridItem(
                    id: 's$n',
                    title: 'short $n',
                    date: date,
                    start: 600 + n,
                    end: 601 + n,
                    onTap: () => opened = '$n',
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    for (var n = 0; n < 3; n++) {
      expect(find.byKey(ValueKey('agenda-week-short-s$n')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('agenda-week-short-s2')));
    expect(opened, '2');
  });
  test(
    'period coordinates retain minutes through lunch and boundary breaks',
    () {
      final axis = AgendaPeriodAxis();
      expect(axis.offset(555) - axis.offset(510), 64);
      expect(axis.offset(840) - axis.offset(730), 24);
      expect(axis.offset(565) - axis.offset(555), 4);
      expect(axis.minuteAt(axis.offset(785)), 785);
      for (var m = 511; m <= 1320; m++) {
        expect(axis.offset(m), greaterThan(axis.offset(m - 1)));
      }
    },
  );

  testWidgets(
    'week grid fits seven days with twelve period labels at phone width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgendaMinuteGrid(
                startDate: DateTime(2026, 11, 23),
                items: const [],
              ),
            ),
          ),
        ),
      );
      expect(find.text('12'), findsOneWidget);
      expect(find.text('午休'), findsOneWidget);
      expect(find.text('左右滑动查看其他日期'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('minute axis is monotonic across lunch and night; overlapping groups use columns', () {
    final items = [
      AgendaGridItem(
        id: 'a',
        title: 'a',
        date: DateTime(2026),
        start: 30,
        end: 90,
      ),
      AgendaGridItem(
        id: 'b',
        title: 'b',
        date: DateTime(2026),
        start: 60,
        end: 120,
      ),
      AgendaGridItem(
        id: 'c',
        title: 'c',
        date: DateTime(2026),
        start: 120,
        end: 180,
      ),
    ];
    final layout = layoutAgendaItems(items);
    expect(layout[0].columns, 2);
    expect(layout[1].column, 1);
    expect(layout[2].columns, 1);
    final axis = AgendaMinuteAxis(items);
    expect(axis.start, 0);
    expect(axis.offset(840) - axis.offset(720), 120);
    expect(axis.end, 1320);
  });
  testWidgets(
    'shared grid shows night, midday and all-day without narrow overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AgendaMinuteGrid(
                startDate: DateTime(2026),
                dayCount: 1,
                items: [
                  AgendaGridItem(
                    id: 'night',
                    title: 'night',
                    date: DateTime(2026),
                    start: 30,
                    end: 90,
                  ),
                  AgendaGridItem(
                    id: 'all',
                    title: 'all day',
                    date: DateTime(2026),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('all day'), findsOneWidget);
      expect(find.text('night'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
