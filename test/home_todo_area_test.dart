import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_store.dart';
import 'package:neu_better_pro/features/agenda/home_todo_area.dart';

void main() {
  testWidgets('accessible undo remains dismissible until explicitly closed', (
    tester,
  ) async {
    final store = MemoryAgendaStore();
    await store.update(
      (d) => d.copyWith(
        todos: [AgendaTodo(id: 'a', title: 'accessible')],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
          child: child!,
        ),
        home: Scaffold(body: HomeTodoArea(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-menu-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).persist, isTrue);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('撤销'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('撤销'), findsNothing);
  });
  testWidgets('quick todos show five, expand, complete and undo at 320', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MemoryAgendaStore();
    await store.update(
      (d) => d.copyWith(
        todos: [
          for (var i = 0; i < 6; i++) AgendaTodo(id: '$i', title: 'task $i'),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HomeTodoArea(store: store)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('task 5'), findsNothing);
    await tester.tap(find.text('展开全部（6）'));
    await tester.pumpAndSettle();
    expect(find.text('task 5'), findsOneWidget);
    await tester.tap(find.byKey(const Key('todo-done-0')));
    await tester.pumpAndSettle();
    expect((await store.read()).todos.first.done, isTrue);
    await tester.tap(find.byKey(const Key('todo-menu-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect((await store.read()).todos.length, 5);
    final snack = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snack.persist, isFalse);
    expect(snack.duration, const Duration(seconds: 5));
    expect(snack.showCloseIcon, isTrue);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect((await store.read()).todos.length, 6);
    expect(tester.takeException(), isNull);
  });
}

class MemoryAgendaStore extends AgendaStore {
  AgendaDocument value = AgendaDocument();
  @override
  Future<AgendaDocument> read() async => value;
  @override
  Future<AgendaDocument> update(
    AgendaDocument Function(AgendaDocument) change,
  ) async {
    value = change(value);
    agendaChanged.value++;
    return value;
  }
}
