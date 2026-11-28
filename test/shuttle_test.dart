import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_config.dart';
import 'package:neu_better_pro/features/home/home_card_catalog.dart';
import 'package:neu_better_pro/features/home/home_card_layout.dart';
import 'package:neu_better_pro/features/home/widgets/shuttle_card.dart';

void main() {
  test('shuttle uses observed platform list and no badminton assistant', () {
    expect(
      BookingService.shuttle.entry.toString(),
      'http://book.neu.edu.cn/booking/page/selectList/stu_bus',
    );
    expect(BookingService.shuttle.supportsAssistant, isFalse);
    expect(BookingService.badminton.supportsAssistant, isTrue);
    expect(BookingService.badminton.entry, bookingEntry);
    expect(homeCardInfo('shuttle')?.name, '班车预约');
  });
  for (final size in HomeCardSize.values) {
    testWidgets('shuttle card fits $size and opens', (tester) async {
      var taps = 0;
      final span = spanOf(size);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: span.$2 * 72,
                height: span.$1 * 72,
                child: ShuttleCard(size: size, onOpen: () => taps++),
              ),
            ),
          ),
        ),
      );
      expect(find.text('班车预约'), findsOneWidget);
      await tester.tap(find.text('班车预约'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
