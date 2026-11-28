import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import 'booking_reminder.dart';

class BookingReminderCard extends StatefulWidget {
  const BookingReminderCard({
    super.key,
    required this.account,
    required this.executeAt,
    required this.reminders,
    this.onPrepare,
  });
  final String account;
  final DateTime executeAt;
  final BookingReminders reminders;
  final VoidCallback? onPrepare;
  @override
  State<BookingReminderCard> createState() => _ReminderCardState();
}

class _ReminderCardState extends State<BookingReminderCard>
    with WidgetsBindingObserver {
  BookingReminderPlan? _plan;
  BookingReminderStatus? _status;
  int _lead = 10;
  bool _busy = false, _loaded = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _load() async {
    try {
      final plan = await widget.reminders.read(widget.account);
      final status = await widget.reminders.status();
      if (mounted) {
        setState(() {
          _plan = plan;
          _lead = plan?.leadMinutes ?? 10;
          _status = status;
          _loaded = true;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = '提醒计划暂时无法读取，请重试；未覆盖原有计划。');
    }
  }

  Future<void> _refreshStatus() async {
    try {
      final s = await widget.reminders.status();
      if (mounted) setState(() => _status = s);
    } catch (_) {
      if (mounted) setState(() => _error = '无法确认系统提醒状态，请重试');
    }
  }

  Future<void> _save() async {
    if (!mounted || !_loaded) return;
    if (_busy) return;
    final plan = BookingReminderPlan(
      executeAt: widget.executeAt,
      leadMinutes: _lead,
    );
    final error = plan.validate(DateTime.now());
    if (error != null) {
      setState(() => _error = '$error；原计划保持不变');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await widget.reminders.save(widget.account, plan);
      if (mounted) {
        setState(() {
          _plan = plan;
          _status = status;
        });
      }
    } catch (_) {
      try {
        final saved = await widget.reminders.read(widget.account);
        if (mounted) setState(() => _plan = saved);
      } catch (_) {
        /* Keep last confirmed plan. */
      }
      await _refreshStatus();
      if (mounted) setState(() => _error = '保存或调度提醒失败；请核对下方系统登记状态后重试。');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<bool> _cancel() async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await widget.reminders.cancel(widget.account);
      await _refreshStatus();
      if (mounted) {
        setState(() {
          _plan = null;
          _error = null;
        });
      }
      return true;
    } catch (_) {
      if (mounted) setState(() => _error = '取消提醒失败，请重试');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _time(DateTime d) =>
      '${d.month}月${d.day}日 ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  Future<void> _custom() async {
    final input = TextEditingController(text: '$_lead');
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('提前多少分钟提醒'),
        content: TextField(
          controller: input,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '1–1440 分钟'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(input.text);
              if (n != null && n >= 1 && n <= 1440) Navigator.pop(ctx, n);
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    input.dispose();
    if (value != null && mounted) {
      setState(() => _lead = value);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border.all(color: AppColors.line),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '抢场安排 · 提前准备',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text('按下方执行日期保存本次计划。建议提前进入官方页面完成登录，再手动开启助手；提前进入也无法保证避开学校拥堵。'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final minutes in [5, 10, 15, 30])
              ChoiceChip(
                label: Text('提前 $minutes 分钟'),
                selected: _lead == minutes,
                onSelected: _busy
                    ? null
                    : (_) {
                        setState(() => _lead = minutes);
                      },
              ),
            ActionChip(
              label: Text(
                [5, 10, 15, 30].contains(_lead) ? '自定义' : '提前 $_lead 分钟',
              ),
              onPressed: _busy ? null : _custom,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('草稿执行：${_time(widget.executeAt)}'),
        Text(
          '草稿提醒：${_time(widget.executeAt.subtract(Duration(minutes: _lead)))}',
        ),
        if (!widget.executeAt
                .subtract(Duration(minutes: _lead))
                .isAfter(DateTime.now()) &&
            widget.executeAt.isAfter(DateTime.now())) ...[
          const Text('提醒时间已过，不会补发通知；可以现在进入准备。'),
          TextButton(onPressed: widget.onPrepare, child: const Text('现在进入准备')),
        ],
        if (_plan != null) Text('已保存执行：${_time(_plan!.executeAt)}'),
        if (_plan != null)
          Text(
            _plan!.remindAt.isAfter(DateTime.now())
                ? '已保存提醒：${_time(_plan!.remindAt)}'
                : '本次提醒时间已过，不会补发',
          ),
        if (_status != null)
          Text(
            _status!.scheduledAt == 0
                ? '系统当前未登记提醒'
                : _plan != null &&
                      _status!.scheduledAt ==
                          _plan!.remindAt.millisecondsSinceEpoch
                ? '系统已登记本次提醒'
                : '系统提醒与已保存计划不一致，请重新保存后核对',
          ),
        if (_status != null)
          Text(
            _status!.description,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        if (_error != null)
          Text(_error!, style: TextStyle(color: AppColors.danger)),
        Wrap(
          spacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: _busy || !_loaded ? null : () => _save(),
              child: const Text('保存预约计划'),
            ),
            if (_plan != null)
              TextButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('取消本次提醒'),
              ),
            if (!_loaded)
              TextButton(onPressed: _load, child: const Text('重试读取')),
            if (_status?.desktop != true)
              TextButton(
                onPressed: () async {
                  try {
                    await widget.reminders.settings();
                  } catch (_) {
                    if (mounted) setState(() => _error = '无法打开系统设置');
                  }
                },
                child: const Text('通知设置'),
              ),
            if (_status?.desktop != true && _status?.exact != true)
              TextButton(
                onPressed: () async {
                  try {
                    await widget.reminders.settings(exact: true);
                  } catch (_) {
                    if (mounted) setState(() => _error = '无法打开定时权限设置');
                  }
                },
                child: const Text('精确定时权限'),
              ),
          ],
        ),
        Text(
          '修改草稿后，点击保存预约计划才会替换提醒；退出登录暂停，重新登录仅恢复未来提醒。手机被强制停止或系统限制时，通知可能无法送达。',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    ),
  );
}
