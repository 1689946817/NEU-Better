import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/home/home_card_layout.dart';
import 'package:neu_better_pro/features/home/widgets/home_card_actions.dart';

void main() {
  testWidgets(
    'small card has one full-sized action target and distinct menu operations',
    (tester) async {
      int deleted = 0;
      HomeCardSize? resized;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 79,
                height: 79,
                child: Align(
                  alignment: Alignment.topRight,
                  child: HomeCardActions(
                    size: HomeCardSize.s1x1,
                    onDelete: () => deleted++,
                    onResize: (s) => resized = s,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byTooltip('卡片操作')).width,
        greaterThanOrEqualTo(44),
      );
      await tester.tap(find.byTooltip('卡片操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckedPopupMenuItem<String>).at(1));
      await tester.pumpAndSettle();
      expect(resized, HomeCardSize.s2x2);
      expect(deleted, 0);
      await tester.tap(find.byTooltip('卡片操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除卡片'));
      await tester.pumpAndSettle();
      expect(deleted, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
