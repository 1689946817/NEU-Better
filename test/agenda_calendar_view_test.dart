import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_calendar.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';

import 'agenda_regression_test.dart' show MemoryStore;

void main() {
  testWidgets(
    'restored day view keeps calendar date and reports preference changes',
    (tester) async {
      DateTime? selected;
      bool? day;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AgendaCalendar(
              data: TimetableData.empty,
              store: MemoryStore(),
              initialDate: DateTime(2027, 1, 1),
              initialDay: true,
              onDateChanged: (d) => selected = d,
              onDayViewChanged: (v) => day = v,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('周视图'), findsOneWidget);
      await tester.tap(find.byTooltip('下一段日期'));
      await tester.pumpAndSettle();
      expect(selected, DateTime(2027, 1, 2));
      await tester.tap(find.text('周视图'));
      await tester.pumpAndSettle();
      expect(day, isFalse);
    },
  );
}
