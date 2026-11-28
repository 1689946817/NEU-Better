import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/dorm/campus_card_payment_navigation.dart';
void main() {
  test('observed Ali POST landing retains school trust without navigation callback', () {
    final p = CampusCardPaymentNavigation();
    p.observePage('https://pay.neu.edu.cn/showPayType123.html');
    p.observePage('https://pay.neu.edu.cn/h5onlinepay');
    p.observePage('https://mapi.alipay.com/gateway.do?_input_charset=utf-8');
    expect(p.allowAliHttps('https://mclient.alipay.com/cashier/mobilepay.htm'), isTrue);
    p.observePage('https://mclient.alipay.com/cashier/mobilepay.htm');
    expect(p.takeNativeTarget('alipays://platformapi/startapp?url=https%3A%2F%2Fmapi.alipay.com%2Fgateway.do'), 'alipay');
  });
  test('unsourced expired and foreign gateway pages do not grant Ali trust', () {
    var now = DateTime(2026);
    final p = CampusCardPaymentNavigation(now: () => now);
    p.observePage('https://mapi.alipay.com/gateway.do');
    expect(p.allowAliHttps('https://mclient.alipay.com/cashier'), isFalse);
    p.observePage('https://pay.neu.edu.cn/showPayType123.html');
    now = now.add(const Duration(minutes: 6));
    p.observePage('https://mapi.alipay.com/gateway.do');
    expect(p.allowAliHttps('https://mclient.alipay.com/cashier'), isFalse);
    p.observePage('https://pay.neu.edu.cn/showPayType124.html');
    p.observePage('https://mapi.alipay.com.evil.test/gateway.do');
    expect(p.allowAliHttps('https://mclient.alipay.com/cashier'), isFalse);
  });
}
