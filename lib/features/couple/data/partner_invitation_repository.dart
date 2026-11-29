import 'package:supabase_flutter/supabase_flutter.dart';

import '../../authentication/application/auth_repository.dart';

enum PartnerInvitationStatus { pending, accepted, declined, revoked, expired }

class PartnerInvitation {
  const PartnerInvitation({
    required this.id,
    required this.status,
    required this.expiresAt,
    this.email,
    this.workspaceName,
    this.inviterName,
  });

  factory PartnerInvitation.fromJson(Map<String, dynamic> row) =>
      PartnerInvitation(
        id: row['id'] as String,
        status: PartnerInvitationStatus.values.byName(row['status'] as String),
        expiresAt: DateTime.parse(row['expires_at'] as String),
        email: row['invited_email'] as String?,
        workspaceName: row['workspace_name'] as String?,
        inviterName: row['inviter_name'] as String?,
      );

  final String id;
  final PartnerInvitationStatus status;
  final DateTime expiresAt;
  final String? email;
  final String? workspaceName;
  final String? inviterName;
}

abstract interface class PartnerInvitationRepository {
  Future<List<PartnerInvitation>> incoming(AuthSession session);
  Future<List<PartnerInvitation>> outgoing(
    AuthSession session,
    String workspace,
  );
  Future<String?> partnerName(AuthSession session, String workspace);
  Future<void> create(AuthSession session, String workspace, String email);
  Future<void> accept(AuthSession session, String id);
  Future<void> decline(AuthSession session, String id);
  Future<void> revoke(AuthSession session, String id);
}

class PostgrestInvitationRepository implements PartnerInvitationRepository {
  PostgrestInvitationRepository(this._client);

  final SupabaseClient _client;

  void _requireCaller(AuthSession session) {
    final user = _client.auth.currentUser;
    if (!session.verified ||
        user?.id != session.uid ||
        user?.emailConfirmedAt == null) {
      throw const AuthException('Verified invitation session required');
    }
  }

  Future<T> _call<T>(
    AuthSession session,
    String function, [
    Map<String, dynamic>? params,
  ]) async {
    _requireCaller(session);
    final result = await _client.rpc<T>(function, params: params);
    _requireCaller(session);
    return result;
  }

  List<PartnerInvitation> _decode(List<dynamic> rows) => [
    for (final row in rows)
      PartnerInvitation.fromJson(Map<String, dynamic>.from(row as Map)),
  ];

  @override
  Future<List<PartnerInvitation>> incoming(AuthSession session) async {
    try {
      return _decode(
        await _call<List<dynamic>>(
          session,
          'load_incoming_partner_invitations',
        ),
      );
    } on PostgrestException catch (error) {
      // Allow established onboarding while the invitation migration is pending.
      if (error.code == 'PGRST202') return const [];
      rethrow;
    }
  }

  @override
  Future<List<PartnerInvitation>> outgoing(
    AuthSession session,
    String workspace,
  ) async => _decode(
    await _call<List<dynamic>>(session, 'load_outgoing_partner_invitations', {
      'workspace_id': workspace,
    }),
  );

  @override
  Future<String?> partnerName(AuthSession session, String workspace) =>
      _call<String?>(session, 'load_workspace_partner_name', {
        'workspace_id': workspace,
      });

  @override
  Future<void> create(
    AuthSession session,
    String workspace,
    String email,
  ) async {
    await _call<String>(session, 'create_partner_invitation', {
      'workspace_id': workspace,
      'recipient_email': email.trim().toLowerCase(),
    });
  }

  @override
  Future<void> accept(AuthSession session, String id) async {
    await _call<String>(session, 'accept_partner_invitation', {
      'invitation_id': id,
    });
  }

  @override
  Future<void> decline(AuthSession session, String id) =>
      _call<void>(session, 'decline_partner_invitation', {'invitation_id': id});

  @override
  Future<void> revoke(AuthSession session, String id) =>
      _call<void>(session, 'revoke_partner_invitation', {'invitation_id': id});
}
