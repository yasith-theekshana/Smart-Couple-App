import '../../administration/mobile_content.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../authentication/application/auth_controllers.dart';
import '../../authentication/application/auth_repository.dart';
import '../../authentication/application/registration_legal.dart';
import '../../authentication/application/supabase_auth_repository.dart';
import '../../administration/published_legal.dart';
import '../../couple/application/supabase_workspace_providers.dart';
import '../application/profile_providers.dart';
import '../application/supabase_profile_providers.dart';
import '../data/supabase_profile_repository.dart';
import '../data/user_profile.dart';
import 'account_removal.dart';
import 'account_screens.dart' show CoupleAvatar;
import 'profile_photo.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({this.backDestination, super.key});
  final String? backDestination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider).asData?.value;
    final usesSupabase = ref.watch(activeSupabaseAuthProvider) != null;
    final state = usesSupabase
        ? ref.watch(supabaseProfileProvider)
        : ref.watch(activeProfileProvider);
    final profile = state.asData?.value;
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: context.strings.profile,
            back: backDestination != null,
            onBack: () => context.go(backDestination ?? '/'),
          ),
          if (state.hasError && !state.isLoading)
            _ProfileStatus(error: state.error, usesSupabase: usesSupabase)
          else if (state.isLoading ||
              session == null ||
              session.uid != profile?.uid)
            state.hasValue &&
                    !state.isLoading &&
                    session?.verified == true &&
                    profile == null
                ? _ProfileStatus(usesSupabase: usesSupabase)
                : const AppLoadingIndicator()
          else
            _ProfileDetails(
              key: ValueKey(profile!.uid),
              profile: profile,
              usesSupabase: usesSupabase,
            ),
          if (usesSupabase &&
              session?.verified == true &&
              profile?.uid == session?.uid) ...[
            const SizedBox(height: 12),
            _AccountPreferences(email: session!.email),
          ],
        ],
      ),
    );
  }
}

class _AccountPreferences extends ConsumerStatefulWidget {
  const _AccountPreferences({required this.email});
  final String? email;

  @override
  ConsumerState<_AccountPreferences> createState() =>
      _AccountPreferencesState();
}

class _AccountPreferencesState extends ConsumerState<_AccountPreferences> {
  bool _sending = false;

  Future<void> _sendRecovery(String email) async {
    final s = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.accountChangePassword),
        content: Text(s.accountRecoveryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.authContinue),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final session = ref.read(authSessionProvider).asData?.value;
    if (session?.verified != true || session?.email != email) return;
    setState(() => _sending = true);
    var message = s.accountRecoverySent;
    try {
      await ref
          .read(passwordResetControllerProvider)
          .submit(email, context.languageCode);
    } catch (_) {
      message = s.accountRecoveryFailed;
    }
    if (!mounted) return;
    setState(() => _sending = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Fall through to localized feedback.
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.strings.accountLinkFailed)),
      );
    }
  }

  Uri? _https(String config) {
    final uri = Uri.tryParse(config);
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    const version = String.fromEnvironment(
      'FLUTTER_BUILD_NAME',
      defaultValue: '1.0.0',
    );
    final email = widget.email;
    final links = [
      (s.accountSupport, _https(const String.fromEnvironment('SUPPORT_URL'))),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (email != null)
                _ActionRow(
                  icon: FontAwesomeIcons.key,
                  label: s.accountChangePassword,
                  onTap: _sending ? null : () => _sendRecovery(email),
                ),
              for (final (label, kind) in [
                (s.accountPrivacy, LegalKind.privacy),
                (s.accountTerms, LegalKind.terms),
              ])
                _ActionRow(
                  icon: FontAwesomeIcons.fileLines,
                  label: label,
                  onTap: () => showPublishedLegal(context, kind.name),
                ),
              for (final (label, uri) in links)
                if (uri != null)
                  _ActionRow(
                    icon: FontAwesomeIcons.arrowUpRightFromSquare,
                    label: label,
                    onTap: () => _open(uri),
                  ),
              const PublishedSupport(),
              if (accountDeletionEnabled) const AccountRemoval(),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '${s.accountVersion} $version',
          textAlign: TextAlign.center,
          style: AppTypography.body(11, AppColors.gray400),
        ),
      ],
    );
  }
}

class _ProfileStatus extends ConsumerWidget {
  const _ProfileStatus({this.error, required this.usesSupabase});
  final Object? error;
  final bool usesSupabase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            error == null ? s.profileMissing : _profileError(context, error!),
          ),
          AppButton(
            s.authRetry,
            onPressed: () => usesSupabase
                ? ref.invalidate(supabaseProfileProvider)
                : ref.invalidate(activeProfileProvider),
          ),
          const AccountSignOutButton(),
        ],
      ),
    );
  }
}

