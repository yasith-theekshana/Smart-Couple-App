import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'registration_legal.dart';

const authCallbackOrigin = 'com.smartcouple.app://auth';

enum AuthLinkStage { idle, processing, recovery, invalid, passwordChanged }

typedef SupabaseAuthFlow = ({String? pendingEmail, AuthLinkStage stage});

const _signedOutFlow = (
  pendingEmail: null as String?,
  stage: AuthLinkStage.idle,
);

final activeSupabaseAuthProvider = Provider<SupabaseAuthRepository?>(
  (ref) => null,
);

final supabaseAuthFlowProvider =
    NotifierProvider<SupabaseAuthFlowNotifier, SupabaseAuthFlow>(
      SupabaseAuthFlowNotifier.new,
    );

class SupabaseAuthFlowNotifier extends Notifier<SupabaseAuthFlow> {
  @override
  SupabaseAuthFlow build() {
    final repository = ref.watch(activeSupabaseAuthProvider);
    if (repository == null) return _signedOutFlow;
    void update() => state = repository.flow.value;
    repository.flow.addListener(update);
    ref.onDispose(() => repository.flow.removeListener(update));
    return repository.flow.value;
  }
}

/// Recovery sessions can change the password but cannot survive an app restart.
class SmartCoupleSessionStorage extends SharedPreferencesLocalStorage {
  SmartCoupleSessionStorage(String persistSessionKey)
    : super(persistSessionKey: persistSessionKey);

  bool pausePersistence = false;

