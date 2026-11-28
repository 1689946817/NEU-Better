import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../timetable/timetable_models.dart';
import 'agenda_models.dart';
import 'agenda_store.dart';
import 'agenda_editor.dart';
import 'agenda_grid.dart';
import 'agenda_conflicts.dart';

/// Both personal events and official courses use one actual-date/minute axis.
class AgendaCalendar extends StatefulWidget {
  const AgendaCalendar({
    super.key,
    required this.data,
    this.store,
    this.initialDate,
    this.initialDay = false,
    this.onDateChanged,
    this.onDayViewChanged,
    this.sundayFirst = false,
    this.onOpenCourse,
    this.onEditCourse,
    this.onNewCourse,
    this.onOpenExam,
    this.onOpenUndatedCourse,
    this.teachingWeekBuilder,
    this.teachingDate,
  });
  final Widget Function(
    AgendaTerm?,
    List<AgendaGridItem> Function(DateTime, int),
    VoidCallback,
    VoidCallback,
  )?
  teachingWeekBuilder;
  final DateTime? Function()? teachingDate;
  final TimetableData data;
  final AgendaStore? store;
  final DateTime? initialDate;
  final bool initialDay;
  final ValueChanged<DateTime>? onDateChanged;
  final ValueChanged<bool>? onDayViewChanged;
  final bool sundayFirst;
  final void Function(CourseSession, DateTime, int)? onOpenCourse, onEditCourse;
  final void Function(DateTime, int, int)? onNewCourse;
  final ValueChanged<ExamEntry>? onOpenExam;
  final void Function(CourseSession, int)? onOpenUndatedCourse;
  @override
  State<AgendaCalendar> createState() => _AgendaCalendarState();
}

