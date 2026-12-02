import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/services/demo_state.dart';
import '../../../core/widgets/design_system.dart';
import '../../authentication/application/auth_controllers.dart';
import '../../couple/application/partner_invitation_providers.dart';
import '../../couple/application/supabase_workspace_providers.dart';
import '../application/supabase_profile_providers.dart';
import '../../couple/application/workspace_photo_provider.dart';

/// Round couple photo (`rounded-full bg-bgGray border-2 border-gold
/// shadow-soft`).
class CoupleAvatar extends ConsumerWidget {
  const CoupleAvatar({this.size = 40, this.borderWidth = 2, super.key});
  final double size;
  final double borderWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(workspacePhotoClientProvider);
    final photo = client == null
        ? null
        : ref.watch(workspacePhotoProvider).asData?.value;
    const placeholder = Center(
      child: FaIcon(FontAwesomeIcons.solidHeart, color: AppColors.navy),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.gold, width: borderWidth),
        color: AppColors.background,
        boxShadow: AppShadows.soft,
      ),
      child: ClipOval(
        child: photo != null
            ? Image.memory(
                photo,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              )
            : client == null && ref.watch(profilePhotoProvider)
            ? Image.asset('assets/images/couple.jpg', fit: BoxFit.cover)
            : placeholder,
      ),
    );
  }
}

/// Production profile sheet in the original layout: couple photo, names,
/// workspace badge, the FR/EN language switch and account shortcuts.
Future<void> showProfileSheet(BuildContext context) async {
  final destination = await showAppSheet<String>(
    context: context,
    topBorder: 2,
    builder: (context) => const _ProfileSheet(),
  );
  if (destination != null && context.mounted) context.go(destination);
}

class _ProfileSheet extends ConsumerStatefulWidget {
  const _ProfileSheet();

  @override
  ConsumerState<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends ConsumerState<_ProfileSheet> {
  bool _saving = false;

  /// Saves the preferred language through the existing profile controller.
  Future<void> _language(String code) async {
    final profile = ref.read(supabaseProfileProvider).asData?.value;
    if (profile == null) {
      ref.read(localeProvider.notifier).select(Locale(code));
      return;
    }
    if (_saving || profile.preferredLanguage == code) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(supabaseProfileProvider.notifier)
          .save(profile, profile.username, code);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.householdSaveError)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final profile = ref.watch(supabaseProfileProvider).asData?.value;
    final workspace = ref.watch(supabaseWorkspaceProvider).asData?.value;
    final partner = workspace?.hasPartner == true
        ? ref.watch(connectedPartnerNameProvider).asData?.value
        : null;
    final name = [?profile?.username, ?partner].join(' & ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: CoupleAvatar(size: 80, borderWidth: 4)),
        const SizedBox(height: 12),
        Text(
          name.isEmpty ? s.profile : name,
          textAlign: TextAlign.center,
          style: AppTypography.heading(18),
        ),
        if (workspace != null) ...[
          const SizedBox(height: 4),
          Center(child: AppPill(workspace.name)),
        ],
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.goldA(0.1)),
          ),
          child: Column(
            children: [
              Text(
                s.languageBoth.toUpperCase(),
                style: AppTypography.label(
                  AppColors.navy,
                  9,
                  0.1,
                  FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              LanguageButtons(
                selected: context.languageCode,
                onSelect: _saving ? null : _language,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final (label, icon, path) in [
          (s.profile, FontAwesomeIcons.solidUser, '/account/profile'),
          (s.workspace, FontAwesomeIcons.solidHeart, '/workspace'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Pressable(
              onTap: () => Navigator.pop(context, path),
              semanticLabel: label,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FaIcon(icon, size: 12, color: AppColors.gold),
                    const SizedBox(width: 12),
                    AppLabel(label, size: 9),
                  ],
                ),
              ),
            ),
          ),
        AppSheetCancel(label: s.close),
      ],
    );
  }
}

