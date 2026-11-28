/// Transient trust for one school-initiated payment attempt. Never stores tokens.
class CampusCardPaymentNavigation {
  CampusCardPaymentNavigation({DateTime Function()? now})
    : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  DateTime? _since;
  String? _wxReload;
  bool _wx = false, _ali = false, _launched = false;
  bool get _active =>
      _since != null &&
      !_launched &&
      _now().difference(_since!) >= Duration.zero &&
      _now().difference(_since!) < const Duration(minutes: 5);
  static bool https(Uri u, String host) =>
      u.scheme == 'https' &&
      u.host == host &&
      u.port == 443 &&
      u.userInfo.isEmpty;
  static bool isWeChatH5(String url) {
    final u = Uri.tryParse(url);
    return u != null &&
        https(u, 'wx.tenpay.com') &&
        u.path == '/cgi-bin/mmpayweb-bin/checkmweb';
  }

  void observePage(String url, {bool isMainFrame = true}) {
    if (!isMainFrame) return;
    final u = Uri.tryParse(url);
    if (u != null &&
        https(u, 'pay.neu.edu.cn') &&
        RegExp(r'^/showPayType[0-9]+\.html$').hasMatch(u.path)) {
      _since = _now();
      _wxReload = null;
      _wx = false;
      _ali = false;
      _launched = false;
    } else if (_active && u != null &&
        https(u, 'mapi.alipay.com') && u.path == '/gateway.do') {
      // Android does not invoke the navigation delegate for POST requests.
      // Trust this observed landing only within the live school payment attempt;
      // the signed form and its POST body continue untouched in the WebView.
      _ali = true;
    } else if (_active && url == _wxReload) {
      _wx = true;
    } else if (u == null ||
        !(https(u, 'pay.neu.edu.cn') && u.path == '/h5onlinepay') &&
            !(_ali && _aliHttps(u))) {
      _since = null;
      _wxReload = null;
      _wx = false;
      _ali = false;
    }
  }

  Map<String, String>? takeWeChatHeaders(String url) {
    if (!_active || !isWeChatH5(url) || _wxReload != null) return null;
    final u = Uri.parse(url);
    if ([
      'prepay_id',
      'ct',
      'sign',
      'package',
      'redirect_url',
    ].any((key) => (u.queryParameters[key] ?? '').isEmpty)) {
      return null;
    }
    _wxReload = url;
    return const {'Referer': 'https://pay.neu.edu.cn/'};
  }

  bool allowWeChatHttps(String url) => _active && _wxReload == url;
  static bool _aliHttps(Uri u) =>
      (https(u, 'mapi.alipay.com') && u.path == '/gateway.do') ||
      (https(u, 'openapi.alipay.com') && u.path == '/gateway.do') ||
      (https(u, 'mclient.alipay.com') && u.path.startsWith('/'));
  bool allowAliHttps(String url) {
    if (!_active) return false;
    final u = Uri.tryParse(url);
    if (u == null) return false;
    if (https(u, 'mapi.alipay.com') && u.path == '/gateway.do') {
      _ali = true;
      return true;
    }
    return _ali && _aliHttps(u);
  }

  String? takeNativeTarget(String url) {
    if (!_active) return null;
    final u = Uri.tryParse(url);
    if (u == null || u.userInfo.isNotEmpty || u.hasPort) return null;
    String? target;
    if (_wx &&
        u.scheme == 'weixin' &&
        u.host == 'wap' &&
        u.path == '/pay' &&
        u.hasQuery) {
      target = 'wechat';
    }
    if (_ali &&
        u.scheme == 'alipays' &&
        u.host == 'platformapi' &&
        u.path == '/startapp') {
      final nested = Uri.tryParse(u.queryParameters['url'] ?? '');
      if (nested != null && _aliHttps(nested)) target = 'alipay';
    }
    if (target != null) {
      _launched = true;
      _wxReload = null;
    }
    return target;
  }
}
