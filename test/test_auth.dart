import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_couple/features/authentication/application/auth_repository.dart';
import 'package:smart_couple/features/authentication/application/registration_legal.dart';

const verifiedSession = (
  uid: 'test',
  email: 'user@example.test',
  name: 'Camille',
  verified: true,
  accountCreatedAt: null as DateTime?,
);

class TestAuth implements AuthRepository {
  TestAuth(this.session);

  AuthSession? session;
  final _updates = StreamController<AuthSession?>.broadcast();
  int registrations = 0;

  Future<void> close() => _updates.close();

  void setSession(AuthSession? next) {
    session = next;
    _updates.add(next);
  }

  @override
  Stream<AuthSession?> watchSession() async* {
    yield session;
    yield* _updates.stream;
  }

  @override
  Future<void> register(
    String name,
    String email,
    String password,
    String language, {
    LegalConsent? agreement,
  }) async {
    registrations++;
    setSession((
      uid: 'test',
      email: email,
      name: name,
      verified: false,
      accountCreatedAt: null,
    ));
  }

  @override
  Future<void> login(String email, String password) async {
    throw AuthRetryableFetchException(message: 'Network unavailable');
  }

  @override
  Future<void> resetPassword(String email, String language) async {}

  @override
  Future<void> sendVerification(String language) async {}

  @override
  Future<void> verifySignupCode(String code) async {
    await refreshVerification();
  }

  @override
  Future<bool> refreshVerification() async {
    session = verifiedSession;
    _updates.add(session);
    return true;
  }

  @override
  Future<void> signOut() async {
    session = null;
    _updates.add(null);
  }
}
