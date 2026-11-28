import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_reminder.dart';
import 'package:neu_better_pro/features/booking/booking_reminder_card.dart';

import 'booking_reminder_test.dart' show MemoryPlans;

class FailingPlans extends MemoryPlans {
  bool fail = false;
  @override
  Future<void> write(BookingReminderPlan? plan) async {
    if (fail) throw StateError('disk');
    await super.write(plan);
  }
}

class DelayedPlans extends MemoryPlans {
  final first = Completer<void>();
  bool waiting = true;
  @override
  Future<void> write(BookingReminderPlan? plan) async {
    if (waiting) {
      waiting = false;
      await first.future;
    }
    await super.write(plan);
  }
}

class DelayedReadPlans extends MemoryPlans {
  bool block = false;
  final gate = Completer<void>();
  @override
  Future<BookingReminderPlan?> read() async {
    if (block) await gate.future;
    return super.read();
  }
}

void main() {
  testWidgets(
    'save reminder without arming, show permission fallback and cancel',
    (tester) async {
      const ch = MethodChannel('test/reminder_ui');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            ch,
            (call) async => {
              'notifications': true,
              'exact': false,
              'scheduledAt': 0,
            },
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );
      final now = DateTime.now();
      final store = MemoryPlans();
      final service = BookingReminders(
        channel: ch,
        android: true,
        windows: false,
        clock: () => now,
        repositoryFor: (_) => store,
      );
      await service.activate('A');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: BookingReminderCard(
                account: 'A',
                executeAt: now.add(const Duration(hours: 1)),
                reminders: service,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存预约计划'));
      await tester.pumpAndSettle();
      expect(store.value!.leadMinutes, 10);
      expect(find.textContaining('提醒可能延迟'), findsOneWidget);
      await tester.ensureVisible(find.text('取消本次提醒'));
      await tester.tap(find.text('取消本次提醒'));
      await tester.pumpAndSettle();
      expect(store.value, isNull);
      await service.deactivate();
    },
  );
  testWidgets('invalid execution draft leaves saved reminder unchanged', (
    tester,
  ) async {
    const ch = MethodChannel('test/reminder_cancel_failure');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          ch,
          (_) async => {'notifications': true, 'exact': true},
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, null),
    );
    final now = DateTime.now();
    final store = FailingPlans();
    final service = BookingReminders(
      channel: ch,
      android: true,
      windows: false,
      clock: () => now,
      repositoryFor: (_) => store,
    );
    await service.activate('A');
    Widget screen(DateTime at) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BookingReminderCard(
            account: 'A',
            executeAt: at,
            reminders: service,
          ),
        ),
      ),
    );
    await tester.pumpWidget(screen(now.add(const Duration(hours: 1))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存预约计划'));
    await tester.pumpAndSettle();
    store.fail = true;
    await tester.pumpWidget(screen(now.add(const Duration(minutes: 2))));
    await tester.pumpAndSettle();
    expect(find.textContaining('本次提醒已取消'), findsNothing);
    expect(find.textContaining('取消提醒失败'), findsNothing);
    expect(store.value, isNotNull);
    await service.deactivate();
  });
  testWidgets(
    'execution edit during save does not replace explicitly saved snapshot',
    (tester) async {
      const ch = MethodChannel('test/reminder_edit_race');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            ch,
            (_) async => {'notifications': true, 'exact': true},
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, null),
      );
      final now = DateTime.now();
      final store = DelayedPlans();
      final service = BookingReminders(
        channel: ch,
        android: true,
        windows: false,
        clock: () => now,
        repositoryFor: (_) => store,
      );
      await service.activate('A');
      Widget screen(DateTime at) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BookingReminderCard(
              account: 'A',
              executeAt: at,
              reminders: service,
            ),
          ),
        ),
      );
      await tester.pumpWidget(screen(now.add(const Duration(hours: 1))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存预约计划'));
      await tester.pump();
      final next = now.add(const Duration(hours: 2));
      await tester.pumpWidget(screen(next));
      await tester.pump();
      store.first.complete();
      await tester.pumpAndSettle();
      expect(store.value!.executeAt, now.add(const Duration(hours: 1)));
      await service.deactivate();
    },
  );
  testWidgets('execution edit during initial read preserves saved plan', (
    tester,
  ) async {
    const ch = MethodChannel('test/reminder_loading_race');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          ch,
          (_) async => {'notifications': true, 'exact': true},
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ch, null),
    );
    final now = DateTime.now();
    final store = DelayedReadPlans()
      ..value = BookingReminderPlan(
        executeAt: now.add(const Duration(hours: 1)),
        leadMinutes: 10,
      );
    final service = BookingReminders(
      channel: ch,
      android: true,
      windows: false,
      clock: () => now,
      repositoryFor: (_) => store,
    );
    await service.activate('A');
    store.block = true;
    Widget screen(DateTime at) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: BookingReminderCard(
            account: 'A',
            executeAt: at,
            reminders: service,
          ),
        ),
      ),
    );
    await tester.pumpWidget(screen(now.add(const Duration(hours: 1))));
    await tester.pump();
    final next = now.add(const Duration(hours: 2));
    await tester.pumpWidget(screen(next));
    await tester.pump();
    store.gate.complete();
    await tester.pumpAndSettle();
    expect(store.value!.executeAt, now.add(const Duration(hours: 1)));
    await service.deactivate();
  });
}
