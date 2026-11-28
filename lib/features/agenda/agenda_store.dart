import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/storage/account_scope.dart';
import 'agenda_models.dart';

final agendaChanged = ValueNotifier<int>(0);

/// Identity and primary path are captured at construction. All instances sharing
/// a path serialize reads and read-modify-write operations through one queue.
class AgendaStore {
  AgendaStore({String? account, File? file})
    : account = account ?? AccountScope.id,
      file =
          file ??
          AccountScope.scopedFiles(
            'personal_agenda.json',
            account: account ?? AccountScope.id,
          ).first;
  final String account;
  final File file;
  static final Map<String, Future<void>> _queues = {};
  Future<T> _serial<T>(Future<T> Function() action) {
    final key = file.absolute.path.toLowerCase();
    final result = (_queues[key] ?? Future<void>.value()).then((_) => action());
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _queues[key] = tail;
    tail.whenComplete(() {
      if (identical(_queues[key], tail)) _queues.remove(key);
    });
    return result;
  }

  Future<AgendaDocument> _read() async {
    if (!await file.exists()) return AgendaDocument();
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) throw const FormatException('个人日程文件损坏');
      return AgendaDocument.fromJson(Map<String, dynamic>.from(decoded));
    } on FileSystemException {
      rethrow;
    } catch (error) {
      throw FormatException('无法读取个人日程：$error');
    }
  }

  Future<AgendaDocument> read() => _serial(_read);
  Future<AgendaDocument> update(
    AgendaDocument Function(AgendaDocument) change,
  ) => _serial(() async {
    final next = change(await _read());
    // Validate the whole replacement before touching the original document.
    final payload = jsonEncode(next.toJson());
    AgendaDocument.fromJson(jsonDecode(payload));
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.pending');
    try {
      await staged.writeAsString(payload, flush: true);
      await staged.rename(file.path);
    } catch (_) {
      if (await staged.exists()) await staged.delete();
      rethrow;
    }
    agendaChanged.value++;
    return next;
  });
  Future<AgendaDocument> convertTodo(
    String todoId,
    AgendaEvent event, {
    bool recreate = false,
  }) => update((d) {
    final todo = d.todos.firstWhere((t) => t.id == todoId);
    if (todo.eventId != null) {
      if (d.events.any((e) => e.id == todo.eventId)) return d;
      if (!recreate) throw StateError('关联日程已删除，请明确选择重新创建');
    }
    if (d.events.any((e) => e.id == event.id)) throw StateError('日程标识重复，请重新创建');
    return d.copyWith(
      todos: [
        for (final t in d.todos)
          if (t.id == todoId) t.copyWith(eventId: event.id) else t,
      ],
      events: [...d.events, event],
    );
  });
}
