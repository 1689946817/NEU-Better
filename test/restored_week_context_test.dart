import 'package:neu_better_pro/core/settings/app_settings.dart';
import 'package:neu_better_pro/features/agenda/agenda_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/timetable/timetable_page.dart';
import 'package:neu_better_pro/features/timetable/timetable_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_calendar.dart';
import 'package:neu_better_pro/features/agenda/agenda_store.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';

import 'agenda_regression_test.dart' show MemoryStore;

class BrokenStore extends AgendaStore {
  @override
  Future<AgendaDocument> read() async => throw StateError('offline');
}

void main() {
  testWidgets(
    'Sunday display week uses actual dates and academic course weeks',
    (tester) async {
      final settings = AppSettingsController(
        initial: const AppSettings(weekStart: WeekStart.sunday),
      );
      final store = MemoryStore()
        ..value = AgendaDocument(
          terms: [AgendaTerm(id: 'Sunday term', monday: DateTime(2026, 8, 31))],
          events: [
            AgendaEvent(
              id: 'sun-event',
              title: 'Sunday personal',
              date: DateTime(2026, 11, 29),
              start: 510,
              end: 555,
            ),
          ],
        );
      CourseSession course(String id, int day, int week) => CourseSession(
        id: id,
        name: id,
        teacher: '',
        room: '',
        className: '',
        day: day,
        startPeriod: 3,
        endPeriod: 4,
        weeks: {week},
      );
      final data = TimetableData(
        termName: 'Sunday term',
        totalWeeks: 20,
        currentWeek: 14,
        sessions: [
          course('Sunday academic 13', 7, 13),
          course('Sunday academic 14', 7, 14),
          course('Monday academic 14', 1, 14),
        ],
        exams: [
          ExamEntry(
            id: 'sun-exam',
            name: 'Sunday fixed exam',
            date: DateTime(2026, 11, 29),
            startTime: '08:30',
            endTime: '09:15',
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timetableDataProvider.overrideWith((ref) => data),
            appSettingsProvider.overrideWith((ref) => settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: TimetablePage(
                mobile: true,
                compact: true,
                agendaStore: store,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sunday fixed exam'), findsOneWidget);
      expect(find.text('Sunday academic 13'), findsOneWidget);
      expect(find.text('Sunday academic 14'), findsNothing);
      expect(find.text('Monday academic 14'), findsOneWidget);
      expect(find.text('Sunday personal'), findsOneWidget);
      expect(
        tester.getRect(find.text('Sunday academic 13')).left,
        lessThan(tester.getRect(find.text('Monday academic 14')).left),
      );
      await tester.longPress(find.text('Sunday academic 13'));
      await tester.pumpAndSettle();
      expect(find.text('仅本周（第13周）'), findsOneWidget);
      Navigator.of(tester.element(find.text('仅本周（第13周）'))).pop();
      await tester.pumpAndSettle();
      final calendar = tester.widget<AgendaCalendar>(
        find.byType(AgendaCalendar),
      );
      calendar.onDateChanged!(DateTime(2026, 11, 29));
      settings.setWeekStart(WeekStart.monday);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AgendaCalendar>(find.byType(AgendaCalendar))
            .teachingDate!(),
        DateTime(2026, 11, 29),
      );
      settings.setWeekStart(WeekStart.sunday);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AgendaCalendar>(find.byType(AgendaCalendar))
            .teachingDate!(),
        DateTime(2026, 11, 29),
      );
      await tester.fling(find.text('12'), const Offset(220, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.text('Sunday fixed exam'), findsNothing);
      expect(find.text('Sunday personal'), findsNothing);
      expect(
        tester
            .widget<AgendaCalendar>(find.byType(AgendaCalendar))
            .teachingDate!(),
        DateTime(2026, 11, 22),
      );
      await tester.tap(find.text('今天'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        tester
            .widget<AgendaCalendar>(find.byType(AgendaCalendar))
            .teachingDate!(),
        DateTime(now.year, now.month, now.day),
      );
    },
  );
  testWidgets(
    'first Sunday display week shows dated items without borrowing week one courses',
    (tester) async {
      final store = MemoryStore()
        ..value = AgendaDocument(
          terms: [AgendaTerm(id: 'First', monday: DateTime(2026, 8, 31))],
          events: [
            AgendaEvent(
              id: 'before',
              title: 'Before term event',
              date: DateTime(2026, 8, 30),
            ),
          ],
        );
      final settings = AppSettingsController(
        initial: const AppSettings(weekStart: WeekStart.sunday),
      );
      final data = TimetableData(
        termName: 'First',
        totalWeeks: 20,
        currentWeek: 1,
        sessions: [
          CourseSession(
            id: 'sun1',
            name: 'Academic Sunday one',
            teacher: '',
            room: '',
            className: '',
            day: 7,
            startPeriod: 1,
            endPeriod: 2,
            weeks: {1},
          ),
        ],
        exams: [
          ExamEntry(
            id: 'before-exam',
            name: 'Before term exam',
            date: DateTime(2026, 8, 30),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timetableDataProvider.overrideWith((ref) => data),
            appSettingsProvider.overrideWith((ref) => settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: TimetablePage(
                mobile: true,
                compact: true,
                agendaStore: store,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Before term exam'), findsOneWidget);
      expect(find.text('Academic Sunday one'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('personal-day-7')));
      await tester.pumpAndSettle();
      expect(find.text('Before term event'), findsOneWidget);
    },
  );
  testWidgets(
    'last academic Sunday is reachable in the extra Sunday display week',
    (tester) async {
      final store = MemoryStore()
        ..value = AgendaDocument(
          terms: [
            AgendaTerm(id: 'Last', monday: DateTime(2026, 8, 31), weeks: 2),
          ],
        );
      final settings = AppSettingsController(
        initial: const AppSettings(weekStart: WeekStart.sunday),
      );
      final data = TimetableData(
        termName: 'Last',
        totalWeeks: 2,
        currentWeek: 2,
        sessions: [
          CourseSession(
            id: 'last-sun',
            name: 'Last Sunday course',
            teacher: '',
            room: '',
            className: '',
            day: 7,
            startPeriod: 3,
            endPeriod: 4,
            weeks: {2},
          ),
        ],
        exams: [
          ExamEntry(
            id: 'last-exam',
            name: 'Last Sunday exam',
            date: DateTime(2026, 9, 13),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timetableDataProvider.overrideWith((ref) => data),
            appSettingsProvider.overrideWith((ref) => settings),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: TimetablePage(
                mobile: true,
                compact: true,
                agendaStore: store,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Last Sunday exam'), findsNothing);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Last Sunday exam'), findsOneWidget);
      expect(find.text('Last Sunday course'), findsOneWidget);
      await tester.longPress(find.text('Last Sunday course'));
      await tester.pumpAndSettle();
      expect(find.text('仅本周（第2周）'), findsOneWidget);
      Navigator.of(tester.element(find.text('仅本周（第2周）'))).pop();
      await tester.pumpAndSettle();
      final calendar = tester.widget<AgendaCalendar>(
        find.byType(AgendaCalendar),
      );
      calendar.onNewCourse!(DateTime(2026, 9, 14), 1, 3);
      await tester.pumpAndSettle();
      expect(find.text('课程名称'), findsNothing);
    },
  );
  testWidgets(
    'week swipe updates the date used by personal editor and day view',
    (tester) async {
      final monday = DateTime(2027, 1, 4);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            timetableDataProvider.overrideWith(
              (ref) => TimetableData(
                termName: 'T',
                totalWeeks: 16,
                sessions: const [],
                currentWeek: 1,
                termStartDate: monday,
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: TimetablePage(mobile: true, compact: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.fling(find.text('12'), const Offset(-220, 0), 1500);
      await tester.pumpAndSettle();
      final calendar = tester.widget<AgendaCalendar>(
        find.byType(AgendaCalendar),
      );
      final expected = monday.add(
        Duration(days: 7 + DateTime.now().weekday - 1),
      );
      expect(calendar.initialDate, expected);
      await tester.tap(find.byTooltip('日程与教学日历'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加个人日程'));
      await tester.pumpAndSettle();
      expect(find.text(agendaDateLabel(expected)), findsOneWidget);
      Navigator.of(tester.element(find.text('添加个人日程'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('日视图'));
      await tester.pumpAndSettle();
      expect(find.text(agendaDateLabel(expected)), findsOneWidget);
    },
  );
  testWidgets(
    'manual anchor keeps fixed-date exam and personal event in separate visible columns',
    (tester) async {
      final store = MemoryStore()
        ..value = AgendaDocument(
          terms: [AgendaTerm(id: 'T', monday: DateTime(2027, 1, 11))],
          events: [
            AgendaEvent(
              id: 'e',
              title: 'personal overlap',
              date: DateTime(2027, 1, 11),
              start: 510,
              end: 555,
            ),
          ],
        );
      final data = TimetableData(
        termName: 'T',
        totalWeeks: 16,
        sessions: const [],
        currentWeek: 1,
        termStartDate: DateTime(2027, 1, 4),
        exams: [
          ExamEntry(
            id: 'x',
            name: 'fixed exam',
            date: DateTime(2027, 1, 11),
            startTime: '08:30',
            endTime: '09:15',
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [timetableDataProvider.overrideWith((ref) => data)],
          child: MaterialApp(
            home: Scaffold(
              body: TimetablePage(
                mobile: true,
                compact: true,
                agendaStore: store,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('fixed exam'), findsOneWidget);
      expect(find.text('personal overlap'), findsOneWidget);
      final exam = tester.getRect(find.text('fixed exam'));
      final personal = tester.getRect(find.text('personal overlap'));
      expect(exam.right, lessThanOrEqualTo(personal.left));
      await tester.tap(find.text('fixed exam'));
      await tester.pumpAndSettle();
      expect(find.text('fixed exam'), findsWidgets);
    },
  );
  testWidgets('custom teaching grid reports read errors and offers retry', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AgendaCalendar(
            data: TimetableData.empty,
            store: BrokenStore(),
            teachingWeekBuilder: (_, _, _, _) => const Text('grid'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('个人日程暂时无法读取，原数据已保留，请重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });
  testWidgets('custom teaching grid preserves anchor mismatch warning', (
    tester,
  ) async {
    final store = MemoryStore()
      ..value = AgendaDocument(
        terms: [AgendaTerm(id: 'T', monday: DateTime(2027, 1, 4))],
      );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AgendaCalendar(
            data: TimetableData(
              termName: 'T',
              totalWeeks: 16,
              sessions: const [],
              termStartDate: DateTime(2027, 1, 11),
            ),
            store: store,
            teachingWeekBuilder: (_, _, _, _) => const Text('grid'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('校历待核对：官方日期发生变化，预览后确认'), findsOneWidget);
  });
}
