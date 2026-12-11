import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../household/household_data.dart';
import '../application/partner_invitation_providers.dart';
import '../application/supabase_workspace_providers.dart';

const workspaceDepartureEnabled = bool.fromEnvironment(
  'ENABLE_WORKSPACE_DEPARTURE',
  defaultValue: true,
);

class LeaveWorkspaceButton extends ConsumerStatefulWidget {
  const LeaveWorkspaceButton({super.key});

  @override
  ConsumerState<LeaveWorkspaceButton> createState() =>
      _LeaveWorkspaceButtonState();
}

class _LeaveWorkspaceButtonState extends ConsumerState<LeaveWorkspaceButton> {
  bool _busy = false;

  Future<void> _depart({required bool delete}) async {
    if (_busy) return;
    final scope = ref.read(householdScopeProvider);
    final client = ref.read(householdClientProvider);
    if (scope == null || client == null) return;
    if (delete && !scope.workspace.isCreator(scope.session.uid)) return;
    final s = context.strings;
    final label = delete ? s.workspaceDelete : s.workspaceLeave;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label),
        content: Text(
          delete ? s.workspaceDeleteWarning : s.workspaceLeaveWarning,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (!mounted ||
        accepted != true ||
        ref.read(householdScopeProvider)?.session.uid != scope.session.uid ||
        ref.read(householdScopeProvider)?.workspace.id != scope.workspace.id) {
      return;
    }
    setState(() => _busy = true);
    try {
      await client.rpc<bool>(
        delete ? 'delete_workspace' : 'leave_workspace',
        params: {'workspace_id': scope.workspace.id},
      );
      if (!mounted ||
          ref.read(invitationSessionProvider)?.uid != scope.session.uid) {
        return;
      }
      ref.invalidate(supabaseWorkspaceProvider);
      ref.invalidate(incomingInvitationsProvider);
      ref.invalidate(outgoingInvitationsProvider);
      ref.invalidate(connectedPartnerNameProvider);
      ref.invalidate(workspaceActivityProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              delete ? s.workspaceDeleteFailed : s.workspaceLeaveFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = ref.watch(householdScopeProvider);
    final s = context.strings;
    if (scope == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _depart(delete: false),
          icon: const Icon(Icons.logout),
          label: Text(s.workspaceLeave),
        ),
        if (scope.workspace.isCreator(scope.session.uid))
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _depart(delete: true),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.delete_outline),
            label: Text(s.workspaceDelete),
          ),
      ],
    );
  }
}
