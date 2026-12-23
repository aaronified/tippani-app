import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/apk_install.dart';
import 'package:tippani/harness/update_check.dart';
import 'package:tippani/harness/update_controller.dart';
import 'package:tippani/harness/update_ui.dart';
import 'package:tippani/screens/admin_widgets.dart' show confirmDialog;
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/theme_choice.dart';
import 'package:tippani/widgets/text_prompt.dart';

/// Every dialog the app opens has one layout: one width, a title larger than what is in it, and words to end it.
void main() {
  Future<BuildContext> page(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext at;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(ColorScheme.fromSeed(seedColor: tippaniSeed)),
        home: Builder(
          builder: (context) {
            at = context;
            return const Scaffold();
          },
        ),
      ),
    );
    return at;
  }

  /// The card of the dialog on screen.
  Size card(WidgetTester tester) => tester.getSize(
    find
        .descendant(of: find.byType(Dialog), matching: find.byType(Material))
        .first,
  );

  testWidgets('a short question and a field are asked at one width, whatever '
      'they hold', (tester) async {
    final context = await page(tester);
    confirmDialog(context, title: 'Go?', body: 'Now.', yes: 'Go');
    await tester.pumpAndSettle();
    final short = card(tester).width;
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    askText(context, title: 'A name', label: 'Name', action: 'Save');
    await tester.pumpAndSettle();
    expect(card(tester).width, short);
    expect(short, 412 - 80);
  });

  testWidgets('the update dialog with nothing to install has a title, set '
      'larger than its words, and a filled OK', (tester) async {
    final context = await page(tester);
    final updates = UpdateController(
      check: FixedReleaseCheck(const UpToDate()),
      installer: FixedApkInstaller(const []),
    );
    showUpdateDialog(context, updates);
    await tester.pumpAndSettle();
    double size(String words) =>
        DefaultTextStyle.of(tester.element(find.text(words))).style.fontSize!;
    const said = 'There is no update to install.';
    expect(find.text('Updates'), findsOneWidget);
    expect(size('Updates'), greaterThan(size(said)));
    await tester.tap(find.widgetWithText(FilledButton, 'OK'));
    await tester.pumpAndSettle();
    expect(find.text(said), findsNothing);
  });
}
