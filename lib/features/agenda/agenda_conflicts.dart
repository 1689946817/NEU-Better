import '../timetable/timetable_models.dart';
import 'agenda_models.dart';

/// Shared by calendar edits and explicit todo conversion. Unknown calendars are
/// never guessed; official courses are compared only on an anchored teaching date.
List<String> agendaConflicts(
  AgendaDocument document,
  AgendaEvent candidate, {
  TimetableData? timetable,
  String? excludingOccurrenceKey,
}) {
  final dates = candidate.date != null
      ? [candidate.date!]
      : candidate.weeks
            .map(
              (w) => document
                  .term(candidate.termId!)!
                  .dateFor(w, candidate.weekday),
            )
            .toList();
  final result = <String>{};
  bool overlaps(int? start, int? end) =>
      candidate.allDay ||
      start == null ||
      end == null ||
      candidate.start! < end && start < candidate.end!;
  final data = timetable;
  final term = data == null
      ? null
      : document.term(data.termName) ??
            (data.termStartDate == null || data.termName.trim().isEmpty
                ? null
                : AgendaTerm(
                    id: data.termName,
                    monday: TimetableData.mondayOf(data.termStartDate!),
                    weeks: data.totalWeeks,
                  ));
  for (final date in dates) {
    final label =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    for (final o in document.onDate(date)) {
      if (excludingOccurrenceKey != null
          ? o.key == excludingOccurrenceKey
          : (o.seriesId ?? o.event.id) == candidate.id) {
        continue;
      }
      if (overlaps(o.event.start, o.event.end)) {
        result.add('$label · ${o.event.title}');
      }
    }
    if (data != null) {
      final week = term?.weekOn(date);
      if (week != null) {
        for (final c in data.forDay(date.weekday, week)) {
          if (overlaps(
            PeriodTimes.startMinutes(c.startPeriod),
            PeriodTimes.endMinutes(c.endPeriod),
          )) {
            result.add('$label · ${c.name}');
          }
        }
      }
      for (final exam in data.examsOn(date)) {
        final start = PeriodTimes.parseTime(exam.startTime),
            end = PeriodTimes.parseTime(exam.endTime);
        final timed =
            start != null && end != null && start < end && end <= 1440;
        if (overlaps(timed ? start : null, timed ? end : null)) {
          result.add('$label · 考试 ${exam.name}');
        }
      }
    }
  }
  return result.toList();
}
