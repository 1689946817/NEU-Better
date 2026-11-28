import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:neu_better_pro/features/ecode/ecode_shortcut.dart';

void main() {
  testWidgets('shortcut returns from detail route and selects ecode', (
    tester,
  ) async {
    late BuildContext homeContext;
    var selected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            homeContext = context;
            return const Scaffold(body: Text('home'));
          },
        ),
      ),
    );
    Navigator.of(homeContext).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('detail')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);
    showEcodeFromShortcut(homeContext, () => selected = true);
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(selected, isTrue);
  });
}
