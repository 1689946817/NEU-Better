import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/agenda/agenda_models.dart';
import 'package:neu_better_pro/features/agenda/agenda_store.dart';

void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('agenda_'); });
  tearDown(() async { await dir.delete(recursive: true); });
  test('serialized transactions retain concurrent additions and valid empty data', () async {
    final file = File('${dir.path}/a.json');
    final a = AgendaStore(account: 'a', file: file);
    final b = AgendaStore(account: 'a', file: file);
    await Future.wait([
      a.update((d) => d.copyWith(todos: [...d.todos, AgendaTodo(id: '1', title: 'one')])),
      b.update((d) => d.copyWith(todos: [...d.todos, AgendaTodo(id: '2', title: 'two')])),
    ]);
    expect((await a.read()).todos.length, 2);
    await a.update((d) => d.copyWith(todos: []));
    expect((await b.read()).todos, isEmpty);
  });
  test('corruption and write failures are visible and do not destroy prior data', () async {
    final file = File('${dir.path}/bad.json');
    await file.writeAsString('{bad');
    final store = AgendaStore(account: 'a', file: file);
    await expectLater(store.read(), throwsFormatException);
    await expectLater(store.update((d) => d), throwsFormatException);
    expect(await file.readAsString(), '{bad');
    final blocking = File('${dir.path}/block');
    await blocking.writeAsString('block');
    await expectLater(AgendaStore(account: 'b', file: File('${blocking.path}/a')).update((d) => d), throwsA(isA<FileSystemException>()));
  });
  test('conversion is atomic, idempotent, independent, and requires explicit recreation', () async {
    final a = AgendaStore(account: 'a', file: File('${dir.path}/a.json'));
    await a.update((d) => d.copyWith(todos: [AgendaTodo(id: 't', title: 'task')]));
    final event = AgendaEvent(id: 'e', title: 'task', date: DateTime(2027, 1, 1), start: 30, end: 60);
    await a.convertTodo('t', event);
    await a.convertTodo('t', event.copyWith(id: 'different'));
    expect((await a.read()).events.single.id, 'e');
    await a.update((d) => d.copyWith(events: []));
    await expectLater(a.convertTodo('t', event), throwsStateError);
    await a.convertTodo('t', event, recreate: true);
    await a.update((d) => d.copyWith(todos: []));
    expect((await a.read()).events.single.id, 'e');
    expect((await AgendaStore(account: 'b', file: File('${dir.path}/b.json')).read()).events, isEmpty);
  });
}
