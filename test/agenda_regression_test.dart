import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_store.dart';
import 'package:neu_better_pro/features/agenda/agenda_editor.dart';
import 'package:neu_better_pro/features/agenda/agenda_grid.dart';
import 'package:neu_better_pro/features/agenda/agenda_calendar.dart';
import 'package:neu_better_pro/features/agenda/home_todo_area.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';

class MemoryStore extends AgendaStore {
  AgendaDocument value = AgendaDocument();
  Completer<void>? writeGate;
  @override
  Future<AgendaDocument> read() async => value;
  @override
  Future<AgendaDocument> update(
    AgendaDocument Function(AgendaDocument) change,
  ) async {
    await writeGate?.future;
    value = change(value);
    agendaChanged.value++;
    return value;
  }
}

void main() {
  testWidgets('midnight end remains editable and saves as minute1440', (
    tester,
  ) async {
    AgendaEvent? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await editAgendaEvent(
                  context,
                  document: AgendaDocument(),
                  event: AgendaEvent(
                    id: 'e',
                    title: 'late',
                    date: DateTime(2027),
                    start: 1410,
                    end: 1440,
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存日程'));
    await tester.tap(find.text('保存日程'));
    await tester.pumpAndSettle();
    expect(result?.end, 1440);
    expect(tester.takeException(), isNull);
  });
  testWidgets('pending quick add cannot erase the next draft or create twice', (
    tester,
  ) async {
    final store = MemoryStore()..writeGate = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HomeTodoArea(store: store)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byType(TextField).first;
    await tester.enterText(input, 'first');
    await tester.tap(find.byTooltip('添加待办'));
    await tester.pump();
    await tester.enterText(input, 'second');
    await tester.tap(find.byTooltip('添加待办'));
    await tester.pump();
    store.writeGate!.complete();
    await tester.pumpAndSettle();
    expect(store.value.todos.map((t) => t.title), ['first']);
    expect(tester.widget<TextField>(input).controller!.text, 'second');
  });
  testWidgets('one minute grid event remains accessible without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AgendaMinuteGrid(
              startDate: DateTime(2027),
              dayCount: 1,
              items: [
                AgendaGridItem(
                  id: 'short',
                  title: 'short event',
                  date: DateTime(2027),
                  start: 600,
                  end: 601,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('agenda-accessible-short')),
      findsOneWidget,
    );
  });
  testWidgets(
    'Sunday and Monday preserve independent teaching weeks and edit context',
    (tester) async {
      final store = MemoryStore();
      final sunday = CourseSession(
        id: 'sun',
        name: 'SundayWeek1',
        teacher: '',
        className: '',
        room: '',
        day: 7,
        startPeriod: 1,
        endPeriod: 2,
        weeks: {1},
      );
      final monday = CourseSession(
        id: 'mon',
        name: 'MondayWeek2',
        teacher: '',
        className: '',
        room: '',
        day: 1,
        startPeriod: 1,
        endPeriod: 2,
        weeks: {2},
      );
      int? selectedWeek;
      DateTime? selectedDate;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AgendaCalendar(
              store: store,
              data: TimetableData(
                termName: '2026',
                totalWeeks: 3,
                termStartDate: DateTime(2026, 12, 28),
                sessions: [sunday, monday],
              ),
              initialDate: DateTime(2027, 1, 3),
              sundayFirst: true,
              onOpenCourse: (c, d, w) {
                selectedWeek = w;
                selectedDate = d;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SundayWeek1'), findsWidgets);
      expect(find.text('MondayWeek2'), findsWidgets);
      await tester.tap(find.text('MondayWeek2').first);
      await tester.pump();
      expect(selectedWeek, 2);
      expect(selectedDate, DateTime(2027, 1, 4));
    },
  );
  testWidgets('todo conversion warns before saving an overlapping event', (
    tester,
  ) async {
    final store = MemoryStore()
      ..value = AgendaDocument(
        todos: [AgendaTodo(id: 't', title: 'task')],
        events: [
          AgendaEvent(
            id: 'existing',
            title: 'existing',
            date: DateTime.now(),
            start: 600,
            end: 660,
          ),
        ],
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HomeTodoArea(store: store)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-menu-t')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加到日历'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存日程'));
    await tester.tap(find.text('保存日程'));
    await tester.pumpAndSettle();
    expect(find.text('时间存在重叠'), findsOneWidget);
    expect(store.value.events.length, 1);
  });
}
