class BookingTimeSlot {
  const BookingTimeSlot(this.start, this.end);
  final String start, end;
  String get label => '$start–$end';
  bool get isValid {
    final pattern = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');
    return pattern.hasMatch(start) &&
        pattern.hasMatch(end) &&
        start.compareTo(end) < 0;
  }

  Map<String, dynamic> toJson() => {'start': start, 'end': end};
}

class BookingCompanion {
  const BookingCompanion(this.name, this.no);
  final String name;
  final String no;
  Map<String, dynamic> toJson() => {'name': name, 'no': no};
}

String bookingDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class BookingPlan {
  const BookingPlan({
    required this.date,
    required this.executeAt,
    required this.slots,
    required this.courts,
    required this.companions,
    this.autoCreate = false,
  });
  final DateTime date, executeAt;
  final List<BookingTimeSlot> slots;
  final List<int> courts;
  final List<BookingCompanion> companions;
  final bool autoCreate;

  String? validate(DateTime now, {String? owner}) {
    if (!executeAt.isAfter(now)) return '执行时间需要晚于当前时间';
    if (date.year != executeAt.year ||
        date.month != executeAt.month ||
        date.day != executeAt.day) {
      return '官方当前仅展示当天场次，请选择执行当天';
    }
    if (courts.isEmpty ||
        courts.length > 12 ||
        courts.any((c) => c < 1 || c > 12) ||
        courts.toSet().length != courts.length) {
      return '场地请填写 1–12，按优先顺序排列且不重复';
    }
    if (slots.isEmpty ||
        slots.length > 10 ||
        slots.any((slot) => !slot.isValid)) {
      return '请设置 1–10 个有效的备选时段';
    }
    if (slots.map((slot) => slot.label).toSet().length != slots.length) {
      return '备选时段不能重复';
    }
    if (companions.isEmpty || companions.length > 5) {
      return '请填写 1–5 名同行人（不含本人）';
    }
    final ids = <String>{};
    for (final p in companions) {
      if (p.name.trim().isEmpty ||
          p.name.length > 40 ||
          !RegExp(r'^[0-9A-Za-z_-]{1,32}$').hasMatch(p.no)) {
        return '请填写完整的姓名和账号／证件号';
      }
      if (p.no.length > 10 &&
          !RegExp(r'^(?:\d{15}|\d{17}[0-9Xx])$').hasMatch(p.no)) {
        return '校外证件号须为 15 或 18 位身份证号';
      }
      if (p.no == owner || !ids.add(p.no.toUpperCase())) {
        return '同行人不能填写本人或重复人员';
      }
    }
    return null;
  }

  bool get anyCourt =>
      courts.toSet().containsAll(List.generate(12, (i) => i + 1));

  Map<String, dynamic> toJson() => {
    'date': bookingDate(date),
    'courts': courts,
    'slots': slots.map((slot) => slot.toJson()).toList(),
    'companions': companions.map((p) => p.toJson()).toList(),
  };
}

/// A task never reclaims a validation or submission, even after stopping.
class BookingAttemptGate {
  bool active = true, _validated = false, _submitted = false;
  bool claimValidation() {
    if (!active || _validated) return false;
    _validated = true;
    return true;
  }

  bool claimSubmission() {
    if (!active || !_validated || _submitted) return false;
    _submitted = true;
    return true;
  }

  void stop() => active = false;
}
