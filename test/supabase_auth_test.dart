import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_couple/app/app.dart';
import 'package:smart_couple/app/router/app_router.dart';
import 'package:smart_couple/features/authentication/application/auth_repository.dart';
import 'package:smart_couple/features/authentication/application/supabase_auth_repository.dart';
import 'package:smart_couple/features/authentication/presentation/auth_screens.dart';
import 'package:smart_couple/features/couple/application/supabase_workspace_providers.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/couple/data/supabase_workspace_repository.dart';
import 'package:smart_couple/features/couple/presentation/private_workspace_screen.dart';
import 'package:smart_couple/features/profile/application/supabase_profile_providers.dart';
import 'package:smart_couple/features/profile/data/supabase_profile_repository.dart';
import 'package:smart_couple/features/profile/data/user_profile.dart';
import 'package:smart_couple/features/profile/presentation/profile_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _user = <String, Object>{
  'id': 'user-id',
  'email': 'camille@example.test',
  'aud': 'authenticated',
  'created_at': '2026-01-01T00:00:00Z',
  'email_confirmed_at': '2026-01-01T00:00:00Z',
  'user_metadata': {'display_name': 'Camille'},
};

Map<String, Object> _session({bool expired = false}) {
  final seconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final payload = base64Url
      .encode(
        utf8.encode(jsonEncode({'exp': seconds + (expired ? -120 : 3600)})),
      )
      .replaceAll('=', '');
  return {
    'access_token': 'eyJhbGciOiJIUzI1NiJ9.$payload.signature',
    'token_type': 'bearer',
    'refresh_token': 'fixture-refresh-token',
    'user': _user,
  };
}

http.Response _json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {
    'content-type': 'application/json',
    'x-supabase-api-version': '2024-01-01',
  },
);

class _VerifierStorage extends GotrueAsyncStorage {
  final _values = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _values[key] = value;

  @override
  Future<void> removeItem({required String key}) async => _values.remove(key);
}

class _SessionStorage extends SmartCoupleSessionStorage {
  _SessionStorage() : super('test-session');

  String? saved;

  @override
  Future<void> persistSession(String persistSessionString) async {
    if (!pausePersistence) saved = persistSessionString;
  }

  @override
  Future<void> removePersistedSession() async => saved = null;
}

({
  GoTrueClient auth,
  SupabaseAuthRepository repository,
  _SessionStorage storage,
})
fixture(MockClientHandler handler) {
  final auth = GoTrueClient(
    url: 'https://example.test/auth/v1',
    httpClient: MockClient(handler),
    autoRefreshToken: false,
    asyncStorage: _VerifierStorage(),
  );
  final storage = _SessionStorage();
  final repository = SupabaseAuthRepository(
    auth,
    storage,
    links: const Stream.empty(),
  );
  addTearDown(repository.dispose);
  addTearDown(auth.dispose);
  return (auth: auth, repository: repository, storage: storage);
}

class _LoadingProfile implements SupabaseProfileRepository {
  final result = Completer<UserProfile>();
  var reads = 0;

  @override
  Future<UserProfile> load(AuthSession session) {
    reads++;
    return result.future;
  }

  @override
  Future<UserProfile> update(
    AuthSession session, {
    String? username,
    String? language,
  }) => throw UnimplementedError();
}

class _TestWorkspace implements SupabaseWorkspaceRepository {
  CoupleWorkspace? _workspace;

  @override
  Future<CoupleWorkspace?> load(AuthSession session) async => _workspace;

  @override
  Future<CoupleWorkspace> create(
    AuthSession session,
    String name,
    String currency,
  ) async {
    return _workspace = CoupleWorkspace(
      id: 'workspace',
      name: name,
      createdBy: session.uid,
      memberIds: [session.uid],
      currency: currency,
    );
  }

  @override
  Future<CoupleWorkspace> update(
    AuthSession session,
    CoupleWorkspace workspace,
    String name,
    String currency,
  ) async {
    return _workspace = workspace.copyWith(name: name, currency: currency);
  }
}

