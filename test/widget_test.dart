import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_couple/core/services/locale_provider.dart';
import 'package:smart_couple/features/authentication/application/registration_legal.dart';
import 'package:smart_couple/features/couple/application/partner_invitation_providers.dart';
import 'package:smart_couple/features/couple/application/supabase_workspace_providers.dart';
import 'package:smart_couple/features/couple/data/supabase_workspace_repository.dart';
import 'package:smart_couple/features/profile/application/supabase_profile_providers.dart';
import 'package:smart_couple/features/profile/data/supabase_profile_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/app/app.dart';
import 'package:smart_couple/app/router/app_router.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/household/household_home.dart';
import 'package:smart_couple/features/profile/presentation/profile_screen.dart';
import 'package:smart_couple/features/authentication/application/auth_repository.dart';

import 'package:smart_couple/features/profile/data/user_profile.dart';

import 'test_auth.dart';

Future<ProviderContainer> startApp(
  WidgetTester tester, {
  String path = '/',
  TestAuth? auth,
  TestProfiles? profiles,
  bool member = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final repository = auth ?? TestAuth(verifiedSession);
  final profileRepository = profiles ?? TestProfiles();
  addTearDown(repository.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repository),
        localeProvider.overrideWith(_EnglishLocale.new),
        registrationLegalProvider.overrideWith(
          (ref) async => const RegistrationLegal(null, null, required: false),
        ),
        supabaseProfileRepositoryProvider.overrideWithValue(profileRepository),
        supabaseWorkspaceRepositoryProvider.overrideWithValue(
          _TestWorkspaces(member: member),
        ),
        incomingInvitationsProvider.overrideWith((ref) => const []),
        outgoingInvitationsProvider.overrideWith((ref) => const []),
      ],
      child: const SmartCoupleApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(SmartCoupleApp)),
    listen: false,
  );
  container.read(appRouterProvider).go(path);
  await tester.pumpAndSettle();
  return container;
}

