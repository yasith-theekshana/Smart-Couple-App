import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'registration_legal.dart';

const authCallbackOrigin = 'com.smartcouple.app://auth';

enum AuthLinkStage {
  idle,
  processing,
  recoveryCode,
  recoveryVerifying,
  recovery,
  invalid,
  passwordChanged,
}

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
  final _resendAfter = <String, DateTime>{};
  bool _requestingRecovery = false;

  static const recoveryResendInterval = Duration(
    seconds: int.fromEnvironment(
      'SUPABASE_RECOVERY_RESEND_SECONDS',
      defaultValue: 60,
    ),
  );
  static const recoveryPasswordMinLength = int.fromEnvironment(
    'SUPABASE_RECOVERY_PASSWORD_MIN_LENGTH',
    defaultValue: 8,
  );

  void dismissRecoverySuccess() {
    if (flow.value.stage == AuthLinkStage.passwordChanged) {
      _setStage(AuthLinkStage.idle);
    }
  }

  int get recoveryResendSeconds => _resendSecondsFor(flow.value.pendingEmail);

  int _resendSecondsFor(String? address) {
    final remaining = _resendAfter[address]?.difference(DateTime.now());
    return remaining == null || remaining <= Duration.zero
        ? 0
        : (remaining.inMilliseconds / 1000).ceil();
  }

  bool get _inRecovery => switch (flow.value.stage) {
    AuthLinkStage.recoveryCode ||
    AuthLinkStage.recoveryVerifying ||
    AuthLinkStage.recovery => true,
    _ => false,
  };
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
      final current = _inRecovery ? null : _currentSession();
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
    flow.addListener(publishSession);
    publishSession();
    sink.onCancel = () async {
      expiration?.cancel();
      flow.removeListener(publishSession);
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
    final address = _normalizeEmail(email);
    try {
      final response = await _auth.signUp(
        email: address,
        password: password,
        data: {
          'display_name': name.trim(),
          'preferred_language': language,
          if (agreement != null)
            'registration_agreement': {
              'accepted': true,
              'language': agreement.language,
              'privacy': {
                'id': agreement.privacyId,
                'version': agreement.privacyVersion,
              },
              if (agreement.termsId != null)
                'terms': {
                  'id': agreement.termsId,
                  'version': agreement.termsVersion,
                },
            },
        },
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
  Future<void> resetPassword(String email, String language) async {
    final address = _normalizeEmail(email);
    if (_requestingRecovery ||
        (_inRecovery && flow.value.stage != AuthLinkStage.recoveryCode)) {
      throw StateError('Recovery is already in progress');
    }
    final resending = flow.value.stage == AuthLinkStage.recoveryCode;
    if (resending && _resendSecondsFor(address) > 0) {
      throw const AuthException('Try again later.', statusCode: '429');
    }
    _requestingRecovery = true;
    try {
      _resendAfter.removeWhere((_, expiry) => !expiry.isAfter(DateTime.now()));
      try {
        if (_resendSecondsFor(address) == 0) {
          await _auth.resetPasswordForEmail(address);
        }
      } on AuthException catch (error) {
        final rateLimited =
            error.statusCode == '429' ||
            error.code == 'over_email_send_rate_limit' ||
            error.code == 'over_request_rate_limit';
        if (rateLimited) {
          _resendAfter[address] = DateTime.now().add(recoveryResendInterval);
          if (resending) rethrow;
        } else if (error.code != 'user_not_found' &&
            error.code != 'email_not_confirmed') {
          rethrow;
        }
      }
      _resendAfter.putIfAbsent(
        address,
        () => DateTime.now().add(recoveryResendInterval),
      );
      _setStage(AuthLinkStage.recoveryCode, email: address);
      if (_auth.currentSession != null) await _finishLocalSignOut();
    } finally {
      _requestingRecovery = false;
    }
  }

  void abandonRecoveryCode() {
    if (flow.value.stage == AuthLinkStage.recoveryCode &&
        !_requestingRecovery) {
      _setStage(AuthLinkStage.idle);
    }
  }

  Future<void> verifyRecoveryCode(String code) async {
    final address = flow.value.pendingEmail;
    if (flow.value.stage != AuthLinkStage.recoveryCode ||
        address == null ||
        _requestingRecovery) {
      throw AuthSessionMissingException();
    }
    _setStage(AuthLinkStage.recoveryVerifying, email: address);
    _storage.pausePersistence = true;
    try {
      await _storage.removePersistedSession();
      final result = await _auth.verifyOTP(
        email: address,
        token: code,
        type: OtpType.recovery,
      );
      final session = result.session;
      if (session == null ||
          session.isExpired ||
          _normalizeEmail(session.user.email ?? '') != address) {
        throw AuthSessionMissingException();
      }
      _recoveryUserId = session.user.id;
      _setStage(AuthLinkStage.recovery, email: address);
    } catch (_) {
      try {
        await _finishLocalSignOut();
      } finally {
        _storage.pausePersistence = false;
        _setStage(AuthLinkStage.recoveryCode, email: address);
      }
      rethrow;
    }
  }

  Future<void> _finishLocalSignOut() async {
    if (_auth.currentSession == null) return;
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } on AuthException {
      if (_auth.currentSession != null) rethrow;
    }
  }

  @override
  Future<void> verifySignupCode(String code) async {
    final email = flow.value.pendingEmail ?? _auth.currentUser?.email;
    if (flow.value.stage != AuthLinkStage.idle || email == null) {
      throw AuthSessionMissingException();
    }
    final address = _normalizeEmail(email);
    final response = await _auth.verifyOTP(
      email: address,
      token: code.trim(),
      type: OtpType.email,
    );
    final session = response.session;
    if (session == null ||
        session.isExpired ||
        session.user.emailConfirmedAt == null ||
        _normalizeEmail(session.user.email ?? '') != address) {
      await _finishLocalSignOut();
      throw const AuthException(
        'The verification code was rejected.',
        code: 'otp_expired',
      );
    }
    _setStage(AuthLinkStage.idle);
  }

  @override
  Future<void> sendVerification(String language) async {
    final email = flow.value.pendingEmail ?? _auth.currentUser?.email;
    if (email == null) throw AuthSessionMissingException();
    await _auth.resend(type: OtpType.signup, email: email);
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
        uri.path != '/confirm' ||
        _inRecovery ||
        _requestingRecovery ||
        flow.value.stage == AuthLinkStage.processing) {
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
      if (recovery) {
        await signOut();
        _setStage(AuthLinkStage.invalid, email: pendingEmail);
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
        session.uid != _recoveryUserId) {
      if (flow.value.stage == AuthLinkStage.recovery) {
        final email = flow.value.pendingEmail;
        await _finishLocalSignOut();
        _recoveryUserId = null;
        _storage.pausePersistence = false;
        _setStage(AuthLinkStage.recoveryCode, email: email);
      }
      throw AuthSessionMissingException();
    }
    await _auth.updateUser(UserAttributes(password: password));
    await _finishLocalSignOut();
    _recoveryUserId = null;
    _storage.pausePersistence = false;
    _setStage(AuthLinkStage.passwordChanged);
  }
}
