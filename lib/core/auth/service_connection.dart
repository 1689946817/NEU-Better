import 'package:flutter/foundation.dart';

import 'auth_session.dart';

enum ConnectedService { campusCard, booking, recharge }

enum ConnectionPhase {
  unverified,
  connecting,
  connected,
  loginRequired,
  unavailable,
}

class ServiceConnection {
  const ServiceConnection({
    this.phase = ConnectionPhase.unverified,
    this.checkedAt,
    this.detail,
  });
  final ConnectionPhase phase;
  final DateTime? checkedAt;
  final String? detail;
  String get label => switch (phase) {
    ConnectionPhase.unverified => '尚未验证',
    ConnectionPhase.connecting => '正在连接',
    ConnectionPhase.connected => '已连接',
    ConnectionPhase.loginRequired => '需要登录',
    ConnectionPhase.unavailable => '暂时连接失败',
  };
}

/// Session-identity scoped, memory only. Persisted cookies are not proof of login.
class ServiceConnections extends ChangeNotifier {
  static final _sessions = Expando<ServiceConnections>();
  static ServiceConnections forSession(AuthSession session) =>
      _sessions[session] ??= ServiceConnections._();
  ServiceConnections._();
  final _states = <ConnectedService, ServiceConnection>{};
  final _revisions = <ConnectedService, int>{};
  bool _valid = true;
  bool get valid => _valid;
  bool _bookingIdentityUnconfirmed = false;
  bool get bookingIdentityUnconfirmed => _bookingIdentityUnconfirmed;
  set bookingIdentityUnconfirmed(bool value) {
    if (!_valid || value == _bookingIdentityUnconfirmed) return;
    _bookingIdentityUnconfirmed = value;
    notifyListeners();
  }

  ServiceConnection operator [](ConnectedService service) =>
      _states[service] ?? const ServiceConnection();
  void update(
    ConnectedService service,
    ConnectionPhase phase, {
    String? detail,
  }) {
    if (!_valid) return;
    _revisions[service] = (_revisions[service] ?? 0) + 1;
    _states[service] = ServiceConnection(
      phase: phase,
      checkedAt: phase == ConnectionPhase.connected
          ? DateTime.now()
          : this[service].checkedAt,
      detail: detail,
    );
    notifyListeners();
  }

  int begin(ConnectedService service) {
    update(service, ConnectionPhase.connecting);
    return _revisions[service] ?? 0;
  }

  void updateIfCurrent(
    ConnectedService service,
    int revision,
    ConnectionPhase phase, {
    String? detail,
  }) {
    if (!_valid || _revisions[service] != revision) return;
    update(service, phase, detail: detail);
  }

  void restoreIfCurrent(
    ConnectedService service,
    int revision,
    ServiceConnection previous,
  ) {
    if (!_valid || _revisions[service] != revision) return;
    _revisions[service] = revision + 1;
    _states[service] = previous;
    notifyListeners();
  }

  void invalidate() {
    if (!_valid) return;
    _valid = false;
    _states.clear();
    notifyListeners();
  }
}

/// Only inspected official HTML can confirm a service; payment URLs are not proof.
bool isBookingConnectionUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.userInfo.isEmpty &&
      ['http', 'https'].contains(uri.scheme) &&
      uri.port == (uri.scheme == 'https' ? 443 : 80) &&
      ['pass.neu.edu.cn', 'book.neu.edu.cn'].contains(uri.host);
}

ConnectionPhase? bookingPagePhase(
  String url, {
  required bool loginForm,
  required bool businessContent,
}) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.userInfo.isNotEmpty ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.port != (uri.scheme == 'https' ? 443 : 80)) {
    return null;
  }
  if (!['pass.neu.edu.cn', 'book.neu.edu.cn'].contains(uri.host)) return null;
  if (loginForm) return ConnectionPhase.loginRequired;
  if (uri.host == 'book.neu.edu.cn' &&
      uri.path.startsWith('/booking/page/') &&
      businessContent) {
    return ConnectionPhase.connected;
  }
  return null;
}
