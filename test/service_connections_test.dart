import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/auth/auth_session.dart';
import 'package:neu_better_pro/core/auth/service_connection.dart';
import 'package:neu_better_pro/core/network/campus_card_client.dart';
import 'package:neu_better_pro/features/dorm/campus_card_service.dart';
import 'package:neu_better_pro/features/dorm/campus_card_storage.dart';

import 'campus_card_alert_test.dart' show FakeClient;

AuthSession owner(String id) =>
    AuthSession(studentId: id, cookies: const {}, createdAt: DateTime(2026));
void main() {
  test('unconfirmed booking identity survives reopening a page in the same login session', () {
    final account = owner('IDENTITY');
    final first = ServiceConnections.forSession(account);
    first.bookingIdentityUnconfirmed = true;
    final reopened = ServiceConnections.forSession(account);
    expect(reopened.bookingIdentityUnconfirmed, true);
    first.update(ConnectedService.booking, ConnectionPhase.unavailable);
    expect(reopened.bookingIdentityUnconfirmed, true);
    reopened.bookingIdentityUnconfirmed = false;
    expect(first.bookingIdentityUnconfirmed, false);
  });

  test(
    'post-login query waits for old request and starts a fresh singleflight',
    () async {
      final account = owner('AFTER');
      final old = Completer<CampusCardBalance>();
      var calls = 0;
      final service = CampusCardService(
        session: account,
        store: CampusCardStorage(
          'AFTER',
          readValue: () async => null,
          writeValue: (v) async {},
        ),
        client: FakeClient(() {
          calls++;
          return calls == 1
              ? old.future
              : Future.value(
                  CampusCardBalance(42, 'wallet', null, DateTime.now()),
                );
        }),
      );
      final first = service.queryNow();
      final assertion = expectLater(first, throwsA(isA<CampusCardException>()));
      final a = service.queryAfterLogin(), b = service.queryAfterLogin();
      old.completeError(const CampusCardException('old', loginRequired: true));
      await assertion;
      expect((await a).balance, 42);
      expect((await b).balance, 42);
      expect(calls, 2);
    },
  );

  test('cancel restores exact prior confirmation and ignores later successful login', () {
    final states = ServiceConnections.forSession(owner('CANCEL'));
    states.update(ConnectedService.booking, ConnectionPhase.connected);
    final previous = states[ConnectedService.booking];
    final first = states.begin(ConnectedService.booking);
    states.restoreIfCurrent(ConnectedService.booking, first, previous);
    expect(identical(states[ConnectedService.booking], previous), true);
    final second = states.begin(ConnectedService.booking);
    states.update(ConnectedService.booking, ConnectionPhase.loginRequired);
    states.restoreIfCurrent(ConnectedService.booking, second, previous);
    expect(
      states[ConnectedService.booking].phase,
      ConnectionPhase.loginRequired,
    );
  });
  test('older query failure cannot overwrite a newer official login', () async {
    final account = owner('RACE');
    final pending = Completer<CampusCardBalance>();
    final service = CampusCardService(
      session: account,
      store: CampusCardStorage(
        'RACE',
        readValue: () async => null,
        writeValue: (v) async {},
      ),
      client: FakeClient(() => pending.future),
    );
    final result = service.queryNow();
    final states = ServiceConnections.forSession(account);
    states.update(ConnectedService.campusCard, ConnectionPhase.connected);
    pending.completeError(
      const CampusCardException('expired', loginRequired: true),
    );
    await expectLater(result, throwsA(isA<CampusCardException>()));
    expect(
      states[ConnectedService.campusCard].phase,
      ConnectionPhase.connected,
    );
  });

  test(
    'connections belong to login session and ignore invalidated results',
    () {
      final a = owner('A'), b = owner('A');
      final first = ServiceConnections.forSession(a),
          second = ServiceConnections.forSession(b);
      expect(first[ConnectedService.booking].phase, ConnectionPhase.unverified);
      first.update(ConnectedService.booking, ConnectionPhase.connected);
      expect(
        second[ConnectedService.booking].phase,
        ConnectionPhase.unverified,
      );
      final confirmed = first[ConnectedService.booking].checkedAt;
      first.update(ConnectedService.booking, ConnectionPhase.unavailable);
      expect(first[ConnectedService.booking].checkedAt, confirmed);
      first.invalidate();
      first.update(ConnectedService.booking, ConnectionPhase.connected);
      expect(first[ConnectedService.booking].phase, ConnectionPhase.unverified);
    },
  );
  test(
    'booking proof rejects unrelated routes, login hosts and spoofed domains',
    () {
      expect(
        bookingPagePhase(
          'https://pass.neu.edu.cn/tpass/login',
          loginForm: true,
          businessContent: false,
        ),
        ConnectionPhase.loginRequired,
      );
      expect(
        bookingPagePhase(
          'http://book.neu.edu.cn/booking/page/orderList',
          loginForm: false,
          businessContent: false,
        ),
        isNull,
      );
      expect(
        bookingPagePhase(
          'http://book.neu.edu.cn/booking/page/rule/stadium/ypg_ymb',
          loginForm: false,
          businessContent: true,
        ),
        ConnectionPhase.connected,
      );
      expect(
        bookingPagePhase(
          'http://book.neu.edu.cn.evil.invalid/booking/page/orderList',
          loginForm: false,
          businessContent: true,
        ),
        isNull,
      );
      expect(
        bookingPagePhase(
          'https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb',
          loginForm: false,
          businessContent: true,
        ),
        isNull,
      );
      expect(
        bookingPagePhase(
          'http://book.neu.edu.cn:9999/booking/page/orderList',
          loginForm: false,
          businessContent: true,
        ),
        isNull,
      );
    },
  );
  test('login-required suppresses repeated automatic checks and explicit retry can recover', () async {
    final account = owner('EXPIRED');
    var calls = 0;
    final service = CampusCardService(
      session: account,
      store: CampusCardStorage(
        'EXPIRED',
        readValue: () async => null,
        writeValue: (v) async {},
      ),
      client: FakeClient(() async {
        calls++;
        if (calls == 1) {
          throw const CampusCardException('expired', loginRequired: true);
        }
        return CampusCardBalance(30, 'wallet', null, DateTime.now());
      }),
    );
    await service.dailyCheck();
    await service.dailyCheck();
    expect(calls, 1);
    expect(
      ServiceConnections.forSession(account)[ConnectedService.campusCard].phase,
      ConnectionPhase.loginRequired,
    );
    await service.queryNow(retryConnection: true);
    expect(calls, 2);
    expect(
      ServiceConnections.forSession(account)[ConnectedService.campusCard].phase,
      ConnectionPhase.connected,
    );
  });
  test(
    'saving preferences succeeds even when its follow-up query requires login',
    () async {
      String? raw;
      final account = owner('SAVE');
      final service = CampusCardService(
        session: account,
        store: CampusCardStorage(
          'SAVE',
          readValue: () async => raw,
          writeValue: (v) async => raw = v,
        ),
        client: FakeClient(
          () async =>
              throw const CampusCardException('expired', loginRequired: true),
        ),
      );
      await service.savePrefs(const CampusCardAlertPrefs(thresholdCents: 1500));
      expect((await service.loadPrefs()).thresholdCents, 1500);
      expect(
        ServiceConnections.forSession(
          account,
        )[ConnectedService.campusCard].phase,
        ConnectionPhase.loginRequired,
      );
    },
  );
  test(
    'singleflight and stale account failure never corrupt current connection',
    () async {
      final account = owner('LATE');
      final pending = Completer<CampusCardBalance>();
      var active = true, calls = 0;
      final service = CampusCardService(
        session: account,
        isCurrent: () => active,
        store: CampusCardStorage(
          'LATE',
          readValue: () async => null,
          writeValue: (v) async {},
        ),
        client: FakeClient(() {
          calls++;
          return pending.future;
        }),
      );
      final a = service.queryNow(), b = service.queryNow();
      expect(identical(a, b), true);
      expect(calls, 1);
      active = false;
      final state = ServiceConnections.forSession(account);
      state.invalidate();
      pending.completeError(
        const CampusCardException('expired', loginRequired: true),
      );
      await expectLater(a, throwsA(isA<CampusCardException>()));
      expect(
        state[ConnectedService.campusCard].phase,
        ConnectionPhase.unverified,
      );
    },
  );
}
