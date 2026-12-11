import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/widgets/design_system.dart';
import '../../household/household_data.dart';
import '../application/partner_invitation_providers.dart';
import '../application/supabase_workspace_providers.dart';

class WorkspaceActivity extends ConsumerStatefulWidget {
  const WorkspaceActivity({this.summary = false, super.key});

  final bool summary;

  @override
  ConsumerState<WorkspaceActivity> createState() => _WorkspaceActivityState();
}

class _WorkspaceActivityState extends ConsumerState<WorkspaceActivity> {
  bool _busy = false;

  Future<void> _change(String rpc, Map<String, dynamic> params) async {
    final client = ref.read(householdClientProvider);
    final uid = ref.read(invitationSessionProvider)?.uid;
    if (_busy ||
        client == null ||
        uid == null ||
        client.auth.currentUser?.id != uid) {
      return;
    }
    setState(() => _busy = true);
    try {
      await client.rpc<void>(rpc, params: params);
      if (mounted &&
          ref.read(invitationSessionProvider)?.uid == uid &&
          params['action'] == 'approve') {
        ref.invalidate(supabaseWorkspaceProvider);
      }
    } catch (_) {
      if (mounted && ref.read(invitationSessionProvider)?.uid == uid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.workspaceActivityFailed)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (ref.read(invitationSessionProvider)?.uid == uid) {
          ref.invalidate(workspaceActivityProvider);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final activity = ref.watch(workspaceActivityProvider);
    final data = activity.asData?.value;
    final notices = (data?['notices'] as List?) ?? const [];
    final returns = (data?['returns'] as List?) ?? const [];
    String noticeTime(Map notice) {
      final date = DateTime.parse(notice['created_at'] as String).toLocal();
      final material = MaterialLocalizations.of(context);
      return '${material.formatMediumDate(date)} \u00b7 '
          '${material.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    }

    String message(Map notice) {
      final name = notice['workspace_name'] as String;
      return switch (notice['event']) {
        'left' => s.workspacePartnerLeft(name),
        'deleted' => s.workspacePartnerDeleted(name),
        'approved' => s.workspaceReturnApproved(name),
        _ => s.workspaceReturnDeclined(name),
      };
    }

    if (widget.summary) {
      final pending = returns.any((row) => row['incoming'] == true);
      if (notices.isEmpty && !pending) return const SizedBox.shrink();
      return TextButton(
        onPressed: () => context.go('/workspace'),
        child: Text(
          pending ? s.workspaceReturnWaiting : message(notices.first),
        ),
      );
    }

    if (activity.hasError) {
      if (activity.error case PostgrestException(code: 'PGRST202')) {
        return const SizedBox.shrink();
      }
      return ListTile(
        leading: const Icon(Icons.notifications_none),
        title: Text(s.workspaceActivityLoadFailed),
        trailing: IconButton(
          tooltip: s.authRetry,
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.invalidate(workspaceActivityProvider),
        ),
      );
    }
    if (notices.isEmpty && returns.isEmpty) return const SizedBox.shrink();

    return AppCard(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final notice in notices)
              ListTile(
                title: Text(message(notice)),
                subtitle: Text(noticeTime(notice)),
                trailing: IconButton(
                  tooltip: s.workspaceDismissNotice,
                  icon: const Icon(Icons.close),
                  onPressed: _busy
                      ? null
                      : () => _change('dismiss_workspace_notice', {
                          'notice_id': notice['id'],
                        }),
                ),
              ),
            for (final row in returns)
              ListTile(
                title: Text(
                  row['incoming'] == true
                      ? s.workspaceReturnFrom(row['partner_name'] as String)
                      : row['workspace_name'] as String,
                ),
                subtitle: Wrap(
                  children: [
                    if (row['incoming'] == true) ...[
                      _returnButton(row, 'approve', s.workspaceApproveReturn),
                      _returnButton(row, 'decline', s.workspaceDeclineReturn),
                    ] else if (row['requested'] == true)
                      Text(s.workspaceReturnPending)
                    else
                      _returnButton(row, 'request', s.workspaceRequestReturn),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _returnButton(Map row, String action, String label) => TextButton(
    onPressed: _busy
        ? null
        : () => _change('manage_workspace_return', {
            'target_workspace': row['workspace_id'],
            'partner_id': row['partner_id'],
            'action': action,
          }),
    child: Text(label),
  );
}
