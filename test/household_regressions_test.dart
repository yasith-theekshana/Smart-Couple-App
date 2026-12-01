import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/features/household/shopping_view.dart';
import 'package:smart_couple/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('Shopping quick add keeps the typed item when saving fails '
      '(AUD-004)', (tester) async {
    // A client without a signed-in session: every write is rejected.
    final client = SupabaseClient(
      'https://example.test',
      'anon-key',
      httpClient: MockClient((_) async => http.Response('{}', 500)),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          householdClientProvider.overrideWithValue(client),
          householdScopeProvider.overrideWithValue((
            session: (
              uid: 'member',
              email: 'member@example.test',
              name: 'Alex',
              verified: true,
              accountCreatedAt: null,
            ),
            workspace: CoupleWorkspace(
              id: 'workspace',
              name: 'Home',
              createdBy: 'member',
              memberIds: const ['member'],
              currency: 'EUR',
            ),
          )),
          workspacePeopleProvider.overrideWith((ref) async => const []),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const ShoppingView(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextField).first, 'Milk');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(
      find.text('Could not save your changes. Check the fields and try again.'),
      findsOneWidget,
    );
    expect(find.text('Milk'), findsOneWidget);
  });
}
