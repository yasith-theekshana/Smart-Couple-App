import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../authentication/application/auth_repository.dart';
import '../../household/household_data.dart' show workspaceActivityProvider;
import '../../profile/application/supabase_profile_providers.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../profile/presentation/account_screens.dart';
import '../application/supabase_workspace_providers.dart';
import '../application/partner_invitation_providers.dart';
import '../application/workspace_photo_provider.dart';
import '../data/couple_workspace.dart';
import '../data/supabase_workspace_repository.dart';
import 'leave_workspace_button.dart' show workspaceDepartureEnabled;
import 'workspace_activity.dart';

class PrivateWorkspaceScreen extends ConsumerWidget {
  const PrivateWorkspaceScreen({this.settings = false, super.key});

  final bool settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final profileState = ref.watch(supabaseProfileProvider);
    final candidate = profileState.asData?.value;
    final session = ref.watch(authSessionProvider).asData?.value;
    final profile = session?.verified == true && session?.uid == candidate?.uid
        ? candidate
        : null;
    final workspaceState = ref.watch(supabaseWorkspaceProvider);
    final workspace = workspaceState.asData?.value;
    final id = workspace?.id;
    final loaded =
        profile != null &&
        id != null &&
        workspace?.id == id &&
        workspace!.hasMember(profile.uid);
    final checkingInvitations =
        id == null && ref.watch(incomingInvitationsProvider).isLoading;
    final partnerName = loaded && workspace.hasPartner
        ? ref.watch(connectedPartnerNameProvider)
        : null;
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: settings ? s.workspaceSettings : s.workspace,
            back: settings || loaded,
            action: profile != null && !loaded && workspaceDepartureEnabled
                ? const WorkspaceNotificationButton()
                : null,
            onBack: () => context.go(settings ? '/workspace' : '/'),
          ),
          if (profile != null && workspaceDepartureEnabled)
            const WorkspaceActivity(),
          if (profileState.hasError && !profileState.isLoading)
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(s.profileFailure),
                  AppButton(
                    s.authRetry,
                    onPressed: () => ref.invalidate(supabaseProfileProvider),
                  ),
                  const AccountSignOutButton(),
                ],
              ),
            )
          else if (profile == null ||
              workspaceState.isLoading ||
              checkingInvitations)
            const AppLoadingIndicator()
          else if (id == null && !workspaceState.hasError)
            _WorkspaceForm(key: ValueKey(profile.uid), uid: profile.uid)
          else if (workspaceState.hasError ||
              (!workspaceState.isLoading && !loaded))
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    workspaceState.hasError
                        ? _workspaceError(context, workspaceState.error!)
                        : s.privateWorkspaceUnavailable,
                  ),
                  AppButton(
                    s.authRetry,
                    onPressed: () => ref.invalidate(supabaseWorkspaceProvider),
                  ),
                  const _ProfileLink(),
                  const AccountSignOutButton(),
                ],
              ),
            )
          else if (!loaded)
            const AppLoadingIndicator()
          else if (settings)
            _WorkspaceForm(
              key: ValueKey(workspace.id),
              uid: profile.uid,
              workspace: workspace,
              photoOnly: !workspace.isCreator(profile.uid),
            )
          else
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const CoupleAvatar(size: 56),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              workspace.name,
                              style: AppTypography.heading(24),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              workspace.isCreator(profile.uid)
                                  ? s.privateCreator
                                  : s.privateMember,
                              style: AppTypography.body(12, AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: s.workspaceRefresh,
                        icon: const Icon(Icons.refresh),
                        onPressed: () {
                          ref.invalidate(supabaseWorkspaceProvider);
                          ref.invalidate(connectedPartnerNameProvider);
                          ref.invalidate(workspacePhotoProvider);
                          ref.invalidate(workspaceActivityProvider);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _WorkspaceField(s.username, profile.username),
                      ),
                      if (partnerName?.asData?.value case final name?)
                        Expanded(child: _WorkspaceField(s.partner, name)),
                    ],
                  ),
                  if (partnerName?.hasError == true)
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(connectedPartnerNameProvider),
                      child: Text(s.authRetry),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: _WorkspaceField(
                          s.privateCurrency,
                          workspace.currency,
                        ),
                      ),
                      Expanded(
                        child: _WorkspaceField(
                          s.privateMembers,
                          '${workspace.memberCount} / 2',
                        ),
                      ),
                    ],
                  ),
                  if (!workspace.hasPartner) ...[
                    const SizedBox(height: 12),
                    if (workspace.isCreator(profile.uid))
                      AppButton(
                        s.invitePartner,
                        onPressed: () => context.go('/workspace/invite'),
                      ),
                  ],
                  const Divider(height: 24),
                  Material(
                    type: MaterialType.transparency,
                    child: Column(
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.settings_outlined),
                          title: Text(s.workspaceSettings),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.go('/workspace/settings'),
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.person_outline),
                          title: Text(s.accountSettings),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.go('/account/profile'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WorkspaceField extends StatelessWidget {
  const _WorkspaceField(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppLabel(label, color: AppColors.muted),
        Text(value),
      ],
    ),
  );
}

