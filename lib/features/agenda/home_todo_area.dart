import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import 'agenda_models.dart';
import 'agenda_store.dart';
import 'agenda_editor.dart';
import 'agenda_conflicts.dart';
import '../timetable/timetable_models.dart';

class HomeTodoArea extends StatefulWidget {
  const HomeTodoArea({super.key, this.store, this.timetable});
  final AgendaStore? store;
  final TimetableData? timetable;
  @override
  State<HomeTodoArea> createState() => _HomeTodoAreaState();
}

class _HomeTodoAreaState extends State<HomeTodoArea> {
  late final AgendaStore _store;
  AgendaDocument _document = AgendaDocument();
  final _add = TextEditingController();
  bool _expanded = false, _completed = false, _loading = true, _adding = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _store = widget.store ?? AgendaStore();
    agendaChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    agendaChanged.removeListener(_load);
    _add.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _store.read();
      if (mounted) {
        setState(() {
          _document = d;
          _error = null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '待办暂时无法读取，请重试';
          _loading = false;
        });
      }
    }
  }

  Future<bool> _update(AgendaDocument Function(AgendaDocument) change) async {
    try {
      await _store.update(change);
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = '保存失败，原数据已保留，请重试');
      return false;
    }
  }

  Future<void> _edit(AgendaTodo todo) async {
    final text = TextEditingController(text: todo.title);
    DateTime? deadline = todo.deadline;
    final result = await showDialog<AgendaTodo>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('编辑待办'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: text,
                autofocus: true,
                decoration: const InputDecoration(labelText: '标题'),
              ),
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: deadline ?? DateTime.now(),
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2200),
                  );
                  if (d != null) setDialog(() => deadline = d);
                },
                child: Text(
                  deadline == null ? '设置截止日期（可选）' : agendaDateLabel(deadline!),
                ),
              ),
              if (deadline != null)
                TextButton(
                  onPressed: () => setDialog(() => deadline = null),
                  child: const Text('清除截止日期'),
                ),
              const Text('截止日期不会自动添加到日历', style: TextStyle(fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                if (text.text.trim().isNotEmpty) {
                  Navigator.pop(
                    context,
                    todo.copyWith(
                      title: text.text.trim(),
                      deadline: deadline,
                      clearDeadline: deadline == null,
                    ),
                  );
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    text.dispose();
    if (result != null) {
      await _update(
        (d) => d.copyWith(
          todos: [
            for (final t in d.todos)
              if (t.id == todo.id) result else t,
          ],
        ),
      );
    }
  }

  Future<void> _convert(AgendaTodo todo) async {
    AgendaEvent? linked;
    for (final e in _document.events) {
      if (e.id == todo.eventId) linked = e;
    }
    bool recreate = false;
    if (todo.eventId != null && linked == null) {
      recreate =
          await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('关联日程已删除'),
              content: const Text('待办保留原关联记录。是否明确重新创建日程？'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('重新创建'),
                ),
              ],
            ),
          ) ??
          false;
      if (!recreate) return;
    }
    if (!mounted) return;
    final event = await editAgendaEvent(
      context,
      document: _document,
      event: linked,
      title: todo.title,
      date: todo.deadline,
    );
    if (event == null || !mounted) return;
    final conflicts = agendaConflicts(
      _document,
      event,
      timetable: widget.timetable,
    );
    if (conflicts.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('时间存在重叠'),
          content: SingleChildScrollView(
            child: Text('与以下安排重叠，是否仍添加？\n${conflicts.take(20).join('\n')}'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('仍然保存'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      if (linked != null) {
        await _store.update(
          (d) => d.copyWith(
            events: [
              for (final e in d.events)
                if (e.id == linked!.id) event else e,
            ],
          ),
        );
      } else {
        await _store.convertTodo(todo.id, event, recreate: recreate);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '日程保存失败，请重试');
    }
  }

  Future<void> _action(AgendaTodo todo, String action) async {
    if (action == 'edit') {
      await _edit(todo);
      return;
    }
    if (action == 'event') {
      await _convert(todo);
      return;
    }
    if (action == 'pin') {
      await _update(
        (d) => d.copyWith(
          todos: [
            for (final t in d.todos)
              if (t.id == todo.id) t.copyWith(pinned: !t.pinned) else t,
          ],
        ),
      );
      return;
    }
    if (action == 'delete') {
      final ok = await _update(
        (d) =>
            d.copyWith(todos: d.todos.where((t) => t.id != todo.id).toList()),
      );
      if (ok && mounted) {
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              persist: MediaQuery.accessibleNavigationOf(context),
              duration: const Duration(seconds: 5),
              showCloseIcon: true,
              content: const Text('已删除待办'),
              action: SnackBarAction(
                label: '撤销',
                onPressed: () => _update(
                  (d) => d.copyWith(
                    todos: d.todos.any((t) => t.id == todo.id)
                        ? d.todos
                        : [...d.todos, todo],
                  ),
                ),
              ),
            ),
          );
      }
    }
  }

  Widget _row(AgendaTodo t) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Checkbox(
        key: Key('todo-done-${t.id}'),
        value: t.done,
        onChanged: (v) => _update(
          (d) => d.copyWith(
            todos: [
              for (final x in d.todos)
                if (x.id == t.id) x.copyWith(done: v) else x,
            ],
          ),
        ),
      ),
      Expanded(
        child: InkWell(
          onTap: () => _edit(t),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t.pinned ? '📌 ' : ''}${t.title}',
                  style: TextStyle(
                    color: t.done ? AppColors.muted : AppColors.ink,
                    decoration: t.done ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (t.deadline != null)
                  Text(
                    '截止 ${agendaDateLabel(t.deadline!)}',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
      PopupMenuButton<String>(
        key: Key('todo-menu-${t.id}'),
        tooltip: '待办操作',
        onSelected: (v) => _action(t, v),
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'edit', child: Text('编辑')),
          PopupMenuItem(value: 'pin', child: Text(t.pinned ? '取消置顶' : '置顶')),
          PopupMenuItem(
            value: 'event',
            child: Text(t.eventId == null ? '添加到日历' : '打开关联日程'),
          ),
          const PopupMenuItem(value: 'delete', child: Text('删除')),
        ],
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final unfinished = _document.todos.where((t) => !t.done).toList()
      ..sort((a, b) => (b.pinned ? 1 : 0) - (a.pinned ? 1 : 0));
    final done = _document.todos.where((t) => t.done).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '随手待办',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${unfinished.length} 项未完成',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _add,
                  maxLength: 200,
                  enabled: !_loading && _error == null,
                  decoration: const InputDecoration(
                    hintText: '记下接下来要做的事',
                    counterText: '',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _addTodo(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: '添加待办',
                onPressed: _loading || _adding || _error != null
                    ? null
                    : _addTodo,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_error != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    _error!,
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
                IconButton(
                  tooltip: '重试',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          for (final t in _expanded ? unfinished : unfinished.take(5)) _row(t),
          if (unfinished.length > 5)
            TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? '收起' : '展开全部（${unfinished.length}）'),
            ),
          if (done.isNotEmpty) ...[
            TextButton(
              onPressed: () => setState(() => _completed = !_completed),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('${_completed ? '收起' : '已完成'}（${done.length}）'),
              ),
            ),
            if (_completed)
              for (final t in done) _row(t),
          ],
          if (!_loading && _document.todos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '还没有待办，记下第一件事。',
                style: TextStyle(fontSize: 12, color: AppColors.faint),
              ),
            ),
          Divider(color: AppColors.line),
        ],
      ),
    );
  }

  Future<void> _addTodo() async {
    if (_adding) return;
    final text = _add.text;
    final title = text.trim();
    if (title.isEmpty || title.length > 200) return;
    setState(() => _adding = true);
    try {
      if (await _update(
            (d) => d.copyWith(
              todos: [
                ...d.todos,
                AgendaTodo(id: agendaId(), title: title),
              ],
            ),
          ) &&
          mounted &&
          _add.text == text) {
        _add.clear();
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }
}
