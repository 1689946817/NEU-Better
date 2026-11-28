import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/dorm/campus_card_payment_navigation.dart';

void main() {
  const wx =
      'https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?prepay_id=x&ct=y&sign=z&package=p&redirect_url=https%3A%2F%2Fpay.neu.edu.cn';
  test('source, expiry, reload and single native handoff', () {
    var now = DateTime(2026);
    final p = CampusCardPaymentNavigation(now: () => now);
    expect(p.takeWeChatHeaders(wx), isNull);
    p.observePage(
      'https://pay.neu.edu.cn/showPayType123.html',
      isMainFrame: false,
    );
    expect(p.takeWeChatHeaders(wx), isNull);
    p.observePage('https://pay.neu.edu.cn/showPayType123.html');
    expect(p.takeWeChatHeaders(wx), {'Referer': 'https://pay.neu.edu.cn/'});
    expect(p.takeWeChatHeaders(wx), isNull);
    p.observePage(wx);
    expect(p.takeNativeTarget('weixin://wap/pay?x=y'), 'wechat');
    expect(p.takeNativeTarget('weixin://wap/pay?x=y'), isNull);
    p.observePage('https://pay.neu.edu.cn/showPayType124.html');
    now = now.add(const Duration(minutes: 6));
    expect(p.takeWeChatHeaders(wx), isNull);
  });
  test('Ali signed form allowed unchanged; nested foreign destinations blocked', () {
    final p = CampusCardPaymentNavigation();
    const ali = 'https://mapi.alipay.com/gateway.do?_input_charset=utf-8';
    expect(p.allowAliHttps(ali), isFalse);
    p.observePage('https://pay.neu.edu.cn/showPayType123.html');
    expect(
      p.takeWeChatHeaders(
        'https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?sign=x',
      ),
      isNull,
    );
    expect(
      p.allowAliHttps('https://mapi.alipay.com.evil.test/gateway.do'),
      isFalse,
    );
    expect(p.allowAliHttps(ali), isTrue);
    expect(
      p.takeNativeTarget(
        'alipays://platformapi/startapp?url=https%3A%2F%2Fevil.test',
      ),
      isNull,
    );
    const link =
        'alipays://platformapi/startapp?appId=20000067&url=https%3A%2F%2Fmapi.alipay.com%2Fgateway.do';
    expect(p.takeNativeTarget(link), 'alipay');
    expect(p.takeNativeTarget(link), isNull);
  });
}