class _AgendaCalendarState extends State<AgendaCalendar> {
  late final AgendaStore _store;
  late DateTime _date;
  AgendaDocument _document = AgendaDocument();
  bool _day = false;
  late int _undatedWeek;
  String? _error;
  @override
  void initState() {
    super.initState();
    _store = widget.store ?? AgendaStore();
    _date = agendaDay(widget.initialDate ?? DateTime.now());
    _day = widget.initialDay;
    _undatedWeek = widget.data.currentWeek.clamp(1, widget.data.totalWeeks);
    agendaChanged.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(covariant AgendaCalendar old) {
    super.didUpdateWidget(old);
    if (widget.initialDate != old.initialDate && widget.initialDate != null) {
      _date = agendaDay(widget.initialDate!);
    }
    if (old.data.termName != widget.data.termName ||
        _undatedWeek > widget.data.totalWeeks) {
      _undatedWeek = widget.data.currentWeek.clamp(1, widget.data.totalWeeks);
    }
  }

  void _setDate(DateTime date) {
    if (date.isBefore(DateTime(1900)) || date.isAfter(DateTime(2200, 12, 31))) {
      return;
    }
    setState(() => _date = agendaDay(date));
    widget.onDateChanged?.call(_date);
  }

  @override
  void dispose() {
    agendaChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await _store.read();
      if (mounted) {
        setState(() {
          _document = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '个人日程暂时无法读取，原数据已保留，请重试');
    }
  }

  AgendaTerm? get _term => _document.term(widget.data.termName);
  AgendaTerm? get _courseTerm =>
      _term ??
      (widget.data.termStartDate == null
          ? null
          : AgendaTerm(
              id: widget.data.termName,
              monday: TimetableData.mondayOf(widget.data.termStartDate!),
              weeks: widget.data.totalWeeks,
            ));
  Future<bool> _update(AgendaDocument Function(AgendaDocument) change) async {
    try {
      await _store.update(change);
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = '保存失败，原数据已保留，请重试');
      return false;
    }
  }

  Future<bool> _confirm(String title, String content) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(content)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认'),
            ),
          ],
        ),
      ) ??
      false;
  List<AgendaGridItem> _items(DateTime start, int count) {
    final result = <AgendaGridItem>[];
    for (var i = 0; i < count; i++) {
      final date = start.add(Duration(days: i));
      final week = _courseTerm?.weekOn(date);
      if (week != null) {
        for (final c in widget.data.sessions.where(
          (c) => c.day == date.weekday && c.weeks.contains(week),
        )) {
          result.add(
            AgendaGridItem(
              id: 'course:${c.id}:$date',
              title: c.name,
              date: date,
              start: PeriodTimes.startMinutes(c.startPeriod),
              end: PeriodTimes.endMinutes(c.endPeriod),
              detail: c.room,
              color: AppColors.pigmentFor(c.name).$2,
              onTap: () => widget.onOpenCourse?.call(c, date, week),
              onEdit: () => widget.onEditCourse?.call(c, date, week),
            ),
          );
        }
      }
      for (final x in widget.data.exams.where(
        (x) => agendaDay(x.date) == date,
      )) {
        final a = PeriodTimes.parseTime(x.startTime),
            b = PeriodTimes.parseTime(x.endTime);
        final timed = a != null && b != null && a < b && b <= 1440;
        result.add(
          AgendaGridItem(
            id: 'exam:${x.id}',
            title: '考试 · ${x.name}',
            date: date,
            start: timed ? a : null,
            end: timed ? b : null,
            color: AppColors.danger,
            detail: x.room,
            onTap: () => widget.onOpenExam?.call(x),
          ),
        );
      }
      for (final o in _document.onDate(date)) {
        final e = o.event;
        result.add(
          AgendaGridItem(
            id: o.key,
            title: '${e.done ? '✓ ' : ''}${e.title}',
            date: date,
            start: e.start,
            end: e.end,
            color: AppColors.accent,
            detail: e.location,
            onTap: () => _open(o),
            onEdit: () => _edit(o),
          ),
        );
      }
    }
    return result;
  }

  Future<void> _new() async {
    _date = agendaDay(widget.teachingDate?.call() ?? _date);
    final event = await editAgendaEvent(
      context,
      document: _document,
      date: _date,
      termId: widget.data.termName,
    );
    if (event != null && mounted) await _saveEvent(event);
  }

  Future<bool> _saveEvent(
    AgendaEvent event, {
    AgendaOccurrence? occurrence,
    bool one = false,
    bool checkConflicts = true,
  }) async {
    final conflicts = checkConflicts
        ? agendaConflicts(
            _document,
            event,
            timetable: widget.data,
            excludingOccurrenceKey: one ? occurrence?.key : null,
          )
        : <String>[];
    if (conflicts.isNotEmpty &&
        !await _confirm(
          '时间存在重叠',
          '此日程与以下安排重叠，是否仍保留并列显示？\n${conflicts.take(20).join('\n')}',
        )) {
      return false;
    }
    return _update((d) {
      if (one && occurrence?.week != null) {
        final original = d.events.firstWhere(
          (e) => e.id == occurrence!.seriesId,
        );
        final term = d.term(original.termId!)!;
        final base = term.dateFor(occurrence!.week!, 1);
        final selected =
            event.date ?? term.dateFor(occurrence.week!, event.weekday);
        final offset = DateTime.utc(
          selected.year,
          selected.month,
          selected.day,
        ).difference(DateTime.utc(base.year, base.month, base.day)).inDays;
        return d.copyWith(
          exceptions: [
            ...d.exceptions.where(
              (x) => !(x.seriesId == original.id && x.week == occurrence.week),
            ),
            AgendaException(
              seriesId: original.id,
              week: occurrence.week!,
              replacement: event,
              dayOffset: offset,
            ),
          ],
        );
      }
      if (d.events.any((e) => e.id == event.id)) {
        return d.copyWith(
          events: [
            for (final e in d.events)
              if (e.id == event.id) event else e,
          ],
        );
      }
      return d.copyWith(events: [...d.events, event]);
    });
  }

  Future<void> _open(AgendaOccurrence o) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .85,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(o.event.title),
                  subtitle: Text(
                    '${agendaDateLabel(o.date)} ${o.event.allDay ? '全天' : '${agendaTime(o.event.start!)}–${agendaTime(o.event.end!)}'}\n${o.event.location}\n${o.event.notes}',
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('编辑'),
                  onTap: () => Navigator.pop(context, 'edit'),
                ),
                ListTile(
                  leading: const Icon(Icons.check),
                  title: Text(o.event.done ? '标为未完成' : '完成日程'),
                  onTap: () => Navigator.pop(context, 'done'),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('删除日程'),
                  onTap: () => Navigator.pop(context, 'delete'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'edit') await _edit(o);
    if (action == 'delete') await _delete(o);
    if (action == 'done') {
      if (o.week != null) {
        final e = AgendaEvent(
          id: o.event.id,
          title: o.event.title,
          date: o.date,
          start: o.event.start,
          end: o.event.end,
          done: !o.event.done,
          location: o.event.location,
          notes: o.event.notes,
        );
        await _saveEvent(e, occurrence: o, one: true, checkConflicts: false);
      } else {
        await _update(
          (d) => d.copyWith(
            events: [
              for (final e in d.events)
                if (e.id == o.event.id) e.copyWith(done: !e.done) else e,
            ],
          ),
        );
      }
    }
  }

  Future<bool?> _scope(String verb) async {
    return showDialog<bool>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('$verb重复日程'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('仅这一次'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('整个系列（保留已有单次例外）'),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(AgendaOccurrence o) async {
    final one = o.week == null ? false : await _scope('编辑');
    if (one == null || !mounted) return;
    final source = one
        ? AgendaEvent(
            id: o.event.id,
            title: o.event.title,
            date: o.date,
            start: o.event.start,
            end: o.event.end,
            done: o.event.done,
            location: o.event.location,
            notes: o.event.notes,
          )
        : _document.events.firstWhere(
            (e) => e.id == (o.seriesId ?? o.event.id),
          );
    final e = await editAgendaEvent(
      context,
      document: _document,
      event: source,
    );
    if (e != null && mounted) await _saveEvent(e, occurrence: o, one: one);
  }

  Future<void> _delete(AgendaOccurrence o) async {
    final one = o.week == null ? false : await _scope('删除');
    if (one == null) return;
    await _update(
      (d) => one
          ? d.copyWith(
              exceptions: [
                ...d.exceptions.where(
                  (x) => !(x.seriesId == o.seriesId && x.week == o.week),
                ),
                AgendaException(
                  seriesId: o.seriesId!,
                  week: o.week!,
                  cancelled: true,
                ),
              ],
            )
          : d.copyWith(
              events: d.events
                  .where((e) => e.id != (o.seriesId ?? o.event.id))
                  .toList(),
              exceptions: d.exceptions
                  .where((x) => x.seriesId != (o.seriesId ?? o.event.id))
                  .toList(),
            ),
    );
  }

  Future<void> _anchor() async {
    final name = TextEditingController(text: widget.data.termName);
    final count = TextEditingController(
      text:
          '${_term?.weeks ?? (widget.data.termName.isEmpty ? 24 : widget.data.totalWeeks)}',
    );
    String? error;
    final chosen = await showDialog<({String id, int weeks})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, updateDialog) => AlertDialog(
          title: const Text('设置教学日历'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: '学期名称',
                    helperText: '与当前课表使用相同的学期名称',
                  ),
                ),
                TextField(
                  key: const Key('term-weeks'),
                  controller: count,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '总教学周数（1–60）'),
                ),
                const Text(
                  '同名学期调整日期；新名称创建另一学期，已有日程不会自动迁移。',
                  style: TextStyle(fontSize: 12),
                ),
                if (error != null)
                  Text(error!, style: TextStyle(color: AppColors.danger)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final id = name.text.trim(), weeks = int.tryParse(count.text);
                var needed = 1;
                for (final e in _document.events.where((e) => e.termId == id)) {
                  for (final w in e.weeks) {
                    if (w > needed) needed = w;
                  }
                }
                for (final x in _document.exceptions) {
                  final e = _document.events
                      .where((e) => e.id == x.seriesId)
                      .firstOrNull;
                  if (e?.termId == id && x.week > needed) needed = x.week;
                }
                if (id == widget.data.termName) {
                  for (final c in widget.data.sessions) {
                    for (final w in c.weeks) {
                      if (w > needed) needed = w;
                    }
                  }
                }
                if (id.isEmpty || weeks == null || weeks < 1 || weeks > 60) {
                  updateDialog(() => error = '请填写学期名称和 1–60 周');
                  return;
                }
                if (weeks < needed) {
                  updateDialog(() => error = '已有安排需要至少 $needed 周，请先调整相关安排');
                  return;
                }
                Navigator.pop(ctx, (id: id, weeks: weeks));
              },
              child: const Text('选择首周周一'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    count.dispose();
    if (chosen == null || !mounted) return;
    final old = _document.term(chosen.id);
    final initial =
        old?.monday ??
        (chosen.id == widget.data.termName
            ? widget.data.termStartDate
            : null) ??
        _date;
    final date = await showDatePicker(
      context: context,
      initialDate: TimetableData.mondayOf(initial),
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      selectableDayPredicate: (d) => d.weekday == 1,
    );
    if (date == null || !mounted) return;
    final changes = old == null
        ? <AnchorChange>[]
        : _document.previewAnchor(chosen.id, date);
    final text =
        '学期：${chosen.id}\n总教学周数：${chosen.weeks}\n首周周一：${agendaDateLabel(date)}\n固定日期日程不会移动；其他学期不受影响。\n${changes.isEmpty ? '没有重复日程的日期发生变化。' : changes.map((c) => '${c.title}: ${agendaDateLabel(c.before)} → ${agendaDateLabel(c.after)}').join('\n')}';
    if (!await _confirm('校历变更预览', text) || !mounted) return;
    await _update(
      (d) => d.copyWith(
        terms: [
          for (final term in d.terms)
            if (term.id != chosen.id) term,
          AgendaTerm(id: chosen.id, monday: date, weeks: chosen.weeks),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = _day
        ? _date
        : _date.subtract(
            Duration(
              days: widget.sundayFirst ? _date.weekday % 7 : _date.weekday - 1,
            ),
          );
    final items = _items(start, _day ? 1 : 7);
    final week = _courseTerm?.weekOn(_date);
    final anchorMismatch =
        _term?.monday != null &&
        widget.data.termStartDate != null &&
        _term!.monday != TimetableData.mondayOf(widget.data.termStartDate!);
    if (widget.teachingWeekBuilder != null && !_day) {
      return Column(
        children: [
          if (anchorMismatch)
            TextButton(
              onPressed: _anchor,
              child: const Text('校历待核对：官方日期发生变化，预览后确认'),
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
                TextButton(onPressed: _load, child: const Text('重试')),
              ],
            ),
          Expanded(
            child: widget.teachingWeekBuilder!(
              _courseTerm,
              _items,
              _new,
              _anchor,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: '上一段日期',
                    onPressed: () =>
                        _setDate(_date.subtract(Duration(days: _day ? 1 : 7))),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  TextButton(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2200, 12, 31),
                      );
                      if (date != null && mounted) _setDate(date);
                    },
                    child: Text(agendaDateLabel(_date)),
                  ),
                  IconButton(
                    tooltip: '下一段日期',
                    onPressed: () =>
                        _setDate(_date.add(Duration(days: _day ? 1 : 7))),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  IconButton(
                    tooltip: '添加个人日程',
                    onPressed: _new,
                    icon: const Icon(Icons.event_available_outlined),
                  ),
                  IconButton(
                    tooltip: '设置教学日历',
                    onPressed: _anchor,
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                  TextButton(
                    onPressed: () => _setDate(DateTime.now()),
                    child: const Text('今天'),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _day = !_day);
                      widget.onDayViewChanged?.call(_day);
                    },
                    child: Text(_day ? '周视图' : '日视图'),
                  ),
                ],
              ),
              Text(
                '${widget.data.termName.isEmpty ? '个人日历' : widget.data.termName} · ${week == null ? '非教学周 / 校历未设置' : '第 $week 教学周'}',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              if (anchorMismatch)
                TextButton(
                  onPressed: _anchor,
                  child: const Text('校历待核对：官方日期发生变化，预览后确认'),
                ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: AppColors.danger)),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              children: [
                if (_courseTerm?.monday == null &&
                    widget.data.sessions.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '课程尚未关联开学日期，按教学周列出；设置教学日历后会合并到日期网格。',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        DropdownButton<int>(
                          value: _undatedWeek,
                          items: [
                            for (var w = 1; w <= widget.data.totalWeeks; w++)
                              DropdownMenuItem(
                                value: w,
                                child: Text('第 $w 教学周课程（未关联日期）'),
                              ),
                          ],
                          onChanged: (w) {
                            if (w != null) setState(() => _undatedWeek = w);
                          },
                        ),
                        for (final c in widget.data.forWeek(_undatedWeek))
                          ListTile(
                            title: Text(c.name),
                            subtitle: Text(
                              '周${['一', '二', '三', '四', '五', '六', '日'][c.day - 1]} ${PeriodTimes.rangeLabel(c.startPeriod, c.endPeriod)} · ${c.room}',
                            ),
                            onTap: () => widget.onOpenUndatedCourse?.call(
                              c,
                              _undatedWeek,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                AgendaMinuteGrid(
                  startDate: start,
                  dayCount: _day ? 1 : 7,
                  items: items,
                  onEmptyLongPress: _emptyAction,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _emptyAction(DateTime date, int minute) async {
    final week = _courseTerm?.weekOn(date);
    final courseWeek = week != null && week <= widget.data.totalWeeks;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('${agendaDateLabel(date)} ${agendaTime(minute)}'),
            ),
            ListTile(
              title: const Text('添加个人日程'),
              onTap: () => Navigator.pop(context, 'event'),
            ),
            if (courseWeek && widget.onNewCourse != null)
              ListTile(
                title: Text('新增课程 · 第 $week 教学周'),
                onTap: () => Navigator.pop(context, 'course'),
              )
            else
              const ListTile(title: Text('此日期无明确教学周，可添加个人日程')),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'course' && courseWeek) {
      widget.onNewCourse?.call(date, _nearestPeriod(minute), week);
    }
    if (action == 'event') {
      final event = await editAgendaEvent(
        context,
        document: _document,
        date: date,
        termId: widget.data.termName,
      );
      if (event != null && mounted) await _saveEvent(event);
    }
  }

  int _nearestPeriod(int minute) {
    var best = 1;
    for (var i = 1; i <= 12; i++) {
      if ((PeriodTimes.startMinutes(i) - minute).abs() <
          (PeriodTimes.startMinutes(best) - minute).abs()) {
        best = i;
      }
    }
    return best;
  }
}
