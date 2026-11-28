import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_web_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('encrypted identity guard survives reload and resets only with account cookie reset', () async {
    final before = await BookingWebSessionStorage.readIdentity();
    try {
      await BookingWebSessionStorage.writeIdentity(
        'GUARD_TEST',
        isCurrent: () => true,
      );
      expect(await BookingWebSessionStorage.readIdentity(), 'GUARD_TEST');
      await expectLater(
        BookingWebSessionStorage.writeIdentity(null, isCurrent: () => false),
        throwsStateError,
      );
      expect(await BookingWebSessionStorage.readIdentity(), 'GUARD_TEST');
      String? owner = 'other';
      var cleared = false;
      await prepareBookingWebSession(
        account: 'GUARD_TEST',
        readOwner: () async => owner,
        writeOwner: (v) async => owner = v,
        clear: () async {
          cleared = true;
        },
        seed: () async {},
        onAccountReset: BookingWebSessionStorage.resetIdentity,
      );
      expect(cleared, true);
      expect(await BookingWebSessionStorage.readIdentity(), isNull);
    } finally {
      await BookingWebSessionStorage.writeIdentity(
        before,
        isCurrent: () => true,
      );
    }
  }, skip: !Platform.isWindows);
}
