import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../administration/mobile_content.dart';
import '../../household/household_data.dart';
import '../application/partner_invitation_providers.dart';
import '../application/supabase_workspace_providers.dart';
import '../data/partner_invitation_repository.dart';

bool _isAccountDeletionNotice(Object? event) =>
    event == 'account_deleted' || event == 'workspace_and_account_deleted';

bool _isDeletionNotice(Object? event) =>
    event == 'deleted' || _isAccountDeletionNotice(event);

class WorkspaceDepartureNotice extends ConsumerWidget {
  const WorkspaceDepartureNotice({this.highlight = false, super.key});

  final bool highlight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(householdScopeProvider);
    if (scope == null || scope.workspace.hasPartner) {
      return const SizedBox.shrink();
    }
    final activity = ref.watch(workspaceActivityProvider).asData?.value;
    final notices = (activity?['notices'] as List?) ?? const [];
    final departureRecorded = notices.any(
      (row) =>
          row['event'] == 'left' &&
          row['workspace_name'] == scope.workspace.name,
    );
    final previousInvites = ref
        .watch(outgoingInvitationsProvider)
        .asData
        ?.value;
    final hadPartner =
        previousInvites?.any(
          (invite) => invite.status == PartnerInvitationStatus.accepted,
        ) ??
        false;
    if (!departureRecorded && !hadPartner) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Row(
          children: [
            Icon(
              Icons.person_remove_outlined,
              color: highlight ? AppColors.dangerText : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                context.strings.workspacePartnerLeft(scope.workspace.name),
                style: highlight
                    ? const TextStyle(color: AppColors.dangerText)
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkspaceNotificationButton extends ConsumerWidget {
  const WorkspaceNotificationButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final data = ref.watch(workspaceActivityProvider).asData?.value;
    final notices = (data?['notices'] as List?) ?? const [];
    final returns = (data?['returns'] as List?) ?? const [];
    final uid = ref.watch(invitationSessionProvider.select((s) => s?.uid));
    final announcements = uid == null
        ? null
        : ref.watch(mobileAnnouncementsProvider(uid)).asData?.value;
    final readAnnouncements = uid == null
        ? const <String>{}
        : ref.watch(readAnnouncementsProvider(uid));
    final unreadAnnouncements = announcements?.where(
      (row) => !readAnnouncements.contains(row['id']),
    );
    final readNotices = uid == null
        ? const <String>{}
        : ref.watch(readWorkspaceNoticesProvider(uid));
    final count =
        notices.where((notice) => !readNotices.contains(notice['id'])).length +
        returns.where((row) => row['incoming'] == true).length +
        (unreadAnnouncements?.length ?? 0);
    return IconButton(
      tooltip: s.workspaceNotifications,
      icon: Badge.count(
        count: count,
        isLabelVisible: count > 0,
        child: Icon(
          Icons.notifications_none_outlined,
          semanticLabel: s.workspaceNotifications,
        ),
      ),
      onPressed: () {
        ref.invalidate(workspaceActivityProvider);
        if (uid != null) ref.invalidate(mobileAnnouncementsProvider(uid));
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (context) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SafeArea(
              top: false,
              child: FractionallySizedBox(
                heightFactor: 0.75,
                child: ListView(
                  children: [
                    Text(
                      s.workspaceNotifications,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    const WorkspaceActivity(inSheet: true),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class WorkspaceActivity extends ConsumerStatefulWidget {
  const WorkspaceActivity({this.inSheet = false, super.key}) : _home = false;

  const WorkspaceActivity.home({super.key}) : inSheet = false, _home = true;

  final bool inSheet;
  final bool _home;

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
    final uid = widget.inSheet
        ? ref.watch(invitationSessionProvider.select((s) => s?.uid))
        : null;
    final announcementState = uid == null
        ? null
        : ref.watch(mobileAnnouncementsProvider(uid));
    final announcements = announcementState?.asData?.value ?? const [];
    final readNotices = uid == null
        ? const <String>{}
        : ref.watch(readWorkspaceNoticesProvider(uid));
    final data = activity.asData?.value;
    final workspaceNotices = (data?['notices'] as List?) ?? const [];
    final notices = workspaceNotices.where((notice) {
      final event = notice['event'];
      if (widget._home) return event == 'deleted';
      return widget.inSheet || !_isAccountDeletionNotice(event);
    });
    final returns = widget._home
        ? const []
        : (data?['returns'] as List?) ?? const [];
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
        'account_deleted' => s.workspacePartnerAccountDeleted(name),
        'workspace_and_account_deleted' =>
          s.workspacePartnerWorkspaceAndAccountDeleted(name),
        'approved' => s.workspaceReturnApproved(name),
        _ => s.workspaceReturnDeclined(name),
      };
    }

    final hasRows =
        notices.isNotEmpty || returns.isNotEmpty || announcements.isNotEmpty;
    final loading = activity.isLoading || announcementState?.isLoading == true;
    final failed =
        !widget._home &&
        (activity.hasError || announcementState?.hasError == true);
    if (!hasRows && loading && widget.inSheet) {
      return const AppLoadingIndicator();
    }

    if (!hasRows && !failed) {
      if (!widget.inSheet) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            const Icon(Icons.notifications_none_outlined, size: 36),
            const SizedBox(height: 12),
            Text(s.workspaceNotificationsEmpty, textAlign: TextAlign.center),
          ],
        ),
      );
    }

    final entries = <Widget>[
      if (failed)
        ListTile(
          leading: const Icon(Icons.notifications_none),
          title: Text(s.workspaceActivityLoadFailed),
          trailing: IconButton(
            tooltip: s.authRetry,
            icon: const Icon(Icons.refresh),
            onPressed: () {
              if (activity.hasError) {
                ref.invalidate(workspaceActivityProvider);
              }
              if (uid != null && announcementState?.hasError == true) {
                ref.invalidate(mobileAnnouncementsProvider(uid));
              }
            },
          ),
        ),
      if (uid != null)
        for (final announcement in announcements)
          MobileAnnouncementNotice(uid: uid, row: announcement),
      for (final notice in notices)
        ListTile(
          leading: _isAccountDeletionNotice(notice['event'])
              ? Icon(
                  readNotices.contains(notice['id'])
                      ? Icons.drafts_outlined
                      : Icons.mail_outline,
                )
              : null,
          title: Text(
            message(notice),
            style: _isDeletionNotice(notice['event'])
                ? const TextStyle(color: AppColors.dangerText)
                : null,
          ),
          subtitle: Text(noticeTime(notice)),
          onTap: uid != null && _isAccountDeletionNotice(notice['event'])
              ? () {
                  ref
                      .read(readWorkspaceNoticesProvider(uid).notifier)
                      .markRead(notice['id'] as String);
                  showAppSheet<void>(
                    context: context,
                    builder: (_) => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          message(notice),
                          style: AppTypography.heading(
                            20,
                            AppColors.dangerText,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(noticeTime(notice)),
                        AppSheetCancel(label: s.close),
                      ],
                    ),
                  );
                }
              : null,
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
          leading: Icon(
            row['requested'] == true && row['incoming'] != true
                ? Icons.schedule
                : Icons.person_add_alt_1_outlined,
            color: AppColors.navy,
          ),
          title: Text(
            row['incoming'] == true
                ? s.workspaceReturnFrom(row['partner_name'] as String)
                : row['workspace_name'] as String,
          ),
          subtitle: Wrap(
            children: [
              if (row['incoming'] == true)
                Wrap(
                  spacing: 8,
                  children: [
                    _returnButton(row, 'approve', s.workspaceApproveReturn),
                    _returnButton(row, 'decline', s.workspaceDeclineReturn),
                  ],
                )
              else if (row['requested'] == true)
                Text(
                  s.workspaceReturnPending,
                  style: AppTypography.body(12, AppColors.muted),
                )
              else
                _returnButton(row, 'request', s.workspaceRequestReturn),
            ],
          ),
        ),
    ];
    final card = AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < entries.length; index++) ...[
              if (index > 0)
                const Divider(height: 12, thickness: 1, color: AppColors.line),
              entries[index],
            ],
          ],
        ),
      ),
    );
    return !widget.inSheet
        ? Padding(padding: const EdgeInsets.only(bottom: 12), child: card)
        : card;
  }

  Widget _returnButton(Map row, String action, String label) => TextButton(
    style: action == 'decline'
        ? TextButton.styleFrom(foregroundColor: AppColors.dangerText)
        : null,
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
