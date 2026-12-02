import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/authentication/presentation/auth_screens.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const WelcomeScreen(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [
    ('small phone', const Size(320, 568)),
    ('tall phone', const Size(412, 915)),
  ]) {
    testWidgets('Welcome photo hero fits a $name', (tester) async {
      await _pump(tester, size);
      expect(tester.takeException(), isNull);
      // Brand, both actions and the language pill are all present.
      expect(find.bySemanticsLabel('SmartCouple'), findsWidgets);
      expect(find.text('LOG IN'), findsOneWidget);
      expect(find.text('CREATE ACCOUNT'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      // On a tall phone everything is visible without scrolling.
      if (size.height > 800) {
        final bottom = tester.getBottomLeft(find.text('CREATE ACCOUNT')).dy;
        expect(bottom, lessThan(size.height));
      }
    });
  }
}
