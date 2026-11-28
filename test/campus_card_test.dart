import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/core/network/campus_card_client.dart';

void main() {
  test('verified official student number must match local account', () {
    CampusCardClient.verifyAccount({'stu_no': '2026001'}, '2026001');
    for (final info in [
      {'stu_no': '2026002'},
      <String, dynamic>{},
    ]) {
      expect(
        () => CampusCardClient.verifyAccount(info, '2026001'),
        throwsA(
          isA<CampusCardException>().having(
            (e) => e.accountMismatch,
            'accountMismatch',
            true,
          ),
        ),
      );
    }
  });

  test(
    'balance respects configured yuan wallet and separate pending funds',
    () {
      final value = CampusCardBalance.parse(
        {
          'moneyShowMode': '1',
          'walletNameMap': {'main_fare': '主钱包'},
        },
        {'main_fare': '12.34', 'my_fare': '99', 'fund_fare': '5'},
        DateTime(2026),
      );
      expect(value.balance, 12.34);
      expect(value.walletName, '主钱包');
      expect(value.pending, 5);
    },
  );
  test('subsidy and default wallet selection', () {
    for (final mode in ['2', '0']) {
      final value = CampusCardBalance.parse(
        {'moneyShowMode': mode},
        {'subsidy_fare': 3, 'my_fare': 4},
        DateTime(2026),
      );
      expect(value.balance, mode == '2' ? 3 : 4);
    }
  });
  test('missing and invalid balances never become zero', () {
    for (final amount in [null, 'NaN', 'Infinity', 'broken']) {
      expect(
        () => CampusCardBalance.parse({}, {'my_fare': amount}, DateTime(2026)),
        throwsFormatException,
      );
    }
  });
  test(
    'strict official origin policy rejects lookalikes and insecure URLs',
    () {
      expect(
        CampusCardClient.allowed(Uri.parse(CampusCardClient.entry)),
        isTrue,
      );
      for (final url in [
        'http://hub.17wanxiao.com/',
        'https://hub.17wanxiao.com.evil.test/',
        'https://evil@hub.17wanxiao.com/',
        'https://hub.17wanxiao.com:444/',
      ]) {
        expect(CampusCardClient.allowed(Uri.parse(url)), isFalse);
      }
    },
  );
}
