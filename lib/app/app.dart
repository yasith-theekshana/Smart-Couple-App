import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
import '../core/services/demo_state.dart';
import '../core/widgets/brand.dart';
import '../features/administration/mobile_content.dart';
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
          statusBarColor: AppColors.cream,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: AppColors.cream,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        child: LaunchSplash(
          enabled: showLaunchSplash,
          child: Stack(
            children: [
              ApkUpdateHost(child: child ?? const SizedBox.shrink()),
              // The reference paints the status bar band in cream on every
              // screen.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: MediaQuery.paddingOf(context).top,
                child: const IgnorePointer(
                  child: ColoredBox(color: AppColors.cream),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
