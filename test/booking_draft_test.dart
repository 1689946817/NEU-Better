import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/booking/booking_assistant_settings.dart';
import 'package:neu_better_pro/features/booking/booking_draft_cache.dart';

void main() {
  test('drafts are isolated, copied and cleared on logout', () {
    BookingDraftCache.clear();
    final draft = <String, dynamic>{
      'customCourtsText': '3,5',
      'companions': [
        {'name': 'test', 'no': ''},
      ],
    };
    BookingDraftCache.put('A', draft);
    draft['customCourtsText'] = '9';
    expect(BookingDraftCache.read('A')!['customCourtsText'], '3,5');
    expect(BookingDraftCache.read('B'), isNull);
    BookingDraftCache.clear();
    expect(BookingDraftCache.read('A'), isNull);
  });
  testWidgets('fresh drafts persist by default', (tester) async {
    Map<String, dynamic>? draft;
    await tester.pumpWidget(
      MaterialApp(
        home: BookingAssistantSettings(
          owner: 'A',
          onDraftChanged: (d) => draft = d,
        ),
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(draft!['remember'], isTrue);
  });
  testWidgets(
    'back preserves unfinished input and execution settings without arming',
    (tester) async {
      Map<String, dynamic>? draft;
      await tester.pumpWidget(
        MaterialApp(
          home: BookingAssistantSettings(
            owner: 'A',
            saved: {
              'customCourtsText': '3,5',
              'anyCourt': true,
              'remember': false,
              'date': '2026-11-26',
              'executeAt': '2026-11-26T06:00:00',
              'companions': [
                {'name': 'test', 'no': ''},
              ],
            },
            onDraftChanged: (value) => draft = value,
          ),
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      expect(draft!['companions'], [
        {'name': 'test', 'no': ''},
      ]);
      expect(draft!['customCourtsText'], '3,5');
      expect(draft!['executeAt'], '2026-11-26T06:00:00.000');
      expect(draft!.containsKey('autoCreate'), isFalse);
      await tester.pumpWidget(
        MaterialApp(
          home: BookingAssistantSettings(owner: 'A', saved: draft),
        ),
      );
      await tester.scrollUntilVisible(
        find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == '姓名',
        ),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('test'), findsOneWidget);
    },
  );
}
