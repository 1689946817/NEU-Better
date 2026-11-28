import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import 'agenda_editor.dart';
import '../timetable/timetable_models.dart';

class AgendaGridItem {
  const AgendaGridItem({
    required this.id,
    required this.title,
    required this.date,
    this.start,
    this.end,
    this.detail = '',
    this.color,
    this.onTap,
    this.onEdit,
  });
  final String id, title, detail;
  final DateTime date;
  final int? start, end;
  final Color? color;
  final VoidCallback? onTap, onEdit;
  bool get allDay => start == null;
}

class AgendaGridPlacement {
  const AgendaGridPlacement(this.item, this.column, this.columns);
  final AgendaGridItem item;
  final int column, columns;
}

List<AgendaGridPlacement> layoutAgendaItems(List<AgendaGridItem> items) {
  final sorted = items.where((i) => !i.allDay).toList()
    ..sort((a, b) => a.start!.compareTo(b.start!));
  final result = <AgendaGridPlacement>[];
  var group = <AgendaGridItem>[], end = -1;
  void flush() {
    if (group.isEmpty) return;
    final ends = <int>[];
    final columns = <int>[];
    for (final i in group) {
      var col = ends.indexWhere((e) => e <= i.start!);
      if (col < 0) {
        col = ends.length;
        ends.add(i.end!);
      } else {
        ends[col] = i.end!;
      }
      columns.add(col);
    }
    for (var i = 0; i < group.length; i++) {
      result.add(AgendaGridPlacement(group[i], columns[i], ends.length));
    }
    group = [];
  }

  for (final i in sorted) {
    if (i.start! >= end) {
      flush();
      end = -1;
    }
    group.add(i);
    end = math.max(end, i.end!);
  }
  flush();
  return result;
}

class AgendaMinuteAxis {
  AgendaMinuteAxis(List<AgendaGridItem> items)
    : start = math.min(
        480,
        items
                .where((i) => !i.allDay)
                .fold<int>(480, (v, i) => math.min(v, i.start!)) ~/
            60 *
            60,
      ),
      end = math.max(
        1320,
        ((items
                        .where((i) => !i.allDay)
                        .fold<int>(1320, (v, i) => math.max(v, i.end!)) +
                    59) ~/
                60) *
            60,
      );
  final int start, end;
  double offset(int minute) => (minute - start).toDouble();
  double get height => (end - start).toDouble();
}

