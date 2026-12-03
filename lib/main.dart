import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/theme/app_theme.dart';
import 'core/errors/app_error_handling.dart';
import 'features/authentication/application/auth_repository.dart';
import 'features/authentication/application/registration_legal.dart';
import 'features/authentication/application/supabase_auth_repository.dart';
import 'features/authentication/presentation/auth_screens.dart';
import 'features/household/household_data.dart';
import 'features/couple/application/supabase_workspace_providers.dart';
import 'features/couple/application/partner_invitation_providers.dart';
import 'features/couple/data/partner_invitation_repository.dart';
import 'features/couple/data/supabase_workspace_repository.dart';
import 'features/profile/application/supabase_profile_providers.dart';
import 'features/couple/application/workspace_photo_provider.dart';
import 'features/profile/data/supabase_profile_repository.dart';
import 'l10n/app_localizations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the system bars so the original cream status band shows.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  configureErrorHandling();
  runApp(const _SupabaseStartup());
}

class _SupabaseStartup extends StatefulWidget {
  const _SupabaseStartup();

  @override
  State<_SupabaseStartup> createState() => _SupabaseStartupState();
}

class _SupabaseStartupState extends State<_SupabaseStartup> {
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static bool get _hasConfiguration {
    final uri = Uri.tryParse(_url);
    return uri != null &&
        (uri.scheme == 'https' ||
            // Debug builds may use a disposable local stack through the
            // emulator's host alias (cleartext is allowed only for it).
            (kDebugMode && uri.scheme == 'http' && uri.host == '10.0.2.2')) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        (uri.path.isEmpty || uri.path == '/') &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        RegExp(r'^sb_publishable_[A-Za-z0-9_-]+$').hasMatch(_key);
  }

  late final _sessionStorage = SmartCoupleSessionStorage(
    'sb-${Uri.parse(_url).host.split('.').first}-auth-token',
  );

  Future<Supabase> _initialize() => Supabase.initialize(
    url: _url,
    publishableKey: _key,
    debug: false,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      detectSessionInUri: false,
      localStorage: _sessionStorage,
    ),
  );

  late final Future<Supabase>? _initialization = _hasConfiguration
      ? _initialize()
      : null;

  @override
  Widget build(BuildContext context) => FutureBuilder<Supabase>(
    future: _initialization,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          snapshot.hasData) {
        return ProviderScope(
          overrides: [
            registrationLegalClientProvider.overrideWithValue(
              snapshot.requireData.client,
            ),
            householdClientProvider.overrideWithValue(
              snapshot.requireData.client,
            ),
            workspacePhotoClientProvider.overrideWithValue(
              snapshot.requireData.client,
            ),
            partnerInvitationRepositoryProvider.overrideWith(
              (ref) =>
                  PostgrestInvitationRepository(snapshot.requireData.client),
            ),
            supabaseWorkspaceRepositoryProvider.overrideWith(
              (ref) =>
                  PostgrestWorkspaceRepository(snapshot.requireData.client),
            ),
            supabaseProfileRepositoryProvider.overrideWith(
              (ref) => PostgrestProfileRepository(snapshot.requireData.client),
            ),
            activeSupabaseAuthProvider.overrideWith((ref) {
              final repository = SupabaseAuthRepository(
                snapshot.requireData.client.auth,
                _sessionStorage,
              );
              ref.onDispose(repository.dispose);
              return repository;
            }),
            authRepositoryProvider.overrideWith(
              (ref) => ref.watch(activeSupabaseAuthProvider)!,
            ),
          ],
          child: const SmartCoupleApp(showLaunchSplash: true),
        );
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            final strings = AppLocalizations.of(context);
            return SplashScreen(
              errorMessage: !_hasConfiguration
                  ? strings.supabaseConfigurationError
                  : snapshot.hasError
                  ? strings.supabaseStartupError
                  : null,
            );
          },
        ),
      );
    },
  );
}
