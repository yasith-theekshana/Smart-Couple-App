import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/design_system.dart';
import '../theme/app_theme.dart';
import '../../core/widgets/error_screen.dart';
import '../../features/articles/presentation/article_screens.dart';
import '../../features/articles/presentation/published_article_screens.dart';
import '../../features/authentication/application/auth_repository.dart';
import '../../features/authentication/application/auth_controllers.dart';
import '../../features/authentication/application/supabase_auth_repository.dart';
import '../../features/authentication/presentation/auth_screens.dart';
import '../../features/calendar/presentation/calendar_screen.dart';
import '../../features/couple/application/partner_invitation_providers.dart';
import '../../features/couple/application/supabase_workspace_providers.dart';
import '../../features/couple/presentation/partner_invitation_screen.dart';
import '../../features/couple/presentation/workspace_screen.dart';
import '../../features/couple/presentation/private_workspace_screen.dart';
import '../../features/profile/application/profile_providers.dart';
import '../../features/profile/application/supabase_profile_providers.dart';
import '../../features/finance/presentation/finance_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/profile/presentation/account_screens.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/shopping/presentation/shopping_screen.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../../features/household/household_data.dart';
import '../../features/household/household_home.dart';
import '../../features/household/household_screen.dart';

final appRouterProvider = Provider<GoRouter>(createAppRouter);