class AgendaMinuteGrid extends StatelessWidget {
  const AgendaMinuteGrid({
    super.key,
    required this.startDate,
    required this.items,
    this.dayCount = 7,
    this.onEmptyLongPress,
  });
  final DateTime startDate;
  final List<AgendaGridItem> items;
  final int dayCount;
  final void Function(DateTime, int)? onEmptyLongPress;
  bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  @override
  Widget build(BuildContext context) {
    if (dayCount == 7) return _periodWeek(context);
    final axis = AgendaMinuteAxis(items);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(
          constraints.maxWidth,
          dayCount == 1 ? 0.0 : dayCount * 116.0 + 48,
        );
        final columnWidth = (width - 48) / dayCount;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(width: 48),
                    for (var d = 0; d < dayCount; d++)
                      SizedBox(
                        width: columnWidth,
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                '${agendaDateLabel(startDate.add(Duration(days: d))).substring(5)} 周${['一', '二', '三', '四', '五', '六', '日'][startDate.add(Duration(days: d)).weekday - 1]}',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            for (final i in items.where(
                              (i) =>
                                  i.allDay &&
                                  _same(
                                    i.date,
                                    startDate.add(Duration(days: d)),
                                  ),
                            ))
                              _tile(i),
                          ],
                        ),
                      ),
                  ],
                ),
                if (dayCount > 1 && constraints.maxWidth < width)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      '左右滑动查看其他日期',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ),
                for (final short in items.where(
                  (i) => !i.allDay && i.end! - i.start! < 24,
                ))
                  ListTile(
                    key: ValueKey('agenda-accessible-${short.id}'),
                    title: Text(short.title),
                    subtitle: Text(
                      '${agendaDateLabel(short.date)} ${agendaTime(short.start!)}–${agendaTime(short.end!)}',
                    ),
                    onTap: short.onTap,
                    onLongPress: short.onEdit,
                  ),
                SizedBox(
                  height: axis.height,
                  child: Stack(
                    children: [
                      for (var m = axis.start; m <= axis.end; m += 60)
                        Positioned(
                          top: axis.offset(m),
                          left: 0,
                          right: 0,
                          child: Row(
                            children: [
                              SizedBox(
                                width: 48,
                                child: Text(
                                  agendaTime(m),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  height: 1,
                                  color: AppColors.line,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (var d = 0; d < dayCount; d++)
                        Positioned(
                          left: 48 + d * columnWidth,
                          top: 0,
                          width: columnWidth,
                          height: axis.height,
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onLongPressStart: (details) =>
                                onEmptyLongPress?.call(
                                  startDate.add(Duration(days: d)),
                                  (axis.start +
                                          details.localPosition.dy.toInt())
                                      .clamp(0, 1439),
                                ),
                            onSecondaryTapDown: (details) =>
                                onEmptyLongPress?.call(
                                  startDate.add(Duration(days: d)),
                                  (axis.start +
                                          details.localPosition.dy.toInt())
                                      .clamp(0, 1439),
                                ),
                            child: Stack(
                              children: [
                                for (final p in layoutAgendaItems(
                                  items
                                      .where(
                                        (i) => _same(
                                          i.date,
                                          startDate.add(Duration(days: d)),
                                        ),
                                      )
                                      .toList(),
                                ))
                                  Positioned(
                                    top: axis.offset(p.item.start!),
                                    left: p.column * columnWidth / p.columns,
                                    width: columnWidth / p.columns,
                                    height: (p.item.end! - p.item.start!)
                                        .toDouble(),
                                    child: _tile(p.item),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _periodWeek(BuildContext context) {
    const slot = 64.0;
    final axis = AgendaPeriodAxis(slotHeight: slot);
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 40) / 7;
        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: 40),
                for (var d = 0; d < 7; d++)
                  SizedBox(
                    width: width,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            '${['一', '二', '三', '四', '五', '六', '日'][startDate.add(Duration(days: d)).weekday - 1]}\n${startDate.add(Duration(days: d)).day}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        for (final i in items.where(
                          (i) =>
                              _same(i.date, startDate.add(Duration(days: d))) &&
                              (i.allDay || i.start! < 510 || i.end! > 1320),
                        ))
                          SizedBox(height: 44, child: _compact(i)),
                      ],
                    ),
                  ),
              ],
            ),
            for (final i in items.where(
              (i) =>
                  !i.allDay &&
                  i.start! >= 510 &&
                  i.end! <= 1320 &&
                  axis.offset(i.end!) - axis.offset(i.start!) < 24,
            ))
              ListTile(
                key: ValueKey('agenda-week-short-${i.id}'),
                dense: true,
                title: Text(i.title),
                subtitle: Text(
                  '${agendaDateLabel(i.date)} ${agendaTime(i.start!)}–${agendaTime(i.end!)} · ${i.detail}',
                ),
                onTap: i.onTap,
                onLongPress: i.onEdit,
              ),
            SizedBox(
              height: axis.height,
              child: Stack(
                children: [
                  for (var p = 1; p <= 12; p++)
                    Positioned(
                      top: axis.offset(PeriodTimes.startMinutes(p)),
                      left: 0,
                      right: 0,
                      height: slot,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 40,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$p',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  Text(
                                    '${PeriodTimes.startLabel(p)}\n${PeriodTimes.endLabel(p)}',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 8,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: AppColors.line),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final p in [4, 8])
                    Positioned(
                      top: axis.offset(PeriodTimes.endMinutes(p)),
                      left: 40,
                      right: 0,
                      height: 24,
                      child: ColoredBox(
                        color: AppColors.canvas,
                        child: Center(
                          child: Text(
                            p == 4 ? '午休' : '晚休',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  for (var d = 0; d < 7; d++)
                    Positioned(
                      left: 40 + d * width,
                      top: 0,
                      width: width,
                      height: axis.height,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onLongPressStart: (details) => onEmptyLongPress?.call(
                          startDate.add(Duration(days: d)),
                          axis.minuteAt(details.localPosition.dy),
                        ),
                        onSecondaryTapDown: (details) => onEmptyLongPress?.call(
                          startDate.add(Duration(days: d)),
                          axis.minuteAt(details.localPosition.dy),
                        ),
                        child: _periodDay(
                          context,
                          startDate.add(Duration(days: d)),
                          width,
                          axis,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _periodDay(
    BuildContext context,
    DateTime date,
    double width,
    AgendaPeriodAxis axis,
  ) {
    final timed = items
        .where(
          (i) =>
              !i.allDay &&
              i.start! >= 510 &&
              i.end! <= 1320 &&
              _same(i.date, date),
        )
        .toList();
    final placements = layoutAgendaItems(timed);
    final groups = <List<AgendaGridPlacement>>[];
    var end = -1;
    for (final p in placements) {
      if (p.item.start! >= end) {
        groups.add([]);
        end = -1;
      }
      groups.last.add(p);
      end = math.max(end, p.item.end!);
    }
    return Stack(
      children: [
        for (final p in placements.where((p) => p.column < 2))
          Positioned(
            top: axis.offset(p.item.start!),
            left: p.column * width / math.min(2, p.columns),
            width: width / math.min(2, p.columns),
            height: math.max(
              1,
              axis.offset(p.item.end!) - axis.offset(p.item.start!),
            ),
            child: axis.offset(p.item.end!) - axis.offset(p.item.start!) < 24
                ? ColoredBox(color: p.item.color ?? AppColors.campusBlue)
                : _compact(p.item),
          ),
        for (final group in groups.where((g) => g.any((p) => p.column >= 2)))
          Positioned(
            right: 0,
            top: axis.offset(group.first.item.start!),
            child: InkWell(
              onTap: () => showModalBottomSheet<void>(
                context: context,
                builder: (context) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final i in group.map((p) => p.item))
                        ListTile(
                          title: Text(i.title),
                          subtitle: Text(
                            '${agendaTime(i.start!)}–${agendaTime(i.end!)} · ${i.detail}',
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            i.onTap?.call();
                          },
                        ),
                    ],
                  ),
                ),
              ),
              child: Container(
                color: AppColors.surface,
                padding: const EdgeInsets.all(4),
                child: Text(
                  '+${group.where((p) => p.column >= 2).length}',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _compact(AgendaGridItem i) {
    final outside = i.allDay || i.start! < 510 || i.end! > 1320;
    final label = i.allDay
        ? '全天'
        : i.start! < 510
        ? '清晨'
        : '夜间';
    final time = i.allDay
        ? '全天'
        : '${agendaTime(i.start!)}–${agendaTime(i.end!)}';
    return Padding(
      padding: const EdgeInsets.all(1),
      child: Material(
        color: i.id.startsWith('course:')
            ? AppColors.pigmentFor(i.title).$1
            : (i.color ?? AppColors.campusBlue).withValues(alpha: .13),
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: i.onTap,
          onLongPress: i.onEdit,
          onSecondaryTap: i.onEdit,
          child: Tooltip(
            message: '${i.title} · $time',
            child: LayoutBuilder(
              builder: (context, bounds) => Padding(
                padding: const EdgeInsets.all(3),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (outside)
                      Text(
                        '$label${i.allDay ? '' : ' $time'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 8, color: AppColors.muted),
                      ),
                    Flexible(
                      child: Text(
                        i.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: i.color ?? AppColors.campusBlue,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!outside &&
                        bounds.maxHeight >= 80 &&
                        i.detail.isNotEmpty)
                      Text(
                        i.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9, color: AppColors.muted),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(AgendaGridItem i) => !i.allDay && i.end! - i.start! < 24
      ? Tooltip(
          message: '${i.title} · ${agendaTime(i.start!)}–${agendaTime(i.end!)}',
          child: ColoredBox(color: i.color ?? AppColors.campusBlue),
        )
      : Padding(
          padding: const EdgeInsets.all(1),
          child: Material(
            color: (i.color ?? AppColors.campusBlue).withValues(alpha: .13),
            borderRadius: BorderRadius.circular(5),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: i.onTap,
              onLongPress: i.onEdit,
              onSecondaryTap: i.onEdit,
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: Text(
                        i.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: i.color ?? AppColors.campusBlue,
                        ),
                      ),
                    ),
                    if (i.allDay)
                      const Text('全天', style: TextStyle(fontSize: 9))
                    else if (i.end! - i.start! >= 45)
                      Text(
                        '${agendaTime(i.start!)}–${agendaTime(i.end!)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9, color: AppColors.muted),
                      ),
                    if (i.detail.isNotEmpty &&
                        !i.allDay &&
                        i.end! - i.start! >= 70)
                      Text(
                        i.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
}

/// Piecewise monotone coordinates preserve wall-clock minutes while compressing
/// meal breaks and leaving a narrow strip at other class boundaries.
class AgendaPeriodAxis {
  const AgendaPeriodAxis({this.slotHeight = 64});
  final double slotHeight;
  double get height => offset(1320);
  double offset(int minute) {
    var y = 0.0;
    for (var p = 1; p <= 12; p++) {
      final start = PeriodTimes.startMinutes(p),
          end = PeriodTimes.endMinutes(p);
      if (minute <= end) {
        return y + (minute - start).clamp(0, 45) / 45 * slotHeight;
      }
      y += slotHeight;
      if (p < 12) {
        final next = PeriodTimes.startMinutes(p + 1),
            gap = (p == 4 || p == 8) ? 24.0 : 4.0;
        if (minute < next) return y + (minute - end) / (next - end) * gap;
        y += gap;
      }
    }
    return y;
  }

  int minuteAt(double y) {
    for (var m = 510; m <= 1320; m++) {
      if (offset(m) >= y) return m;
    }
    return 1320;
  }
}
