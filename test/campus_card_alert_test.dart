import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/auth/auth_session.dart';
import 'package:neu_better_pro/core/network/campus_card_client.dart';
import 'package:neu_better_pro/features/dorm/campus_card_storage.dart';
import 'package:neu_better_pro/features/dorm/campus_card_service.dart';

class FakeClient extends CampusCardClient {
  FakeClient(this.run);
  final Future<CampusCardBalance> Function() run;
  @override
  Future<CampusCardBalance> query(AuthSession session) => run();
}

void main() {
  test('threshold requires nonnegative currency and two decimals', () {
    expect(CampusCardAlertPrefs.parseCents('0'), 0);
    expect(CampusCardAlertPrefs.parseCents('20.01'), 2001);
    for (final bad in ['-1', 'NaN', '1.001', 'Infinity', '']) {
      expect(() => CampusCardAlertPrefs.parseCents(bad), throwsFormatException);
    }
  });
  test('fresh singleflight, pending excluded, day dedup and advance', () async {
    String? raw;
    var now = DateTime(2026, 11, 27);
    var calls = 0;
    var warnings = 0;
    final pending = Completer<CampusCardBalance>();
    final store = CampusCardStorage(
      'A',
      readValue: () async => raw,
      writeValue: (v) async => raw = v,
    );
    await store.write('cookie', 'keep');
    final service = CampusCardService(
      session: AuthSession(studentId: 'A', cookies: const {}, createdAt: now),
      store: store,
      client: FakeClient(() {
        calls++;
        return calls == 1
            ? pending.future
            : Future.value(CampusCardBalance(20, 'wallet', 100, now));
      }),
      clock: () => now,
      onWarning: (_) async {
        warnings++;
      },
    );
    final a = service.queryNow();
    final b = service.queryNow();
    pending.complete(CampusCardBalance(20, 'wallet', 100, now));
    await Future.wait([a, b]);
    expect(calls, 1);
    expect(warnings, 1);
    expect(await store.read('cookie'), 'keep');
    await service.queryNow();
    expect(warnings, 1);
    await service.dailyCheck();
    expect(calls, 2);
    now = now.add(const Duration(days: 1));
    await service.dailyCheck();
    expect(warnings, 2);
  });
  test('failure does not consume successful check or warning; stale session ignored', () async {
    String? raw;
    var calls = 0;
    var warnings = 0;
    var active = true;
    final store = CampusCardStorage(
      'B',
      readValue: () async => raw,
      writeValue: (v) async => raw = v,
    );
    final session = AuthSession(
      studentId: 'B',
      cookies: const {},
      createdAt: DateTime(2026),
    );
    final service = CampusCardService(
      session: session,
      store: store,
      isCurrent: () => active,
      client: FakeClient(() async {
        calls++;
        if (calls == 1) throw StateError('offline');
        return CampusCardBalance(0, 'wallet', 99, DateTime.now());
      }),
      onWarning: (_) async {
        warnings++;
      },
    );
    await service.dailyCheck();
    expect((await service.loadPrefs()).checkedDay, isNull);
    await service.dailyCheck();
    expect(warnings, 1);
    active = false;
    expect(() => service.queryNow(), throwsStateError);
    expect(warnings, 1);
  });
  test(
    'failed preference save and claim do not report success or warn',
    () async {
      var warnings = 0;
      final service = CampusCardService(
        session: AuthSession(
          studentId: 'C',
          cookies: const {},
          createdAt: DateTime(2026),
        ),
        store: CampusCardStorage(
          'C',
          readValue: () async => null,
          writeValue: (v) async => throw StateError('disk'),
        ),
        client: FakeClient(
          () async => CampusCardBalance(0, 'wallet', null, DateTime.now()),
        ),
        onWarning: (_) async {
          warnings++;
        },
      );
      await expectLater(
        service.savePrefs(const CampusCardAlertPrefs(thresholdCents: 100)),
        throwsStateError,
      );
      final result = await service.queryNow();
      expect(result.balance, 0);
      expect(service.persistenceError, isNotNull);
      expect(warnings, 0);
    },
  );

  test('disabled/global-off and above threshold never warn; zero threshold is inclusive', () async {
    for (final amount in [20.01, 21.0, 0.0]) {
      String? raw;
      var warns = 0;
      final service = CampusCardService(
        session: AuthSession(
          studentId: 'D',
          cookies: const {},
          createdAt: DateTime(2026),
        ),
        store: CampusCardStorage(
          'D',
          readValue: () async => raw,
          writeValue: (v) async => raw = v,
        ),
        client: FakeClient(
          () async => CampusCardBalance(amount, 'wallet', 1000, DateTime.now()),
        ),
        onWarning: (_) async {
          warns++;
        },
      );
      await service.queryNow();
      expect(warns, amount == 0 ? 1 : 0);
    }
    String? raw;
    var warns = 0;
    final service = CampusCardService(
      session: AuthSession(
        studentId: 'E',
        cookies: const {},
        createdAt: DateTime(2026),
      ),
      store: CampusCardStorage(
        'E',
        readValue: () async => raw,
        writeValue: (v) async => raw = v,
      ),
      client: FakeClient(
        () async => CampusCardBalance(0, 'wallet', 1000, DateTime.now()),
      ),
      onWarning: (_) async {
        warns++;
      },
    );
    service.notificationsEnabled = () => false;
    await service.queryNow();
    expect(warns, 0);
    expect((await service.loadPrefs()).warnedDay, isNull);
    await service.savePrefs(
      const CampusCardAlertPrefs(enabled: false, thresholdCents: 0),
    );
    service.notificationsEnabled = () => true;
    await service.queryNow();
    expect(warns, 0);
    await service.savePrefs(const CampusCardAlertPrefs(thresholdCents: 0));
    expect(warns, 1);
  });
  test('late result from invalidated session cannot save or warn', () async {
    String? raw;
    var warns = 0;
    final response = Completer<CampusCardBalance>();
    final service = CampusCardService(
      session: AuthSession(
        studentId: 'F',
        cookies: const {},
        createdAt: DateTime(2026),
      ),
      store: CampusCardStorage(
        'F',
        readValue: () async => raw,
        writeValue: (v) async => raw = v,
      ),
      client: FakeClient(() => response.future),
      onWarning: (_) async {
        warns++;
      },
    );
    final future = service.queryNow();
    final rejected = expectLater(future, throwsStateError);
    service.invalidate();
    response.complete(CampusCardBalance(0, 'wallet', null, DateTime.now()));
    await rejected;
    expect(raw, isNull);
    expect(warns, 0);
  });
  test('shared session can rebind after former UI owner is disposed', () {
    final session = AuthSession(
      studentId: 'S',
      cookies: const {},
      createdAt: DateTime(2026),
    );
    var oldMounted = true;
    final first = CampusCardService.shared(
      session,
      isCurrent: () => oldMounted,
    );
    oldMounted = false;
    final next = CampusCardService.shared(session, isCurrent: () => true);
    expect(identical(first, next), isTrue);
    expect(next.active, isTrue);
    CampusCardService.deactivate();
    expect(next.active, isFalse);
  });
  test(
    'presentation failure cannot turn a successful query into an error',
    () async {
      String? raw;
      final service = CampusCardService(
        session: AuthSession(
          studentId: 'P',
          cookies: const {},
          createdAt: DateTime(2026),
        ),
        store: CampusCardStorage(
          'P',
          readValue: () async => raw,
          writeValue: (v) async => raw = v,
        ),
        client: FakeClient(
          () async => CampusCardBalance(0, 'wallet', null, DateTime.now()),
        ),
        onWarning: (_) async {
          throw StateError('presentation');
        },
      );
      expect((await service.queryNow()).balance, 0);
      expect((await service.loadPrefs()).checkedDay, isNotNull);
    },
  );
}
