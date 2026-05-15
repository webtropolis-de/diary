import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:diary_app/main.dart';

void main() {
  testWidgets('shows dashboard and write flow', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const DiaryApp());
    await tester.pumpAndSettle();

    expect(find.text('Heute'), findsWidgets);
    expect(find.text('Wie fuehlst du dich?'.toUpperCase()), findsOneWidget);
    expect(find.text('Kalender'), findsOneWidget);
    expect(find.text('Schreiben'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-2')));
    await tester.pumpAndSettle();

    expect(find.text('Eintrag speichern'), findsOneWidget);
    expect(find.text('Per Sprache eintragen'), findsOneWidget);
  });
}
