import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_calendar.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';

import 'agenda_regression_test.dart' show MemoryStore;

void main() {
  testWidgets('term length is explicit and cannot hide referenced weeks', (
    tester,
  ) async {
    final store = MemoryStore()
      ..value = AgendaDocument(
        terms: [
          AgendaTerm(id: 'term', monday: DateTime(2027, 1, 4), weeks: 20),
        ],
        events: [
          AgendaEvent(
            id: 'weekly',
            title: 'week20',
            termId: 'term',
            weeks: {20},
          ),
        ],
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AgendaCalendar(
            store: store,
            data: TimetableData(
              termName: 'term',
              totalWeeks: 20,
              termStartDate: DateTime(2027, 1, 4),
              sessions: [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('设置教学日历'));
    await tester.pumpAndSettle();
    final count = find.byKey(const Key('term-weeks'));
    expect(count, findsOneWidget);
    await tester.enterText(count, '10');
    await tester.tap(find.text('选择首周周一'));
    await tester.pumpAndSettle();
    expect(find.textContaining('至少 20 周'), findsOneWidget);
    expect(store.value.terms.single.weeks, 20);
  });
}
