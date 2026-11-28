import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_retry.dart';

void main() {
  test('bounded read-only backoff never repeats validation or submission', () {
    expect(bookingRetryDelay(1), const Duration(seconds: 3));
    expect(bookingRetryDelay(2), const Duration(seconds: 5));
    expect(bookingRetryDelay(3), const Duration(seconds: 10));
    expect(bookingRetryDelay(20), isNull);
    expect(bookingRetryDelay(1, validationStarted: true), isNull);
    expect(bookingRetryDelay(1, elapsed: const Duration(minutes: 2)), isNull);
  });
}
