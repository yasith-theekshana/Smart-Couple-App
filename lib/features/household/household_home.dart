import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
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
    const showModules = bool.fromEnvironment('ENABLE_HOUSEHOLD_MODULES');
    final profile = ref.watch(supabaseProfileProvider).asData?.value;
    final partner = workspace.hasPartner
        ? ref.watch(connectedPartnerNameProvider).asData?.value
        : null;
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final page = AppPage(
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
          enabled: showModules,
          items: [
            (s.finance, Icons.account_balance_wallet, '/finance'),
            (s.tasks, Icons.cleaning_services, '/tasks'),
          ],
        ),
        const SizedBox(height: 24),
        DashboardSectionTitle(s.extras),
        DashboardShortcutRow(
          enabled: showModules,
          items: [
            (s.shopping, Icons.shopping_cart, '/shopping'),
            (s.calendar, Icons.calendar_month, '/calendar'),
          ],
        ),
        if (!showModules) ...[
          const SizedBox(height: 14),
          Text(s.householdUnavailable),
        ],
        if (showModules)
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
                      data: (rows) => Text('${rows.length}'),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => Text(s.householdLoadError),
                    ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go(path),
              ),
            ),
      ],
    );
    return showModules
        ? page
        : Scaffold(
            body: page,
            bottomNavigationBar: AppBottomNavigation(
              index: 0,
              homeOnly: true,
              onSelect: (_) => context.go('/'),
            ),
          );
  }
}
