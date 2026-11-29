import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../articles/presentation/published_article_screens.dart';
import '../couple/application/partner_invitation_providers.dart';
import '../home/presentation/home_screen.dart';
import '../profile/application/supabase_profile_providers.dart';
import 'household_data.dart';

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
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    return AppPage(
      children: [
        DashboardHeader(
          greeting: profile?.uid == scope.session.uid
              ? profile!.username
              : workspace.name,
          onAccount: () => context.go('/account/profile'),
        ),
        const SizedBox(height: 16),
        AppCard(
          onTap: () => context.go('/workspace'),
          child: Row(
            children: [
              const Icon(Icons.favorite_border, color: AppColors.gold),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLabel(s.workspace),
                    Text(workspace.name, style: AppTypography.heading(18)),
                    if (partner != null) Text('${s.partner}: $partner'),
                    Text('${workspace.memberCount} / 2'),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.navy),
            ],
          ),
        ),
        if (!workspace.hasPartner &&
            workspace.isCreator(scope.session.uid)) ...[
          const SizedBox(height: 12),
          AppButton(
            s.invitePartner,
            onPressed: () => context.go('/workspace/invite'),
          ),
        ],
        const SizedBox(height: 25),
        DashboardSectionTitle(s.responsibilities),
        DashboardShortcutRow(
          items: [
            (s.finance, Icons.account_balance_wallet, '/finance'),
            (s.tasks, Icons.cleaning_services, '/tasks'),
          ],
        ),
        const SizedBox(height: 24),
        DashboardSectionTitle(s.extras),
        DashboardShortcutRow(
          items: [
            (s.shopping, Icons.shopping_cart, '/shopping'),
            (s.calendar, Icons.calendar_month, '/calendar'),
          ],
        ),
        for (final (table, label, path) in [
          (HouseholdTable.expenses, s.householdFinance, '/finance'),
          (HouseholdTable.shopping, s.householdShopping, '/shopping'),
          (HouseholdTable.calendar, s.householdCalendar, '/calendar'),
          (HouseholdTable.tasks, s.householdTasks, '/tasks'),
        ])
          AppCard(
            child: ListTile(
              title: Text(label),
              subtitle: ref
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
                  .when(
                    data: (rows) => Text(switch (table) {
                      HouseholdTable.expenses when rows.isNotEmpty =>
                        currencyTotals(rows).entries
                            .map(
                              (entry) => currencyText(
                                entry.value,
                                entry.key,
                                Localizations.localeOf(context).toLanguageTag(),
                              ),
                            )
                            .join(' · '),
                      HouseholdTable.shopping || HouseholdTable.tasks =>
                        '${s.householdPending} ${rows.where((row) => row['completed'] != true).length}',
                      HouseholdTable.calendar =>
                        '${s.householdUpcoming} ${rows.where((row) => eventIsUpcoming(row, now)).length}',
                      _ => s.householdEmpty,
                    }),
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => Text(s.householdLoadError),
                  ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go(path),
            ),
          ),
        if (relationshipArticlesEnabled) ...[
          const SizedBox(height: 16),
          DashboardSectionTitle(s.articles),
          for (final article
              in (ref.watch(publishedArticlesProvider(null)).asData?.value ??
                      const [])
                  .take(2))
            PublishedArticlePreview(article),
          TextButton(
            onPressed: () => context.push('/articles'),
            child: Text(s.viewAll),
          ),
        ],
      ],
    );
  }
}
