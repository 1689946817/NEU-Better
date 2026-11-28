import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_web_session.dart';

void main() {
  test(
    'same account retains cookies and does not overwrite fresh CAS',
    () async {
      var clears = 0, seeds = 0;
      String? owner = 'A';
      await prepareBookingWebSession(
        account: 'A',
        readOwner: () async => owner,
        writeOwner: (v) async => owner = v,
        clear: () async {
          clears++;
        },
        seed: () async {
          seeds++;
        },
      );
      expect(clears, 0);
      expect(seeds, 0);
      expect(owner, 'A');
    },
  );
  test(
    'account change clears before seeding and only then records owner',
    () async {
      String? owner = 'A';
      final calls = <String>[];
      await prepareBookingWebSession(
        account: 'B',
        readOwner: () async => owner,
        writeOwner: (v) async {
          owner = v;
          calls.add('owner:$v');
        },
        clear: () async {
          calls.add('clear');
        },
        seed: () async {
          calls.add('seed');
        },
      );
      expect(calls, ['owner:null', 'clear', 'seed', 'owner:B']);
    },
  );
  test('failed reseeding does not retain trusted owner', () async {
    String? owner = 'A';
    await expectLater(
      prepareBookingWebSession(
        account: 'B',
        readOwner: () async => owner,
        writeOwner: (v) async => owner = v,
        clear: () async {},
        seed: () async {
          throw StateError('failed');
        },
      ),
      throwsStateError,
    );
    expect(owner, isNull);
  });
}
