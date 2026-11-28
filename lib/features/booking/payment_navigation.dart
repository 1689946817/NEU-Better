class PaymentNavigation {
  PaymentNavigation({DateTime Function()? now}) : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  DateTime? _since;
  bool _onWeChat = false;
  String? _attempted;
  static bool _https(Uri u, String host) =>
      u.scheme == 'https' &&
      u.host == host &&
      u.port == 443 &&
      u.userInfo.isEmpty;
  static bool isWeChatH5(String url) {
    final u = Uri.tryParse(url);
    return u != null &&
        _https(u, 'wx.tenpay.com') &&
        u.path == '/cgi-bin/mmpayweb-bin/checkmweb';
  }

  bool get _active =>
      _since != null && _now().difference(_since!) < const Duration(minutes: 5);
  void observePage(String url) {
    final u = Uri.tryParse(url);
    if (u != null &&
        _https(u, 'pay.neu.edu.cn') &&
        u.path.startsWith('/PayPreService/')) {
      _since = _now();
      _attempted = null;
      _onWeChat = false;
      return;
    }
    if (isWeChatH5(url) && _active && _attempted == url) {
      _onWeChat = true;
      return;
    }
    _since = null;
    _attempted = null;
    _onWeChat = false;
  }

  Map<String, String>? takeHeaders(String url) {
    if (!isWeChatH5(url) || !_active || _attempted == url) return null;
    final u = Uri.parse(url);
    if ((u.queryParameters['prepay_id'] ?? '').isEmpty ||
        (u.queryParameters['sign'] ?? '').isEmpty) {
      return null;
    }
    _attempted = url;
    return const {'Referer': 'https://pay.neu.edu.cn/'};
  }

  bool canLaunchWeChat(String url) {
    final u = Uri.tryParse(url);
    return _active &&
        _onWeChat &&
        u != null &&
        u.scheme == 'weixin' &&
        u.host == 'wap' &&
        u.path == '/pay' &&
        u.userInfo.isEmpty &&
        u.hasQuery;
  }
}
