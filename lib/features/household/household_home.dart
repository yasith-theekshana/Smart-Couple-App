import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../administration/mobile_content.dart';
import '../articles/presentation/published_article_screens.dart';
import '../couple/application/partner_invitation_providers.dart';
import '../couple/presentation/leave_workspace_button.dart'
    show workspaceDepartureEnabled;
import '../couple/presentation/workspace_activity.dart';
import '../profile/application/supabase_profile_providers.dart';
import '../profile/presentation/account_screens.dart';
import 'finance_data.dart';
import 'household_data.dart';

/// Production dashboard in the original SmartCouple layout, showing the
/// signed-in member's real workspace and household data.
class HouseholdHome extends ConsumerWidget {
  const HouseholdHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(householdScopeProvider);
    if (scope == null) return const AppLoadingIndicator();
    final s = context.strings;
    final workspace = scope.workspace;
    final profile = ref.watch(supabaseProfileProvider).asData?.value;
    final partner = workspace.hasPartner
        ? ref.watch(connectedPartnerNameProvider).asData?.value
        : null;
    final ownName = profile?.uid == scope.session.uid
        ? profile!.username
        : null;
    final greeting = switch ((ownName, partner)) {
      (final own?, final other?) => '$own & $other',
      (final own?, null) => own,
      _ => workspace.name,
    };
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final locale = Localizations.localeOf(context).toLanguageTag();

    // Monthly household spending from the payment-based finance overview,
    // including recurring occurrences, in the workspace currency first.
    final finance = ref.watch(financeOverviewProvider(month)).asData?.value;
    String? financeCaption() {
      if (finance == null || finance.occurrences.isEmpty) return null;
      final totals = <String, int>{finance.currency: 0};
      for (final row in finance.occurrences) {
        totals.update(
          row.currency,
          (sum) => sum + row.amountMinor,
          ifAbsent: () => row.amountMinor,
        );
      }
      return totals.entries
          .where((entry) => entry.value > 0)
          .map((entry) => currencyText(entry.value, entry.key, locale))
          .join(' · ');
    }

    String? caption(HouseholdTable table) {
      final rows = ref
          .watch(
            householdRowsProvider((
              table: table,
              month:
                  table == HouseholdTable.expenses ||
                      table == HouseholdTable.calendar
                  ? month
                  : null,
            )),
          )
          .asData
          ?.value;
      if (rows == null) return null;
      return switch (table) {
        HouseholdTable.expenses when rows.isNotEmpty =>
          currencyTotals(rows).entries
              .map((entry) => currencyText(entry.value, entry.key, locale))
              .join(' · '),
        HouseholdTable.expenses => null,
        HouseholdTable.shopping || HouseholdTable.tasks =>
          '${s.householdPending} ${rows.where((row) => row['completed'] != true).length}',
        HouseholdTable.calendar =>
          '${s.householdUpcoming} ${rows.where((row) => eventIsUpcoming(row, now)).length}',
        HouseholdTable.budgets => null,
      };
    }

    final captions = {
      '/finance': ?financeCaption(),
      '/tasks': ?caption(HouseholdTable.tasks),
      '/shopping': ?caption(HouseholdTable.shopping),
      '/calendar': ?caption(HouseholdTable.calendar),
    };
    final articles = relationshipArticlesEnabled
        ? ref.watch(publishedArticlesProvider(null)).asData?.value
        : null;

    return AppPage(
      children: [
        DashboardHeader(
          greeting: greeting,
          onAccount: () => showProfileSheet(context),
        ),
        MobileAnnouncements(uid: scope.session.uid),
        if (workspaceDepartureEnabled) ...[
          const WorkspaceActivity.home(),
          const WorkspaceDepartureNotice(),
        ],
        _WorkspaceCard(
          name: workspace.name,
          partner: partner,
          members: workspace.memberCount,
          onTap: () => context.push('/workspace'),
        ),
        if (!workspace.hasPartner &&
            workspace.isCreator(scope.session.uid)) ...[
          const SizedBox(height: 12),
          AppButton(
            s.invitePartner,
            onPressed: () => context.push('/workspace/invite'),
          ),
        ],
        const SizedBox(height: 32),
        AppSectionTitle(s.responsibilities),
        DashboardShortcutRow(
          captions: captions,
          items: [
            (s.finance, FontAwesomeIcons.wallet, '/finance'),
            (s.tasks, FontAwesomeIcons.broom, '/tasks'),
          ],
        ),
        const SizedBox(height: 32),
        AppSectionTitle(s.extras),
        DashboardShortcutRow(
          captions: captions,
          items: [
            (s.shopping, FontAwesomeIcons.cartShopping, '/shopping'),
            (s.calendar, FontAwesomeIcons.solidCalendarDays, '/calendar'),
          ],
        ),
        if (articles != null && articles.isNotEmpty) ...[
          const SizedBox(height: 32),
          DashboardArticlesHeader(
            title: s.articles,
            onViewAll: () => context.push('/articles'),
          ),
          PublishedArticlePreview(articles.first),
        ],
      ],
    );
  }
}

/// Workspace summary in the original card style.
class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard({
    required this.name,
    required this.partner,
    required this.members,
    required this.onTap,
  });
  final String name;
  final String? partner;
  final int members;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          AppIconTile(
            FontAwesomeIcons.solidHeart,
            color: AppColors.gold,
            background: AppColors.goldA(0.1),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLabel(s.workspace, color: AppColors.gold, size: 9),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.heading(16),
                ),
                if (partner != null)
                  Text(
                    '${s.partner}: $partner',
                    style: AppTypography.body(
                      11,
                      AppColors.gray400,
                      FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          AppPill('$members / 2', icon: FontAwesomeIcons.solidUser),
          const SizedBox(width: 8),
          const FaIcon(
            FontAwesomeIcons.chevronRight,
            size: 12,
            color: AppColors.navy,
          ),
        ],
      ),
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
        if (workspaceDepartureEnabled) const WorkspaceNotificationButton(),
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
