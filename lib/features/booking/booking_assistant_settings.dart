import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import 'booking_assistant_model.dart';
import 'booking_presets.dart';
import 'booking_reminder.dart';
import 'booking_reminder_card.dart';

class BookingAssistantSettings extends StatefulWidget {
  const BookingAssistantSettings({
    super.key,
    required this.owner,
    this.saved,
    this.onDraftChanged,
    this.storageWarning,
    this.reminders,
  });
  final ValueChanged<Map<String, dynamic>>? onDraftChanged;
  final String? storageWarning;
  final BookingReminders? reminders;
  final String owner;
  final Map<String, dynamic>? saved;
  @override
  State<BookingAssistantSettings> createState() => _SettingsState();
}

class _SettingsState extends State<BookingAssistantSettings> {
  final _courts = TextEditingController(text: '1,2,3');
  final _people = <(TextEditingController, TextEditingController)>[];
  late DateTime _date, _execute;
  final _slots = <BookingTimeSlot>[const BookingTimeSlot('15:30', '17:00')];
  bool _anyCourt = true;
  bool _auto = false, _remember = true;
  String? _error;
  Timer? _draftTimer;
  late BookingPresets _presets;
  Map<String, dynamic> _draft() => {
    ..._presets.toJson(),
    'date': bookingDate(_date),
    'executeAt': _execute.toIso8601String(),
    'executionClock': _time(TimeOfDay.fromDateTime(_execute)),
    'customCourtsText': _courts.text,
    'anyCourt': _anyCourt,
    'remember': _remember,
    'courts': _anyCourt
        ? List.generate(12, (i) => i + 1)
        : _courts.text
              .split(RegExp(r'[,，\s]+'))
              .where((s) => s.isNotEmpty)
              .map((s) => int.tryParse(s) ?? 0)
              .toList(),
    'slots': _slots.map((s) => s.toJson()).toList(),
    'companions': _people
        .map((p) => {'name': p.$1.text, 'no': p.$2.text})
        .toList(),
  };
  void _scheduleDraft() {
    if (widget.onDraftChanged == null) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) widget.onDraftChanged?.call(_draft());
    });
  }

  void _edit(VoidCallback change) {
    setState(change);
    _scheduleDraft();
  }

  @override
  void initState() {
    super.initState();
    _presets = BookingPresets.fromDraft(widget.saved);
    final now = DateTime.now();
    _execute = DateTime(now.year, now.month, now.day, now.hour, now.minute + 5);
    _date = DateUtils.dateOnly(_execute);
    final saved = widget.saved == null
        ? null
        : {..._presets.selectedPreferences, ...widget.saved!};
    if (saved?['courts'] is List) {
      _courts.text = (saved!['courts'] as List).join(',');
    }
    if (saved?['customCourtsText'] is String) {
      _courts.text = saved!['customCourtsText'] as String;
    }
    if (saved?['date'] is String) {
      _date = DateTime.tryParse(saved!['date'] as String) ?? _date;
    }
    if (saved?['executeAt'] is String) {
      _execute = DateTime.tryParse(saved!['executeAt'] as String) ?? _execute;
    }
    _courts.addListener(_scheduleDraft);
    _anyCourt = saved?['anyCourt'] != false;
    final savedSlots = saved?['slots'];
    if (savedSlots is List) {
      final restored = <BookingTimeSlot>[];
      for (final item in savedSlots.take(10)) {
        if (item is Map && item['start'] is String && item['end'] is String) {
          final slot = BookingTimeSlot(
            item['start'] as String,
            item['end'] as String,
          );
          if (RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(slot.start) &&
              RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(slot.end)) {
            restored.add(slot);
          }
        }
      }
      if (restored.isNotEmpty) {
        _slots.clear();
        _slots.addAll(restored);
      }
    }
    final list = saved?['companions'];
    if (list is List) {
      for (final item in list.take(5)) {
        if (item is Map) {
          _add(
            name: item['name'] is String ? item['name'] as String : '',
            no: item['no'] is String ? item['no'] as String : '',
          );
        }
      }
      _remember = saved?['presets'] is List && saved?['remember'] is bool
          ? saved!['remember'] as bool
          : true;
    }
    if (_people.isEmpty) _add();
    if (saved?['executeAt'] == null && _presets.selected != null) {
      _loadPreset(_presets.selected!);
    }
  }

  void _loadPreset(String id) {
    _presets.selected = id;
    final saved = _presets.selectedPreferences;
    _auto = false;
    final clock = saved['executionClock'];
    if (clock is String &&
        RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(clock)) {
      final parts = clock.split(':');
      _execute = DateTime(
        _date.year,
        _date.month,
        _date.day,
        int.parse(parts[0]),
        int.parse(parts[1]),
      );
    }
    _anyCourt = saved['anyCourt'] != false;
    _courts.text =
        saved['customCourtsText'] as String? ??
        (saved['courts'] as List? ?? []).join(',');
    for (final pair in _people) {
      pair.$1.dispose();
      pair.$2.dispose();
    }
    _people.clear();
    for (final item in (saved['companions'] as List? ?? []).take(5)) {
      if (item is Map) {
        _add(
          name: item['name'] as String? ?? '',
          no: item['no'] as String? ?? '',
        );
      }
    }
    if (_people.isEmpty) _add();
    _slots.clear();
    for (final item in (saved['slots'] as List? ?? []).take(10)) {
      if (item is Map && item['start'] is String && item['end'] is String) {
        _slots.add(BookingTimeSlot(item['start'], item['end']));
      }
    }
    if (_slots.isEmpty) _slots.add(const BookingTimeSlot('15:30', '17:00'));
  }

  Future<void> _namePreset({bool rename = false}) async {
    final input = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(rename ? '重命名预设' : '另存为预设'),
        content: TextField(
          controller: input,
          autofocus: true,
          maxLength: 40,
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => null,
          decoration: const InputDecoration(labelText: '预设名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, input.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    input.dispose();
    if (!mounted || name == null) return;
    try {
      _edit(() {
        if (rename) {
          _presets.rename(name);
        } else {
          _presets.save(name, _draft());
        }
      });
    } on ArgumentError catch (_) {
      setState(() => _error = '预设名称不能为空、过长或重复');
    }
  }

  void _add({String name = '', String no = ''}) {
    final pair = (
      TextEditingController(text: name),
      TextEditingController(text: no),
    );
    pair.$1.addListener(_scheduleDraft);
    pair.$2.addListener(_scheduleDraft);
    _people.add(pair);
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    widget.onDraftChanged?.call(_draft());
    _courts.dispose();
    for (final p in _people) {
      p.$1.dispose();
      p.$2.dispose();
    }
    super.dispose();
  }

  String _time(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  Widget _card(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    ),
  );
  Future<void> _chooseExecutionDate() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _execute.isBefore(now) ? now : DateUtils.dateOnly(_execute),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      _edit(
        () => _execute = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _execute.hour,
          _execute.minute,
        ),
      );
    }
  }

  Future<void> _chooseDate() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(now)
          ? now
          : _date.isAfter(now.add(const Duration(days: 7)))
          ? now.add(const Duration(days: 7))
          : _date,
      firstDate: now,
      lastDate: now.add(const Duration(days: 7)),
    );
    if (picked != null && mounted) {
      _edit(() {
        _date = picked;
      });
    }
  }

  Future<void> _pickTime(int kind, {int? slotIndex}) async {
    final slot = slotIndex == null ? null : _slots[slotIndex];
    final text = kind == 0 ? slot?.start : slot?.end;
    final initial = text == null
        ? TimeOfDay.fromDateTime(_execute)
        : TimeOfDay(
            hour: int.parse(text.split(':')[0]),
            minute: int.parse(text.split(':')[1]),
          );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    _edit(() {
      if (slotIndex == null) {
        _execute = DateTime(
          _execute.year,
          _execute.month,
          _execute.day,
          picked.hour,
          picked.minute,
        );
      } else {
        _slots[slotIndex] = BookingTimeSlot(
          kind == 0 ? _time(picked) : slot!.start,
          kind == 1 ? _time(picked) : slot!.end,
        );
      }
    });
  }

  void _moveSlot(int index, int offset) => _edit(() {
    final slot = _slots.removeAt(index);
    _slots.insert(index + offset, slot);
  });

  void _finish() {
    final courts = _courts.text
        .split(RegExp(r'[,，\s]+'))
        .where((s) => s.isNotEmpty)
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final plan = BookingPlan(
      date: _date,
      executeAt: _execute,
      slots: List.unmodifiable(_slots),
      courts: _anyCourt ? List.generate(12, (i) => i + 1) : courts,
      companions: _people
          .map((p) => BookingCompanion(p.$1.text.trim(), p.$2.text.trim()))
          .toList(),
      autoCreate: _auto,
    );
    final error = plan.validate(DateTime.now(), owner: widget.owner);
    if (error != null) {
      _edit(() => _error = error);
      return;
    }
    widget.onDraftChanged?.call(_draft());
    Navigator.pop(context, (plan: plan, remember: _remember));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('预约助手')),
    backgroundColor: AppColors.canvas,
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '提前准备，到点执行',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '仅在 Android 应用前台运行。请保持预约页打开和网络畅通；切到后台会停止。',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 20),
            if (widget.storageWarning != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  widget.storageWarning!,
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            _card('预约预设', [
              if (_presets.entries.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey(
                    'preset-${_presets.selected}-${_presets.entries.length}',
                  ),
                  initialValue: _presets.selected,
                  isExpanded: true,
                  items: [
                    for (final p in _presets.entries)
                      DropdownMenuItem(
                        value: p['id'] as String,
                        child: Text(
                          p['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) _edit(() => _loadPreset(id));
                  },
                ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => _namePreset(),
                    child: const Text('另存为'),
                  ),
                  if (_presets.selected != null) ...[
                    TextButton(
                      onPressed: () => _edit(() => _presets.update(_draft())),
                      child: const Text('更新预设'),
                    ),
                    TextButton(
                      onPressed: () => _namePreset(rename: true),
                      child: const Text('重命名'),
                    ),
                    TextButton(
                      onPressed: () => _edit(() {
                        _presets.deleteSelected();
                        if (_presets.selected != null) {
                          _loadPreset(_presets.selected!);
                        }
                      }),
                      child: const Text('删除预设'),
                    ),
                  ],
                ],
              ),
              const Text('人员、时段与场地偏好按账号加密保存在本机；执行日期与本次授权单独设置。'),
            ]),
            _card('场地与时段', [
              const Text('南湖羽毛球馆 · 按备选时段顺序选择'),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _anyCourt,
                onChanged: (value) => _edit(() => _anyCourt = value),
                title: const Text('不限场地'),
                subtitle: const Text('在全部 12 块场地中寻找可约场次，优先保证备选时段。'),
              ),
              if (!_anyCourt)
                TextField(
                  controller: _courts,
                  decoration: const InputDecoration(
                    labelText: '场地优先顺序',
                    helperText: '例如 3,1,2；只尝试这些场地，范围 1–12',
                  ),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('预约日期'),
                subtitle: Text(bookingDate(_date)),
                onTap: _chooseDate,
              ),
              for (var i = 0; i < _slots.length; i++) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        i == 0 ? '第一优先' : '备选 ${i + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (i > 0)
                      IconButton(
                        tooltip: '提高时段优先级',
                        onPressed: () => _moveSlot(i, -1),
                        icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                      ),
                    if (i < _slots.length - 1)
                      IconButton(
                        tooltip: '降低时段优先级',
                        onPressed: () => _moveSlot(i, 1),
                        icon: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 20,
                        ),
                      ),
                    if (_slots.length > 1)
                      IconButton(
                        tooltip: '删除时段',
                        onPressed: () => _edit(() => _slots.removeAt(i)),
                        icon: const Icon(Icons.close, size: 20),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      key: ValueKey('slot-$i-start'),
                      onPressed: () => _pickTime(0, slotIndex: i),
                      child: Text('开始 ${_slots[i].start}'),
                    ),
                    OutlinedButton(
                      key: ValueKey('slot-$i-end'),
                      onPressed: () => _pickTime(1, slotIndex: i),
                      child: Text('结束 ${_slots[i].end}'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (_slots.length < 10)
                TextButton.icon(
                  onPressed: () => _edit(
                    () => _slots.add(const BookingTimeSlot('09:00', '10:00')),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('添加备选时段'),
                ),
              Text(
                '先找第一优先时段，再尝试后续备选；每次只预约一个官方完整场次，不拼接时段。最多设置 10 个。',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ]),
            _card('同行人（不含本人）', [
              const Text('至少 1 人，最多 5 人。校内填统一认证账号，校外填身份证号。'),
              for (var i = 0; i < _people.length; i++) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '同行人 ${i + 1}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (_people.length > 1)
                      IconButton(
                        tooltip: '移除同行人',
                        onPressed: () {
                          _edit(() {
                            final removed = _people.removeAt(i);
                            removed.$1.dispose();
                            removed.$2.dispose();
                          });
                        },
                        icon: const Icon(Icons.close, size: 20),
                      ),
                  ],
                ),
                TextField(
                  controller: _people[i].$1,
                  decoration: const InputDecoration(labelText: '姓名'),
                  maxLength: 40,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
                ),
                TextField(
                  controller: _people[i].$2,
                  decoration: const InputDecoration(labelText: '统一认证账号／身份证号'),
                  maxLength: 32,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
                  autocorrect: false,
                  enableSuggestions: false,
                ),
              ],
              if (_people.length < 5)
                TextButton.icon(
                  onPressed: () => _edit(() => _add()),
                  icon: const Icon(Icons.person_add_outlined),
                  label: const Text('添加同行人'),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _remember,
                onChanged: (v) => _edit(() => _remember = v ?? false),
                title: const Text('在本机加密保存人员和预约偏好'),
                subtitle: const Text('返回自动保留本次草稿；勾选后加密保存，重启也可恢复。取消勾选将清除本机保存。'),
              ),
            ]),
            _card('抢场安排', [
              const Text('执行日期是助手开始操作的日期；可预约的目标场次日期以当天官方页面为准。'),
              ListTile(
                title: const Text('执行日期'),
                subtitle: Text(bookingDate(_execute)),
                onTap: _chooseExecutionDate,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('执行时间'),
                subtitle: Text(_time(TimeOfDay.fromDateTime(_execute))),
                onTap: () => _pickTime(2),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final day in [0, 1])
                    ActionChip(
                      label: Text(day == 0 ? '今天 06:00' : '明天 06:00'),
                      onPressed: () {
                        final now = DateTime.now();
                        _edit(
                          () => _execute = DateTime(
                            now.year,
                            now.month,
                            now.day + day,
                            6,
                          ),
                        );
                      },
                    ),
                  for (final time in [
                    const TimeOfDay(hour: 6, minute: 0),
                    const TimeOfDay(hour: 12, minute: 30),
                  ])
                    ActionChip(
                      label: Text(_time(time)),
                      onPressed: () => _edit(
                        () => _execute = DateTime(
                          _execute.year,
                          _execute.month,
                          _execute.day,
                          time.hour,
                          time.minute,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _auto,
                onChanged: (v) => _edit(() => _auto = v ?? false),
                title: const Text('自动创建预约'),
                subtitle: const Text(
                  '我已阅读官方预约与收费规则，同意创建所选场次订单。可能产生待支付订单，付款由我操作。',
                ),
              ),
              Text(
                _auto
                    ? '到点刷新、选择、校验并创建一次预约；结果不明时停止，请检查我的预约。'
                    : '到点选择并填写官方表单，完成官方人员校验后由你继续提交。',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ]),
            if (widget.reminders != null)
              BookingReminderCard(
                account: widget.owner,
                executeAt: _execute,
                reminders: widget.reminders!,
                onPrepare: () {
                  widget.onDraftChanged?.call(_draft());
                  Navigator.pop(context);
                },
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: TextStyle(color: AppColors.danger)),
              ),
            FilledButton.icon(
              onPressed: _finish,
              icon: const Icon(Icons.timer_outlined),
              label: const Text('确认配置，开始等待'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    ),
  );
}
