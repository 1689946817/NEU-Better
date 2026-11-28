import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/app/theme/app_theme.dart';
import 'package:neu_better_pro/features/home/home_card_layout.dart';
import 'package:neu_better_pro/features/home/widgets/badminton_card.dart';

void main() {
  for (final dark in [false, true]) {
    for (final size in HomeCardSize.values) {
      testWidgets('badminton card fits $size in dark=$dark and opens once', (
        tester,
      ) async {
        AppColors.setDark(dark);
        addTearDown(() => AppColors.setDark(false));
        var opens = 0;
        final span = spanOf(size);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: span.$2 * 72,
                  height: span.$1 * 72,
                  child: BadmintonCard(size: size, onOpen: () => opens++),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(Card), findsNothing);
        expect(find.text('羽毛球预约'), findsOneWidget);
        final containers = tester.widgetList<Container>(find.byType(Container));
        expect(
          containers.any(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration! as BoxDecoration).borderRadius ==
                    BorderRadius.circular(16) &&
                (c.decoration! as BoxDecoration).color == AppColors.surface,
          ),
          isTrue,
        );
        await tester.tap(find.text('羽毛球预约'));
        expect(opens, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
