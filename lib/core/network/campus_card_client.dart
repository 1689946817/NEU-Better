import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';

import '../auth/auth_session.dart';

class CampusCardBalance {
  const CampusCardBalance(
    this.balance,
    this.walletName,
    this.pending,
    this.updatedAt,
  );
  final double balance;
  final String walletName;
  final double? pending;
  final DateTime updatedAt;
  static double amount(dynamic raw) {
    final n = raw is num ? raw.toDouble() : double.tryParse('$raw');
    if (n == null || !n.isFinite) throw const FormatException('校园卡余额格式无法识别');
    return n;
  }

  factory CampusCardBalance.parse(Map info, Map data, DateTime now) {
    final mode = '${info['moneyShowMode']}';
    final field = mode == '1'
        ? 'main_fare'
        : mode == '2'
        ? 'subsidy_fare'
        : 'my_fare';
    dynamic names = info['walletNameMap'];
    if (names is String) {
      try {
        names = jsonDecode(names);
      } catch (_) {
        names = null;
      }
    }
    final label = names is Map ? names[field]?.toString().trim() : null;
    return CampusCardBalance(
      amount(data[field]),
      label == null || label.isEmpty
          ? (field == 'main_fare'
                ? '主钱包'
                : field == 'subsidy_fare'
                ? '补助钱包'
                : '校园卡余额')
          : label,
      data['fund_fare'] == null ? null : amount(data['fund_fare']),
      now,
    );
  }
  Map<String, dynamic> toJson() => {
    'balance': balance,
    'walletName': walletName,
    'pending': pending,
    'updatedAt': updatedAt.toIso8601String(),
  };
  factory CampusCardBalance.fromJson(Map data) => CampusCardBalance(
    amount(data['balance']),
    '${data['walletName']}',
    data['pending'] == null ? null : amount(data['pending']),
    DateTime.parse('${data['updatedAt']}'),
  );
}

class CampusCardException implements Exception {
  const CampusCardException(
    this.message, {
    this.loginRequired = false,
    this.accountMismatch = false,
  });
  final String message;
  final bool loginRequired;
  final bool accountMismatch;
  @override
  String toString() => message;
}

