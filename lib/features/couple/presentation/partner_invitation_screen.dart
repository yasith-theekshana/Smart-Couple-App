import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../household/household_data.dart' show householdRealtimeProvider;
import '../application/partner_invitation_providers.dart';
import '../application/supabase_workspace_providers.dart';
import '../data/partner_invitation_repository.dart';
import 'leave_workspace_button.dart' show workspaceDepartureEnabled;
import 'workspace_activity.dart'
    show WorkspaceDepartureNotice, WorkspaceNotificationButton;

class PartnerInvitationScreen extends ConsumerStatefulWidget {
  const PartnerInvitationScreen({required this.outgoing, super.key});
  final bool outgoing;

  @override
  ConsumerState<PartnerInvitationScreen> createState() =>
      _PartnerInvitationScreenState();
}

class _PartnerInvitationScreenState
    extends ConsumerState<PartnerInvitationScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  Object? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _perform(
    Future<void> Function(PartnerInvitationRepository repo) operation, {
    bool accepting = false,
  }) async {
    if (_busy) return;
    final session = ref.read(invitationSessionProvider);
    if (session == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation(ref.read(partnerInvitationRepositoryProvider));
      if (!mounted || ref.read(invitationSessionProvider)?.uid != session.uid) {
        return;
      }
      if (accepting) ref.invalidate(supabaseWorkspaceProvider);
      ref.invalidate(incomingInvitationsProvider);
      ref.invalidate(outgoingInvitationsProvider);
      if (widget.outgoing) _email.clear();
    } catch (error) {
      if (mounted && ref.read(invitationSessionProvider)?.uid == session.uid) {
        setState(() => _error = error);
        if (error is PostgrestException &&
            const {'P0702', 'P0703', 'P0704', '23505'}.contains(error.code)) {
          ref.invalidate(incomingInvitationsProvider);
          ref.invalidate(outgoingInvitationsProvider);
          if (error.code == 'P0702' || error.code == 'P0704') {
            ref.invalidate(supabaseWorkspaceProvider);
          }
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    if (widget.outgoing) ref.watch(householdRealtimeProvider);
    final session = ref.watch(invitationSessionProvider);
    final workspace = ref.watch(supabaseWorkspaceProvider).asData?.value;
    final provider = widget.outgoing
        ? outgoingInvitationsProvider
        : incomingInvitationsProvider;
    final state = ref.watch(provider);
    final invitations = state.asData?.value ?? const <PartnerInvitation>[];
    final invitingWorkspace =
        widget.outgoing &&
            session != null &&
            workspace != null &&
            workspace.isCreator(session.uid) &&
            !workspace.hasPartner
        ? workspace
        : null;
    final hasPending = invitations.any(
      (invitation) => invitation.status == PartnerInvitationStatus.pending,
    );
    final invitedEmails = <String?>{};
    final inviteAgainIds = {
      for (final invitation in invitations)
        if (invitation.status == PartnerInvitationStatus.accepted &&
            invitation.email != null &&
            invitedEmails.add(invitation.email))
          invitation.id,
      for (final invitation in invitations)
        if (invitation.status != PartnerInvitationStatus.pending &&
            invitation.email != null &&
            invitedEmails.add(invitation.email))
          invitation.id,
    };
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: widget.outgoing ? s.invitePartner : s.invitationIncoming,
            action:
                !widget.outgoing && session != null && workspaceDepartureEnabled
                ? const WorkspaceNotificationButton()
                : null,
            onBack: () => context.go('/workspace'),
          ),
          if (invitingWorkspace != null)
            const WorkspaceDepartureNotice(highlight: true),
          if (session == null || (state.isLoading && !state.hasValue))
            const AppLoadingIndicator(),
          if (invitingWorkspace != null && hasPending)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(s.invitationSinglePending),
            ),
          if (session != null &&
              invitingWorkspace != null &&
              state.hasValue &&
              !hasPending)
            AppCard(
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(s.invitationInAppHelp),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: s.partnerEmail,
                      controller: _email,
                      enabled: !_busy,
                      keyboard: TextInputType.emailAddress,
                      validator: (value) {
                        final email = (value ?? '').trim().toLowerCase();
                        if (email == session.email.trim().toLowerCase()) {
                          return s.invalidPartner;
                        }
                        return email.length > 254
                            ? s.authInvalidEmail
                            : emailError(context, value);
                      },
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      s.sendInvite,
                      onPressed: _busy
                          ? null
                          : () {
                              if (!_form.currentState!.validate()) return;
                              FocusScope.of(context).unfocus();
                              _perform(
                                (repo) => repo.create(
                                  session,
                                  invitingWorkspace.id,
                                  _email.text,
                                ),
                              );
                            },
                    ),
                  ],
                ),
              ),
            ),
          if (_error != null)
            Semantics(
              liveRegion: true,
              child: Text(_message(context, _error!)),
            ),
          if (state.hasError && !state.isLoading)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_message(context, state.error!)),
                  AppButton(
                    s.authRetry,
                    onPressed: () => ref.invalidate(provider),
                  ),
                ],
              ),
            ),
          if (state.hasValue && invitations.isEmpty)
            Text(
              widget.outgoing ? s.invitationNoOutgoing : s.invitationNoIncoming,
            ),
          if (_busy) const AppLoadingIndicator(),
          if (session != null)
            for (final invitation in invitations)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        (widget.outgoing
                                ? invitation.email
                                : invitation.workspaceName) ??
                            '',
                        style: AppTypography.heading(18),
                      ),
                      if (invitation.inviterName case final name?) ...[
                        const SizedBox(height: 4),
                        Text(name),
                      ],
                      const SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _InvitationStatusBadge(
                          status: invitation.status,
                          left:
                              invitingWorkspace != null &&
                              invitation.status ==
                                  PartnerInvitationStatus.accepted,
                        ),
                      ),
                      if (invitingWorkspace != null &&
                          !hasPending &&
                          inviteAgainIds.contains(invitation.id)) ...[
                        const SizedBox(height: 16),
                        AppButton(
                          s.invitePartnerAgain,
                          onPressed: _busy
                              ? null
                              : () => _perform(
                                  (repo) => repo.create(
                                    session,
                                    invitingWorkspace.id,
                                    invitation.email!,
                                  ),
                                ),
                        ),
                      ],
                      if (invitation.status ==
                          PartnerInvitationStatus.pending) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${s.invitationExpires}: '
                          '${MaterialLocalizations.of(context).formatMediumDate(invitation.expiresAt.toLocal())} '
                          '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(invitation.expiresAt.toLocal()))}',
                        ),
                        if (widget.outgoing)
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.dangerText,
                            ),
                            onPressed: _busy
                                ? null
                                : () => _perform(
                                    (repo) =>
                                        repo.revoke(session, invitation.id),
                                  ),
                            child: Text(s.invitationRevoke),
                          )
                        else ...[
                          const SizedBox(height: 16),
                          AppButton(
                            s.accept,
                            onPressed: _busy
                                ? null
                                : () => _perform(
                                    (repo) =>
                                        repo.accept(session, invitation.id),
                                    accepting: true,
                                  ),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.dangerText,
                            ),
                            onPressed: _busy
                                ? null
                                : () => _perform(
                                    (repo) =>
                                        repo.decline(session, invitation.id),
                                  ),
                            child: Text(s.decline),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
          if (!state.isLoading)
            TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      if (widget.outgoing) {
                        ref.invalidate(supabaseWorkspaceProvider);
                      }
                      ref.invalidate(provider);
                    },
              child: Text(s.invitationCheck),
            ),
          TextButton(
            onPressed: () => context.go('/account/profile'),
            child: Text(s.accountSettings),
          ),
        ],
      ),
    );
  }
}

