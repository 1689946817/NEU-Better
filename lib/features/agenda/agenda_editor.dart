import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import 'agenda_models.dart';

String agendaDateLabel(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String agendaTime(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
Future<AgendaEvent?> editAgendaEvent(
  BuildContext context, {
  required AgendaDocument document,
  AgendaEvent? event,
  DateTime? date,
  String? title,
  String? termId,
}) => showModalBottomSheet<AgendaEvent>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: AgendaEventEditor(
      document: document,
      event: event,
      initialDate: date,
      initialTitle: title,
      initialTermId: termId,
    ),
  ),
);

class AgendaEventEditor extends StatefulWidget {
  const AgendaEventEditor({
    super.key,
    required this.document,
    this.event,
    this.initialDate,
    this.initialTitle,
    this.initialTermId,
  });
  final AgendaDocument document;
  final AgendaEvent? event;
  final DateTime? initialDate;
  final String? initialTitle, initialTermId;
  @override
  State<AgendaEventEditor> createState() => _AgendaEventEditorState();
}

class _AgendaEventEditorState extends State<AgendaEventEditor> {
  late final TextEditingController _title,
      _start,
      _end,
      _weeks,
      _location,
      _notes;
  late DateTime _date;
  late bool _allDay, _weekly;
  String? _termId, _error;
  late int _weekday;
  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _title = TextEditingController(text: e?.title ?? widget.initialTitle ?? '');
    _start = TextEditingController(text: agendaTime(e?.start ?? 540));
    _end = TextEditingController(text: agendaTime(e?.end ?? 600));
    _weeks = TextEditingController(text: e?.weeks.join(',') ?? '1');
    _date = e?.date ?? widget.initialDate ?? agendaDay(DateTime.now());
    _allDay = e?.allDay ?? true;
    _weekly = e?.termId != null;
    _termId =
        e?.termId ??
        (widget.document.term(widget.initialTermId ?? '') == null
            ? null
            : widget.initialTermId);
    _weekday = e?.weekday ?? _date.weekday;
    _location = TextEditingController(text: e?.location ?? '');
    _notes = TextEditingController(text: e?.notes ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _start.dispose();
    _end.dispose();
    _weeks.dispose();
    _location.dispose();
    _notes.dispose();
    super.dispose();
  }

  int? _minute(String text, {bool end = false}) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(text.trim());
    if (m == null) return null;
    final h = int.parse(m[1]!);
    final min = int.parse(m[2]!);
    if (min > 59 || h > 24 || (h == 24 && (!end || min != 0))) return null;
    return h * 60 + min;
  }

  void _save() {
    try {
      final start = _minute(_start.text), end = _minute(_end.text, end: true);
      if (!_allDay && (start == null || end == null || start >= end)) {
        throw ArgumentError('结束时间必须晚于开始，开始使用 00:00–23:59，结束可用 24:00；跨午夜请拆为两天');
      }
      final weeks = <int>{};
      if (_weekly) {
        final term = _termId == null ? null : widget.document.term(_termId!);
        if (term?.monday == null) throw ArgumentError('请先在日历中设置学期首周周一');
        for (final token in _weeks.text.split(RegExp(r'[,，\s]+'))) {
          final w = int.tryParse(token);
          if (w == null || w < 1 || w > term!.weeks) {
            throw ArgumentError('周次应为 1–${term!.weeks}，用逗号分隔');
          }
          weeks.add(w);
        }
      }
      final result = AgendaEvent(
        id: widget.event?.id ?? agendaId(),
        title: _title.text.trim(),
        date: _weekly ? null : _date,
        termId: _weekly ? _termId : null,
        weeks: weeks,
        weekday: _weekday,
        start: _allDay ? null : start,
        end: _allDay ? null : end,
        done: widget.event?.done ?? false,
        location: _location.text.trim(),
        notes: _notes.text.trim(),
      );
      Navigator.of(context).pop(result);
    } catch (e) {
      setState(
        () => _error = e.toString().replaceFirst('Invalid argument(s): ', ''),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * .9,
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.event == null ? '添加个人日程' : '编辑个人日程',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('event-title'),
                controller: _title,
                maxLength: 200,
                decoration: const InputDecoration(labelText: '标题'),
              ),
              TextField(
                controller: _location,
                maxLength: 200,
                decoration: const InputDecoration(labelText: '地点（可选）'),
              ),
              TextField(
                controller: _notes,
                maxLength: 10000,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(labelText: '备注（可选）'),
              ),
              if (widget.event == null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('按教学周重复'),
                  value: _weekly,
                  onChanged: (v) => setState(() => _weekly = v),
                ),
              if (_weekly) ...[
                DropdownButtonFormField<String>(
                  initialValue: _termId,
                  decoration: const InputDecoration(labelText: '所属学期'),
                  isExpanded: true,
                  items: [
                    for (final t in widget.document.terms)
                      DropdownMenuItem(
                        value: t.id,
                        child: Text(t.id, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _termId = v),
                ),
                TextField(
                  controller: _weeks,
                  decoration: const InputDecoration(labelText: '周次（例如 1,2,4）'),
                ),
                DropdownButtonFormField<int>(
                  initialValue: _weekday,
                  decoration: const InputDecoration(labelText: '星期'),
                  items: [
                    for (var i = 1; i <= 7; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          '周${['一', '二', '三', '四', '五', '六', '日'][i - 1]}',
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _weekday = v!),
                ),
                if (widget.document.term(_termId ?? '')?.monday != null)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final mode in ['全周', '单周', '双周'])
                        ActionChip(
                          label: Text(mode),
                          onPressed: () {
                            final term = widget.document.term(_termId!)!;
                            _weeks.text = [
                              for (var w = 1; w <= term.weeks; w++)
                                if (mode == '全周' ||
                                    (mode == '单周' ? w.isOdd : w.isEven))
                                  w,
                            ].join(',');
                          },
                        ),
                    ],
                  ),
                if (_termId == null ||
                    widget.document.term(_termId!)?.monday == null)
                  const Text('尚未设置明确的学期锚点，请先在日历中设置。'),
              ] else
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(agendaDateLabel(_date)),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2200),
                    );
                    if (d != null) setState(() => _date = d);
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('全天'),
                value: _allDay,
                onChanged: (v) => setState(() => _allDay = v),
              ),
              if (!_allDay)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('event-start'),
                        controller: _start,
                        decoration: const InputDecoration(
                          labelText: '开始 HH:mm',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('event-end'),
                        controller: _end,
                        decoration: const InputDecoration(
                          labelText: '结束 HH:mm',
                        ),
                      ),
                    ),
                  ],
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(color: AppColors.danger),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _save, child: const Text('保存日程')),
            ],
          ),
        ),
      ),
    ),
  );
}
