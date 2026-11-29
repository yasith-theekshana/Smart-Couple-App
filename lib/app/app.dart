import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../core/services/demo_state.dart';
import '../core/widgets/brand.dart';
import '../features/authentication/application/supabase_auth_repository.dart';
import '../features/authentication/application/auth_repository.dart';
import '../features/profile/application/profile_providers.dart';
import '../features/profile/application/supabase_profile_providers.dart';
import '../l10n/app_localizations.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class SmartCoupleApp extends ConsumerWidget {
  const SmartCoupleApp({this.showLaunchSplash = false, super.key});

  /// Plays the original 2 s brand splash on cold start.
  final bool showLaunchSplash;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usesSupabase = ref.watch(activeSupabaseAuthProvider) != null;
    final profile = usesSupabase
        ? ref.watch(supabaseProfileProvider).asData?.value
        : ref.watch(activeProfileProvider).asData?.value;
    final session = ref.watch(authSessionProvider).asData?.value;
    return MaterialApp.router(
      title: AppConstants.name,
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(appRouterProvider),
      theme: AppTheme.light,
      locale: profile == null || (usesSupabase && profile.uid != session?.uid)
          ? ref.watch(localeProvider) ??
                (usesSupabase ? const Locale('fr') : null)
          : Locale(profile.preferredLanguage),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.cream,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: LaunchSplash(
          enabled: showLaunchSplash,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