  @override
  Future<void> persistSession(String persistSessionString) async {
    if (!pausePersistence) await super.persistSession(persistSessionString);
  }
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth, this._storage, {Stream<Uri>? links}) {
    _links = (links ?? AppLinks().uriLinkStream).listen(
      (uri) => unawaited(handleCallback(uri)),
      onError: (Object _) {
        if (flow.value.stage == AuthLinkStage.idle) {
          _setStage(AuthLinkStage.invalid, email: flow.value.pendingEmail);
        }
      },
    );
  }

  final GoTrueClient _auth;
  final SmartCoupleSessionStorage _storage;
  late final StreamSubscription<Uri> _links;
  final flow = ValueNotifier<SupabaseAuthFlow>(_signedOutFlow);
  String? _recoveryUserId;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    unawaited(_links.cancel());
    flow.dispose();
  }

  void _setStage(AuthLinkStage stage, {String? email}) {
    if (!_disposed) flow.value = (pendingEmail: email, stage: stage);
  }

  AuthSession? _currentSession() {
    final session = _auth.currentSession;
    final user = session?.user;
    if (session == null || session.isExpired || user == null) return null;
    return (
      uid: user.id,
      email: user.email ?? '',
      name: user.userMetadata?['display_name'] is String
          ? user.userMetadata!['display_name'] as String
          : null,
      verified: user.emailConfirmedAt != null,
      accountCreatedAt: DateTime.tryParse(user.createdAt),
    );
  }

  @override
  Stream<AuthSession?> watchSession() => Stream<AuthSession?>.multi((sink) {
    Timer? expiration;
    void publishSession() {
      expiration?.cancel();
      final current = _currentSession();
      sink.add(current);
      final expiresAt = _auth.currentSession?.expiresAt;
      if (current != null && expiresAt != null) {
        final expiry = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
        expiration = Timer(expiry.difference(DateTime.now()), publishSession);
      }
    }

    final subscription = _auth.onAuthStateChange.listen(
      (_) => publishSession(),
      onError: (Object _) => publishSession(),
      onDone: () {
        expiration?.cancel();
        sink.close();
      },
    );
    publishSession();
    sink.onCancel = () async {
      expiration?.cancel();
      await subscription.cancel();
    };
  }).distinct();

  String _normalizeEmail(String email) => email.trim().toLowerCase();

  @override
  Future<void> register(
    String name,
    String email,
    String password,
    String language, {
    LegalConsent? agreement,
  }) async {
    if (agreement == null) {
      throw const AuthException(
        'Registration agreement required',
        code: 'legal_agreement_required',
      );
    }
    final address = _normalizeEmail(email);
    try {
      final response = await _auth.signUp(
        email: address,
        password: password,
        data: {
          'display_name': name.trim(),
          'preferred_language': language,
          'registration_agreement': {
            'accepted': true,
            'language': agreement.language,
            'privacy': {
              'id': agreement.privacyId,
              'version': agreement.privacyVersion,
            },
            'terms': {
              'id': agreement.termsId,
              'version': agreement.termsVersion,
            },
          },
        },
        emailRedirectTo: '$authCallbackOrigin/confirm',
      );
      if (response.session != null) {
        await _auth.signOut();
        throw const AuthException(
          'Email confirmation is required.',
          code: 'confirmation_required',
        );
      }
    } on AuthException catch (error) {
      if (error.code != 'user_already_exists' && error.code != 'email_exists') {
        rethrow;
      }
    }
    _setStage(AuthLinkStage.idle, email: address);
  }

  @override
  Future<void> login(String email, String password) async {
    final address = _normalizeEmail(email);
    try {
      await _auth.signInWithPassword(email: address, password: password);
      _setStage(AuthLinkStage.idle);
    } on AuthException catch (error) {
      if (error.code != 'email_not_confirmed') rethrow;
      _setStage(AuthLinkStage.idle, email: address);
    }
  }

  @override
  Future<void> resetPassword(String email, String language) =>
      _auth.resetPasswordForEmail(
        _normalizeEmail(email),
        redirectTo: '$authCallbackOrigin/recovery',
      );

  @override
  Future<void> sendVerification(String language) async {
    final email = flow.value.pendingEmail ?? _auth.currentUser?.email;
    if (email == null) throw AuthSessionMissingException();
    await _auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: '$authCallbackOrigin/confirm',
    );
  }

  @override
  Future<bool> refreshVerification() async =>
      _currentSession()?.verified == true;

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } finally {
      if (_auth.currentSession == null) {
        _storage.pausePersistence = false;
        _recoveryUserId = null;
        _setStage(AuthLinkStage.idle);
      }
    }
  }

  void dismissLinkError() =>
      _setStage(AuthLinkStage.idle, email: flow.value.pendingEmail);

  Future<void> handleCallback(Uri uri) async {
    if (uri.scheme != 'com.smartcouple.app' ||
        uri.authority != 'auth' ||
        (uri.path != '/confirm' && uri.path != '/recovery') ||
        flow.value.stage == AuthLinkStage.processing ||
        flow.value.stage == AuthLinkStage.recovery) {
      return;
    }
    final pendingEmail = flow.value.pendingEmail;
    final code = uri.queryParametersAll['code'];
    if (code == null ||
        code.length != 1 ||
        code.single.isEmpty ||
        uri.hasFragment ||
        uri.queryParameters.containsKey('error')) {
      _setStage(AuthLinkStage.invalid, email: pendingEmail);
      return;
    }
    _setStage(AuthLinkStage.processing, email: pendingEmail);
    _storage.pausePersistence = true;
    var exchanged = false;
    try {
      final result = await _auth.exchangeCodeForSession(code.single);
      exchanged = true;
      final recovery =
          result.redirectType == AuthChangeEvent.passwordRecovery.name;
      if (recovery != (uri.path == '/recovery')) {
        await signOut();
        _setStage(AuthLinkStage.invalid, email: pendingEmail);
      } else if (recovery) {
        await _storage.removePersistedSession();
        _recoveryUserId = result.session.user.id;
        _setStage(AuthLinkStage.recovery);
      } else {
        _storage.pausePersistence = false;
        await _storage.persistSession(jsonEncode(result.session.toJson()));
        _setStage(AuthLinkStage.idle);
      }
    } catch (_) {
      if (exchanged) {
        try {
          await signOut();
        } on AuthException {
          // The SDK clears the local session before attempting revocation.
        }
      }
      _setStage(AuthLinkStage.invalid, email: pendingEmail);
    } finally {
      if (flow.value.stage != AuthLinkStage.recovery) {
        _storage.pausePersistence = false;
      }
    }
  }

  Future<void> updateRecoveredPassword(String password) async {
    final session = _currentSession();
    if (flow.value.stage != AuthLinkStage.recovery ||
        session == null ||
        !session.verified ||
        session.uid != _recoveryUserId) {
      throw AuthSessionMissingException();
    }
    await _auth.updateUser(UserAttributes(password: password));
    try {
      await signOut();
    } on AuthException {
      if (_auth.currentSession != null) rethrow;
    }
    _setStage(AuthLinkStage.passwordChanged);
  }
}
