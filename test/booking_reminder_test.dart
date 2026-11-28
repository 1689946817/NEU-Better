import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:neu_better_pro/features/booking/booking_reminder.dart';

class MemoryPlans implements BookingReminderPersistence {
  BookingReminderPlan? value;
  @override
  Future<BookingReminderPlan?> read() async => value;
  @override
  Future<void> write(BookingReminderPlan? plan) async {
    value = plan;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 11, 26, 12);
  test('reminder is dated once, independent of reusable personnel', () {
    final p = BookingReminderPlan(
      executeAt: now.add(const Duration(minutes: 30)),
      leadMinutes: 10,
    );
    expect(p.remindAt, now.add(const Duration(minutes: 20)));
    expect(p.validate(now), isNull);
    expect(BookingReminderPlan.fromJson(p.toJson()).remindAt, p.remindAt);
    expect(p.toJson().keys, unorderedEquals(['executeAt', 'leadMinutes']));
    expect(
      BookingReminderPlan(executeAt: now, leadMinutes: 10).validate(now),
      isNotNull,
    );
    expect(
      BookingReminderPlan(
        executeAt: now.add(const Duration(hours: 1)),
        leadMinutes: 0,
      ).validate(now),
      isNotNull,
    );
  });
  test('failed scheduling preserves previous persisted plan', () async {
    const ch = MethodChannel('test/reminder_rollback');
    var fail = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          if (call.method == 'schedule' && fail) {
            throw PlatformException(code: 'alarm');
          }
          return {'notifications': true, 'exact': true};
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, null),
    );
    final old = BookingReminderPlan(
      executeAt: now.add(const Duration(hours: 1)),
      leadMinutes: 10,
    );
    final repo = MemoryPlans()..value = old;
    final service = BookingReminders(
      channel: ch,
      android: true,
      windows: false,
      clock: () => now,
      repositoryFor: (_) => repo,
    );
    await service.activate('A');
    fail = true;
    await expectLater(
      service.save(
        'A',
        BookingReminderPlan(
          executeAt: now.add(const Duration(hours: 2)),
          leadMinutes: 10,
        ),
      ),
      throwsA(isA<PlatformException>()),
    );
    expect(repo.value!.executeAt, old.executeAt);
    await service.deactivate();
  });
  test(
    'past preparation time keeps future execution without notification burst',
    () async {
      const ch = MethodChannel('test/reminder_past_preparation');
      final scheduled = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
            scheduled.add(call);
            return {'notifications': true, 'exact': true};
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );
      final repo = MemoryPlans();
      final service = BookingReminders(
        channel: ch,
        android: true,
        windows: false,
        clock: () => now,
        repositoryFor: (_) => repo,
      );
      await service.activate('A');
      final plan = BookingReminderPlan(
        executeAt: now.add(const Duration(minutes: 5)),
        leadMinutes: 10,
      );
      await service.save('A', plan);
      expect(repo.value!.executeAt, plan.executeAt);
      expect(scheduled.where((c) => c.method == 'schedule'), isEmpty);
      await service.deactivate();
    },
  );
  test(
    'dated early-morning execution keeps prior-day and year boundaries exact',
    () {
      for (final now in [
        DateTime(2026, 11, 26, 22, 40),
        DateTime(2026, 12, 31, 22, 40),
      ]) {
        final next = DateTime(now.year, now.month, now.day + 1, 6);
        final plan = BookingReminderPlan(executeAt: next, leadMinutes: 10);
        expect(plan.validate(now), isNull);
        expect(
          plan.remindAt,
          DateTime(now.year, now.month, now.day + 1, 5, 50),
        );
        expect(BookingReminderPlan.fromJson(plan.toJson()).executeAt, next);
      }
    },
  );
  test('hashed identity is stable and does not expose student number', () {
    expect(
      bookingReminderAccount('studentA'),
      matches(RegExp(r'^[a-f0-9]{64}$')),
    );
    expect(
      bookingReminderAccount('studentA'),
      isNot(bookingReminderAccount('studentB')),
    );
  });
  test('modify replaces, cancel deletes, login restores only future active account', () async {
    const channel = MethodChannel('test/booking_reminders');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'status' ||
              call.method == 'schedule' ||
              call.method == 'activate') {
            return {'notifications': true, 'exact': false, 'scheduledAt': 0};
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final stores = <String, MemoryPlans>{};
    final service = BookingReminders(
      channel: channel,
      android: true,
      windows: false,
      clock: () => now,
      repositoryFor: (a) => stores.putIfAbsent(a, MemoryPlans.new),
    );
    await service.activate('A');
    final p = BookingReminderPlan(
      executeAt: now.add(const Duration(minutes: 30)),
      leadMinutes: 10,
    );
    final status = await service.save('A', p);
    expect(status.exact, isFalse);
    expect(stores['A']!.value!.remindAt, p.remindAt);
    await service.save(
      'A',
      BookingReminderPlan(executeAt: p.executeAt, leadMinutes: 15),
    );
    expect(
      calls.where((c) => c.method == 'schedule').last.arguments['at'],
      now.add(const Duration(minutes: 15)).millisecondsSinceEpoch,
    );
    await service.deactivate();
    expect(calls.last.arguments, '');
    await service.activate('B');
    expect(stores['B']!.value, isNull);
    final count = calls.where((c) => c.method == 'schedule').length;
    await service.activate('A');
    expect(calls.where((c) => c.method == 'schedule').length, count + 1);
    await service.cancel('A');
    expect(stores['A']!.value, isNull);
    stores['A']!.value = BookingReminderPlan(executeAt: now, leadMinutes: 10);
    final before = calls.where((c) => c.method == 'schedule').length;
    await service.activate('A');
    expect(calls.where((c) => c.method == 'schedule').length, before);
    await service.deactivate();
  });
  test('a late account read cannot rearm after logout', () async {
    const channel = MethodChannel('test/booking_reminder_race');
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return {'notifications': true, 'exact': true};
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final repo = MemoryPlans()
      ..value = BookingReminderPlan(
        executeAt: now.add(const Duration(hours: 1)),
        leadMinutes: 10,
      );
    final service = BookingReminders(
      channel: channel,
      android: true,
      windows: false,
      clock: () => now,
      repositoryFor: (_) => repo,
    );
    final pending = service.activate('A');
    await service.deactivate();
    await pending;
    expect(calls.where((c) => c.method == 'schedule'), isEmpty);
  });
  test(
    'notification intent consumed once and cannot open another account',
    () async {
      const ch = MethodChannel('test/reminder_intent');
      String? pending;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, (call) async {
            if (call.method == 'consume') {
              final p = pending;
              pending = null;
              return p;
            }
            return {'notifications': true, 'exact': true};
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );
      final service = BookingReminders(
        channel: ch,
        android: true,
        windows: false,
        clock: () => now,
        repositoryFor: (_) => MemoryPlans(),
      );
      await service.activate('A');
      pending = bookingReminderAccount('B');
      expect(await service.consumeFor('A'), isFalse);
      pending = bookingReminderAccount('A');
      expect(await service.consumeFor('A'), isTrue);
      expect(await service.consumeFor('A'), isFalse);
      await service.deactivate();
    },
  );
}
