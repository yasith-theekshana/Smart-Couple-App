import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/application/auth_repository.dart';
import '../../authentication/application/supabase_auth_repository.dart';
import '../../profile/application/supabase_profile_providers.dart';
import '../data/partner_invitation_repository.dart';
import 'supabase_workspace_providers.dart';

final partnerInvitationRepositoryProvider =
    Provider<PartnerInvitationRepository>(
      (ref) =>
          throw StateError('Supabase invitation repository is unavailable'),
    );

final invitationSessionProvider = Provider<AuthSession?>((ref) {
  final session = ref.watch(authSessionProvider).asData?.value;
  final stage = ref.watch(
    supabaseAuthFlowProvider.select((flow) => flow.stage),
  );
  return session?.verified == true && stage == AuthLinkStage.idle
      ? session
      : null;
});

final incomingInvitationsProvider =
    FutureProvider.autoDispose<List<PartnerInvitation>>((ref) async {
      final session = ref.watch(invitationSessionProvider);
      final profile = ref.watch(supabaseProfileProvider).asData?.value;
      final workspace = ref.watch(supabaseWorkspaceProvider).asData;
      if (session == null ||
          profile?.uid != session.uid ||
          workspace == null ||
          workspace.value != null) {
        return const [];
      }
      return ref.watch(partnerInvitationRepositoryProvider).incoming(session);
    }, retry: (_, _) => null);

final outgoingInvitationsProvider =
    FutureProvider.autoDispose<List<PartnerInvitation>>((ref) async {
      final session = ref.watch(invitationSessionProvider);
      final workspace = ref.watch(supabaseWorkspaceProvider).asData?.value;
      if (session == null ||
          workspace == null ||
          !workspace.isCreator(session.uid)) {
        return const [];
      }
      return ref
          .watch(partnerInvitationRepositoryProvider)
          .outgoing(session, workspace.id);
    }, retry: (_, _) => null);

final connectedPartnerNameProvider = FutureProvider.autoDispose<String?>((
  ref,
) async {
  final session = ref.watch(invitationSessionProvider);
  final workspace = ref.watch(supabaseWorkspaceProvider).asData?.value;
  if (session == null ||
      workspace == null ||
      !workspace.hasMember(session.uid) ||
      !workspace.hasPartner) {
    return null;
  }
  return ref
      .watch(partnerInvitationRepositoryProvider)
      .partnerName(session, workspace.id);
}, retry: (_, _) => null);
