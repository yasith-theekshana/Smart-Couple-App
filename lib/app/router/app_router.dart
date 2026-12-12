import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/design_system.dart';
import '../theme/app_theme.dart';
import '../../core/widgets/error_screen.dart';
import '../../features/articles/presentation/published_article_screens.dart';
import '../../features/authentication/application/auth_repository.dart';
import '../../features/authentication/application/auth_controllers.dart';
import '../../features/authentication/application/supabase_auth_repository.dart';
import '../../features/authentication/presentation/auth_screens.dart';
import '../../features/couple/application/partner_invitation_providers.dart';
import '../../features/couple/application/supabase_workspace_providers.dart';
import '../../features/couple/presentation/partner_invitation_screen.dart';
import '../../features/couple/presentation/private_workspace_screen.dart';
import '../../features/couple/presentation/leave_workspace_button.dart';
import '../../features/profile/application/supabase_profile_providers.dart';
import '../../features/profile/presentation/account_screens.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/household/household_data.dart';
import '../../features/household/household_home.dart';
import '../../features/household/household_screen.dart';

final appRouterProvider = Provider<GoRouter>(createAppRouter);

GoRouter createAppRouter(Ref ref) {
  final refresh = ValueNotifier(0);
  final lifecycle = AppLifecycleListener(
    onResume: () {
      ref.invalidate(supabaseWorkspaceProvider);
      ref.invalidate(incomingInvitationsProvider);
      ref.invalidate(outgoingInvitationsProvider);
      ref.invalidate(connectedPartnerNameProvider);
      ref.invalidate(householdRowsProvider);
      ref.invalidate(workspaceActivityProvider);
    },
  );
  if (workspaceDepartureEnabled) {
    ref.listen(workspaceUserRealtimeProvider, (_, _) {});
  }
  ref.listen(authSessionProvider, (_, _) => refresh.value++);
  ref.listen(registrationControllerProvider, (_, _) => refresh.value++);
  ref.listen(supabaseAuthFlowProvider, (_, _) => refresh.value++);
  ref.listen(supabaseProfileProvider, (_, _) => refresh.value++);
  ref.listen(supabaseWorkspaceProvider, (_, _) => refresh.value++);
  ref.listen(incomingInvitationsProvider, (_, _) => refresh.value++);
  final router = GoRouter(
    refreshListenable: refresh,
    redirect: (_, state) {
      final path = state.uri.path;
      final session = ref.read(authSessionProvider);
      final flow = ref.read(supabaseAuthFlowProvider);
      final destination = switch (flow.stage) {
        AuthLinkStage.processing => '/splash',
        AuthLinkStage.recoveryCode ||
        AuthLinkStage.recoveryVerifying => '/recovery-code',
        AuthLinkStage.recovery => '/new-password',
        AuthLinkStage.invalid => '/auth-link-error',
        AuthLinkStage.passwordChanged => '/recovery-success',
        AuthLinkStage.idle => null,
      };
      if (destination != null) {
        return path == destination ? null : destination;
      }
      if (flow.stage == AuthLinkStage.idle &&
          flow.pendingEmail != null &&
          session.asData?.value == null) {
        return path == '/verify' || path == '/language' ? null : '/verify';
      }
      if (session.isLoading && !session.hasValue) {
        return path == '/splash' ? null : '/splash';
      }
      if (session.hasError) return path == '/auth-error' ? null : '/auth-error';
      final user = session.asData?.value;
      if (user == null) {
        if (const {
          '/welcome',
          '/login',
          '/register',
          '/forgot-password',
          '/language',
        }.contains(path)) {
          return null;
        }
        return '/login';
      }
      if (path == '/register' &&
          ref.read(registrationControllerProvider).isLoading) {
        return null;
      }
      if (!user.verified) {
        return path == '/verify' || path == '/language' ? null : '/verify';
      }
      if (relationshipArticlesEnabled &&
          (path == '/articles' || path.startsWith('/articles/'))) {
        return null;
      }
      final workspaceState = ref.read(supabaseWorkspaceProvider);
      final workspace = workspaceState.asData?.value;
      final member = workspace?.hasMember(user.uid) == true;
      final householdPage = const {
        '/',
        '/finance',
        '/shopping',
        '/calendar',
        '/tasks',
      }.contains(path);
      if (householdPage && (member || workspaceState.isLoading)) {
        return null;
      }
      if (path == '/account/profile') return null;
      if (path == '/workspace/join' && !member) return null;
      if (path == '/workspace/settings' &&
          (member || workspaceState.isLoading)) {
        return null;
      }
      if (path == '/workspace/invite' &&
          (workspaceState.isLoading ||
              (member && workspace!.isCreator(user.uid)))) {
        return null;
      }
      if (!member) {
        final incoming = ref.read(incomingInvitationsProvider);
        if (incoming.hasError || incoming.asData?.value.isNotEmpty == true) {
          return '/workspace/join';
        }
      }
      if (path == '/workspace') return null;
      final profile = ref.read(supabaseProfileProvider);
      if (!member &&
          !workspaceState.hasError &&
          (profile.isLoading || workspaceState.isLoading)) {
        return path == '/splash' ? null : '/splash';
      }
      return member ? '/' : '/workspace';
    },
    initialLocation: '/splash',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _WorkspaceShell(shell: shell),
        branches: [
          for (final (path, screen) in <(String, Widget)>[
            ('/', const HouseholdHome()),
            ('/finance', const HouseholdScreen(HouseholdTable.expenses)),
            ('/shopping', const HouseholdScreen(HouseholdTable.shopping)),
            ('/calendar', const HouseholdScreen(HouseholdTable.calendar)),
            ('/tasks', const HouseholdScreen(HouseholdTable.tasks)),
          ])
            StatefulShellBranch(
              routes: [GoRoute(path: path, builder: (_, _) => screen)],
            ),
        ],
      ),
      for (final (path, screen) in <(String, Widget)>[
        ('/splash', const SplashScreen()),
        ('/auth-error', const AuthErrorScreen()),
        ('/welcome', const WelcomeScreen()),
        ('/forgot-password', const AuthFormScreen(AuthMode.reset)),
        ('/verify', const VerifyEmailScreen()),
        ('/workspace', const PrivateWorkspaceScreen()),
        ('/workspace/settings', const PrivateWorkspaceScreen(settings: true)),
        ('/account/profile', const ProfileScreen(backDestination: '/')),
        ('/workspace/invite', const PartnerInvitationScreen(outgoing: true)),
        ('/workspace/join', const PartnerInvitationScreen(outgoing: false)),
        if (relationshipArticlesEnabled)
          ('/articles', const PublishedArticleLibrary()),
        ('/recovery-code', const RecoveryCodeScreen()),
        ('/recovery-success', const RecoverySuccessScreen()),
        ('/new-password', const AuthFormScreen(AuthMode.newPassword)),
        ('/auth-link-error', const AuthLinkErrorScreen()),
        ('/language', const LanguageScreen()),
      ])
        GoRoute(
          path: path,
          builder: (_, _) {
            final backTo = switch (path) {
              '/forgot-password' => '/login',
              '/workspace/settings' ||
              '/workspace/invite' ||
              '/workspace/join' => '/workspace',
              '/account/profile' || '/workspace' || '/articles' => '/',
              '/language' => '/welcome',
              _ => null,
            };
            return backTo == null
                ? screen
                : _BackToParent(destination: backTo, child: screen);
          },
        ),
      GoRoute(
        path: '/register',
        builder: (_, state) => _BackToParent(
          destination: '/welcome',
          child: AuthFormScreen(
            AuthMode.register,
            initialEmail: state.extra is String ? state.extra as String : null,
          ),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, state) => _BackToParent(
          destination: '/welcome',
          child: AuthFormScreen(
            AuthMode.login,
            initialEmail: state.extra is String ? state.extra as String : null,
          ),
        ),
      ),
      if (relationshipArticlesEnabled)
        GoRoute(
          path: '/articles/:id',
          builder: (context, state) {
            final id = state.pathParameters['id'] ?? '';
            if (!RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
                .hasMatch(id)) {
              return ErrorScreen(onGoHome: () => context.go('/'));
            }
            return _BackToParent(
              destination: '/articles',
              child: PublishedArticleDetail(id),
            );
          },
        ),
    ],
    errorBuilder: (context, _) => ErrorScreen(onGoHome: () => context.go('/')),
  );
  ref.onDispose(() {
    lifecycle.dispose();
    router.dispose();
    refresh.dispose();
  });
  return router;
}

class _BackToParent extends StatelessWidget {
  const _BackToParent({required this.destination, required this.child});

  final String destination;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // A pushed screen already has history. Supply a parent only when the
    // screen was opened with go() or directly from a link.
    if (ModalRoute.of(context)?.isFirst != true) return child;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(destination);
      },
      child: child,
    );
  }
}

class _WorkspaceShell extends ConsumerWidget {
  const _WorkspaceShell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(householdRealtimeProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && shell.currentIndex != 0) shell.goBranch(0);
      },
      child: Scaffold(
        body: Column(
          children: [
            // The reference paints the status bar area in cream.
            ColoredBox(
              color: AppColors.cream,
              child: SizedBox(
                height: MediaQuery.paddingOf(context).top,
                width: double.infinity,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                // Each tab replays the original entrance when selected: Home
                // slides in from the left, modules from the right.
                child: AppEntrance(
                  trigger: shell.currentIndex,
                  offset: shell.currentIndex == 0 ? -20 : 20,
                  child: shell,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: AppBottomNavigation(
          index: shell.currentIndex,
          onSelect: (index) => shell.goBranch(index),
        ),
      ),
    );
  }
}