class _InvitationStatusBadge extends StatelessWidget {
  const _InvitationStatusBadge({required this.status, required this.left});

  final PartnerInvitationStatus status;
  final bool left;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final label = switch (status) {
      PartnerInvitationStatus.pending => s.invitationPendingStatus,
      PartnerInvitationStatus.accepted =>
        left ? s.invitationLeftStatus : s.invitationAcceptedStatus,
      PartnerInvitationStatus.declined => s.invitationDeclinedStatus,
      PartnerInvitationStatus.revoked => s.invitationRevokedStatus,
      PartnerInvitationStatus.expired => s.invitationExpiredStatus,
    };
    final color = switch (status) {
      PartnerInvitationStatus.pending => AppColors.navy,
      PartnerInvitationStatus.accepted when !left => AppColors.navy,
      _ => AppColors.dangerText,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(label, style: TextStyle(color: color)),
      ),
    );
  }
}

String _message(BuildContext context, Object error) {
  final s = context.strings;
  return switch (error is PostgrestException ? error.code : null) {
    '23505' => s.invitationSinglePending,
    '22023' || 'P0701' => s.invalidPartner,
    'P0702' || 'P0703' || 'P0704' || '42501' => s.invitationNoLongerAvailable,
    'PGRST202' => s.partnerInvitationsUnavailable,
    _ => s.invitationFailure,
  };
}
