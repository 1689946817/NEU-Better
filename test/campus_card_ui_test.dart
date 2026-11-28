import 'package:flutter/services.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:neu_better_pro/features/booking/booking_web_session.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/auth/auth_session.dart';
import 'package:neu_better_pro/core/network/campus_card_client.dart';
import 'package:neu_better_pro/features/dorm/campus_card_card.dart';
import 'package:neu_better_pro/features/dorm/campus_card_storage.dart';

class StubClient extends CampusCardClient {
  StubClient(this.result);
  Future<CampusCardBalance> Function() result;
  @override
  Future<CampusCardBalance> query(AuthSession session) => result();
}

AuthSession account(String id) =>
    AuthSession(studentId: id, cookies: const {}, createdAt: DateTime(2026));
CampusCardBalance reading(double amount) =>
    CampusCardBalance(amount, '主钱包', 3, DateTime(2026, 11, 27, 12));
void main() {
  test('empty service-cookie export does not confirm reusable login', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('neu_better/campus_card');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => '');
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final storage = CampusCardStorage(
      'EMPTY',
      readValue: () async => null,
      writeValue: (v) async {},
    );
    expect(await captureCampusCardServiceCookies(storage), false);
  });

  testWidgets(
    'reminder sheet saves threshold and toggle at narrow large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? raw;
      final store = CampusCardStorage(
        'SETTINGS',
        readValue: () async => raw,
        writeValue: (v) async => raw = v,
      );
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.8)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: CampusCardBalancePanel(
                session: account('SETTINGS'),
                store: store,
                client: StubClient(() async => reading(25)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsNothing);
      await tester.ensureVisible(find.byTooltip('校园卡提醒设置'));
      await tester.tap(find.byTooltip('校园卡提醒设置'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await tester.ensureVisible(find.text('修改金额'));
      await tester.tap(find.text('修改金额'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '30.50');
      await tester.ensureVisible(find.text('保存'));
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.textContaining('30.50'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test('captured account store rejects other owner and serializes bridge/cookie writes', () async {
    String? raw;
    final a = CampusCardStorage(
      'A',
      readValue: () async => raw,
      writeValue: (v) async => raw = v,
    );
    final bridge = CampusCardStorage(
      'A',
      readValue: () async => raw,
      writeValue: (v) async => raw = v,
    );
    await Future.wait([
      a.write('ecardh5.17wanxiao.com', 'synthetic-cookie'),
      bridge.saveReading(reading(19)),
    ]);
    a.reload();
    expect(await a.read('ecardh5.17wanxiao.com'), 'synthetic-cookie');
    expect((await a.reading())!.balance, 19);
    final b = CampusCardStorage(
      'B',
      readValue: () async => raw,
      writeValue: (v) async {},
    );
    expect(await b.reading(), isNull);
    expect(await b.read('ecardh5.17wanxiao.com'), isNull);
    expect(jsonDecode(raw!)['owner'], 'A');
  });
  testWidgets('failed refresh preserves last balance, pending and timestamp', (
    tester,
  ) async {
    String? raw;
    final store = CampusCardStorage(
      'A',
      readValue: () async => raw,
      writeValue: (v) async => raw = v,
    );
    await store.saveReading(reading(12));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusCardBalancePanel(
            session: account('A'),
            store: store,
            client: StubClient(
              () async =>
                  throw const CampusCardException('会话过期', loginRequired: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('¥12.00'), findsOneWidget);
    expect(find.text('连接校园卡后可刷新余额'), findsOneWidget);
    expect(find.text('去登录'), findsOneWidget);
    expect(find.textContaining('会话过期'), findsNothing);
    expect(find.textContaining('上次查询'), findsOneWidget);
    expect(find.textContaining('待领取'), findsOneWidget);
    expect(find.textContaining('2026-11-27 12:00'), findsOneWidget);
  });
  testWidgets(
    'successful reading remains visible if encrypted cache write fails',
    (tester) async {
      final store = CampusCardStorage(
        'A',
        readValue: () async => null,
        writeValue: (v) async => throw StateError('storage unavailable'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusCardBalancePanel(
              session: account('A'),
              store: store,
              client: StubClient(() async => reading(27)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¥27.00'), findsOneWidget);
      expect(find.textContaining('未能保存本地缓存'), findsOneWidget);
    },
  );
  testWidgets('account switch ignores late former-account result', (
    tester,
  ) async {
    final pending = Completer<CampusCardBalance>();
    CampusCardStorage memory(String id) => CampusCardStorage(
      id,
      readValue: () async => null,
      writeValue: (v) async {},
    );
    Widget panel(String id, StubClient client) => MaterialApp(
      home: Scaffold(
        body: CampusCardBalancePanel(
          key: ValueKey(id),
          session: account(id),
          store: memory(id),
          client: client,
        ),
      ),
    );
    await tester.pumpWidget(panel('A', StubClient(() => pending.future)));
    await tester.pump();
    await tester.pumpWidget(panel('B', StubClient(() async => reading(22))));
    await tester.pumpAndSettle();
    pending.complete(reading(11));
    await tester.pumpAndSettle();
    expect(find.text('¥22.00'), findsOneWidget);
    expect(find.text('¥11.00'), findsNothing);
  });
  test(
    'balance bridge origin policy excludes pay, insecure and non-home pages',
    () {
      expect(
        CampusCardClient.isBalancePage(
          Uri.parse('https://ecardh5.17wanxiao.com/ecardh5/ecard_t/index.html'),
        ),
        isTrue,
      );
      for (final url in [
        'https://pay.neu.edu.cn/ecardh5/ecard_t/index.html',
        'http://ecardh5.17wanxiao.com/ecardh5/ecard_t/index.html',
        'https://ecardh5.17wanxiao.com/ecardh5/ecard_t/recharge.html',
      ]) {
        expect(CampusCardClient.isBalancePage(Uri.parse(url)), isFalse);
      }
    },
  );

  test(
    'manual login exports fixed-origin cookies without URL arguments',
    () async {
      const channel = MethodChannel('neu_better/campus_card');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'readServiceCookies');
            expect(call.arguments, isNull);
            return 'ecard_session=fixture; CASTGC=forbidden';
          });
      String? raw;
      final storage = CampusCardStorage(
        'A',
        readValue: () async => raw,
        writeValue: (v) async => raw = v,
      );
      await captureCampusCardServiceCookies(storage);
      final jar = PersistCookieJar(storage: storage);
      expect(
        (await jar.loadForRequest(
          Uri.parse('https://ecardh5.17wanxiao.com/ecardh5/bootcallback'),
        )).map((c) => c.name),
        ['ecard_session'],
      );
      expect(
        await jar.loadForRequest(
          Uri.parse('https://pass.neu.edu.cn/tpass/login'),
        ),
        isEmpty,
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    },
  );
  test(
    'cancelled account seed cannot commit ownership ahead of next account',
    () async {
      String? owner;
      var current = 'A';
      final seedStarted = Completer<void>();
      final release = Completer<void>();
      final a = prepareBookingWebSession(
        account: 'A',
        readOwner: () async => owner,
        writeOwner: (v) async => owner = v,
        clear: () async {},
        seed: () async {
          seedStarted.complete();
          await release.future;
        },
        isCurrent: () => current == 'A',
      );
      final failure = expectLater(a, throwsStateError);
      await seedStarted.future;
      current = 'B';
      final b = prepareBookingWebSession(
        account: 'B',
        readOwner: () async => owner,
        writeOwner: (v) async => owner = v,
        clear: () async {},
        seed: () async {},
        isCurrent: () => current == 'B',
      );
      release.complete();
      await failure;
      await b;
      expect(owner, 'B');
    },
  );

  test(
    'late cookie bridge response cannot persist after account changes',
    () async {
      const channel = MethodChannel('neu_better/campus_card');
      final response = Completer<String>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) => response.future);
      var active = true;
      String? raw;
      final storage = CampusCardStorage(
        'A',
        readValue: () async => raw,
        writeValue: (v) async => raw = v,
      );
      final capture = captureCampusCardServiceCookies(
        storage,
        isCurrent: () => active,
      );
      active = false;
      response.complete('ecard_session=other_account');
      await capture;
      expect(raw, isNull);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    },
  );
  testWidgets(
    'failed alert preference save stays visible and leaves switch enabled',
    (tester) async {
      final store = CampusCardStorage(
        'PREF',
        readValue: () async => null,
        writeValue: (v) async => throw StateError('locked'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusCardBalancePanel(
              session: account('PREF'),
              store: store,
              client: StubClient(() async => reading(25)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsNothing);
      await tester.tap(find.byTooltip('校园卡提醒设置'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.textContaining('提醒设置保存失败'), findsWidgets);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    },
  );
}
