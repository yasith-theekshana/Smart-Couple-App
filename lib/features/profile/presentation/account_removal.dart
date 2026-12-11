import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/design_system.dart';
import '../../household/household_data.dart';
import '../../couple/application/supabase_workspace_providers.dart';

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
    if (workspace.asData?.value case final activeWorkspace?) {
      return activeWorkspace.createdBy == client.auth.currentUser?.id
          ? AppCard(child: Text(context.strings.accountLeaveFirst))
          : const SizedBox.shrink();
    }
    return TextButton(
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
}

class _AccountRemovalDialog extends StatefulWidget {
  const _AccountRemovalDialog({required this.client});
  final SupabaseClient client;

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
        body: {'password': password},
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
          _workspaceBlocked = error.status == 409;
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
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(s.accountDelete),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.accountDeleteWarning),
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
            onPressed: _busy ? null : _delete,
            child: Text(s.accountDelete),
          ),
        ],
      ),
    );
  }
}