Future<void> go(
  WidgetTester tester,
  ProviderContainer container,
  String path,
) async {
  container.read(appRouterProvider).go(path);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Verified users edit their profile while workspace access is guarded',
    (tester) async {
      final profiles = TestProfiles();
      final container = await startApp(
        tester,
        path: '/finance',
        profiles: profiles,
        member: false,
      );
      expect(find.text('CREATE WORKSPACE'), findsOneWidget);
      expect(find.text('Finances'), findsNothing);
      await go(tester, container, '/account/profile');
      await tester.tap(find.text('EDIT PROFILE'));
      await tester.pumpAndSettle();
      final username = find.byType(TextFormField);
      await tester.enterText(username, '   ');
      final save = find.text('SAVE CHANGES');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a username from 1 to 50 characters.'),
        findsOneWidget,
      );
      await tester.enterText(username, '  Camille Roy  ');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('Camille Roy'), findsOneWidget);
      await tester.ensureVisible(find.text('EDIT PROFILE'));
      await tester.tap(find.text('EDIT PROFILE'));
      await tester.pumpAndSettle();
      final language = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(language);
      await tester.tap(
        find.descendant(
          of: language,
          matching: find.byType(DropdownButton<String>),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fran\u00e7ais').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.text('MODIFIER LE PROFIL'), findsOneWidget);
    },
  );

  testWidgets('Profile permission and network errors can be retried', (
    tester,
  ) async {
    final profiles = TestProfiles()
      ..loadError = const PostgrestException(message: 'Denied', code: '42501');
    await startApp(
      tester,
      path: '/account/profile',
      profiles: profiles,
      member: false,
    );
    expect(find.text('Access to your profile was denied.'), findsOneWidget);
    expect(find.text('SIGN OUT'), findsOneWidget);
    profiles.loadError = TimeoutException('Profile lookup');
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pumpAndSettle();
    expect(
      find.text('Check your internet connection and try again.'),
      findsOneWidget,
    );
    expect(profiles.profiles, isEmpty);
    profiles.loadError = null;
    await tester.tap(find.text('TRY AGAIN'));
    await tester.pumpAndSettle();
    expect(find.text('Camille'), findsOneWidget);
  });

  testWidgets('Account switch and logout clear the previous profile', (
    tester,
  ) async {
    final profiles = TestProfiles();
    final auth = TestAuth(verifiedSession);
    final container = await startApp(
      tester,
      path: '/account/profile',
      auth: auth,
      profiles: profiles,
      member: false,
    );
    expect(find.text('Camille'), findsOneWidget);
    auth.setSession((
      uid: 'other',
      email: 'other@example.test',
      name: 'Morgan',
      verified: true,
      accountCreatedAt: null,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Camille'), findsNothing);
    await go(tester, container, '/account/profile');
    expect(find.text('Morgan'), findsOneWidget);
    expect(profiles.loaded.last, 'other');
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Morgan'), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('Signed-out users see welcome and protected links go to login', (
    tester,
  ) async {
    final container = await startApp(
      tester,
      path: '/welcome',
      auth: TestAuth(null),
    );
    expect(find.text('SMARTCOUPLE'), findsOneWidget);
    expect(find.text('Open demo workspace'), findsNothing);
    await go(tester, container, '/finance');
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Finances'), findsNothing);
  });

  testWidgets('Login displays a localized network failure', (tester) async {
    final container = await startApp(
      tester,
      path: '/login',
      auth: TestAuth(null),
    );
    container.read(localeProvider.notifier).select(const Locale('fr'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'user@example.test');
    await tester.enterText(fields.at(1), 'password');
    await tester.tap(find.byType(FilledButton).first);
    await tester.pumpAndSettle();
    expect(
      find.text('Vérifiez votre connexion Internet et réessayez.'),
      findsOneWidget,
    );
  });

  testWidgets('Unverified session is guarded and logout returns to login', (
    tester,
  ) async {
    final auth = TestAuth((
      uid: 'test',
      email: 'user@example.test',
      name: null,
      verified: false,
      accountCreatedAt: null,
    ));
    final container = await startApp(tester, path: '/tasks', auth: auth);
    expect(find.text('Verify email'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '12345678');
    await tester.tap(find.byType(FilledButton).first);
    await tester.pumpAndSettle();
    expect(find.byType(HouseholdHome), findsOneWidget);
    await go(tester, container, '/account/profile');
    final signOut = find.text('SIGN OUT');
    await tester.ensureVisible(signOut);
    await tester.tap(signOut);
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(2));
    await go(tester, container, '/authenticated');
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets(
    'Registration validates confirmation and starts email verification through the repository',
    (tester) async {
      final auth = TestAuth(null);
      await startApp(tester, path: '/register', auth: auth);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Camille');
      await tester.enterText(fields.at(1), 'camille@example.test');
      await tester.enterText(fields.at(2), 'samplePassword');
      await tester.enterText(fields.at(3), 'different');
      await tester.ensureVisible(find.text('CREATE ACCOUNT'));
      await tester.tap(find.text('CREATE ACCOUNT'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(auth.registrations, 0);
      await tester.enterText(fields.at(3), 'samplePassword');
      await tester.ensureVisible(find.text('CREATE ACCOUNT'));
      await tester.tap(find.text('CREATE ACCOUNT'));
      await tester.pumpAndSettle();
      expect(find.text('Verify email'), findsOneWidget);
      expect(find.text('camille@example.test'), findsOneWidget);
      expect(find.textContaining('Resend in'), findsOneWidget);
    },
  );

  testWidgets(
    'Production destinations render in French and English at phone width',
    (tester) async {
      final container = await startApp(tester);
      for (final language in ['en', 'fr']) {
        final state = container.read(supabaseProfileProvider).requireValue!;
        await container
            .read(supabaseProfileProvider.notifier)
            .save(state, state.username, language);
        await tester.pumpAndSettle();
        for (final width in [330.0, 390.0]) {
          await tester.binding.setSurfaceSize(Size(width, 900));
          for (final path in [
            '/',
            '/finance',
            '/shopping',
            '/calendar',
            '/tasks',
            '/workspace',
            '/workspace/settings',
            '/account/profile',
            '/articles',
          ]) {
            await go(tester, container, path);
            expect(
              tester.takeException(),
              isNull,
              reason: '$language $path at $width px',
            );
          }
        }
      }
    },
  );
  testWidgets('Account sheet opens settings over the tab shell', (
    tester,
  ) async {
    await startApp(tester);
    await tester.tap(find.byTooltip('My profile'));
    await tester.pumpAndSettle();
    final settings = find.text('MY PROFILE');
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });
}

class _EnglishLocale extends LocaleController {
  @override
  Locale build() => const Locale('en');
}

class TestProfiles implements SupabaseProfileRepository {
  final profiles = <String, UserProfile>{};
  final loaded = <String>[];
  Object? loadError;

  @override
  Future<UserProfile> load(AuthSession session) async {
    loaded.add(session.uid);
    if (loadError case final error?) throw error;
    return profiles.putIfAbsent(
      session.uid,
      () => UserProfile(
        uid: session.uid,
        username: session.name ?? session.email,
        email: session.email,
        preferredLanguage: 'en',
      ),
    );
  }

  @override
  Future<UserProfile> update(
    AuthSession session, {
    String? username,
    String? language,
  }) async {
    final current = await load(session);
    return profiles[session.uid] = UserProfile(
      uid: current.uid,
      username: username ?? current.username,
      email: current.email,
      preferredLanguage: language ?? current.preferredLanguage,
    );
  }
}

class _TestWorkspaces extends Fake implements SupabaseWorkspaceRepository {
  _TestWorkspaces({required this.member});

  final bool member;

  @override
  Future<CoupleWorkspace?> load(AuthSession session) async => member
      ? CoupleWorkspace(
          id: 'workspace',
          name: 'Our Home',
          createdBy: session.uid,
          memberIds: [session.uid],
          currency: 'EUR',
        )
      : null;
}
