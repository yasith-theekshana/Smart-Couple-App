import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_couple/features/authentication/application/auth_repository.dart';
import 'package:smart_couple/features/profile/application/supabase_profile_providers.dart';
import 'package:smart_couple/features/profile/data/supabase_profile_repository.dart';
import 'package:smart_couple/features/profile/data/user_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'test_auth.dart';

const _row = {
  'id': 'test',
  'username': 'Camille',
  'preferred_language': 'fr',
  'created_at': '2026-01-01T00:00:00Z',
  'updated_at': '2026-01-02T00:00:00Z',
};

http.Response _json(http.Request request, Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
  request: request,
);

Future<SupabaseClient> _client(MockClientHandler respond) async {
  final client = SupabaseClient(
    'https://example.test',
    'publishable-fixture',
    httpClient: MockClient(respond),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  addTearDown(client.dispose);
  final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
  final payload = base64Url.encode(utf8.encode(jsonEncode({'exp': expiry})));
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': 'eyJhbGciOiJIUzI1NiJ9.$payload.fixture',
      'refresh_token': 'fixture',
      'token_type': 'bearer',
      'user': {
        'id': verifiedSession.uid,
        'email': verifiedSession.email,
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'email_confirmed_at': '2026-01-01T00:00:00Z',
      },
    }),
  );
  return client;
}

class _PendingProfiles implements SupabaseProfileRepository {
  final loads = <String, Completer<UserProfile>>{};

  @override
  Future<UserProfile> load(AuthSession session) =>
      loads.putIfAbsent(session.uid, Completer<UserProfile>.new).future;

  @override
  Future<UserProfile> update(
    AuthSession session, {
    String? username,
    String? language,
  }) => throw UnimplementedError();
}

void main() {
  test(
    'Load filters by Auth UUID and initializes a missing row once',
    () async {
      final operations = <String>[];
      final client = await _client((request) async {
        operations.add('${request.method} ${request.url.path}');
        if (request.method == 'POST') {
          expect(request.url.path, '/rest/v1/rpc/ensure_my_profile');
          return _json(request, _row);
        }
        expect(request.url.queryParameters['id'], 'eq.test');
        return _json(request, switch (operations.length) {
          1 => [],
          3 => _row,
          _ => [_row],
        });
      });
      final repository = PostgrestProfileRepository(client);
      final profile = await repository.load(verifiedSession);
      expect(profile.email, verifiedSession.email);
      expect(profile.createdAt, DateTime.utc(2026));
      expect(profile.updatedAt, DateTime.utc(2026, 1, 2));
      expect((await repository.load(verifiedSession)).preferredLanguage, 'fr');
      expect(operations.where((item) => item.startsWith('POST')), hasLength(1));
    },
  );

  test(
    'Update sends only editable fields and rejects invalid values',
    () async {
      var writes = 0;
      final client = await _client((request) async {
        writes++;
        expect(request.method, 'PATCH');
        expect(request.url.queryParameters['id'], 'eq.test');
        expect(jsonDecode(request.body), {
          'username': 'Camille 2',
          'preferred_language': 'en',
        });
        return _json(request, {
          ..._row,
          'username': 'Camille 2',
          'preferred_language': 'en',
        });
      });
      final repository = PostgrestProfileRepository(client);
      await expectLater(
        repository.update(verifiedSession, username: 'Camille\n2'),
        throwsArgumentError,
      );
      await expectLater(
        repository.update(verifiedSession, language: 'de'),
        throwsArgumentError,
      );
      final saved = await repository.update(
        verifiedSession,
        username: ' Camille 2 ',
        language: 'en',
      );
      expect(saved.username, 'Camille 2');
      expect(saved.preferredLanguage, 'en');
      expect(writes, 1);
    },
  );

  test(
    'Late profile responses are discarded on account switch and logout',
    () async {
      final auth = TestAuth(verifiedSession);
      final repository = _PendingProfiles();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          supabaseProfileRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(auth.close);
      addTearDown(container.dispose);
      final subscription = container.listen(supabaseProfileProvider, (_, _) {});
      addTearDown(subscription.close);
      await container.read(authSessionProvider.future);
      await Future<void>.delayed(Duration.zero);
      await container.pump();
      expect(repository.loads.keys, ['test']);

      auth.setSession((
        uid: 'other',
        email: 'other@example.test',
        name: null,
        verified: true,
        accountCreatedAt: null,
      ));
      await Future<void>.delayed(Duration.zero);
      await container.pump();
      expect(repository.loads.keys, ['test', 'other']);
      repository.loads['test']!.complete(
        const UserProfile(
          uid: 'test',
          username: 'Old',
          email: 'old@example.test',
          preferredLanguage: 'en',
        ),
      );
      await container.pump();
      expect(container.read(supabaseProfileProvider).asData?.value, isNull);

      await auth.signOut();
      await Future<void>.delayed(Duration.zero);
      await container.pump();
      repository.loads['other']!.complete(
        const UserProfile(
          uid: 'other',
          username: 'Other',
          email: 'other@example.test',
          preferredLanguage: 'fr',
        ),
      );
      await container.pump();
      expect(container.read(supabaseProfileProvider).requireValue, isNull);
    },
  );
}
