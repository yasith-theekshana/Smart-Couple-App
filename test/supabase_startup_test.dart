import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/authentication/presentation/auth_screens.dart';
import 'package:smart_couple/main.dart' as app;

void main() {
  testWidgets(
    'Missing Supabase configuration shows an actionable startup error',
    (tester) async {
      final previousErrorHandler = PlatformDispatcher.instance.onError;
      addTearDown(
        () => PlatformDispatcher.instance.onError = previousErrorHandler,
      );
      app.main();
      await tester.pumpAndSettle();

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(
        find.textContaining('SUPABASE_URL et SUPABASE_PUBLISHABLE_KEY'),
        findsOneWidget,
      );
    },
  );
}
