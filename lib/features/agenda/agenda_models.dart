DateTime agendaDay(DateTime d) => DateTime(d.year, d.month, d.day);
int _days(DateTime a, DateTime b) => DateTime.utc(
  a.year,
  a.month,
  a.day,
).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
int _sequence = 0;
String agendaId() => '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
DateTime _storedDay(dynamic raw) {
  if (raw is! String) throw const FormatException('日期格式错误');
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
  final parsed = DateTime.tryParse(raw);
  if (match == null ||
      parsed == null ||
      parsed.year != int.parse(match[1]!) ||
      parsed.month != int.parse(match[2]!) ||
      parsed.day != int.parse(match[3]!)) {
    throw const FormatException('无效日期');
  }
  return agendaDay(parsed);
}

class AgendaTerm {
  AgendaTerm({required this.id, DateTime? monday, this.weeks = 24})
    : monday = monday == null ? null : agendaDay(monday) {
    if (id.trim().isEmpty ||
        weeks < 1 ||
        weeks > 60 ||
        (monday != null && monday.weekday != 1)) {
      throw ArgumentError('学期首周必须以周一为锚点');
    }
  }
  final String id;
  final DateTime? monday;
  final int weeks;
  int? weekOn(DateTime date) {
    if (monday == null) return null;
    final days = _days(date, monday!);
    if (days < 0 || days >= weeks * 7) return null;
    return days ~/ 7 + 1;
  }

  DateTime dateFor(int week, int weekday) {
    if (week < 1 || week > weeks || weekday < 1 || weekday > 7) {
      throw ArgumentError('无效周次或星期');
    }
    if (monday == null) throw StateError('请先设置学期首周周一');
    return monday!.add(Duration(days: (week - 1) * 7 + weekday - 1));
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'monday': monday?.toIso8601String(),
    'weeks': weeks,
  };
  factory AgendaTerm.fromJson(Map<String, dynamic> j) => AgendaTerm(
    id: j['id'] as String,
    monday: j['monday'] == null ? null : _storedDay(j['monday']),
    weeks: j['weeks'] as int,
  );
}

class AgendaTodo {
  AgendaTodo({
    required this.id,
    required this.title,
    this.done = false,
    this.pinned = false,
    this.deadline,
    this.eventId,
  }) {
    if (id.isEmpty || title.trim().isEmpty || title.length > 200) {
      throw ArgumentError('待办标题不能为空');
    }
  }
  final String id, title;
  final bool done, pinned;
  final DateTime? deadline;
  final String? eventId;
  AgendaTodo copyWith({
    String? title,
    bool? done,
    bool? pinned,
    DateTime? deadline,
    bool clearDeadline = false,
    String? eventId,
  }) => AgendaTodo(
    id: id,
    title: title ?? this.title,
    done: done ?? this.done,
    pinned: pinned ?? this.pinned,
    deadline: clearDeadline ? null : deadline ?? this.deadline,
    eventId: eventId ?? this.eventId,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'done': done,
    'pinned': pinned,
    'deadline': deadline?.toIso8601String(),
    'eventId': eventId,
  };
  factory AgendaTodo.fromJson(Map<String, dynamic> j) => AgendaTodo(
    id: j['id'],
    title: j['title'],
    done: j['done'] ?? false,
    pinned: j['pinned'] ?? false,
    deadline: j['deadline'] == null ? null : _storedDay(j['deadline']),
    eventId: j['eventId'],
  );
}