class CampusCardClient {
  CampusCardClient({Dio? dio, CookieJar? jar})
    : dio =
          dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15))),
      jar = jar ?? CookieJar();
  final Dio dio;
  final CookieJar jar;
  static const entry =
      'https://hub.17wanxiao.com/bsacs/light.action?flag=cassso30_dbdx-ecardh5&ecardFunc=index';
  static const hosts = {
    'pass.neu.edu.cn',
    'hub.17wanxiao.com',
    'ecardh5.17wanxiao.com',
  };
  static bool allowed(Uri uri) =>
      uri.scheme == 'https' &&
      uri.port == 443 &&
      uri.userInfo.isEmpty &&
      hosts.contains(uri.host);
  static bool isBalancePage(Uri? uri) =>
      uri != null &&
      allowed(uri) &&
      uri.host == 'ecardh5.17wanxiao.com' &&
      uri.path == '/ecardh5/ecard_t/index.html';
  Future<Response<String>> request(
    Uri uri, {
    Map<String, String>? form,
    String? casCookies,
  }) async {
    if (!allowed(uri)) throw const CampusCardException('校园卡登录跳转无法验证');
    final cookies = await jar.loadForRequest(uri);
    final header = uri.host == 'pass.neu.edu.cn'
        ? casCookies
        : cookies.map((c) => '${c.name}=${c.value}').join('; ');
    final response = await dio.requestUri<String>(
      uri,
      data: form == null ? null : Uri(queryParameters: form).query,
      options: Options(
        method: form == null ? 'GET' : 'POST',
        responseType: ResponseType.plain,
        followRedirects: false,
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 20),
        validateStatus: (s) => s != null,
        headers: {
          'User-Agent': 'Mozilla/5.0',
          if (header != null && header.isNotEmpty) 'Cookie': header,
          'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8',
        },
      ),
    );
    if ((response.statusCode ?? 0) >= 500) {
      throw const CampusCardException('校园卡服务器暂时不可用，请稍后重试');
    }
    // The school session remains exclusively in AuthSession. Third-party jar
    // never receives it, including cookies claiming an overly broad domain.
    if (uri.host != 'pass.neu.edu.cn') {
      final captured = <Cookie>[];
      for (final raw in response.headers['set-cookie'] ?? <String>[]) {
        try {
          final cookie = Cookie.fromSetCookieValue(raw);
          final domain = cookie.domain?.replaceFirst(RegExp(r'^\.'), '');
          if (domain != null &&
              domain != uri.host &&
              !(domain == '17wanxiao.com' &&
                  uri.host.endsWith('.17wanxiao.com'))) {
            continue;
          }
          captured.add(cookie);
        } catch (_) {
          /* Malformed cookies cannot authenticate. */
        }
      }
      await jar.saveFromResponse(uri, captured);
    }
    return response;
  }

  Future<void> establish(AuthSession session) async {
    var uri = Uri.parse(entry);
    final school =
        session.cookies['pass.neu.edu.cn'] ??
        session.cookies['.pass.neu.edu.cn'];
    final deadline = DateTime.now().add(const Duration(seconds: 45));
    for (var hop = 0; hop < 16; hop++) {
      if (DateTime.now().isAfter(deadline)) {
        throw const CampusCardException('校园卡认证超时，请稍后重试');
      }
      final response = await request(uri, casCookies: school);
      final location = response.headers.value('location');
      if (location != null) {
        uri = uri.resolve(location);
        continue;
      }
      final body = response.data ?? '';
      if (uri.host == 'hub.17wanxiao.com' &&
          uri.path == '/bsacs/light.action') {
        final match = RegExp(r"data:\s*'data=([^']+)'").firstMatch(body);
        if (match == null) {
          throw const CampusCardException('校园卡认证页面已变化，请打开官方页面');
        }
        final exchange = await request(
          Uri.https('hub.17wanxiao.com', '/bsacs/redirect.action'),
          form: {'data': Uri.decodeComponent(match.group(1)!)},
        );
        final payload = jsonDecode(exchange.data ?? '');
        if (payload is! Map ||
            payload['error'] != false ||
            payload['url'] is! String) {
          throw const CampusCardException('校园卡认证服务暂时不可用，请打开官方页面检查');
        }
        uri = Uri.parse(payload['url'] as String);
        continue;
      }
      if (response.statusCode == 200 &&
          uri.host == 'ecardh5.17wanxiao.com' &&
          uri.path == '/ecardh5/ecard_t/index.html') {
        return;
      }
      if (response.statusCode == 401 ||
          (uri.host == 'pass.neu.edu.cn' &&
              RegExp(
                r'''<input[^>]*type=["']password["']''',
                caseSensitive: false,
              ).hasMatch(body))) {
        throw const CampusCardException('请完成校园卡官方登录', loginRequired: true);
      }
      throw const CampusCardException('校园卡认证页面暂时无法确认，请打开官方页面检查');
    }
    throw const CampusCardException('校园卡登录跳转次数过多');
  }

  Future<Map> operation(String name) async {
    final response = await request(
      Uri.https('ecardh5.17wanxiao.com', '/ecardh5/bootcallback'),
      form: {'gotowhere': name},
    );
    final location = response.headers.value('location');
    final loginTarget = location == null
        ? null
        : Uri.https('ecardh5.17wanxiao.com').resolve(location);
    if (response.statusCode == 401 ||
        (loginTarget != null &&
            allowed(loginTarget) &&
            loginTarget.host == 'pass.neu.edu.cn' &&
            loginTarget.path == '/tpass/login')) {
      throw const CampusCardException('请完成校园卡官方登录', loginRequired: true);
    }
    if (response.statusCode != 200) {
      throw const CampusCardException('校园卡查询暂时不可用，请稍后刷新');
    }
    dynamic envelope;
    try {
      envelope = jsonDecode(response.data ?? '');
    } catch (_) {
      throw const CampusCardException('校园卡返回内容暂时无法识别，请稍后刷新');
    }
    if (envelope is! Map ||
        !(envelope['code_'] == 0 ||
            envelope['success'] == true ||
            envelope['result_'] == true) ||
        envelope['data'] is! Map) {
      throw const CampusCardException('校园卡查询暂时不可用，请稍后刷新');
    }
    return envelope['data'] as Map;
  }

  static void verifyAccount(Map info, String expected) {
    final actual = info['stu_no']?.toString().trim();
    if (actual == null || actual.isEmpty || actual != expected.trim()) {
      throw const CampusCardException(
        '无法确认官方校园卡属于当前学校账号，请使用当前账号登录',
        accountMismatch: true,
      );
    }
  }

  Future<CampusCardBalance> query(AuthSession session) async {
    Future<CampusCardBalance> read() async {
      final info = await operation('userInfo');
      verifyAccount(info, session.studentId);
      final data = await operation('XYK_BASE_INFO');
      return CampusCardBalance.parse(info, data, DateTime.now());
    }

    try {
      final cookies = await jar.loadForRequest(
        Uri.https('ecardh5.17wanxiao.com', '/ecardh5/bootcallback'),
      );
      if (cookies.isNotEmpty) {
        try {
          return await read();
        } on CampusCardException catch (error) {
          if (!error.loginRequired) rethrow;
        }
      }
      await establish(session);
      return await read();
    } on DioException {
      throw const CampusCardException('校园卡连接失败，请稍后刷新');
    }
  }
}
