import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

  Future<void> _leave() async {
    if (_busy) return;
    final scope = ref.read(householdScopeProvider);
    final client = ref.read(householdClientProvider);
    if (scope == null || client == null) return;
    final s = context.strings;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.workspaceLeave),
        content: Text(s.workspaceLeaveWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.workspaceLeave),
          ),
        ],
      ),
    );
    if (!mounted ||
        accepted != true ||
        ref.read(householdScopeProvider)?.session.uid != scope.session.uid) {
      return;
    }
    final router = GoRouter.of(context);
    setState(() => _busy = true);
    try {
      await client.rpc<bool>(
        'leave_workspace',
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
      router.go('/workspace');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.workspaceLeaveFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _busy ? null : _leave,
    child: Text(context.strings.workspaceLeave),
  );
}