class _ProfileLink extends StatelessWidget {
  const _ProfileLink();

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => context.go('/account/profile'),
    child: Text(context.strings.accountSettings),
  );
}

class _WorkspaceForm extends ConsumerStatefulWidget {
  const _WorkspaceForm({
    required this.uid,
    this.workspace,
    this.photoOnly = false,
    super.key,
  });

  final String uid;
  final CoupleWorkspace? workspace;
  final bool photoOnly;

  @override
  ConsumerState<_WorkspaceForm> createState() => _WorkspaceFormState();
}

class _WorkspaceFormState extends ConsumerState<_WorkspaceForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.workspace?.name);
  late String _currency = widget.workspace?.currency ?? 'EUR';
  bool _saving = false;
  bool _photoBusy = false;
  Uint8List? _photo;
  String? _photoError;
  Object? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_saving || _photoBusy) return;
    final s = context.strings;
    setState(() {
      _photoBusy = true;
      _photoError = null;
    });
    String? error;
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 640,
        maxHeight: 640,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      if (await file.length() > maxWorkspacePhotoBytes) {
        error = s.workspacePhotoTooLarge;
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > maxWorkspacePhotoBytes) {
        error = s.workspacePhotoTooLarge;
        return;
      }
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
      codec.dispose();
      if (mounted) setState(() => _photo = bytes);
    } catch (_) {
      error = s.workspacePhotoError;
    } finally {
      if (mounted) {
        setState(() {
          _photoBusy = false;
          _photoError = error;
        });
      }
    }
  }

  Future<void> _submit() async {
    if (_saving ||
        _photoBusy ||
        (widget.photoOnly && _photo == null) ||
        !_form.currentState!.validate()) {
      return;
    }
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final photoErrorMessage = context.strings.workspacePhotoSaveLater;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final workspace = widget.workspace;
      final photo = _photo;
      final uid = widget.uid;
      if (widget.photoOnly) {
        final session = ref.read(authSessionProvider).asData?.value;
        if (session == null || session.uid != uid) {
          throw StateError('Workspace session changed');
        }
        await ref
            .read(supabaseWorkspaceRepositoryProvider)
            .savePhoto(session, workspace!.id, photo!);
        if (mounted) ref.invalidate(workspacePhotoProvider);
      } else {
        await ref
            .read(supabaseWorkspaceProvider.notifier)
            .save(
              uid,
              workspace,
              _name.text,
              _currency,
              photo: photo,
              onOptionalPhotoFailure: () {
                if (messenger.mounted) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(photoErrorMessage)),
                  );
                }
              },
            );
      }
      if (workspace == null) {
        // The workspace provider can replace this form before save returns.
        if (router.state.uri.path == '/workspace') router.go('/');
      } else if (mounted) {
        context.go('/workspace');
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmRemovePhoto() async {
    final s = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.removePhoto),
        content: Text(s.workspacePhotoRemoveConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.removePhoto),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) await _removePhoto();
  }

  Future<void> _removePhoto() async {
    final session = ref.read(authSessionProvider).asData?.value;
    final workspace = widget.workspace;
    if (session?.uid != widget.uid || workspace == null) return;
    final message = context.strings.workspacePhotoError;
    setState(() {
      _photoBusy = true;
      _photoError = null;
    });
    try {
      await ref
          .read(supabaseWorkspaceRepositoryProvider)
          .removePhoto(session!, workspace.id);
      if (!mounted) return;
      ref.invalidate(workspacePhotoProvider);
      setState(() => _photo = null);
    } catch (_) {
      if (mounted) setState(() => _photoError = message);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final busy = _saving;
    final canChoosePhoto = ref.watch(workspacePhotoClientProvider) != null;
    final savedPhoto = canChoosePhoto && widget.workspace != null
        ? ref.watch(workspacePhotoProvider)
        : null;
    final photo = _photo ?? savedPhoto?.asData?.value;
    return AppCard(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.workspace == null)
              Text(s.createWorkspace, style: AppTypography.heading(20))
            else if (widget.photoOnly) ...[
              Text(widget.workspace!.name, style: AppTypography.heading(22)),
              const SizedBox(height: 12),
            ],
            if (canChoosePhoto) ...[
              if (widget.workspace == null) const SizedBox(height: 12),
              Row(
                children: [
                  if (_photo == null)
                    const CoupleAvatar(size: 64)
                  else
                    ClipOval(
                      child: Image.memory(
                        _photo!,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      s.workspacePhoto,
                      style: AppTypography.body(14),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: photo != null
                        ? s.choosePhoto
                        : widget.workspace == null
                        ? s.workspacePhotoAddOptional
                        : s.workspacePhotoAdd,
                    onPressed: busy || _photoBusy ? null : _pickPhoto,
                    icon: Icon(
                      photo != null
                          ? Icons.edit_outlined
                          : Icons.add_a_photo_outlined,
                    ),
                  ),
                  if (savedPhoto?.asData?.value != null) ...[
                    const SizedBox(width: 4),
                    IconButton.outlined(
                      tooltip: s.removePhoto,
                      onPressed: busy || _photoBusy
                          ? null
                          : _confirmRemovePhoto,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppColors.danger,
                      ),
                    ),
                  ],
                ],
              ),
              if (_photoBusy) const AppLoadingIndicator(),
              if (_photoError case final error?)
                Semantics(liveRegion: true, child: Text(error))
              else if (savedPhoto?.hasError == true && _photo == null)
                TextButton(
                  onPressed: () => ref.invalidate(workspacePhotoProvider),
                  child: Text(s.workspacePhotoLoadRetry),
                ),
              const SizedBox(height: 16),
            ],
            if (!widget.photoOnly)
              AppTextField(
                label: s.privateWorkspaceName,
                controller: _name,
                enabled: !busy,
                validator: (value) {
                  return normalizeSupabaseWorkspaceName(value ?? '') == null
                      ? s.privateWorkspaceNameInvalid
                      : null;
                },
              ),
            const SizedBox(height: 12),
            if (widget.workspace == null)
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: InputDecoration(labelText: s.privateCurrency),
                items: [
                  for (final currency in workspaceCurrencies)
                    DropdownMenuItem(value: currency, child: Text(currency)),
                ],
                validator: (value) => workspaceCurrencies.contains(value)
                    ? null
                    : s.privateCurrencyInvalid,
                onChanged: busy
                    ? null
                    : (value) => setState(() => _currency = value!),
              ),
            const SizedBox(height: 12),
            AppButton(
              widget.workspace == null
                  ? s.privateCreateWorkspace
                  : s.profileSaveChanges,
              onPressed:
                  busy || _photoBusy || (widget.photoOnly && _photo == null)
                  ? null
                  : _submit,
            ),
            if (busy) const AppLoadingIndicator(),
            if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(_workspaceError(context, error)),
              ),
            if (widget.workspace != null)
              TextButton(
                onPressed: busy ? null : () => context.go('/workspace'),
                child: Text(s.cancel),
              )
            else if (!busy) ...[
              TextButton(
                onPressed: () => context.go('/workspace/join'),
                child: Text(s.joinPartner),
              ),
              const _ProfileLink(),
            ],
            AccountSignOutButton(disabled: _saving),
          ],
        ),
      ),
    );
  }
}

String _workspaceError(BuildContext context, Object error) {
  final s = context.strings;
  final code = switch (error) {
    PostgrestException(:final code) => code,
    _ => null,
  };
  return switch (code) {
    '42501' => s.privateWorkspacePermission,
    'PGRST202' => s.workspaceEditingUnavailable,
    'unavailable' ||
    'deadline-exceeded' ||
    'network-request-failed' => s.authNetwork,
    _ => s.privateWorkspaceFailure,
  };
}