class _ProfileDetails extends ConsumerStatefulWidget {
  const _ProfileDetails({
    required this.profile,
    required this.usesSupabase,
    super.key,
  });
  final UserProfile profile;
  final bool usesSupabase;

  @override
  ConsumerState<_ProfileDetails> createState() => _ProfileDetailsState();
}

class _ProfileDetailsState extends ConsumerState<_ProfileDetails> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  String _language = 'en';
  bool _editing = false;
  bool _busy = false;
  bool _saved = false;
  Object? _error;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  void _edit() => setState(() {
    _username.text = widget.profile.username;
    _language = widget.profile.preferredLanguage;
    _editing = true;
    _saved = false;
    _error = null;
  });

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    await _perform(() async {
      var synced = true;
      if (widget.usesSupabase) {
        await ref
            .read(supabaseProfileProvider.notifier)
            .save(widget.profile, _username.text, _language);
      } else {
        synced = await ref
            .read(profileEditorProvider)
            .save(widget.profile, _username.text, _language);
      }
      if (!mounted) return;
      setState(() {
        _editing = false;
        _saved = true;
        if (!synced) _error = const _NameSyncFailure();
      });
    });
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _saved = false;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final profile = widget.profile;
    final session = ref.watch(authSessionProvider).asData?.value;
    final authName = session?.name;
    final initials = profile.username
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
    final date = session?.accountCreatedAt ?? profile.createdAt;
    // The account owner is the partner who created the couple workspace.
    final workspace = widget.usesSupabase
        ? ref.watch(supabaseWorkspaceProvider).asData?.value
        : null;
    final owner = workspace != null && workspace.isCreator(profile.uid);
    final photo = widget.usesSupabase
        ? ref.watch(profilePhotoProvider).asData?.value
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProfileHero(
          name: profile.username,
          email: profile.email,
          avatar: photo != null
              ? ClipOval(
                  child: Image.memory(
                    photo,
                    width: 88,
                    height: 88,
                    fit: BoxFit.cover,
                  ),
                )
              : widget.usesSupabase
              ? const CoupleAvatar(size: 88, borderWidth: 3)
              : CircleAvatar(
                  radius: 44,
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.navy,
                  child: Text(initials, style: AppTypography.heading(26)),
                ),
          ownerOf: owner ? workspace.name : null,
          // While editing, the header shrinks so the form stays in view.
          compact: _editing,
        ),
        if (widget.usesSupabase) const ProfilePhotoEditor(),
        const SizedBox(height: 16),
        AppCard(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_editing)
                  AppTextField(
                    label: s.username,
                    controller: _username,
                    enabled: !_busy,
                    validator: (value) {
                      final normalize = widget.usesSupabase
                          ? normalizeSupabaseUsername
                          : normalizeUsername;
                      return normalize(value ?? '') == null
                          ? s.profileUsernameLength
                          : null;
                    },
                  ),
                // Name and email are shown once, in the header above.
                _ProfileField(
                  s.verifyEmail,
                  s.authVerified,
                  icon: FontAwesomeIcons.circleCheck,
                  iconColor: AppColors.success,
                ),
                if (!widget.usesSupabase && date != null)
                  _ProfileField(
                    s.profileCreated,
                    MaterialLocalizations.of(context).formatMediumDate(date),
                    icon: FontAwesomeIcons.solidCalendar,
                  ),
                if (_editing)
                  DropdownButtonFormField<String>(
                    initialValue: _language,
                    decoration: InputDecoration(labelText: s.language),
                    items: const [
                      DropdownMenuItem(value: 'en', child: Text('English')),
                      DropdownMenuItem(
                        value: 'fr',
                        child: Text('Fran\u00e7ais'),
                      ),
                    ],
                    onChanged: _busy
                        ? null
                        : (language) => setState(() => _language = language!),
                  )
                else
                  _ProfileField(
                    s.language,
                    profile.preferredLanguage == 'fr'
                        ? 'Fran\u00e7ais'
                        : 'English',
                    icon: FontAwesomeIcons.globe,
                  ),
                const SizedBox(height: 20),
                if (_editing) ...[
                  AppButton(
                    s.profileSaveChanges,
                    onPressed: _busy ? null : _save,
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _editing = false;
                            _error = null;
                          }),
                    child: Text(s.cancel),
                  ),
                ] else ...[
                  AppButton(s.profileEdit, onPressed: _busy ? null : _edit),
                  if (!widget.usesSupabase &&
                      (authName != profile.username ||
                          _error is _NameSyncFailure))
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _perform(() async {
                              await ref
                                  .read(profileEditorProvider)
                                  .synchronizeName(profile);
                              if (mounted) setState(() => _saved = true);
                            }),
                      child: Text(s.profileSyncName),
                    ),
                ],
                if (_busy) const AppLoadingIndicator(),
                if (_saved || _error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error is _NameSyncFailure
                          ? s.profileSavedSyncFailed
                          : _error != null
                          ? _profileError(context, _error!)
                          : s.profileSaved,
                      textAlign: TextAlign.center,
                    ),
                  ),
                const SizedBox(height: 12),
                AccountSignOutButton(disabled: _busy),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Top of My profile: the couple photo, the name and email on a cream card
