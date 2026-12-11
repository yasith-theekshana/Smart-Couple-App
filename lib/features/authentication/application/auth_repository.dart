import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'registration_legal.dart';

typedef AuthSession = ({
  String uid,
  String email,
  String? name,
  bool verified,
  DateTime? accountCreatedAt,
});

abstract interface class AuthRepository {
  Stream<AuthSession?> watchSession();
  Future<void> register(
    String name,
    String email,
    String password,
    String language, {
    LegalConsent? agreement,
  });
  Future<void> login(String email, String password);
  Future<void> resetPassword(String email, String language);
  Future<void> sendVerification(String language);
  Future<void> verifySignupCode(String code);
  Future<bool> refreshVerification();
  Future<void> signOut();
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => throw StateError('Auth repository must be configured at startup'),
);

final authSessionProvider = StreamProvider<AuthSession?>(
  (ref) => ref.watch(authRepositoryProvider).watchSession(),
);
