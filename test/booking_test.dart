import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_config.dart';
import 'package:neu_better_pro/features/home/home_card_catalog.dart';

void main() {
  test('booking card is available in the gallery', () {
    expect(homeCardInfo('badminton')?.name, '羽毛球预约');
  });
  test(
    'only CAS cookies are seeded; unrelated and booking sessions stay private',
    () {
      final cookies = bookingCookies({
        'pass.neu.edu.cn': 'CASTGC=abc==; SESSION=xyz',
        'evil.neu.edu.cn': 'secret=no',
        'book.neu.edu.cn': 'JSESSIONID=old',
      });
      expect(cookies.length, 2);
      expect(cookies.first.value, 'abc==');
      expect(cookies.every((c) => c.domain == 'pass.neu.edu.cn'), isTrue);
    },
  );
  test('entry matches the observed Nanhu badminton page', () {
    expect(bookingEntry.path, '/booking/page/rule/stadium/ypg_ymb');
    expect(bookingOrders.host, 'book.neu.edu.cn');
  });
}
