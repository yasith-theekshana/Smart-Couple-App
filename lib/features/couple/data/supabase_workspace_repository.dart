import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../authentication/application/auth_repository.dart';
import 'couple_workspace.dart';

abstract interface class SupabaseWorkspaceRepository {
  Future<void> savePhoto(
    AuthSession session,
    String workspaceId,
    Uint8List photo,
  );
  Future<void> removePhoto(AuthSession session, String workspaceId);
  Future<CoupleWorkspace?> load(AuthSession session);
  Future<CoupleWorkspace> create(
    AuthSession session,
    String name,
    String currency,
  );
  Future<CoupleWorkspace> update(
    AuthSession session,
    CoupleWorkspace workspace,
    String name,
    String currency, {
    Uint8List? photo,
  });
}

String? normalizeSupabaseWorkspaceName(String value) {
  final name = value.trim();
  if (name.isEmpty ||
      name.runes.length > maxWorkspaceNameLength ||
      RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(name)) {
    return null;
  }
  return name;
}

class PostgrestWorkspaceRepository implements SupabaseWorkspaceRepository {
  PostgrestWorkspaceRepository(this._client);

  final SupabaseClient _client;

  void _requireCaller(AuthSession session) {
    final user = _client.auth.currentUser;
    if (!session.verified ||
        user?.id != session.uid ||
        user?.emailConfirmedAt == null) {
      throw const AuthException('Verified workspace session required');
    }
  }

  @override
  Future<CoupleWorkspace?> load(AuthSession session) async {
    _requireCaller(session);
    final membership = await _client
        .from('couple_members')
        .select('couple_id,role')
        .eq('user_id', session.uid)
        .maybeSingle();
    _requireCaller(session);
    if (membership == null) return null;
    final id = membership['couple_id'];
    final role = membership['role'];
    if (id is! String || (role != 'owner' && role != 'partner')) {
      throw const FormatException('Invalid workspace membership');
    }
    final row = await _client
        .from('couples')
        .select(
          'id,name,created_by,currency,created_at,updated_at,couple_members(user_id)',
        )
        .eq('id', id)
        .single();
    _requireCaller(session);

    final name = row['name'];
    final owner = row['created_by'];
    final currency = row['currency'];
    final created = row['created_at'];
    final updated = row['updated_at'];
    final roster = row['couple_members'];
    if (row['id'] != id ||
        name is! String ||
        normalizeSupabaseWorkspaceName(name) != name ||
        owner is! String ||
        currency is! String ||
        !workspaceCurrencies.contains(currency) ||
        created is! String ||
        updated is! String ||
        roster is! List ||
        roster.any(
          (member) => member is! Map || member['user_id'] is! String,
        )) {
      throw const FormatException('Invalid workspace data');
    }
    final members = [for (final member in roster) member['user_id'] as String];
    if (members.length > 2 ||
        members.toSet().length != members.length ||
        !members.contains(session.uid) ||
        !members.contains(owner) ||
        (role == 'owner') != (owner == session.uid)) {
      throw const FormatException('Inconsistent workspace membership');
    }
    return CoupleWorkspace(
      id: id,
      name: name,
      createdBy: owner,
      memberIds: members,
      currency: currency,
      createdAt: DateTime.parse(created),
      updatedAt: DateTime.parse(updated),
    );
  }

  Map<String, String> _settings(String name, String currency) {
    final normalized = normalizeSupabaseWorkspaceName(name);
    if (normalized == null || !workspaceCurrencies.contains(currency)) {
      throw ArgumentError('Invalid workspace settings');
    }
    return {'workspace_name': normalized, 'workspace_currency': currency};
  }

  Future<CoupleWorkspace> _reload(
    AuthSession session,
    String expectedId,
  ) async {
    final workspace = await load(session);
    if (workspace == null || workspace.id != expectedId) {
      throw StateError('Workspace membership changed');
    }
    return workspace;
  }

  @override
  Future<void> savePhoto(
    AuthSession session,
    String workspaceId,
    Uint8List photo,
  ) async {
    _requireCaller(session);
    await _client.functions.invoke(
      'workspace-photo',
      method: HttpMethod.put,
      queryParameters: {'workspace': workspaceId},
      body: photo,
    );
  }

  @override
  Future<void> removePhoto(AuthSession session, String workspaceId) async {
    _requireCaller(session);
    await _client.functions.invoke(
      'workspace-photo',
      method: HttpMethod.delete,
      queryParameters: {'workspace': workspaceId},
    );
  }

  @override
  Future<CoupleWorkspace> create(
    AuthSession session,
    String name,
    String currency,
  ) async {
    _requireCaller(session);
    final id = await _client.rpc<String>(
      'create_couple',
      params: _settings(name, currency),
    );
    return _reload(session, id);
  }

  @override
  Future<CoupleWorkspace> update(
    AuthSession session,
    CoupleWorkspace workspace,
    String name,
    String currency, {
    Uint8List? photo,
  }) async {
    _requireCaller(session);
    if (!workspace.isCreator(session.uid) ||
        !workspace.hasMember(session.uid)) {
      throw const AuthException('Workspace owner required');
    }
    await _client.rpc(
      'update_couple_settings',
      params: {'workspace_id': workspace.id, ..._settings(name, currency)},
    );
    if (photo != null) await savePhoto(session, workspace.id, photo);
    return _reload(session, workspace.id);
  }
}
