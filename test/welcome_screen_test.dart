import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/authentication/application/registration_legal.dart';
import 'package:smart_couple/features/authentication/presentation/auth_screens.dart';
import 'package:smart_couple/features/profile/presentation/account_screens.dart';
import 'package:smart_couple/core/services/locale_provider.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  Widget home = const WelcomeScreen(),
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home),
      GoRoute(path: '/language', builder: (_, _) => const LanguageScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        registrationLegalProvider.overrideWith(
          (ref) async => const RegistrationLegal(null, null, required: false),
        ),
      ],
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(
          theme: AppTheme.light,
          locale: ref.watch(localeProvider) ?? const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          routerConfig: router,
        ),
      ),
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

  for (final (name, size) in [
    ('small phone', const Size(320, 568)),
    ('tall phone', const Size(412, 915)),
  ]) {
    testWidgets('Log in page fits a $name', (tester) async {
      await _pump(tester, size, home: const AuthFormScreen(AuthMode.login));
      expect(tester.takeException(), isNull);
      expect(find.text('Log in'), findsOneWidget); // Title.
      expect(find.text('LOG IN'), findsOneWidget); // Button.
      expect(find.text('No account yet?'), findsOneWidget);
      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      // No photo: the only image is the logo.
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('Create account page fits a $name', (tester) async {
      await _pump(tester, size, home: const AuthFormScreen(AuthMode.register));
      expect(tester.takeException(), isNull);
      expect(find.text('CREATE ACCOUNT'), findsOneWidget);
      expect(find.text('Already have an account?'), findsOneWidget);
      final language = find.text('Language');
      await tester.ensureVisible(language);
      await tester.tap(language);
      await tester.pumpAndSettle();
      expect(find.byType(LanguageScreen), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Fran\u00e7ais'), findsOneWidget);
      await tester.tap(find.text('Fran\u00e7ais'));
      await tester.pumpAndSettle();
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('ENREGISTRER'), findsOneWidget);
      await tester.tap(find.text('ENREGISTRER'));
      await tester.pumpAndSettle();
      expect(find.text('Langue'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(4));
      expect(find.byType(Image), findsOneWidget); // Logo only, no photo.
    });
  }
}