/// with a gold border, and for the account owner (the partner who created
/// the couple workspace) a gold badge with a loving title.
class _ProfileHero extends StatelessWidget {
  const _ProfileHero({
    required this.name,
    required this.email,
    required this.avatar,
    this.ownerOf,
    this.compact = false,
  });
  final String name;
  final String email;
  final Widget avatar;
  final bool compact;

  /// Workspace name when this profile is the account owner.
  final String? ownerOf;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AnimatedContainer(
      duration: AppMotion.quick,
      padding: compact
          ? const EdgeInsets.fromLTRB(20, 16, 20, 16)
          : const EdgeInsets.fromLTRB(24, 28, 24, 24),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.goldA(0.5)),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        children: [
          if (compact)
            SizedBox(width: 56, height: 56, child: FittedBox(child: avatar))
          else
            avatar,
          SizedBox(height: compact ? 8 : 16),
          Text(
            name,
            textAlign: TextAlign.center,
            style: AppTypography.heading(26),
          ),
          const SizedBox(height: 4),
          Text(
            email,
            textAlign: TextAlign.center,
            style: AppTypography.body(12, AppColors.gray400),
          ),
          if (ownerOf case final workspace? when !compact) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: BorderRadius.circular(999),
                boxShadow: AppShadows.soft,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const FaIcon(
                    FontAwesomeIcons.crown,
                    size: 11,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      s.profileOwnerBadge.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: AppTypography.label(Colors.white, 9, 0.12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const FaIcon(
                    FontAwesomeIcons.solidHeart,
                    size: 10,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              s.profileOwnerLine(workspace),
              textAlign: TextAlign.center,
              style: AppTypography.body(
                12,
                AppColors.navy,
              ).copyWith(fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}

/// A tappable row of the account card: icon, label and chevron.
class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.icon, required this.label, this.onTap});
  final FaIconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.goldA(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: FaIcon(icon, size: 13, color: AppColors.gold),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: AppTypography.body(13, AppColors.navy, FontWeight.w600),
              ),
            ),
            const FaIcon(
              FontAwesomeIcons.chevronRight,
              size: 11,
              color: AppColors.gray300,
            ),
          ],
        ),
      ),
    ),
  );
}

class _NameSyncFailure {
  const _NameSyncFailure();
}

class _ProfileField extends StatelessWidget {
  const _ProfileField(
    this.label,
    this.value, {
    this.icon,
    this.iconColor = AppColors.gold,
  });
  final String label;
  final String value;
  final FaIconData? icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: FaIcon(icon, size: 13, color: iconColor),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLabel(label, color: AppColors.muted),
              const SizedBox(height: 2),
              Text(
                value,
                style: AppTypography.body(13, AppColors.navy, FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class AccountSignOutButton extends ConsumerStatefulWidget {
  const AccountSignOutButton({this.disabled = false, super.key});
  final bool disabled;

  @override
  ConsumerState<AccountSignOutButton> createState() =>
      AccountSignOutButtonState();
}

class AccountSignOutButtonState extends ConsumerState<AccountSignOutButton> {
  bool _busy = false;

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await ref.read(loginControllerProvider).signOut();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_profileError(context, error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppButton(
    context.strings.signOut,
    outlined: true,
    onPressed: _busy || widget.disabled ? null : _signOut,
  );
}

String _profileError(BuildContext context, Object error) {
  final s = context.strings;
  final code = switch (error) {
    FirebaseException(:final code) => code,
    PostgrestException(:final code) => code,
    TimeoutException() => 'unavailable',
    _ => null,
  };
  return switch (code) {
    'permission-denied' || '42501' => s.profilePermission,
    'unavailable' ||
    'deadline-exceeded' ||
    'network-request-failed' => s.authNetwork,
    _ => s.profileFailure,
  };
}