GoRouter createAppRouter(Ref ref, {bool enableDemoRoutes = false}) {
  final usesSupabase = ref.watch(activeSupabaseAuthProvider) != null;
  final refresh = ValueNotifier(0);
  final lifecycle = usesSupabase
      ? AppLifecycleListener(
          onResume: () {
            ref.invalidate(supabaseWorkspaceProvider);
            ref.invalidate(incomingInvitationsProvider);
            ref.invalidate(outgoingInvitationsProvider);
            ref.invalidate(connectedPartnerNameProvider);
            ref.invalidate(householdRowsProvider);
          },
        )
      : null;
  ref.listen(authSessionProvider, (_, _) => refresh.value++);
  ref.listen(registrationControllerProvider, (_, _) => refresh.value++);
  if (usesSupabase) {
    ref.listen(supabaseAuthFlowProvider, (_, _) => refresh.value++);
    ref.listen(supabaseProfileProvider, (_, _) => refresh.value++);
    ref.listen(supabaseWorkspaceProvider, (_, _) => refresh.value++);
    ref.listen(incomingInvitationsProvider, (_, _) => refresh.value++);
  } else if (!enableDemoRoutes) {
    ref.listen(activeProfileProvider, (_, _) => refresh.value++);
  }
  final router = GoRouter(
    refreshListenable: refresh,
    redirect: (_, state) {
      final path = state.uri.path;
      final session = ref.read(authSessionProvider);
      if (usesSupabase) {
        final flow = ref.read(supabaseAuthFlowProvider);
        final destination = switch (flow.stage) {
          AuthLinkStage.processing => '/splash',
          AuthLinkStage.recovery => '/new-password',
          AuthLinkStage.invalid => '/auth-link-error',
          AuthLinkStage.passwordChanged || AuthLinkStage.idle => null,
        };
        if (destination != null) {
          return path == destination ? null : destination;
        }
        if (flow.pendingEmail != null && session.asData?.value == null) {
          return path == '/verify' || path == '/language' ? null : '/verify';
        }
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
      if (usesSupabase) {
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
      }
      if (!enableDemoRoutes) {
        final profile = ref.read(activeProfileProvider);
        if (profile.isLoading || profile.asData?.value?.uid != user.uid) {
          return path == '/profile-loading' ? null : '/profile-loading';
        }
        if (path == '/workspace/settings' &&
            profile.asData?.value?.coupleId == null) {
          return '/workspace';
        }
        return const {
              '/profile',
              '/workspace',
              '/workspace/settings',
            }.contains(path)
            ? null
            : '/workspace';
      }
      if (const {
        '/splash',
        '/auth-error',
        '/welcome',
        '/login',
        '/register',
        '/forgot-password',
        '/verify',
        '/authenticated',
      }.contains(path)) {
        return '/profile';
      }
      return null;
    },
    initialLocation: '/splash',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) =>
            _WorkspaceShell(shell: shell, usesSupabase: usesSupabase),
        branches: [
          for (final (path, screen) in <(String, Widget)>[
            ('/', usesSupabase ? const HouseholdHome() : const HomeScreen()),
            (
              '/finance',
              usesSupabase
                  ? const HouseholdScreen(HouseholdTable.expenses)
                  : const FinanceScreen(),
            ),
            (
              '/shopping',
              usesSupabase
                  ? const HouseholdScreen(HouseholdTable.shopping)
                  : const ShoppingScreen(),
            ),
            (
              '/calendar',
              usesSupabase
                  ? const HouseholdScreen(HouseholdTable.calendar)
                  : const CalendarScreen(),
            ),
            (
              '/tasks',
              usesSupabase
                  ? const HouseholdScreen(HouseholdTable.tasks)
                  : const TasksScreen(),
            ),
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
        ('/register', const AuthFormScreen(AuthMode.register)),
        ('/forgot-password', const AuthFormScreen(AuthMode.reset)),
        ('/verify', const VerifyEmailScreen()),
        (
          '/workspace',
          usesSupabase
              ? const PrivateWorkspaceScreen(usesSupabase: true)
              : enableDemoRoutes
              ? const WorkspaceScreen()
              : const PrivateWorkspaceScreen(),
        ),
        (
          '/workspace/settings',
          usesSupabase
              ? const PrivateWorkspaceScreen(usesSupabase: true, settings: true)
              : enableDemoRoutes
              ? const WorkspaceScreen(settings: true)
              : const PrivateWorkspaceScreen(settings: true),
        ),
        if (usesSupabase)
          ('/account/profile', const ProfileScreen(backDestination: '/')),
        if (usesSupabase)
          ('/workspace/invite', const PartnerInvitationScreen(outgoing: true)),
        if (usesSupabase)
          ('/workspace/join', const PartnerInvitationScreen(outgoing: false)),
        if (!usesSupabase) ('/articles', const ArticleLibrary()),
        if (usesSupabase && relationshipArticlesEnabled)
          ('/articles', const PublishedArticleLibrary()),
        if (!usesSupabase)
          (
            '/profile',
            ProfileScreen(
              backDestination: enableDemoRoutes ? null : '/workspace',
            ),
          ),
        if (!usesSupabase) ('/profile-loading', const ProfileScreen()),
        if (!usesSupabase) ('/authenticated', const ProfileScreen()),
        ('/new-password', const AuthFormScreen(AuthMode.newPassword)),
        ('/auth-link-error', const AuthLinkErrorScreen()),
        if (!usesSupabase) ('/settings', const SettingsScreen()),
        ('/language', const LanguageScreen()),
        if (!usesSupabase) ('/notifications', const NotificationsScreen()),
      ])
        GoRoute(path: path, builder: (_, _) => screen),
      GoRoute(
        path: '/login',
        builder: (_, state) => AuthFormScreen(
          AuthMode.login,
          initialEmail: state.extra is String ? state.extra as String : null,
        ),
      ),
      if (!usesSupabase)
        GoRoute(
          path: '/articles/:index',
          builder: (context, state) {
            final index = int.tryParse(state.pathParameters['index'] ?? '');
            if (index == null || index < 0 || index > 3) {
              return ErrorScreen(onGoHome: () => context.go('/'));
            }
            return ArticleDetail(index: index, fromHome: state.extra == true);
          },
        ),
      if (usesSupabase && relationshipArticlesEnabled)
        GoRoute(
          path: '/articles/:id',
          builder: (context, state) {
            final id = state.pathParameters['id'] ?? '';
            if (!RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
                .hasMatch(id)) {
              return ErrorScreen(onGoHome: () => context.go('/'));
            }
            return PublishedArticleDetail(id);
          },
        ),
    ],
    errorBuilder: (context, _) => ErrorScreen(onGoHome: () => context.go('/')),
  );
  ref.onDispose(() {
    lifecycle?.dispose();
    router.dispose();
    refresh.dispose();
  });
  return router;
}

class _WorkspaceShell extends ConsumerWidget {
  const _WorkspaceShell({required this.shell, required this.usesSupabase});
  final StatefulNavigationShell shell;
  final bool usesSupabase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (usesSupabase) ref.watch(householdRealtimeProvider);
    return PopScope(
      canPop: shell.currentIndex == 0,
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
