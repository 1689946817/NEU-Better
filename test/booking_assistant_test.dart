import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_config.dart';
import 'package:neu_better_pro/features/booking/booking_assistant_model.dart';

void main() {
  test('official session URL rewriting stays on the exact booking page', () {
    expect(
      isBookingFormUrl(
        'http://book.neu.edu.cn/booking/page/rule/stadium/ypg_ymb;jsessionid=synthetic-fixture',
      ),
      isTrue,
    );
    expect(
      isBookingFormUrl('https://example.org/booking/page/rule/stadium/ypg_ymb'),
      isFalse,
    );
    expect(
      isBookingFormUrl('http://book.neu.edu.cn/booking/page/orderList'),
      isFalse,
    );
  });
  final now = DateTime(2026, 11, 25, 6);
  BookingPlan plan({
    List<int> courts = const [2, 1],
    List<BookingCompanion> people = const [BookingCompanion('测试', '20260001')],
  }) => BookingPlan(
    date: now,
    executeAt: now.add(const Duration(minutes: 1)),
    slots: const [BookingTimeSlot('15:30', '17:00')],
    courts: courts,
    companions: people,
  );
  test('plan preserves court priority and exact target date', () {
    expect(plan().validate(now), isNull);
    expect(plan().toJson()['courts'], [2, 1]);
    expect(plan().toJson()['date'], '2026-11-25');
  });
  test('reject empty or oversized parties, duplicate courts and owner', () {
    expect(plan(people: []).validate(now), isNotNull);
    expect(
      plan(people: List.filled(6, const BookingCompanion('测试', '20260001')))
          .validate(now),
      isNotNull,
    );
    expect(plan(courts: [1, 1]).validate(now), isNotNull);
    expect(plan().validate(now, owner: '20260001'), isNotNull);
  });
  test('reject past schedules and malformed identifiers', () {
    expect(plan().validate(now.add(const Duration(minutes: 2))), isNotNull);
    expect(
      plan(people: [const BookingCompanion('测试', '<script>')]).validate(now),
      isNotNull,
    );
  });
  test('time alternatives preserve order and reject invalid lists', () {
    BookingPlan alternative(List<BookingTimeSlot> slots) => BookingPlan(
      date: now,
      executeAt: now.add(const Duration(minutes: 1)),
      slots: slots,
      courts: List.generate(12, (i) => i + 1),
      companions: const [BookingCompanion('测试', '20260001')],
    );
    final valid = alternative(const [
      BookingTimeSlot('10:00', '12:00'),
      BookingTimeSlot('10:00', '11:00'),
    ]);
    expect(valid.validate(now), isNull);
    expect(valid.toJson()['slots'], [
      {'start': '10:00', 'end': '12:00'},
      {'start': '10:00', 'end': '11:00'},
    ]);
    expect(valid.anyCourt, isTrue);
    expect(alternative([]).validate(now), isNotNull);
    expect(
      alternative(const [BookingTimeSlot('10:00', '10:00')]).validate(now),
      isNotNull,
    );
    expect(
      alternative(List.filled(2, const BookingTimeSlot('10:00', '11:00')))
          .validate(now),
      isNotNull,
    );
    expect(
      alternative(
        List.generate(
          11,
          (i) => BookingTimeSlot(
            '${i.toString().padLeft(2, '0')}:00',
            '${(i + 1).toString().padLeft(2, '0')}:00',
          ),
        ),
      ).validate(now),
      isNotNull,
    );
  });
  test('accepts ten ordered alternatives', () {
    final plan = BookingPlan(
      date: now,
      executeAt: now.add(const Duration(minutes: 1)),
      slots: List.generate(
        10,
        (i) => BookingTimeSlot(
          '${i.toString().padLeft(2, '0')}:00',
          '${(i + 1).toString().padLeft(2, '0')}:00',
        ),
      ),
      courts: const [1],
      companions: const [BookingCompanion('测试', '20260001')],
    );
    expect(plan.validate(now), isNull);
  });
  test('attempt gate stops duplicate submission and stops permanently', () {
    final gate = BookingAttemptGate();
    expect(gate.claimValidation(), isTrue);
    expect(gate.claimValidation(), isFalse);
    expect(gate.claimSubmission(), isTrue);
    expect(gate.claimSubmission(), isFalse);
    gate.stop();
    expect(gate.claimSubmission(), isFalse);
    expect(gate.active, isFalse);
  });
}
