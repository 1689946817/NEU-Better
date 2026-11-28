import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/payment_navigation.dart';

void main() {
  test('payment context expires before another external launch', () {
    var now=DateTime(2026,11,26);
    final p=PaymentNavigation(now:()=>now);
    p.observePage('https://pay.neu.edu.cn/PayPreService/show4wap');
    now=now.add(const Duration(minutes:5));
    expect(p.takeHeaders('https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?prepay_id=fixture&sign=test'),isNull);
    expect(p.canLaunchWeChat('weixin://wap/pay?fixture=1'),isFalse);
  });
  const target =
      'https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?prepay_id=fixture&sign=abc%2Bdef';
  test('only observed school payment context supplies a one-shot referer', () {
    final policy = PaymentNavigation();
    expect(policy.takeHeaders(target), isNull);
    policy.observePage(
      'https://pay.neu.edu.cn/PayPreService/show4wap?secret=hidden',
    );
    expect(policy.takeHeaders(target), {'Referer': 'https://pay.neu.edu.cn/'});
    expect(policy.takeHeaders(target), isNull);
  });
  test('wrong origins, protocols and subframes do not authorize payment', () {
    for (final origin in [
      'http://pay.neu.edu.cn/',
      'https://pay.neu.edu.cn.evil.test/',
      'https://user@pay.neu.edu.cn/',
      'https://pay.neu.edu.cn:444/',
    ]) {
      final p = PaymentNavigation()..observePage(origin);
      expect(p.takeHeaders(target), isNull);
    }
    expect(
      PaymentNavigation.isWeChatH5(
        'https://wx.tenpay.com.evil.test/cgi-bin/mmpayweb-bin/checkmweb',
      ),
      isFalse,
    );
  });
  test('wechat external launch is restricted to payment flow and wap/pay', () {
    final p = PaymentNavigation();
    const link = 'weixin://wap/pay?fixture=1';
    expect(p.canLaunchWeChat(link), isFalse);
    p.observePage('https://pay.neu.edu.cn/PayPreService/show4wap');
    p.takeHeaders(target);
    p.observePage(target);
    expect(p.canLaunchWeChat(link), isTrue);
    expect(p.canLaunchWeChat('weixin://dl/scan'), isFalse);
    p.observePage('https://evil.test/');
    expect(p.canLaunchWeChat(link), isFalse);
  });
}
