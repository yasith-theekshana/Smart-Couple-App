import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/services/demo_state.dart';
import '../../../core/widgets/design_system.dart';
import '../../articles/presentation/article_screens.dart';
import '../../profile/presentation/account_screens.dart';

/// Legacy demo dashboard (non-Supabase builds and tests).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.strings;
    final session = ref.watch(demoSessionProvider);
    final greeting = session.name.isEmpty ? s.demoCouple : session.name;

    return AppPage(
      children: [
        DashboardHeader(
          greeting: greeting,
          onAccount: () => showAccountSheet(context),
        ),
        if (session.workspace.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => context.push('/workspace'),
            title: Text(session.workspace, style: AppTypography.heading(17)),
            subtitle: session.invitation == InvitationStatus.connected
                ? Text(session.partnerEmail)
                : null,
            trailing: const Icon(Icons.chevron_right, color: AppColors.navy),
          ),
        DashboardSectionTitle(s.responsibilities),
        DashboardShortcutRow(
          items: [
            (s.finance, FontAwesomeIcons.wallet, '/finance'),
            (s.tasks, FontAwesomeIcons.broom, '/tasks'),
          ],
        ),
        const SizedBox(height: 32),
        DashboardSectionTitle(s.extras),
        DashboardShortcutRow(
          items: [
            (s.shopping, FontAwesomeIcons.cartShopping, '/shopping'),
            (s.calendar, FontAwesomeIcons.solidCalendarDays, '/calendar'),
          ],
        ),
        const SizedBox(height: 32),
        DashboardArticlesHeader(
          title: s.articles,
          onViewAll: () => context.push('/articles'),
        ),
        const ArticlePreview(index: 0, featured: true),
        const SizedBox(height: 20),
        AppCard(
          onTap: () => context.push('/workspace'),
          child: Row(
            children: [
              const FaIcon(FontAwesomeIcons.solidHeart, color: AppColors.gold),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  s.workspaceOverview,
                  style: AppTypography.heading(18),
                ),
              ),
              const FaIcon(FontAwesomeIcons.chevronRight, size: 14),
            ],
          ),
        ),
      ],
    );
  }
}

/// Greeting header: gold "BIENVENUE" (`text-[10px] tracking-[0.2em]`), the
/// couple name (`text-xl font-serif`) and the round avatar button.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    required this.greeting,
    required this.onAccount,
    super.key,
  });
  final String greeting;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 32),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.strings.welcome.toUpperCase(),
                style: AppTypography.label(AppColors.gold, 10, 0.2),
              ),
              Text(greeting, style: AppTypography.heading(20)),
            ],
          ),
        ),
        Tooltip(
          message: context.strings.profile,
          child: Pressable(
            onTap: onAccount,
            semanticLabel: context.strings.profile,
            child: const CoupleAvatar(),
          ),
        ),
      ],
    ),
  );
}

class DashboardSectionTitle extends StatelessWidget {
  const DashboardSectionTitle(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => AppSectionTitle(title);
}

/// "ARTICLES" heading with the underlined gold "VOIR TOUT" link.
class DashboardArticlesHeader extends StatelessWidget {
  const DashboardArticlesHeader({
    required this.title,
    required this.onViewAll,
    super.key,
  });
  final String title;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
    child: Row(
      children: [
        Expanded(
          child: Text(title.toUpperCase(), style: AppTypography.section()),
        ),
        Pressable(
          onTap: onViewAll,
          semanticLabel: context.strings.viewAll,
          child: Container(
            padding: const EdgeInsets.only(bottom: 2),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.gold, width: 2),
              ),
            ),
            child: AppLabel(
              context.strings.viewAll,
              color: AppColors.gold,
              size: 10,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Two shortcut cards (`grid-cols-2 gap-3`): `border-2 border-gold p-5
/// rounded-2xl shadow-soft active:scale-95` with a `royal/5` icon tile and
/// an 11 px uppercase label. An optional live caption shows real data.
class DashboardShortcutRow extends StatelessWidget {
  const DashboardShortcutRow({
    required this.items,
    this.captions = const {},
    super.key,
  });
  final List<(String, FaIconData, String)> items;
  final Map<String, String> captions;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, icon, path) in items) ...[
          if (path != items.first.$3) const SizedBox(width: 12),
          Expanded(
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 20),
              pressScale: 0.95,
              onTap: () => context.go(path),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIconTile(icon),
                  const SizedBox(height: 12),
                  AppLabel(label, textAlign: TextAlign.center),
                  if (captions[path] case final caption?) ...[
                    const SizedBox(height: 4),
                    Text(
                      caption,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.label(AppColors.gray400, 9, 0.05),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
