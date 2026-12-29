import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/screens/people_console_actions.dart';

class _Console implements PeopleConsole {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('eight spellings and a tall keyboard: the box scrolls and the '
      'dialog does not overflow', (tester) async {
    tester.view.physicalSize = const Size(411, 846);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 390);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => editSpellings(
                context,
                _Console(),
                character: false,
                id: 1,
                names: [for (var i = 0; i < 8; i++) 'Name $i'],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(EditableText), findsOneWidget);
  });
}