class AgendaEvent {
  AgendaEvent({
    required this.id,
    required this.title,
    DateTime? date,
    this.termId,
    Set<int> weeks = const {},
    this.weekday = 1,
    this.start,
    this.end,
    this.done = false,
    this.location = '',
    this.notes = '',
  }) : weeks = Set.unmodifiable(weeks),
       date = date == null ? null : agendaDay(date) {
    if (id.isEmpty ||
        title.trim().isEmpty ||
        title.length > 200 ||
        (date == null) == (termId == null) ||
        weekday < 1 ||
        weekday > 7 ||
        (termId != null && (weeks.isEmpty || weeks.any((w) => w < 1))) ||
        (start == null) != (end == null) ||
        (start != null && (start! < 0 || end! > 1440 || start! >= end!))) {
      throw ArgumentError('请填写有效的单日日程和起止时间');
    }
  }
  final String id, title, location, notes;
  final DateTime? date;
  final String? termId;
  final Set<int> weeks;
  final int weekday;
  final int? start, end;
  final bool done;
  bool get allDay => start == null;
  AgendaEvent copyWith({
    String? id,
    String? title,
    DateTime? date,
    String? termId,
    Set<int>? weeks,
    int? weekday,
    int? start,
    int? end,
    bool? done,
    bool? allDay,
    String? location,
    String? notes,
  }) => AgendaEvent(
    id: id ?? this.id,
    title: title ?? this.title,
    date: date ?? this.date,
    termId: termId ?? this.termId,
    weeks: weeks ?? this.weeks,
    weekday: weekday ?? this.weekday,
    start: allDay == true ? null : start ?? this.start,
    end: allDay == true ? null : end ?? this.end,
    done: done ?? this.done,
    location: location ?? this.location,
    notes: notes ?? this.notes,
  );
  bool overlaps(AgendaEvent other) =>
      allDay || other.allDay || start! < other.end! && other.start! < end!;
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date?.toIso8601String(),
    'termId': termId,
    'weeks': weeks.toList(),
    'weekday': weekday,
    'start': start,
    'end': end,
    'done': done,
    'location': location,
    'notes': notes,
  };
  factory AgendaEvent.fromJson(Map<String, dynamic> j) => AgendaEvent(
    id: j['id'],
    title: j['title'],
    date: j['date'] == null ? null : _storedDay(j['date']),
    termId: j['termId'],
    weeks: Set<int>.from(j['weeks'] ?? []),
    weekday: j['weekday'] ?? 1,
    start: j['start'],
    end: j['end'],
    done: j['done'] ?? false,
    location: j['location'] ?? '',
    notes: j['notes'] ?? '',
  );
}

class AgendaException {
  const AgendaException({
    required this.seriesId,
    required this.week,
    this.cancelled = false,
    this.replacement,
    this.dayOffset,
  });
  final String seriesId;
  final int week;
  final int? dayOffset;
  final bool cancelled;
  final AgendaEvent? replacement;
  Map<String, dynamic> toJson() => {
    'seriesId': seriesId,
    'week': week,
    'cancelled': cancelled,
    'dayOffset': dayOffset,
    'replacement': replacement?.toJson(),
  };
  factory AgendaException.fromJson(Map<String, dynamic> j) => AgendaException(
    seriesId: j['seriesId'],
    week: j['week'],
    cancelled: j['cancelled'] ?? false,
    dayOffset: j['dayOffset'],
    replacement: j['replacement'] == null
        ? null
        : AgendaEvent.fromJson(Map<String, dynamic>.from(j['replacement'])),
  );
}

class AgendaOccurrence {
  const AgendaOccurrence(
    this.event,
    this.date, {
    this.week,
    this.seriesId,
    this.termId,
  });
  final AgendaEvent event;
  final DateTime date;
  final int? week;
  final String? seriesId, termId;
  String get key => '${seriesId ?? event.id}:${week ?? 'date'}';
}

class AnchorChange {
  const AnchorChange(this.title, this.before, this.after);
  final String title;
  final DateTime before, after;
}

class AgendaDocument {
  AgendaDocument({
    List<AgendaTodo> todos = const [],
    List<AgendaEvent> events = const [],
    List<AgendaTerm> terms = const [],
    List<AgendaException> exceptions = const [],
  }) : todos = List.unmodifiable(todos),
       events = List.unmodifiable(events),
       terms = List.unmodifiable(terms),
       exceptions = List.unmodifiable(exceptions);
  final List<AgendaTodo> todos;
  final List<AgendaEvent> events;
  final List<AgendaTerm> terms;
  final List<AgendaException> exceptions;
  AgendaTerm? term(String id) {
    for (final t in terms) {
      if (t.id == id) return t;
    }
    return null;
  }

