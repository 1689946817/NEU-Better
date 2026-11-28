import 'package:cookie_jar/cookie_jar.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/auth/auth_session.dart';
import 'package:neu_better_pro/core/network/campus_card_client.dart';

class FixtureAdapter implements HttpClientAdapter {
  FixtureAdapter(this.respond);
  final ResponseBody Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async => respond(options);
  @override
  void close({bool force = false}) {}
}

ResponseBody reply(
  String body, {
  int status = 200,
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(body, status, headers: headers);
AuthSession session(String id) => AuthSession(
  studentId: id,
  cookies: {'pass.neu.edu.cn': 'CASTGC=fake-test-only'},
  createdAt: DateTime(2026),
);
void main() {
  test('504, malformed JSON and business errors never request login', () async {
    for (final sample in [
      reply('gateway timeout', status: 504),
      reply('<html>maintenance</html>'),
      reply('{"code_":-1,"message_":"busy"}'),
    ]) {
      final dio = Dio()..httpClientAdapter = FixtureAdapter((_) => sample);
      await expectLater(
        CampusCardClient(dio: dio).operation('userInfo'),
        throwsA(
          isA<CampusCardException>().having(
            (e) => e.loginRequired,
            'loginRequired',
            false,
          ),
        ),
      );
    }
  });
  test('authentication response requires login but establishment 504 remains retryable', () async {
    final auth = Dio()
      ..httpClientAdapter = FixtureAdapter((_) => reply('', status: 401));
    await expectLater(
      CampusCardClient(dio: auth).operation('userInfo'),
      throwsA(
        isA<CampusCardException>().having(
          (e) => e.loginRequired,
          'loginRequired',
          true,
        ),
      ),
    );
    final server = Dio()
      ..httpClientAdapter = FixtureAdapter(
        (_) => reply('gateway timeout', status: 504),
      );
    await expectLater(
      CampusCardClient(dio: server).establish(session('testA')),
      throwsA(
        isA<CampusCardException>().having(
          (e) => e.loginRequired,
          'loginRequired',
          false,
        ),
      ),
    );
  });

  test('fresh verified redirect exchange and read-only query never leak CAS cookies', () async {
    final visited = <String>[];
    final dio = Dio();
    dio.httpClientAdapter = FixtureAdapter((r) {
      visited.add('${r.method} ${r.uri.host}${r.uri.path}');
      if (r.uri.host != 'pass.neu.edu.cn') {
        expect('${r.headers['Cookie']}', isNot(contains('CASTGC')));
      }
      if (r.uri.host == 'pass.neu.edu.cn') {
        expect(r.headers['Cookie'], 'CASTGC=fake-test-only');
        return reply(
          '',
          status: 302,
          headers: {
            'location': ['${CampusCardClient.entry}&ticket=fresh-test-only'],
          },
        );
      }
      if (r.uri.host == 'hub.17wanxiao.com' &&
          r.uri.path == '/bsacs/light.action') {
        if (!r.uri.queryParameters.containsKey('ticket')) {
          return reply(
            '',
            status: 302,
            headers: {
              'location': [
                'https://pass.neu.edu.cn/tpass/login?service=${Uri.encodeComponent(CampusCardClient.entry)}',
              ],
            },
          );
        }
        return reply(
          "data: 'data=current%2Bopaque'",
          headers: {
            'set-cookie': ['hub_session=fake; Path=/; Secure; HttpOnly'],
          },
        );
      }
      if (r.uri.path == '/bsacs/redirect.action') {
        expect(r.data, 'data=current%2Bopaque');
        return reply(
          jsonEncode({
            'error': false,
            'url': 'https://ecardh5.17wanxiao.com/ecardh5/ecard_t/index.html',
          }),
        );
      }
      if (r.method == 'GET') {
        return reply(
          '<html></html>',
          headers: {
            'set-cookie': [
              'ecard_session=fake; Path=/ecardh5; Secure; HttpOnly',
            ],
          },
        );
      }
      expect(r.headers['Cookie'], 'ecard_session=fake');
      expect(r.data, anyOf('gotowhere=userInfo', 'gotowhere=XYK_BASE_INFO'));
      return reply(
        jsonEncode({
          'code_': 0,
          'data': r.data == 'gotowhere=userInfo'
              ? {
                  'stu_no': 'testA',
                  'moneyShowMode': '0',
                  'walletNameMap': '{"my_fare":"测试钱包"}',
                }
              : {'my_fare': '8.90', 'fund_fare': 2},
        }),
      );
    });
    final value = await CampusCardClient(dio: dio).query(session('testA'));
    expect(value.balance, 8.9);
    expect(value.walletName, '测试钱包');
    expect(visited.length, 7);
  });
  test('CAS login page is expired and does not query balance', () async {
    final dio = Dio();
    var calls = 0;
    dio.httpClientAdapter = FixtureAdapter((r) {
      calls++;
      return reply('login form');
    });
    await expectLater(
      CampusCardClient(dio: dio).query(session('testA')),
      throwsA(isA<CampusCardException>()),
    );
    expect(calls, 1);
  });
  test('redirect to unknown host blocked before request', () async {
    final dio = Dio();
    var calls = 0;
    dio.httpClientAdapter = FixtureAdapter((r) {
      calls++;
      return reply(
        '',
        status: 302,
        headers: {
          'location': ['https://evil.test/'],
        },
      );
    });
    await expectLater(
      CampusCardClient(dio: dio).query(session('testA')),
      throwsA(isA<CampusCardException>()),
    );
    expect(calls, 1);
  });
  test('server failure never becomes balance zero', () async {
    final dio = Dio();
    dio.httpClientAdapter = FixtureAdapter(
      (r) => reply('{"code_":1,"data":{}}'),
    );
    await expectLater(
      CampusCardClient(dio: dio).operation('userInfo'),
      throwsA(isA<CampusCardException>()),
    );
  });

  test('valid stored service cookie queries directly without CAS', () async {
    final jar = CookieJar();
    await jar.saveFromResponse(
      Uri.parse('https://ecardh5.17wanxiao.com/ecardh5/bootcallback'),
      [
        Cookie('ecard_session', 'fixture')
          ..path = '/ecardh5'
          ..secure = true,
      ],
    );
    final dio = Dio();
    var calls = 0;
    dio.httpClientAdapter = FixtureAdapter((r) {
      calls++;
      expect(r.method, 'POST');
      expect(r.uri.host, 'ecardh5.17wanxiao.com');
      return reply(
        jsonEncode({
          'code_': 0,
          'data': r.data == 'gotowhere=userInfo'
              ? {'stu_no': 'A', 'moneyShowMode': '0'}
              : {'my_fare': '6'},
        }),
      );
    });
    expect(
      (await CampusCardClient(dio: dio, jar: jar).query(session('A'))).balance,
      6,
    );
    expect(calls, 2);
  });
  test(
    'cookie jar enforces expiry, secure and path before transmission',
    () async {
      final client = CampusCardClient();
      final uri = Uri.parse(
        'https://ecardh5.17wanxiao.com/ecardh5/bootcallback',
      );
      await client.jar.saveFromResponse(uri, [
        Cookie('expired', 'no')..expires = DateTime(2000),
        Cookie('scoped', 'yes')
          ..path = '/ecardh5'
          ..secure = true,
      ]);
      expect((await client.jar.loadForRequest(uri)).map((c) => c.name), [
        'scoped',
      ]);
      expect(
        await client.jar.loadForRequest(
          Uri.parse('https://hub.17wanxiao.com/'),
        ),
        isEmpty,
      );
      expect(
        await client.jar.loadForRequest(
          Uri.parse('https://ecardh5.17wanxiao.com/elsewhere'),
        ),
        isEmpty,
      );
      await expectLater(
        client.request(
          Uri.parse('http://ecardh5.17wanxiao.com/ecardh5/bootcallback'),
        ),
        throwsA(isA<CampusCardException>()),
      );
    },
  );
}