/// FR / EN buttons (`grid-cols-2 gap-2`, selected `bg-royal text-white
/// shadow-md`, otherwise white with a `border-gold/10`).
class LanguageButtons extends StatelessWidget {
  const LanguageButtons({
    required this.selected,
    required this.onSelect,
    super.key,
  });
  final String selected;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (code, name) in [
        ('fr', 'Français (FR)'),
        ('en', 'English (EN)'),
      ]) ...[
        if (code == 'en') const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            selected: selected == code,
            child: Pressable(
              onTap: onSelect == null ? null : () => onSelect!(code),
              semanticLabel: name,
              child: AnimatedContainer(
                duration: AppMotion.quick,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected == code ? AppColors.navy : AppColors.paper,
                  borderRadius: BorderRadius.circular(12),
                  border: selected == code
                      ? null
                      : Border.all(color: AppColors.goldA(0.1)),
                  boxShadow: selected == code ? AppShadows.md : null,
                ),
                child: Text(
                  name.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: AppTypography.label(
                    selected == code ? Colors.white : AppColors.navy,
                    9,
                    0.05,
                    FontWeight.w900,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

Future<void> showAccountSheet(BuildContext context) async {
  final destination = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    scrollControlDisabledMaxHeightRatio: 0.72,
    backgroundColor: AppColors.paper,
    barrierColor: const Color(0x801f4e79),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
      side: BorderSide(color: AppColors.gold),
    ),
    showDragHandle: true,
    builder: (context) => const _AccountSheet(),
  );
  if (destination != null && context.mounted) context.push(destination);
}

class _AccountSheet extends ConsumerWidget {
  const _AccountSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final name = ref.watch(demoSessionProvider).name;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: CoupleAvatar(size: 56)),
            const SizedBox(height: 8),
            Text(
              name.isEmpty ? s.demoCouple : name,
              style: AppTypography.heading(),
              textAlign: TextAlign.center,
            ),
            Center(child: AppLabel(s.premium, color: AppColors.gold)),
            const SizedBox(height: 16),
            AppCard(
              color: AppColors.field,
              child: Column(
                children: [AppLabel(s.language), const _LanguageOptions()],
              ),
            ),
            TextButton(
              onPressed: ref.read(profilePhotoProvider.notifier).toggle,
              child: Text(s.choosePhoto),
            ),
            for (final (label, path) in [
              (s.profile, '/profile'),
              (s.notifications, '/notifications'),
              (s.settings, '/settings'),
            ])
              AppButton(
                label,
                outlined: true,
                onPressed: () => Navigator.pop(context, path),
              ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.close),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageOptions extends ConsumerWidget {
  const _LanguageOptions();

  @override
  Widget build(BuildContext context, WidgetRef ref) => LanguageButtons(
    selected: context.languageCode,
    onSelect: (code) => ref.read(localeProvider.notifier).select(Locale(code)),
  );
}

class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppPage(
      children: [
        AppHeader(title: context.strings.language),
        const AppCard(child: _LanguageOptions()),
      ],
    ),
  );
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await ref.read(loginControllerProvider).signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.strings.authFailure)));
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(title: s.settings),
          for (final (label, icon, path) in [
            (s.language, Icons.language, '/language'),
            (s.workspaceSettings, Icons.people, '/workspace/settings'),
            (s.notifications, Icons.notifications_outlined, '/notifications'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                onTap: () => context.push(path),
                child: Row(
                  children: [
                    Icon(icon, color: AppColors.gold),
                    const SizedBox(width: 12),
                    Expanded(child: Text(label)),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          AppButton(
            s.signOut,
            outlined: true,
            onPressed: _signingOut ? null : _signOut,
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final session = ref.watch(demoSessionProvider);
    final incoming = session.invitation == InvitationStatus.incoming;
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(title: s.notifications),
          AppCard(
            onTap: () => context.push('/workspace'),
            child: Row(
              children: [
                const Icon(Icons.notifications_outlined, color: AppColors.gold),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    incoming ? s.incomingInvitation : s.demoNotification,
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
