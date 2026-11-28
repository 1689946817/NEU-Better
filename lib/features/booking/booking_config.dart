final bookingEntry = Uri.parse(
  'http://book.neu.edu.cn/booking/page/rule/stadium/ypg_ymb',
);
final bookingOrders = Uri.parse(
  'http://book.neu.edu.cn/booking/page/orderList',
);

class BookingCookie {
  const BookingCookie(this.name, this.value);
  final String name;
  final String value;
  String get domain => 'pass.neu.edu.cn';
}

// Seed only the authentication host, never unrelated services or stale orders.
List<BookingCookie> bookingCookies(Map<String, String> jar) {
  final result = <BookingCookie>[];
  for (final part in (jar['pass.neu.edu.cn'] ?? '').split(';')) {
    final eq = part.indexOf('=');
    if (eq <= 0) continue;
    final name = part.substring(0, eq).trim();
    final value = part.substring(eq + 1).trim();
    if (name.isNotEmpty && value.isNotEmpty) {
      result.add(BookingCookie(name, value));
    }
  }
  return result;
}

/// The official server sometimes uses URL rewriting when establishing a session.
bool isBookingFormUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host == 'book.neu.edu.cn' &&
      uri.path.replaceFirst(RegExp(r';jsessionid=[A-Za-z0-9._-]+$'), '') ==
          bookingEntry.path;
}

enum BookingService {
  badminton,
  shuttle;

  Uri get entry => this == shuttle
      ? Uri.parse('http://book.neu.edu.cn/booking/page/selectList/stu_bus')
      : bookingEntry;
  String get title => this == shuttle ? '班车预约' : '羽毛球预约';
  bool get supportsAssistant => this == badminton;
}
