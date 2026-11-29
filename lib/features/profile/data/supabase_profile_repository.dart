import 'package:supabase_flutter/supabase_flutter.dart';

import '../../authentication/application/auth_repository.dart';
import 'user_profile.dart';

abstract interface class SupabaseProfileRepository {
  Future<UserProfile> load(AuthSession session);
  Future<UserProfile> update(
    AuthSession session, {
    String? username,
    String? language,
  });
}

String? normalizeSupabaseUsername(String value) {
  final name = value.trim();
  if (name.isEmpty ||
      name.runes.length > maxUsernameLength ||
      RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(name)) {
    return null;
  }
  return name;
}

class PostgrestProfileRepository implements SupabaseProfileRepository {
  PostgrestProfileRepository(this._client);

  final SupabaseClient _client;
  static const _columns =
      'id,username,preferred_language,created_at,updated_at';

  void _requireCaller(AuthSession session) {
    final user = _client.auth.currentUser;
    if (!session.verified ||
        user?.id != session.uid ||
        user?.emailConfirmedAt == null) {
      throw const AuthException('Verified profile session required');
    }
  }

  UserProfile _decode(Map<String, dynamic> row, AuthSession session) {
    final name = row['username'];
    final language = row['preferred_language'];
    final created = row['created_at'];
    final updated = row['updated_at'];
    if (row['id'] != session.uid ||
        name is! String ||
        normalizeSupabaseUsername(name) != name ||
        language is! String ||
        !profileLanguages.contains(language) ||
        created is! String ||
        updated is! String) {
      throw const FormatException('Invalid Supabase profile');
    }
    return UserProfile(
      uid: session.uid,
      username: name,
      email: session.email,
      preferredLanguage: language,
      createdAt: DateTime.parse(created),
      updatedAt: DateTime.parse(updated),
    );
  }

  @override
  Future<UserProfile> load(AuthSession session) async {
    _requireCaller(session);
    final existing = await _client
        .from('profiles')
        .select(_columns)
        .eq('id', session.uid)
        .maybeSingle();
    _requireCaller(session);
    if (existing != null) return _decode(existing, session);

    await _client.rpc('ensure_my_profile');
    _requireCaller(session);
    final initialized = await _client
        .from('profiles')
        .select(_columns)
        .eq('id', session.uid)
        .single();
    _requireCaller(session);
    return _decode(initialized, session);
  }

  @override
  Future<UserProfile> update(
    AuthSession session, {
    String? username,
    String? language,
  }) async {
    _requireCaller(session);
    final name = username == null ? null : normalizeSupabaseUsername(username);
    if ((username != null && name == null) ||
        (language != null && !profileLanguages.contains(language))) {
      throw ArgumentError('Invalid username or preferred language');
    }
    if (name == null && language == null) return load(session);
    final row = await _client
        .from('profiles')
        .update({'username': ?name, 'preferred_language': ?language})
        .eq('id', session.uid)
        .select(_columns)
        .single();
    _requireCaller(session);
    return _decode(row, session);
  }
}