void main() {
  testWidgets('Supabase routing guards demo routes and defaults to French', (
    tester,
  ) async {
    final setup = fixture((_) async => _json({}));
    final profiles = _LoadingProfile();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(setup.repository),
          activeSupabaseAuthProvider.overrideWithValue(setup.repository),
          supabaseProfileRepositoryProvider.overrideWithValue(profiles),
          supabaseWorkspaceRepositoryProvider.overrideWithValue(
            _TestWorkspace(),
          ),
        ],
        child: const SmartCoupleApp(),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartCoupleApp)),
    );
    final router = container.read(appRouterProvider);
    router.go('/finance');
    await tester.pumpAndSettle();
    expect(find.byType(AuthFormScreen), findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(find.byType(AuthFormScreen)))
          .languageCode,
      'fr',
    );

    await setup.auth.setInitialSession(
      jsonEncode({
        ..._session(),
        'user': {..._user, 'email_confirmed_at': null},
      }),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(profiles.reads, 0);

    await setup.auth.setInitialSession(jsonEncode(_session()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(PrivateWorkspaceScreen), findsOneWidget);
    expect(find.text('Camille'), findsNothing);
    profiles.result.complete(
      const UserProfile(
        uid: 'user-id',
        username: 'Camille',
        email: 'camille@example.test',
        preferredLanguage: 'en',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PrivateWorkspaceScreen), findsOneWidget);
    expect(find.text('Join your partner'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Join your partner'),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('EUR'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Our workspace');
    await tester.tap(find.text('CREATE WORKSPACE'));
    await tester.pumpAndSettle();
    expect(find.text('Our workspace'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    router.go('/finance');
    await tester.pumpAndSettle();
    expect(find.byType(PrivateWorkspaceScreen), findsOneWidget);
    await tester.tap(find.text('WORKSPACE SETTINGS'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Updated workspace',
    );
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pumpAndSettle();
    expect(find.text('Updated workspace'), findsOneWidget);
    await tester.tap(find.text('Account settings'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Camille'), findsOneWidget);
    expect(find.text('Account created'), findsNothing);
    expect(find.text('Refresh profile'), findsNothing);
    expect(
      Localizations.localeOf(tester.element(find.byType(ProfileScreen)))
          .languageCode,
      'en',
    );
    await setup.repository.signOut();
    await tester.pumpAndSettle();
    expect(find.byType(AuthFormScreen), findsOneWidget);
    expect(find.text('Camille'), findsNothing);
    expect(container.read(supabaseWorkspaceProvider).asData?.value, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Registration normalizes email, sends metadata and uses PKCE', () async {
    final setup = fixture((request) async {
      final body = jsonDecode(request.body) as Map;
      expect(
        request.url.queryParameters['redirect_to'],
        '$authCallbackOrigin/confirm',
      );
      expect(body['email'], 'camille@example.test');
      expect(body['data'], {
        'display_name': 'Camille',
        'preferred_language': 'fr',
      });
      expect(body['code_challenge_method'], 's256');
      return _json({'code': 'user_already_exists', 'msg': 'Private'}, 422);
    });
    await setup.repository.register(
      ' Camille ',
      ' CAMILLE@example.test ',
      'fixture-password',
      'fr',
    );
    expect(setup.repository.flow.value.pendingEmail, 'camille@example.test');
    expect(setup.auth.currentSession, isNull);
  });

  test(
    'Unconfirmed login allows resend while invalid credentials fail',
    () async {
      var resend = false;
      final setup = fixture((request) async {
        if (request.url.path.endsWith('/resend')) {
          resend = true;
          expect(
            request.url.queryParameters['redirect_to'],
            '$authCallbackOrigin/confirm',
          );
          expect(
            (jsonDecode(request.body) as Map)['email'],
            'camille@example.test',
          );
          return _json({});
        }
        final email = (jsonDecode(request.body) as Map)['email'];
        return _json({
          'code': email == 'camille@example.test'
              ? 'email_not_confirmed'
              : 'invalid_credentials',
          'msg': 'Test response',
        }, 400);
      });
      await setup.repository.login(
        ' Camille@EXAMPLE.test ',
        'fixture-password',
      );
      expect(setup.repository.flow.value.pendingEmail, 'camille@example.test');
      await setup.repository.sendVerification('fr');
      expect(resend, isTrue);
      await expectLater(
        setup.repository.login('wrong@example.test', 'fixture-password'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'invalid_credentials',
          ),
        ),
      );
    },
  );

  test(
    'Restored and refreshed sessions are gated by expiry and logout',
    () async {
      final setup = fixture(
        (request) async =>
            _json(request.url.path.endsWith('/logout') ? {} : _session()),
      );
      final events = <String?>[];
      final subscription = setup.repository.watchSession().listen(
        (s) => events.add(s?.uid),
      );
      addTearDown(subscription.cancel);
      await setup.auth.setInitialSession(jsonEncode(_session(expired: true)));
      await Future<void>.delayed(Duration.zero);
      expect(events.last, isNull);
      await setup.auth.refreshSession();
      await Future<void>.delayed(Duration.zero);
      expect(events.last, 'user-id');
      await setup.repository.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(events, [null, 'user-id', null]);

      await setup.auth.setInitialSession(jsonEncode(_session()));
      final restored = await setup.repository.watchSession().first;
      expect(restored?.verified, isTrue);
      expect(restored?.name, 'Camille');
    },
  );

  test('Confirmation consumes a code and rejects invalid callbacks', () async {
    var exchanges = 0;
    final setup = fixture((request) async {
      if (request.url.path.endsWith('/signup')) return _json(_user);
      exchanges++;
      return _json(_session());
    });
    await setup.repository.register(
      'Camille',
      'camille@example.test',
      'fixture-password',
      'fr',
    );
    await setup.repository.handleCallback(
      Uri.parse('https://evil.example/confirm?code=ignored'),
    );
    expect(exchanges, 0);
    await setup.repository.handleCallback(
      Uri.parse('$authCallbackOrigin/confirm#error=access_denied'),
    );
    expect(setup.repository.flow.value.stage, AuthLinkStage.invalid);
    setup.repository.dismissLinkError();
    await setup.repository.handleCallback(
      Uri.parse('$authCallbackOrigin/confirm?code=fixture'),
    );
    expect(exchanges, 1);
    expect(await setup.repository.refreshVerification(), isTrue);
    expect(setup.storage.saved, isNotNull);
  });

  test(
    'Recovery requires a PKCE exchange, then updates password and signs out',
    () async {
      var updates = 0;
      final setup = fixture((request) async {
        if (request.url.path.endsWith('/recover')) {
          expect(
            request.url.queryParameters['redirect_to'],
            '$authCallbackOrigin/recovery',
          );
          return _json({});
        }
        if (request.url.path.endsWith('/user')) {
          updates++;
          expect(
            (jsonDecode(request.body) as Map)['password'],
            'new-fixture-password',
          );
          return _json(_user);
        }
        if (request.url.path.endsWith('/logout')) return _json({});
        return _json(_session());
      });
      await expectLater(
        setup.repository.updateRecoveredPassword('new-fixture-password'),
        throwsA(isA<AuthSessionMissingException>()),
      );
      await setup.repository.resetPassword('camille@example.test', 'fr');
      await setup.repository.handleCallback(
        Uri.parse('$authCallbackOrigin/recovery?code=fixture'),
      );
      expect(setup.repository.flow.value.stage, AuthLinkStage.recovery);
      expect(setup.storage.pausePersistence, isTrue);
      expect(setup.storage.saved, isNull);
      await setup.repository.updateRecoveredPassword('new-fixture-password');
      expect(updates, 1);
      expect(setup.auth.currentSession, isNull);
      expect(setup.repository.flow.value.stage, AuthLinkStage.passwordChanged);
    },
  );
}