  AgendaDocument copyWith({
    List<AgendaTodo>? todos,
    List<AgendaEvent>? events,
    List<AgendaTerm>? terms,
    List<AgendaException>? exceptions,
  }) => AgendaDocument(
    todos: todos ?? this.todos,
    events: events ?? this.events,
    terms: terms ?? this.terms,
    exceptions: exceptions ?? this.exceptions,
  );
  List<AgendaOccurrence> get occurrences {
    final result = <AgendaOccurrence>[];
    for (final e in events) {
      if (e.date != null) {
        result.add(AgendaOccurrence(e, e.date!));
        continue;
      }
      final t = term(e.termId!);
      if (t?.monday == null) continue;
      for (final w in e.weeks) {
        if (w > t!.weeks) continue;
        AgendaException? exception;
        for (final x in exceptions) {
          if (x.seriesId == e.id && x.week == w) exception = x;
        }
        if (exception?.cancelled == true) continue;
        final replacement = exception?.replacement;
        final original = t.dateFor(w, e.weekday);
        // A replacement's weekday is relative to the stable teaching week.
        final date = exception?.dayOffset != null
            ? t.dateFor(w, 1).add(Duration(days: exception!.dayOffset!))
            : replacement == null
            ? original
            : t.dateFor(w, replacement.weekday);
        result.add(
          AgendaOccurrence(
            replacement ?? e,
            date,
            week: w,
            seriesId: e.id,
            termId: e.termId,
          ),
        );
      }
    }
    return result;
  }

  List<AgendaOccurrence> onDate(DateTime date) =>
      occurrences.where((o) => _days(o.date, date) == 0).toList();
  AgendaDocument withAnchor(String id, DateTime monday) {
    final old = term(id);
    if (old == null) throw StateError('学期不存在');
    return copyWith(
      terms: [
        for (final t in terms)
          if (t.id == id)
            AgendaTerm(id: id, monday: monday, weeks: t.weeks)
          else
            t,
      ],
    );
  }

  List<AnchorChange> previewAnchor(String id, DateTime monday) {
    final updated = withAnchor(id, monday);
    final after = {for (final o in updated.occurrences) o.key: o};
    return [
      for (final o in occurrences)
        if (o.termId == id &&
            after[o.key] != null &&
            o.date != after[o.key]!.date)
          AnchorChange(o.event.title, o.date, after[o.key]!.date),
    ];
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'todos': todos.map((e) => e.toJson()).toList(),
    'events': events.map((e) => e.toJson()).toList(),
    'terms': terms.map((e) => e.toJson()).toList(),
    'exceptions': exceptions.map((e) => e.toJson()).toList(),
  };
  factory AgendaDocument.fromJson(Map<String, dynamic> j) {
    if (j['version'] != 1 ||
        j['todos'] is! List ||
        j['events'] is! List ||
        j['terms'] is! List ||
        j['exceptions'] is! List) {
      throw const FormatException('个人日程文件格式不受支持');
    }
    final document = AgendaDocument(
      todos: [
        for (final x in j['todos'])
          AgendaTodo.fromJson(Map<String, dynamic>.from(x)),
      ],
      events: [
        for (final x in j['events'])
          AgendaEvent.fromJson(Map<String, dynamic>.from(x)),
      ],
      terms: [
        for (final x in j['terms'])
          AgendaTerm.fromJson(Map<String, dynamic>.from(x)),
      ],
      exceptions: [
        for (final x in j['exceptions'])
          AgendaException.fromJson(Map<String, dynamic>.from(x)),
      ],
    );
    void unique(Iterable<String> values) {
      final seen = <String>{};
      for (final id in values) {
        if (!seen.add(id)) throw const FormatException('个人记录标识重复');
      }
    }

    unique(document.todos.map((e) => e.id));
    unique(document.events.map((e) => e.id));
    unique(document.terms.map((e) => e.id));
    for (final event in document.events) {
      if (event.termId != null) {
        final term = document.term(event.termId!);
        if (term?.monday == null || event.weeks.any((w) => w > term!.weeks)) {
          throw const FormatException('重复日程缺少有效学期或周次');
        }
      }
    }
    unique(document.exceptions.map((e) => '${e.seriesId}:${e.week}'));
    for (final exception in document.exceptions) {
      final series = document.events
          .where((e) => e.id == exception.seriesId)
          .firstOrNull;
      final term = series?.termId == null
          ? null
          : document.term(series!.termId!);
      if (term == null ||
          exception.week < 1 ||
          exception.week > term.weeks ||
          (exception.cancelled && exception.replacement != null)) {
        throw const FormatException('单次日程例外无效');
      }
    }
    return document;
  }
}
