import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_couple/features/administration/mobile_content.dart'
    show mobileAnnouncementsProvider;
import 'package:smart_couple/app/app.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/household/calendar_view.dart';
import 'package:smart_couple/features/household/finance_view.dart';
import 'package:smart_couple/features/household/finance_data.dart';
import 'package:smart_couple/features/household/record_editor.dart';
import 'package:smart_couple/features/household/shopping_view.dart';
import 'package:smart_couple/features/household/tasks_view.dart';
import 'package:smart_couple/app/router/app_router.dart';
import 'package:smart_couple/features/authentication/application/auth_repository.dart';
import 'package:smart_couple/features/authentication/application/registration_legal.dart';
import 'package:smart_couple/features/authentication/application/supabase_auth_repository.dart';
import 'package:smart_couple/features/authentication/presentation/auth_screens.dart';
import 'package:smart_couple/features/authentication/presentation/legal_document_sheet.dart';
import 'package:smart_couple/l10n/app_localizations.dart';
import 'package:smart_couple/features/couple/application/supabase_workspace_providers.dart';
import 'package:smart_couple/features/couple/application/workspace_photo_provider.dart';
import 'package:smart_couple/features/couple/application/partner_invitation_providers.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/couple/data/partner_invitation_repository.dart';
import 'package:smart_couple/features/couple/data/supabase_workspace_repository.dart';
import 'package:smart_couple/features/couple/presentation/private_workspace_screen.dart';
import 'package:smart_couple/features/household/household_home.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/features/household/household_screen.dart';
import 'package:smart_couple/core/widgets/design_system.dart';
import 'package:smart_couple/core/services/locale_provider.dart';
import 'package:smart_couple/features/profile/presentation/account_screens.dart';
import 'package:smart_couple/features/profile/presentation/account_removal.dart';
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

RegistrationLegal _publishedRegistrationLegal() {
  LegalDocument document(String id) => LegalDocument(
    id: id,
    version: '1',
    effectiveOn: DateTime(2026, 12, 2),
    titleFr: id,
    contentFr: id,
    titleEn: id,
    contentEn: id,
  );
  return RegistrationLegal(document('privacy'), document('terms'));
}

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
  String? photoAttempt;
  SupabaseWorkspaceRepository? photoRepository;
  Completer<CoupleWorkspace?>? pendingLoad;

  @override
  Future<void> removePhoto(AuthSession session, String workspaceId) async {}

  @override
  Future<void> savePhoto(
    AuthSession session,
    String workspaceId,
    Uint8List photo,
  ) async {
    photoAttempt = workspaceId;
    if (photoRepository case final repository?) {
      return repository.savePhoto(session, workspaceId, photo);
    }
    throw const PostgrestException(
      message: 'Missing photo RPC',
      code: 'PGRST202',
    );
  }

  @override
  Future<CoupleWorkspace?> load(AuthSession session) async =>
      pendingLoad == null ? _workspace : await pendingLoad!.future;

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
    String currency, {
    Uint8List? photo,
  }) async {
    return _workspace = CoupleWorkspace(
      id: workspace.id,
      name: name,
      createdBy: workspace.createdBy,
      memberIds: workspace.memberIds,
      currency: currency,
    );
  }
}

class _TestInvitations extends Fake implements PartnerInvitationRepository {
  _TestInvitations(this.workspaces);
  final _TestWorkspace workspaces;
  PartnerInvitation? sent;

  @override
  Future<List<PartnerInvitation>> outgoing(
    AuthSession session,
    String workspace,
  ) async => [?sent];

  @override
  Future<void> create(
    AuthSession session,
    String workspace,
    String email,
  ) async {
    sent = PartnerInvitation(
      id: 'sent',
      status: PartnerInvitationStatus.pending,
      expiresAt: DateTime.utc(2099),
      email: email,
    );
  }

  @override
  Future<void> revoke(AuthSession session, String id) async {
    expect(id, 'sent');
    sent = PartnerInvitation(
      id: id,
      status: PartnerInvitationStatus.revoked,
      expiresAt: sent!.expiresAt,
      email: sent!.email,
    );
  }

  @override
  Future<List<PartnerInvitation>> incoming(AuthSession session) async => [
    PartnerInvitation(
      id: 'invitation',
      status: PartnerInvitationStatus.pending,
      expiresAt: DateTime.utc(2099),
      workspaceName: 'Shared home',
      inviterName: 'Morgan',
    ),
  ];

  @override
  Future<void> accept(AuthSession session, String id) async {
    expect(id, 'invitation');
    workspaces._workspace = CoupleWorkspace(
      id: 'shared',
      name: 'Shared home',
      createdBy: 'owner',
      memberIds: ['owner', session.uid],
      currency: 'EUR',
    );
  }

  @override
  Future<String?> partnerName(AuthSession session, String workspace) async =>
      'Morgan';
}

const _testAgreement = (
  privacyId: 'privacy-fixture',
  privacyVersion: '1',
  termsId: 'terms-fixture',
  termsVersion: '2',
  language: 'fr',
);

