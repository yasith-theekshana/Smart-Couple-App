import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../household/household_data.dart';
import '../../couple/application/supabase_workspace_providers.dart';
import '../../couple/presentation/leave_workspace_button.dart';

const accountDeletionEnabled = bool.fromEnvironment(
  'ENABLE_ACCOUNT_DELETION',
  defaultValue: true,
);

class AccountRemoval extends ConsumerWidget {
  const AccountRemoval({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(householdClientProvider);
    if (!accountDeletionEnabled || client == null) {
      return const SizedBox.shrink();
    }
    final workspace = ref.watch(supabaseWorkspaceProvider);
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: AppColors.dangerText,
      side: const BorderSide(color: AppColors.danger),
    );
    if (workspace.asData?.value case final activeWorkspace?) {
      if (activeWorkspace.createdBy != client.auth.currentUser?.id) {
        return const SizedBox.shrink();
      }
      return workspaceDepartureEnabled
          ? OutlinedButton(
              style: buttonStyle,
              onPressed: () =>
                  _choose(context, ref, client, activeWorkspace.id),
              child: Text(context.strings.accountDelete),
            )
          : AppCard(child: Text(context.strings.accountLeaveFirst));
    }
    return OutlinedButton(
      style: buttonStyle,
      onPressed: workspace.isLoading || workspace.hasError
          ? null
          : () => showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => _AccountRemovalDialog(client: client),
            ),
      child: Text(context.strings.accountDelete),
    );
  }

  Future<void> _choose(
    BuildContext context,
    WidgetRef ref,
    SupabaseClient client,
    String workspaceId,
  ) async {
    final s = context.strings;
    final caller = client.auth.currentUser?.id;
    final choice = await showDialog<_DeletionChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        shape: AppTheme.destructiveDialogShape,
        titleTextStyle: AppTypography.heading(20, AppColors.dangerText),
        contentTextStyle: AppTypography.body(13, AppColors.dangerText),
        title: Text(s.accountDeletionChoose),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _DeletionChoice.workspace),
            child: Text(s.accountDeleteWorkspaceOnly),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _DeletionChoice.account),
            child: Text(s.accountDeleteOnly),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _DeletionChoice.both),
            child: Text(s.accountDeleteBoth),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
        ],
      ),
    );
    if (!context.mounted ||
        caller == null ||
        client.auth.currentUser?.id != caller) {
      return;
    }
    switch (choice) {
      case _DeletionChoice.workspace:
      case _DeletionChoice.account:
        await confirmWorkspaceDeparture(
          context,
          ref,
          workspaceId: workspaceId,
          delete: choice == _DeletionChoice.workspace,
          leaveBeforeAccountDeletion: choice == _DeletionChoice.account,
        );
      case _DeletionChoice.both:
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) =>
              _AccountRemovalDialog(client: client, workspaceId: workspaceId),
        );
      case null:
        return;
    }
  }
}

enum _DeletionChoice { workspace, account, both }

class _AccountRemovalDialog extends StatefulWidget {
  const _AccountRemovalDialog({required this.client, this.workspaceId});
  final SupabaseClient client;
  final String? workspaceId;

  @override
  State<_AccountRemovalDialog> createState() => _AccountRemovalDialogState();
}

class _AccountRemovalDialogState extends State<_AccountRemovalDialog> {
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _error = false;
  bool _workspaceBlocked = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_busy || !_form.currentState!.validate()) return;
    final caller = widget.client.auth.currentUser?.id;
    if (caller == null) return;
    final password = _password.text;
    _password.clear();
    setState(() {
      _busy = true;
      _error = false;
      _workspaceBlocked = false;
    });
    try {
      final response = await widget.client.functions.invoke(
        'delete-account',
        body: {'password': password, 'workspace_id': ?widget.workspaceId},
      );
      if (response.data is! Map ||
          (response.data as Map)['code'] != 'account_deleted') {
        throw StateError('Account deletion failed');
      }
      if (mounted) Navigator.pop(context);
      if (widget.client.auth.currentUser?.id == caller) {
        await widget.client.auth.signOut(scope: SignOutScope.local);
      }
    } on FunctionException catch (error) {
      if (mounted) {
        setState(() {
          _workspaceBlocked = error.status == 409 && widget.workspaceId == null;
          _error = !_workspaceBlocked;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final combined = widget.workspaceId != null;
    final title = combined ? s.accountDeleteBoth : s.accountDelete;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        shape: AppTheme.destructiveDialogShape,
        titleTextStyle: AppTypography.heading(20, AppColors.dangerText),
        contentTextStyle: AppTypography.body(13, AppColors.dangerText),
        title: Text(title),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                combined ? s.accountDeleteBothWarning : s.accountDeleteWarning,
              ),
              TextFormField(
                controller: _password,
                obscureText: true,
                enabled: !_busy,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(labelText: s.password),
                validator: (value) => requiredText(context, value),
              ),
              if (_error) Text(s.accountDeleteFailed),
              if (_workspaceBlocked) Text(s.accountLeaveFirst),
              if (_busy) const AppLoadingIndicator(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.dangerText),
            onPressed: _busy ? null : _delete,
            child: Text(title),
          ),
        ],
      ),
    );
  }
}
