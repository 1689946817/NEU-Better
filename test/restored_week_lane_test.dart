import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/timetable/timetable_page.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
import 'agenda_regression_test.dart' show MemoryStore;
void main() {
  testWidgets('connected overlaps reserve course lane and meal bands remain inline', (tester) async {
    final monday = DateTime(2027, 1, 4);
    final store = MemoryStore()..value = AgendaDocument(events: [
      AgendaEvent(id: 'a', title: 'long overlap', date: monday, start: 630, end: 730),
      AgendaEvent(id: 'b', title: 'early overlap', date: monday, start: 630, end: 685),
      AgendaEvent(id: 'l', title: 'lunch inline', date: monday, start: 731, end: 839),
      AgendaEvent(id: 'd', title: 'dinner inline', date: monday, start: 1061, end: 1109),
      AgendaEvent(id: 'all', title: 'all day accessible', date: monday),
    ]);
    await tester.pumpWidget(ProviderScope(overrides: [
      timetableDataProvider.overrideWith((ref) => TimetableData(termName: 'T', totalWeeks: 16,
        currentWeek: 1, termStartDate: monday, sessions: const [
          CourseSession(id:'c', name:'course four', teacher:'', room:'', className:'',
            day:1, startPeriod:4, endPeriod:4, weeks:{1}),
        ])),
    ], child: MaterialApp(home: Scaffold(body: TimetablePage(mobile:true, compact:true, agendaStore:store)))));
    await tester.pumpAndSettle();
    expect(find.text('long overlap'), findsOneWidget);
    expect(find.text('early overlap'), findsNothing);
    expect(find.text('lunch inline'), findsOneWidget);
    expect(find.text('dinner inline'), findsOneWidget);
    expect(find.text('•••'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('personal-day-1')));
    await tester.pumpAndSettle();
    expect(find.text('early overlap'), findsOneWidget);
    expect(find.text('all day accessible'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