void main() {
  testWidgets('Calendar and shopping save records through Supabase', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final rows = <String, List<Map<String, dynamic>>>{};
    var activityAvailable = true;
    var deletionArrived = false;
    var announcementPublished = false;
    final client = SupabaseClient(
      'https://example.test',
      'test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final table = request.url.pathSegments.last;
        if (table == 'app_announcements' && announcementPublished) {
          return http.Response(
            jsonEncode([
              {
                'id': 'announcement-id',
                'title_en': 'Maintenance update',
                'title_fr': 'Mise a jour',
                'message_en': 'The maintenance window is complete.',
                'starts_at': '2026-12-11T08:00:00Z',
              },
            ]),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (table == 'load_workspace_activity' && !activityAvailable) {
          return http.Response(
            jsonEncode({'code': 'PGRST202', 'message': 'Function not found'}),
            404,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST' &&
            (table == 'calendar_events' || table == 'shopping_items')) {
          final row = jsonDecode(request.body) as Map<String, dynamic>;
          final saved = rows.putIfAbsent(table, () => []);
          saved.add({'id': '${saved.length + 1}', ...row});
          return http.Response('', 201, request: request);
        }
        return http.Response(
          jsonEncode(
            table == 'load_workspace_activity'
                ? {
                    'notices': [
                      {
                        'id': 'notice-id',
                        'event': 'left',
                        'workspace_name': 'Our home',
                        'created_at': '2026-12-11T08:00:00Z',
                      },
                      if (deletionArrived)
                        for (final event in [
                          'deleted',
                          'account_deleted',
                          'workspace_and_account_deleted',
                        ])
                          {
                            'id': event,
                            'event': event,
                            'workspace_name': 'Our home',
                            'created_at': '2026-12-11T08:00:00Z',
                          },
                    ],
                    'returns': [],
                  }
                : rows[table] ?? [],
          ),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.auth.dispose);
    await client.auth.setInitialSession(jsonEncode(_session()));
    final repository = SupabaseAuthRepository(
      client.auth,
      _SessionStorage(),
      links: const Stream.empty(),
    );
    addTearDown(repository.dispose);
    final profiles = _LoadingProfile()
      ..result.complete(
        const UserProfile(
          uid: 'user-id',
          username: 'Camille',
          email: 'camille@example.test',
          preferredLanguage: 'en',
        ),
      );
    final workspaces = _TestWorkspace();
    await workspaces.create(
      (
        uid: 'user-id',
        email: 'camille@example.test',
        name: 'Camille',
        verified: true,
        accountCreatedAt: null,
      ),
      'Our home',
      'EUR',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          supabaseProfileRepositoryProvider.overrideWithValue(profiles),
          supabaseWorkspaceRepositoryProvider.overrideWithValue(workspaces),
          householdClientProvider.overrideWithValue(client),
          householdRealtimeProvider.overrideWith((ref) {}),
          workspaceUserRealtimeProvider.overrideWith((ref) {}),
          financeOverviewProvider.overrideWith((ref, month) async => null),
          financeOccurrencesProvider.overrideWith((ref, range) async => []),
          incomingInvitationsProvider.overrideWith((ref) => const []),
        ],
        child: const SmartCoupleApp(),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartCoupleApp)),
    );
    final router = container.read(appRouterProvider);
    final bell = find.byTooltip('Notifications');
    final account = find.byTooltip('My profile');
    expect(tester.getCenter(bell).dx, lessThan(tester.getCenter(account).dx));
    const deletionNotices = [
      'Your partner deleted the workspace Our home.',
      'Your former partner from Our home deleted their account.',
      'Your partner deleted their account and the workspace Our home.',
    ];
    expect(find.text(deletionNotices.first), findsNothing);
    deletionArrived = true;
    container.invalidate(workspaceActivityProvider);
    await tester.pumpAndSettle();
    final workspaceDeletion = find.text(deletionNotices.first);
    expect(workspaceDeletion, findsOneWidget);
    expect(
      tester.widget<Text>(workspaceDeletion).style?.color,
      AppColors.dangerText,
    );
    for (final notice in deletionNotices.skip(1)) {
      expect(find.text(notice), findsNothing);
    }
    expect(find.descendant(of: bell, matching: find.text('4')), findsOneWidget);
    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(ListTile, 'Your partner left Our home.'),
      findsOneWidget,
    );
    for (final notice in deletionNotices) {
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.widgetWithText(ListTile, notice),
        ),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byWidgetPredicate(
          (widget) => widget is Divider && widget.color == AppColors.line,
        ),
      ),
      findsNWidgets(3),
    );
    final accountDeletion = find.widgetWithText(ListTile, deletionNotices[1]);
    await tester.tap(accountDeletion);
    await tester.pumpAndSettle();
    final closeMessage = find.text('CLOSE');
    expect(closeMessage, findsOneWidget);
    expect(find.text(deletionNotices[1]), findsWidgets);
    await tester.tap(closeMessage);
    await tester.pumpAndSettle();
    expect(accountDeletion, findsOneWidget);
    Navigator.of(tester.element(find.text('Notifications'))).pop();
    await tester.pumpAndSettle();
    expect(find.descendant(of: bell, matching: find.text('3')), findsOneWidget);
    activityAvailable = false;
    container.invalidate(workspaceActivityProvider);
    await tester.pumpAndSettle();
    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(find.text('No notifications'), findsOneWidget);
    expect(find.text('Could not load workspace notifications.'), findsNothing);
    Navigator.of(tester.element(find.text('Notifications'))).pop();
    await tester.pumpAndSettle();
    announcementPublished = true;
    container.invalidate(mobileAnnouncementsProvider('user-id'));
    await tester.pumpAndSettle();
    final badge = find.descendant(of: bell, matching: find.byType(Badge));
    expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
    await tester.tap(bell);
    await tester.pumpAndSettle();
    final announcement = find.widgetWithText(ListTile, 'Maintenance update');
    expect(announcement, findsOneWidget);
    await tester.tap(announcement);
    await tester.pumpAndSettle();
    final message = find.text('The maintenance window is complete.');
    expect(message, findsOneWidget);
    Navigator.of(tester.element(message)).pop();
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('Notifications'))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(announcement, findsOneWidget);
    Navigator.of(tester.element(find.text('Notifications'))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    router.go('/calendar');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Event'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Dinner out');
    final allDay = find.text('ALL DAY');
    await tester.ensureVisible(allDay);
    await tester.tap(allDay);
    await tester.pumpAndSettle();
    final save = find.text('SAVE CHANGES');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(rows['calendar_events']?.single['title'], 'Dinner out');
    final event = find.text('Dinner out');
    await tester.ensureVisible(event);
    await tester.tap(event);
    await tester.pumpAndSettle();
    final editor = find.byType(HouseholdRecordEditor);
    expect(
      tester.widget<HouseholdRecordEditor>(editor).row?['title'],
      'Dinner out',
    );
    Navigator.of(tester.element(editor)).pop();
    await tester.pumpAndSettle();

    router.go('/shopping');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Tea');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(rows['shopping_items']?.single['title'], 'Tea');
    expect(find.text('Tea'), findsOneWidget);

    activityAvailable = true;
    workspaces._workspace = null;
    container.invalidate(workspaceActivityProvider);
    container.invalidate(supabaseWorkspaceProvider);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/workspace');
    expect(
      find.widgetWithText(
        ListTile,
        'Your partner deleted the workspace Our home.',
      ),
      findsOneWidget,
    );
    expect(find.text(deletionNotices[1]), findsNothing);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Signup is available without a published privacy policy', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Map? signup;
    final setup = fixture((request) async {
      signup = jsonDecode(request.body) as Map;
      return _json(_user);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(setup.repository),
          activeSupabaseAuthProvider.overrideWithValue(setup.repository),
          registrationLegalProvider.overrideWith(
            (ref) async => const RegistrationLegal(null, null),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AuthFormScreen(AuthMode.register),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    final fields = find.byType(TextFormField);
    for (final (index, value) in [
      'Camille',
      'camille@example.test',
      'fixture-password',
      'fixture-password',
    ].indexed) {
      await tester.enterText(fields.at(index), value);
    }
    final button = find.widgetWithText(AppButton, 'CREATE ACCOUNT');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(signup?['data'], {
      'display_name': 'Camille',
      'preferred_language': 'en',
    });
  });

  testWidgets(
    'Signup preserves the draft and requires current legal versions',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map? signup;
      final setup = fixture((request) async {
        signup = jsonDecode(request.body) as Map;
        return _json(_user);
      });
      String? version;
      RegistrationLegal documents() {
        LegalDocument document(String id, String title, {String? english}) =>
            LegalDocument(
              id: id,
              version: version!,
              effectiveOn: DateTime(2026, 12, 2),
              titleFr: title,
              contentFr: 'Texte juridique',
              titleEn: english,
              contentEn: english == null ? null : 'Legal text',
            );
        return version == null
            ? throw StateError('Legal request failed')
            : RegistrationLegal(
                document('privacy', 'Confidentialité'),
                document('terms', 'Conditions', english: 'Terms fixture'),
              );
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(setup.repository),
            activeSupabaseAuthProvider.overrideWithValue(setup.repository),
            registrationLegalProvider.overrideWith((ref) async => documents()),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AuthFormScreen(AuthMode.register),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      for (final (index, value) in [
        'Camille',
        'camille@example.test',
        'fixture-password',
        'fixture-password',
      ].indexed) {
        await tester.enterText(fields.at(index), value);
      }
      await tester.pumpAndSettle();
      final button = find.widgetWithText(AppButton, 'CREATE ACCOUNT');
      expect(tester.widget<AppButton>(button).onPressed, isNull);
      expect(
        find.textContaining('current legal documents are unavailable'),
        findsOneWidget,
      );
      version = '1';
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      final checkbox = find.byType(Checkbox);
      expect(tester.widget<Checkbox>(checkbox).value, isFalse);
      expect(tester.widget<AppButton>(button).onPressed, isNull);
      for (final (link, document) in [
        ('Privacy Policy', 'CONFIDENTIALITÉ'),
        ('Terms and Conditions', 'TERMS FIXTURE'),
      ]) {
        final rowText = tester.widget<Text>(
          find.descendant(
            of: find.byType(LegalAgreementRow),
            matching: find.byType(Text),
          ),
        );
        final spans = (rowText.textSpan! as TextSpan).children!
            .cast<TextSpan>();
        (spans.singleWhere((span) => span.text == link).recognizer!
                as TapGestureRecognizer)
            .onTap!();
        await tester.pumpAndSettle();
        expect(find.text(document), findsOneWidget);
        expect(
          find.textContaining(
            link == 'Privacy Policy' ? 'FRANÇAIS' : 'ENGLISH',
          ),
          findsWidgets,
        );
        await tester.tap(find.text('CANCEL'));
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(checkbox).value, isFalse);
        expect(
          tester.widget<TextFormField>(fields.at(1)).controller?.text,
          'camille@example.test',
        );
      }
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      version = '2';
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(signup, isNull);
      expect(tester.widget<Checkbox>(checkbox).value, isFalse);
      expect(find.textContaining('have been updated'), findsOneWidget);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect((signup!['data'] as Map)['preferred_language'], 'en');
      expect((signup!['data'] as Map)['registration_agreement'], {
        'accepted': true,
        'language': 'en',
        'privacy': {'id': 'privacy', 'version': '2'},
        'terms': {'id': 'terms', 'version': '2'},
      });
      expect(setup.auth.currentSession, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Missing account opens signup and preserves email', (
    tester,
  ) async {
    final setup = fixture(
      (_) async =>
          _json({'code': 'user_not_found', 'msg': 'Missing user'}, 404),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(setup.repository),
          activeSupabaseAuthProvider.overrideWithValue(setup.repository),
          registrationLegalProvider.overrideWith(
            (_) async => const RegistrationLegal(null, null),
          ),
        ],
        child: const SmartCoupleApp(),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SmartCoupleApp)),
    );
    container.read(localeProvider.notifier).select(const Locale('en'));
    final router = container.read(appRouterProvider);
    router.go('/login');
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'missing@example.test');
    await tester.enterText(fields.last, 'fixture-password');
    final button = find.widgetWithText(AppButton, 'LOG IN');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/register');
    expect(find.text('missing@example.test'), findsOneWidget);
    expect(
      find.textContaining('Create an account to continue.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Signup verifies an emailed code inside the app', (tester) async {
    final attempts = <String>[];
    final setup = fixture((request) async {
      if (request.url.path.endsWith('/signup')) {
        expect(request.url.queryParameters.containsKey('redirect_to'), isFalse);
        return _json({
          'user': {..._user, 'email_confirmed_at': null},
        });
      }
      expect(request.url.path, endsWith('/verify'));
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['email'], 'camille@example.test');
      expect(body['type'], 'email');
      attempts.add(body['token'] as String);
      if (attempts.length == 1) {
        return _json({'message': 'Code expired', 'code': 'otp_expired'}, 403);
      }
      return _json(_session());
    });
    await setup.repository.register(
      'Camille',
      'camille@example.test',
      'fixture-password',
      'en',
      agreement: _testAgreement,
    );
    final profiles = _LoadingProfile()
      ..result.complete(
        const UserProfile(
          uid: 'user-id',
          username: 'Camille',
          email: 'camille@example.test',
          preferredLanguage: 'en',
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(setup.repository),
          activeSupabaseAuthProvider.overrideWithValue(setup.repository),
          supabaseProfileRepositoryProvider.overrideWithValue(profiles),
          supabaseWorkspaceRepositoryProvider.overrideWithValue(
            _TestWorkspace(),
          ),
          incomingInvitationsProvider.overrideWith((ref) => const []),
        ],
        child: const SmartCoupleApp(),
      ),
    );
    await tester.pumpAndSettle();
    final code = find.byType(TextFormField);
    final submit = find.byType(AppButton);
    await tester.enterText(code, '12');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(attempts, isEmpty);
    await tester.enterText(code, '12345678');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    expect(setup.auth.currentSession, isNull);
    await tester.enterText(code, '23456789');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(attempts, ['12345678', '23456789']);
    expect(setup.auth.currentUser?.emailConfirmedAt, isNotNull);
    expect(find.byType(PrivateWorkspaceScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Signup code screen offers sign-in with the pending email', (
    tester,
  ) async {
    final setup = fixture(
      (_) async => _json({
        'code': 'user_already_exists',
        'msg': 'Fixture response',
      }, 422),
    );
    await setup.repository.register(
      'Camille',
      'camille@example.test',
      'fixture-password',
      'fr',
      agreement: _testAgreement,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(setup.repository),
          activeSupabaseAuthProvider.overrideWithValue(setup.repository),
        ],
        child: const SmartCoupleApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
    await tester.tap(find.text('Continuer vers la connexion'));
    await tester.pumpAndSettle();
    expect(find.byType(AuthFormScreen), findsOneWidget);
    expect(find.text('camille@example.test'), findsOneWidget);
    expect(setup.auth.currentSession, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Supabase routing guards workspace routes and defaults to French',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final setup = fixture((_) async => _json({}));
      final profiles = _LoadingProfile();
      final workspaces = _TestWorkspace();
      final invitations = _TestInvitations(workspaces);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(setup.repository),
            activeSupabaseAuthProvider.overrideWithValue(setup.repository),
            supabaseProfileRepositoryProvider.overrideWithValue(profiles),
            supabaseWorkspaceRepositoryProvider.overrideWithValue(workspaces),
            partnerInvitationRepositoryProvider.overrideWithValue(invitations),
            incomingInvitationsProvider.overrideWith((ref) => const []),
            registrationLegalProvider.overrideWith(
              (ref) async => _publishedRegistrationLegal(),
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

      Future<void> openPicker() async {
        final s = AppLocalizations.of(
          tester.element(find.byType(AuthFormScreen)),
        );
        final pill = find.text(s.language);
        await tester.ensureVisible(pill);
        await tester.tap(pill);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/language');
        expect(tester.testTextInput.isVisible, isFalse);
      }

      Future<void> selectLanguage(String label) async {
        final choice = find.text(label);
        final before = Localizations.localeOf(tester.element(choice));
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(Localizations.localeOf(tester.element(choice)), before);
      }

      Future<void> saveLanguage(String path, String code) async {
        final s = lookupAppLocalizations(Locale(code));
        final save = find.widgetWithText(
          AppButton,
          s.languageSave.toUpperCase(),
        );
        expect(save, findsOneWidget);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, path);
        expect(
          Localizations.localeOf(tester.element(find.byType(AuthFormScreen)))
              .languageCode,
          code,
        );
      }

      Future<void> returnToForm(String path) async {
        final s = AppLocalizations.of(
          tester.element(find.byType(LanguageScreen)),
        );
        await tester.tap(find.byTooltip(s.back));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, path);
      }

      final signInEmail = find.byType(TextFormField).first;
      final signInPassword = find.byType(TextFormField).last;
      await tester.enterText(signInEmail, 'camille@example.test');
      await tester.enterText(signInPassword, 'fixture-password');
      expect(tester.testTextInput.isVisible, isTrue);
      await openPicker();
      await selectLanguage('English');
      await saveLanguage('/login', 'en');
      expect(
        Localizations.localeOf(tester.element(find.byType(AuthFormScreen)))
            .languageCode,
        'en',
      );
      expect(
        tester.widget<TextFormField>(signInEmail).controller!.text,
        'camille@example.test',
      );
      expect(
        tester.widget<TextFormField>(signInPassword).controller!.text,
        'fixture-password',
      );
      await openPicker();
      await selectLanguage('Fran\u00e7ais');
      await saveLanguage('/login', 'fr');

      router.go('/register');
      await tester.pumpAndSettle();
      final registration = find.byType(AuthFormScreen);
      final registrationFields = find.byType(TextFormField);
      const draft = [
        'Camille',
        'camille@example.test',
        'fixture-password',
        'fixture-password',
      ];
      for (final (index, value) in draft.indexed) {
        await tester.enterText(registrationFields.at(index), value);
      }
      final checkbox = find.byType(Checkbox);
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(checkbox).value, isTrue);
      await openPicker();
      await selectLanguage('English');
      await returnToForm('/register');
      expect(tester.widget<Checkbox>(checkbox).value, isTrue);
      await openPicker();
      await selectLanguage('English');
      await saveLanguage('/register', 'en');
      expect(tester.widget<Checkbox>(checkbox).value, isFalse);
      expect(
        tester
            .widgetList<TextFormField>(registrationFields)
            .map((field) => field.controller!.text),
        orderedEquals(draft),
      );
      expect(router.state.uri.path, '/register');
      expect(
        Localizations.localeOf(tester.element(registration)).languageCode,
        'en',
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
        isNotNull,
      );
      expect(find.text('EUR'), findsOneWidget);
      final createWorkspace = find.text('CREATE WORKSPACE');
      await tester.ensureVisible(createWorkspace);
      await tester.tap(createWorkspace);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a workspace name from 1 to 60 characters.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextFormField).first, 'Our workspace');
      await tester.tap(find.text('CREATE WORKSPACE'));
      await tester.pumpAndSettle();
      expect(find.byType(HouseholdHome), findsOneWidget);
      expect(find.text('Our workspace'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      await tester.ensureVisible(find.text('INVITE YOUR PARTNER'));
      await tester.tap(find.text('INVITE YOUR PARTNER'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'partner@example.test',
      );
      await tester.tap(find.text('SEND INVITATION'));
      await tester.pumpAndSettle();
      expect(find.text('Pending'), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
      await tester.ensureVisible(find.text('Cancel invitation'));
      await tester.tap(find.text('Cancel invitation'));
      await tester.pumpAndSettle();
      expect(find.text('Canceled'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);

      invitations.sent = PartnerInvitation(
        id: 'previous',
        status: PartnerInvitationStatus.accepted,
        expiresAt: DateTime.utc(2099),
        email: 'partner@example.test',
      );
      await tester.ensureVisible(find.text('Check again'));
      await tester.tap(find.text('Check again'));
      await tester.pumpAndSettle();
      expect(find.text('Your partner left Our workspace.'), findsOneWidget);
      expect(find.text('Left workspace'), findsOneWidget);
      final inviteAgain = find.text('REINVITE');
      await tester.ensureVisible(inviteAgain);
      await tester.tap(inviteAgain);
      await tester.pumpAndSettle();
      expect(invitations.sent?.email, 'partner@example.test');
      expect(find.text('Pending'), findsOneWidget);
      expect(inviteAgain, findsNothing);

      router.go('/finance');
      await tester.pumpAndSettle();
      expect(
        tester.widget<HouseholdScreen>(find.byType(HouseholdScreen)).table,
        HouseholdTable.expenses,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HouseholdHome), findsOneWidget);
      for (final (label, icon, table, index) in [
        ('Finances', FontAwesomeIcons.wallet.data, HouseholdTable.expenses, 1),
        (
          'Shopping',
          FontAwesomeIcons.cartShopping.data,
          HouseholdTable.shopping,
          2,
        ),
        (
          'Agenda',
          FontAwesomeIcons.solidCalendarDays.data,
          HouseholdTable.calendar,
          3,
        ),
        ('Tasks', FontAwesomeIcons.broom.data, HouseholdTable.tasks, 4),
      ]) {
        final shortcut = find.descendant(
          of: find.byType(DashboardShortcutRow),
          matching: find.byIcon(icon),
        );
        await tester.ensureVisible(shortcut);
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        expect(
          tester.widget<HouseholdScreen>(find.byType(HouseholdScreen)).table,
          table,
        );
        // Each production module renders its original-design screen.
        expect(
          find.byType(switch (table) {
            HouseholdTable.expenses || HouseholdTable.budgets => FinanceView,
            HouseholdTable.shopping => ShoppingView,
            HouseholdTable.tasks => TasksView,
            HouseholdTable.calendar => CalendarView,
          }),
          findsOneWidget,
        );
        expect(
          tester
              .widget<AppBottomNavigation>(find.byType(AppBottomNavigation))
              .index,
          index,
        );
        await tester.tap(find.byTooltip('Home'));
        await tester.pumpAndSettle();
        expect(find.byType(HouseholdHome), findsOneWidget);
        await tester.tap(find.byTooltip(label));
        await tester.pumpAndSettle();
        expect(
          tester.widget<HouseholdScreen>(find.byType(HouseholdScreen)).table,
          table,
        );
        await tester.tap(find.byTooltip('Home'));
        await tester.pumpAndSettle();
      }
      router.go('/workspace');
      await tester.pumpAndSettle();
      expect(find.byType(PrivateWorkspaceScreen), findsOneWidget);
      router.go('/workspace/settings');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<PrivateWorkspaceScreen>(find.byType(PrivateWorkspaceScreen))
            .settings,
        isTrue,
      );
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/workspace');
      await tester.tap(find.text('Workspace settings'));
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Workspace settings'), findsOneWidget);
      await tester.tap(find.text('Workspace settings'));
      await tester.pumpAndSettle();
      expect(find.text('Leave workspace'), findsNothing);
      expect(find.text('Delete workspace'), findsNothing);
      await tester.enterText(
        find.byType(TextFormField).first,
        'Updated workspace',
      );
      await tester.tap(find.text('SAVE CHANGES'));
      await tester.pumpAndSettle();
      expect(find.text('Updated workspace'), findsOneWidget);
      await tester.ensureVisible(find.text('Account settings'));
      await tester.tap(find.text('Account settings'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(PrivateWorkspaceScreen), findsOneWidget);
      await tester.ensureVisible(find.text('Account settings'));
      await tester.tap(find.text('Account settings'));
      await tester.pumpAndSettle();
      expect(find.text('Camille'), findsOneWidget);
      expect(find.text('Account created'), findsNothing);
      // The user created the workspace, so the profile shows the owner badge.
      expect(find.text('AUTHOR OF OUR LOVE STORY'), findsOneWidget);
      expect(
        find.text('You wrote the first page of Updated workspace.'),
        findsOneWidget,
      );
      expect(find.text('Refresh profile'), findsNothing);
      await tester.ensureVisible(find.text('Change password'));
      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Send a password reset code to your verified email? You\u2019ll be signed out to continue.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      final profileList = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Leave workspace'),
        150,
        scrollable: profileList,
      );
      expect(find.text('Leave workspace'), findsOneWidget);
      expect(find.text('Delete workspace'), findsNothing);
      expect(find.textContaining('Version '), findsOneWidget);
      expect(
        Localizations.localeOf(tester.element(find.byType(ProfileScreen)))
            .languageCode,
        'en',
      );
      final profileBack = find.byTooltip('Back');
      await tester.drag(find.byType(ListView).first, const Offset(0, 700));
      await tester.pumpAndSettle();
      await tester.tap(profileBack);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/');
      expect(find.byType(HouseholdHome), findsOneWidget);
      await setup.repository.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(AuthFormScreen), findsOneWidget);
      expect(find.text('Camille'), findsNothing);
      expect(container.read(supabaseWorkspaceProvider).asData?.value, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Returning from the Android picker uploads while workspace refresh is pending',
    (tester) async {
      const workspaceId = 'f8d8d236-ef90-4c06-8f70-caaa3e159210';
      final setup = fixture((_) async => _json({}));
      final upload = Completer<http.Request>();
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/workspace-photo')) {
              if (request.method == 'PUT') {
                if (!upload.isCompleted) upload.complete(request);
                return _json({'code': 'photo_updated'});
              }
              return _json({'code': 'photo_missing'}, 404);
            }
            return _json([]);
          }),
        ),
      ))!;
      addTearDown(client.dispose);
      final profiles = _LoadingProfile();
      profiles.result.complete(
        const UserProfile(
          uid: 'user-id',
          username: 'Camille',
          email: 'camille@example.test',
          preferredLanguage: 'en',
        ),
      );
      final workspaces = _TestWorkspace()
        .._workspace = CoupleWorkspace(
          id: workspaceId,
          name: 'Our workspace',
          createdBy: 'user-id',
          memberIds: const ['user-id'],
          currency: 'EUR',
        )
        ..photoRepository = PostgrestWorkspaceRepository(client);
      await setup.auth.setInitialSession(jsonEncode(_session()));
      await client.auth.setInitialSession(jsonEncode(_session()));
      final picker =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const pickerChannel = MethodChannel('plugins.flutter.io/image_picker');
      final selectedPhoto = Completer<String>();
      picker.setMockMethodCallHandler(
        pickerChannel,
        (call) => selectedPhoto.future,
      );
      addTearDown(() => picker.setMockMethodCallHandler(pickerChannel, null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(setup.repository),
            activeSupabaseAuthProvider.overrideWithValue(setup.repository),
            supabaseProfileRepositoryProvider.overrideWithValue(profiles),
            supabaseWorkspaceRepositoryProvider.overrideWithValue(workspaces),
            workspacePhotoClientProvider.overrideWithValue(client),
            partnerInvitationRepositoryProvider.overrideWithValue(
              _TestInvitations(workspaces),
            ),
            incomingInvitationsProvider.overrideWith((ref) => const []),
          ],
          child: const SmartCoupleApp(),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SmartCoupleApp)),
      );
      container.read(appRouterProvider).go('/workspace/settings');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      final addPhoto = find.widgetWithText(FilledButton, 'Add workspace photo');
      await tester.tap(addPhoto);
      await tester.pump();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      final refresh = Completer<CoupleWorkspace?>();
      workspaces.pendingLoad = refresh;
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(container.read(supabaseWorkspaceProvider).isLoading, isTrue);
      expect(addPhoto, findsOneWidget);
      selectedPhoto.complete(
        File('assets/images/smartcouple-icon.png').absolute.path,
      );
      for (var attempt = 0; !upload.isCompleted && attempt < 100; attempt++) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      expect(upload.isCompleted, isTrue);
      final request = await upload.future;
      refresh.complete(workspaces._workspace);
      workspaces.pendingLoad = null;
      await tester.pumpAndSettle();
      expect(request.url.queryParameters['workspace'], workspaceId);
      expect(request.bodyBytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      expect(find.text('Workspace photo saved.'), findsOneWidget);
      expect(workspaces._workspace?.name, 'Our workspace');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A failed optional photo upload preserves the created workspace',
    (tester) async {
      final setup = fixture((_) async => _json({}));
      final profiles = _LoadingProfile();
      profiles.result.complete(
        const UserProfile(
          uid: 'user-id',
          username: 'Camille',
          email: 'camille@example.test',
          preferredLanguage: 'en',
        ),
      );
      final workspaces = _TestWorkspace();
      await setup.auth.setInitialSession(jsonEncode(_session()));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(setup.repository),
            activeSupabaseAuthProvider.overrideWithValue(setup.repository),
            supabaseProfileRepositoryProvider.overrideWithValue(profiles),
            supabaseWorkspaceRepositoryProvider.overrideWithValue(workspaces),
            partnerInvitationRepositoryProvider.overrideWithValue(
              _TestInvitations(workspaces),
            ),
            incomingInvitationsProvider.overrideWith((ref) => const []),
          ],
          child: const SmartCoupleApp(),
        ),
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SmartCoupleApp)),
      );
      var uploadFailed = false;
      await container
          .read(supabaseWorkspaceProvider.notifier)
          .save(
            'user-id',
            null,
            'Our workspace',
            'EUR',
            photo: Uint8List.fromList([7]),
            onOptionalPhotoFailure: () => uploadFailed = true,
          );
      await tester.pumpAndSettle();
      expect(uploadFailed, isTrue);
      expect(workspaces.photoAttempt, 'workspace');
      expect(
        container.read(supabaseWorkspaceProvider).requireValue?.name,
        'Our workspace',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A pending invitation precedes onboarding and acceptance opens the shared workspace',
    (tester) async {
      final setup = fixture((_) async => _json({}));
      final profiles = _LoadingProfile();
      profiles.result.complete(
        const UserProfile(
          uid: 'user-id',
          username: 'Camille',
          email: 'camille@example.test',
          preferredLanguage: 'en',
        ),
      );
      final workspaces = _TestWorkspace();
      await setup.auth.setInitialSession(jsonEncode(_session()));
      Widget restoredApp() => ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(setup.repository),
          activeSupabaseAuthProvider.overrideWithValue(setup.repository),
          supabaseProfileRepositoryProvider.overrideWithValue(profiles),
          supabaseWorkspaceRepositoryProvider.overrideWithValue(workspaces),
          partnerInvitationRepositoryProvider.overrideWithValue(
            _TestInvitations(workspaces),
          ),
        ],
        child: const SmartCoupleApp(),
      );
      await tester.pumpWidget(restoredApp());
      await tester.pumpAndSettle();
      expect(find.text('Incoming invitations'), findsOneWidget);
      expect(find.text('CREATE WORKSPACE'), findsNothing);
      await tester.tap(find.text('ACCEPT'));
      await tester.pumpAndSettle();
      expect(find.byType(HouseholdHome), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('Partner: Morgan'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await setup.auth.setInitialSession(jsonEncode(_session()));
      await tester.pumpWidget(restoredApp());
      await tester.pumpAndSettle();
      expect(find.byType(HouseholdHome), findsOneWidget);
      expect(find.text('Shared home'), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget);
      await setup.repository.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(AuthFormScreen), findsOneWidget);
      expect(find.text('Morgan'), findsNothing);
      expect(find.text('Shared home'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('Registration normalizes email, sends metadata and uses PKCE', () async {
    final setup = fixture((request) async {
      final body = jsonDecode(request.body) as Map;
      expect(request.url.queryParameters.containsKey('redirect_to'), isFalse);
      expect(body['email'], 'camille@example.test');
      expect(body['data'], {
        'display_name': 'Camille',
        'preferred_language': 'fr',
        'registration_agreement': {
          'accepted': true,
          'language': 'fr',
          'privacy': {'id': 'privacy-fixture', 'version': '1'},
          'terms': {'id': 'terms-fixture', 'version': '2'},
        },
      });
      expect(body['code_challenge_method'], 's256');
      return _json({'code': 'user_already_exists', 'msg': 'Private'}, 422);
    });
    await setup.repository.register(
      ' Camille ',
      ' CAMILLE@example.test ',
      'fixture-password',
      'fr',
      agreement: _testAgreement,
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
            request.url.queryParameters.containsKey('redirect_to'),
            isFalse,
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
      agreement: _testAgreement,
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

  testWidgets(
    'Recovery routes stay gated until verification and return to sign in',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 950));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var updates = 0;
      final setup = fixture((request) async {
        switch (request.url.pathSegments.last) {
          case 'recover':
          case 'logout':
            return _json({});
          case 'verify':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['type'], 'recovery');
            if (body['token'] == '00000000') {
              return _json({'code': 'otp_expired', 'msg': 'Invalid code'}, 403);
            }
            expect(body['token'], '12345678');
            return _json(_session());
          case 'user':
            updates++;
            return _json(_user);
          default:
            fail('Unexpected request');
        }
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(setup.repository),
            activeSupabaseAuthProvider.overrideWithValue(setup.repository),
          ],
          child: const SmartCoupleApp(),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AuthFormScreen));
      final s = AppLocalizations.of(context);
      final router = ProviderScope.containerOf(context).read(appRouterProvider);
      router.go('/new-password');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/login');
      router.go('/forgot-password');
      await tester.pumpAndSettle();
      final send = find.widgetWithText(
        AppButton,
        s.recoverySendCode.toUpperCase(),
      );
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/forgot-password');
      await tester.enterText(
        find.byType(TextFormField),
        'camille@example.test',
      );
      await tester.tap(
        find.widgetWithText(AppButton, s.recoverySendCode.toUpperCase()),
      );
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/recovery-code');
      expect(
        find.text(s.recoveryCodeSent('c***@example.test')),
        findsOneWidget,
      );
      router.go('/new-password');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/recovery-code');

      for (var index = 0; index < 8; index++) {
        expect(find.byKey(ValueKey('recovery-digit-$index')), findsOneWidget);
      }
      final code = find.byType(TextFormField);
      final editor = tester.widget<EditableText>(find.byType(EditableText));
      expect(editor.keyboardType, TextInputType.number);
      expect(editor.focusNode.hasFocus, isTrue);
      Color? borderAt(int index) {
        final box = tester.widget<Container>(
          find.byKey(ValueKey('recovery-digit-$index')),
        );
        return ((box.decoration as BoxDecoration).border! as Border).top.color;
      }

      final activeColor = borderAt(0);
      await tester.enterText(code, '1');
      await tester.pump();
      expect(borderAt(1), activeColor);
      expect(borderAt(0), isNot(activeColor));
      tester.testTextInput.updateEditingValue(TextEditingValue.empty);
      await tester.pump();
      expect(editor.controller.text, isEmpty);
      expect(borderAt(0), activeColor);
      final resend = find.widgetWithText(
        TextButton,
        s.authResendWait(setup.repository.recoveryResendSeconds),
      );
      expect(tester.widget<TextButton>(resend).onPressed, isNull);
      final verify = find.widgetWithText(
        AppButton,
        s.recoveryVerifyCode.toUpperCase(),
      );
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(find.text(s.recoveryCodeLength), findsOneWidget);
      await tester.enterText(code, '00000000');
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(find.text(s.recoveryCodeRejected), findsOneWidget);
      expect(router.state.uri.path, '/recovery-code');
      await tester.enterText(code, '1234 5678');
      expect(editor.controller.text, '12345678');
      await tester.tap(verify);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/new-password');
      router.go('/');
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/new-password');
      expect(find.byType(HouseholdHome), findsNothing);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'new-fixture-password');
      await tester.enterText(fields.last, 'different-fixture-password');
      final reset = find.widgetWithText(
        AppButton,
        s.resetPassword.toUpperCase(),
      );
      await tester.enterText(fields.first, 'short');
      await tester.enterText(fields.last, 'short');
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(
        find.text(
          s.recoveryPasswordMinimum(
            SupabaseAuthRepository.recoveryPasswordMinLength,
          ),
        ),
        findsWidgets,
      );
      expect(updates, 0);
      await tester.enterText(fields.first, 'new-fixture-password');
      await tester.enterText(fields.last, 'different-fixture-password');
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(find.text(s.passwordMismatch), findsOneWidget);
      expect(updates, 0);
      await tester.enterText(fields.last, 'new-fixture-password');
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/recovery-success');
      expect(find.text(s.authPasswordUpdated), findsOneWidget);
      await tester.tap(find.text(s.recoveryBackToSignIn.toUpperCase()));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/login');
      expect(updates, 1);
      router.go('/forgot-password');
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'camille@example.test',
      );
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/recovery-code');
      await tester.tap(find.widgetWithText(TextButton, s.cancel));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/login');
      expect(setup.auth.currentSession, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final width in [320.0, 330.0, 360.0, 390.0, 430.0]) {
    for (final language in ['fr', 'en']) {
      testWidgets('Auth layout at ${width.toInt()} px in $language', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 640);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final setup = fixture(
          (request) async => switch (request.url.pathSegments.last) {
            'recover' || 'logout' => _json({}),
            'verify' => _json(_session()),
            'user' => _json(_user),
            _ => fail('Unexpected request'),
          },
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(setup.repository),
              activeSupabaseAuthProvider.overrideWithValue(setup.repository),
              registrationLegalProvider.overrideWith(
                (ref) async => _publishedRegistrationLegal(),
              ),
            ],
            child: const SmartCoupleApp(),
          ),
        );
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(SmartCoupleApp)),
        );
        container.read(localeProvider.notifier).select(Locale(language));
        final router = container.read(appRouterProvider);
        await tester.pumpAndSettle();
        final localized = AppLocalizations.of(
          tester.element(find.byType(AuthFormScreen)),
        );
        expect(localized.localeName, language);

        Finder button(String label) =>
            find.widgetWithText(AppButton, label.toUpperCase());

        Future<void> check(
          String path,
          List<Finder> targets, {
          (Finder, String)? validation,
        }) async {
          if (router.state.uri.path != path) router.go(path);
          await tester.pumpAndSettle();
          expect(router.state.uri.path, path);
          for (final scale in [1.0, 2.0]) {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            for (final inset in [0.0, 270.0]) {
              tester.view.viewInsets = FakeViewPadding(bottom: inset);
              await tester.pumpAndSettle();
              final description = '$path, $scale text scale, $inset inset';
              expect(tester.takeException(), isNull, reason: description);
              for (final target in targets) {
                if (target.evaluate().isEmpty) {
                  await tester.scrollUntilVisible(target, 100);
                }
                expect(target, findsOneWidget, reason: description);
                await tester.ensureVisible(target);
                await tester.pumpAndSettle();
                expect(
                  target.hitTestable(),
                  findsOneWidget,
                  reason: description,
                );
                expect(tester.takeException(), isNull, reason: description);
              }
            }
          }
          if (validation case (final submit, final error)) {
            if (path == '/forgot-password') {
              await tester.enterText(find.byType(TextFormField), 'invalid');
            }
            await tester.ensureVisible(submit);
            await tester.tap(submit);
            await tester.pumpAndSettle();
            final message = find.text(error);
            expect(message, findsOneWidget);
            await tester.ensureVisible(message);
            expect(
              tester.renderObject<RenderParagraph>(message).didExceedMaxLines,
              isFalse,
            );
            expect(tester.takeException(), isNull);
          }
          tester.view.resetViewInsets();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          await tester.pumpAndSettle();
        }

        final fields = find.byType(TextFormField);
        await check('/welcome', [
          find.text(localized.language),
          button(localized.login),
          button(localized.register),
        ]);
        await check('/login', [
          find.text(localized.language),
          fields.first,
          fields.last,
          button(localized.login),
        ]);
        await check('/register', [
          find.text(localized.language),
          for (var index = 0; index < 4; index++) fields.at(index),
          find.byType(Checkbox),
          button(localized.register),
        ]);
        await check('/language', [
          button(localized.languageSave),
          find.text('English'),
          find.text('Fran\u00e7ais'),
        ]);
        await check(
          '/forgot-password',
          [fields, button(localized.recoverySendCode)],
          validation: (
            button(localized.recoverySendCode),
            localized.invalidEmail,
          ),
        );
        await setup.repository.resetPassword('camille@example.test', language);
        await check(
          '/recovery-code',
          [
            fields,
            button(localized.recoveryVerifyCode),
            find.widgetWithText(TextButton, localized.cancel),
          ],
          validation: (
            button(localized.recoveryVerifyCode),
            localized.recoveryCodeLength,
          ),
        );
        await setup.repository.verifyRecoveryCode('12345678');
        await check('/new-password', [
          fields.first,
          fields.last,
          button(localized.resetPassword),
        ]);
        await setup.repository.updateRecoveredPassword('new-fixture-password');
        await check('/recovery-success', [
          find.descendant(
            of: find.byType(RecoverySuccessScreen),
            matching: find.byType(AppButton),
          ),
        ]);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  test('Only a verified recovery OTP unlocks the password update', () async {
    var requests = 0;
    var updates = 0;
    var codeUsed = false;
    final setup = fixture((request) async {
      final endpoint = request.url.pathSegments.last;
      final body = request.body.isEmpty
          ? const <String, dynamic>{}
          : jsonDecode(request.body) as Map<String, dynamic>;
      switch (endpoint) {
        case 'recover':
          requests++;
          expect(
            request.url.queryParameters.containsKey('redirect_to'),
            isFalse,
          );
          expect(body['email'], 'camille@example.test');
          return _json({});
        case 'verify':
          expect(body['type'], 'recovery');
          expect(body['email'], 'camille@example.test');
          if (body['token'] != '12345678' || codeUsed) {
            return _json({
              'code': 'otp_expired',
              'msg': 'Token has expired or is invalid',
            }, 403);
          }
          codeUsed = true;
          return _json(_session());
        case 'user':
          updates++;
          expect(body['password'], 'new-fixture-password');
          return _json(_user);
        case 'logout':
          return _json({});
        default:
          fail('Unexpected endpoint: $endpoint');
      }
    });
    final repo = setup.repository;
    final visibleSessions = <AuthSession?>[];
    final subscription = repo.watchSession().listen(visibleSessions.add);
    addTearDown(subscription.cancel);
    await expectLater(
      repo.updateRecoveredPassword('new-fixture-password'),
      throwsA(isA<AuthSessionMissingException>()),
    );
    await repo.resetPassword(' Camille@Example.Test ', 'fr');
    expect(repo.flow.value.stage, AuthLinkStage.recoveryCode);
    expect(repo.recoveryResendSeconds, greaterThan(0));
    await expectLater(
      repo.resetPassword('camille@example.test', 'fr'),
      throwsA(
        isA<AuthException>().having((e) => e.statusCode, 'status', '429'),
      ),
    );
    expect(requests, 1);
    await repo.handleCallback(
      Uri.parse('$authCallbackOrigin/recovery?code=fixture'),
    );
    expect(repo.flow.value.stage, AuthLinkStage.recoveryCode);
    for (final invalidCode in ['00000000', '11111111']) {
      await expectLater(
        repo.verifyRecoveryCode(invalidCode),
        throwsA(
          isA<AuthException>().having((e) => e.code, 'code', 'otp_expired'),
        ),
      );
      expect(repo.flow.value.stage, AuthLinkStage.recoveryCode);
      expect(setup.auth.currentSession, isNull);
    }
    await repo.verifyRecoveryCode('12345678');
    expect(repo.flow.value.stage, AuthLinkStage.recovery);
    expect(setup.storage.pausePersistence, isTrue);
    expect(setup.storage.saved, isNull);
    expect(visibleSessions.whereType<AuthSession>(), isEmpty);
    await repo.updateRecoveredPassword('new-fixture-password');
    expect(updates, 1);
    expect(setup.auth.currentSession, isNull);
    expect(repo.flow.value.stage, AuthLinkStage.passwordChanged);
    expect(setup.storage.pausePersistence, isFalse);

    await repo.resetPassword('camille@example.test', 'fr');
    await expectLater(
      repo.verifyRecoveryCode('12345678'),
      throwsA(
        isA<AuthException>().having((e) => e.code, 'code', 'otp_expired'),
      ),
    );
    expect(repo.flow.value.stage, AuthLinkStage.recoveryCode);
    expect(visibleSessions.whereType<AuthSession>(), isEmpty);
  });

  test('A pending recovery email request cannot be duplicated', () async {
    final response = Completer<http.Response>();
    var requests = 0;
    final setup = fixture((_) {
      requests++;
      return response.future;
    });
    final first = setup.repository.resetPassword('camille@example.test', 'fr');
    await expectLater(
      setup.repository.resetPassword('camille@example.test', 'fr'),
      throwsStateError,
    );
    response.complete(_json({}));
    await first;
    expect(requests, 1);
    expect(setup.repository.recoveryResendSeconds, greaterThan(0));
  });

  test('Interrupted recovery leaves no session for a fresh launch', () async {
    final setup = fixture(
      (request) async => switch (request.url.pathSegments.last) {
        'recover' => _json({}),
        'verify' => _json(_session()),
        _ => fail('Unexpected request'),
      },
    );
    setup.storage.saved = jsonEncode(_session());
    await setup.repository.resetPassword('camille@example.test', 'fr');
    await setup.repository.verifyRecoveryCode('12345678');
    final transientSession = setup.auth.currentSession;
    expect(transientSession, isNotNull);
    await setup.storage.persistSession(jsonEncode(transientSession));
    expect(setup.storage.saved, isNull);

    final restarted = fixture((_) async => fail('Unexpected request'));
    expect(await restarted.repository.watchSession().first, isNull);
    expect(restarted.repository.flow.value.stage, AuthLinkStage.idle);
    await expectLater(
      restarted.repository.updateRecoveredPassword('new-fixture-password'),
      throwsA(isA<AuthSessionMissingException>()),
    );
  });

  testWidgets('Account deletion needs confirmation and signs out locally', (
    tester,
  ) async {
    final passwords = <String>[];
    final combinedRequests = <Map<String, dynamic>>[];
    var ownerId = 'user-id';
    var isMember = true;
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://example.test',
        'fixture-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          switch (request.url.pathSegments.last) {
            case 'delete-account':
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              if (body.containsKey('workspace_id')) {
                combinedRequests.add(body);
                return _json({'code': 'identity_check_failed'}, 403);
              }
              expect(body.keys, ['password']);
              passwords.add(body['password'] as String);
              return passwords.length == 1
                  ? _json({'code': 'invalid_password'}, 403)
                  : _json({'code': 'account_deleted'});
            case 'logout':
              return _json({});
            default:
              fail('Unexpected request');
          }
        }),
      ),
    ))!;
    addTearDown(client.dispose);
    await client.auth.setInitialSession(jsonEncode(_session()));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          householdClientProvider.overrideWithValue(client),
          invitationSessionProvider.overrideWithValue((
            uid: 'user-id',
            email: 'camille@example.test',
            name: 'Camille',
            verified: true,
            accountCreatedAt: null,
          )),
          supabaseWorkspaceProvider.overrideWithBuild(
            (_, _) => isMember
                ? CoupleWorkspace(
                    id: 'workspace',
                    name: 'Our home',
                    createdBy: ownerId,
                    memberIds: ['user-id', 'partner-id'],
                    currency: 'EUR',
                  )
                : null,
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(body: AccountRemoval()),
        ),
      ),
    );
    final warning = find.textContaining(
      'Leave your workspace before deleting your account.',
    );
    final accountButton = find.widgetWithText(OutlinedButton, 'Delete account');
    final style = tester.widget<OutlinedButton>(accountButton).style!;
    expect(style.side?.resolve({})?.color, AppColors.danger);
    expect(style.foregroundColor?.resolve({}), AppColors.dangerText);
    await tester.tap(accountButton);
    await tester.pumpAndSettle();
    expect(find.text('What would you like to delete?'), findsOneWidget);
    final menu = tester.widget<SimpleDialog>(find.byType(SimpleDialog));
    expect(menu.shape, AppTheme.destructiveDialogShape);
    expect(menu.titleTextStyle?.color, AppColors.dangerText);
    expect(menu.contentTextStyle?.color, AppColors.dangerText);
    await tester.tap(find.text('Delete workspace only'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, 'Delete workspace'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(accountButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account only'));
    await tester.pumpAndSettle();
    expect(warning, findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Leave workspace'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(accountButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete workspace and account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'combined-password');
    final confirmCombined = tester
        .widget<TextButton>(
          find.widgetWithText(TextButton, 'Delete workspace and account'),
        )
        .onPressed!;
    await tester.runAsync(confirmCombined as Future<void> Function());
    await tester.pumpAndSettle();
    expect(combinedRequests, [
      {'password': 'combined-password', 'workspace_id': 'workspace'},
    ]);
    expect(passwords, isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AccountRemoval)),
    );
    ownerId = 'partner-id';
    container.invalidate(supabaseWorkspaceProvider);
    await tester.pumpAndSettle();
    expect(warning, findsNothing);
    expect(find.text('Delete account'), findsNothing);
    isMember = false;
    container.invalidate(supabaseWorkspaceProvider);
    await tester.pumpAndSettle();

    final trigger = find.descendant(
      of: find.byType(AccountRemoval),
      matching: find.byType(OutlinedButton),
    );
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final actions = find.descendant(
      of: dialog,
      matching: find.byType(TextButton),
    );
    await tester.tap(actions.first);
    await tester.pumpAndSettle();
    expect(passwords, isEmpty);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    await tester.tap(actions.last);
    await tester.pumpAndSettle();
    expect(passwords, isEmpty);
    final password = find.byType(TextFormField);
    for (final value in [
      'wrong-fixture-password',
      'correct-fixture-password',
    ]) {
      await tester.enterText(password, value);
      final submit = tester.widget<TextButton>(actions.last).onPressed!;
      // The Supabase Functions client encodes and decodes in a real isolate.
      await tester.runAsync(submit as Future<void> Function());
      await tester.pumpAndSettle();
      if (passwords.length == 1) {
        expect(dialog, findsOneWidget);
        expect(client.auth.currentSession, isNotNull);
      }
    }
    expect(passwords, ['wrong-fixture-password', 'correct-fixture-password']);
    expect(dialog, findsNothing);
    expect(client.auth.currentSession, isNull);
  });

  test('Unknown recovery addresses receive the same code prompt', () async {
    final setup = fixture(
      (request) async =>
          _json({'code': 'user_not_found', 'msg': 'Unknown account'}, 404),
    );
    await setup.repository.resetPassword('unknown@example.test', 'en');
    expect(setup.repository.flow.value.stage, AuthLinkStage.recoveryCode);
    setup.repository.abandonRecoveryCode();
    expect(setup.repository.flow.value.stage, AuthLinkStage.idle);
    expect(setup.repository.flow.value.pendingEmail, isNull);
  });
}
