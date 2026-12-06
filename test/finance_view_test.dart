import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/household/finance_data.dart';
import 'package:smart_couple/features/household/finance_view.dart';
import 'package:smart_couple/features/household/finance_widgets.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

const _a = 'aaaaaaaa-0000-4000-8000-000000000001';
const _b = 'bbbbbbbb-0000-4000-8000-000000000002';

final HouseholdScope _scope = (
  session: (
    uid: _a,
    email: 'alex@example.test',
    name: 'Alex',
    verified: true,
    accountCreatedAt: null,
  ),
  workspace: CoupleWorkspace(
    id: 'workspace',
    name: 'Home',
    createdBy: _a,
    memberIds: const [_a, _b],
    currency: 'EUR',
  ),
);

FinancePlan _plan(int amount, {String? member}) => FinancePlan(
  amountMinor: amount,
  recurring: true,
  month: DateTime(2026, 1),
  memberId: member,
);

ExpenseOccurrence _dinner(DateTime month) => ExpenseOccurrence(
  id: 'dinner',
  occurrenceOn: DateTime(month.year, month.month, 10),
  title: 'Dinner out',
  category: 'Leisure',
  currency: 'EUR',
  amountMinor: 10000,
  spentOn: DateTime(month.year, month.month, 10),
  recurring: false,
  responsibility: Responsibility.equal,
  payments: const [
    (memberId: _a, amountMinor: 6000),
    (memberId: _b, amountMinor: 4000),
  ],
  shares: const [
    (memberId: _a, shareMinor: 5000, shareBp: null),
    (memberId: _b, shareMinor: 5000, shareBp: null),
  ],
);

ExpenseOccurrence _rent(DateTime month, int amount) => ExpenseOccurrence(
  id: 'rent',
  occurrenceOn: DateTime(month.year, month.month, 1),
  title: 'Rent',
  category: 'Rent',
  currency: 'EUR',
  amountMinor: amount,
  spentOn: DateTime(2026, 1, 1),
  recurring: true,
  responsibility: Responsibility.none,
  payments: [(memberId: _a, amountMinor: amount)],
  shares: const [],
);

class _BudgetWarningRepository extends FinanceRepository {
  _BudgetWarningRepository()
    : super(
        SupabaseClient(
          'https://example.test',
          'key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final savedPlans = <int>[];
  final savedExpenses = <ExpenseDraft>[];

  @override
  Future<FinanceOverview> overview(
    HouseholdScope scope,
    DateTime month,
  ) async => FinanceOverview(
    currency: 'EUR',
    month: month,
    target: _plan(580000),
    allocations: {
      _a: _plan(300000, member: _a),
      _b: _plan(300000, member: _b),
    },
    occurrences: [_dinner(month)],
  );

  @override
  Future<void> setPlan(
    HouseholdScope scope, {
    required DateTime month,
    required String? member,
    required int amountMinor,
    required bool recurring,
  }) async => savedPlans.add(amountMinor);

  @override
  Future<void> saveExpense(
    HouseholdScope scope,
    ExpenseDraft draft, {
    SeriesScope applyTo = SeriesScope.all,
    DateTime? occurrenceMonth,
  }) async => savedExpenses.add(draft);
}

Future<void> _pump(
  WidgetTester tester, {
  int target = 580000,
  int? spend,
  bool introHidden = false,
  bool empty = false,
  Object? overviewError,
  Object? ledgerError,
  FinanceRepository? repository,
  List<WorkspacePerson> people = const [
    (id: _a, name: 'Alex'),
    (id: _b, name: 'Sam'),
  ],
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        householdScopeProvider.overrideWithValue(_scope),
        if (repository != null)
          financeRepositoryProvider.overrideWithValue(repository),
        workspacePeopleProvider.overrideWith((ref) async => people),
        financeOverviewProvider.overrideWith((ref, month) async {
          if (overviewError != null) throw overviewError;
          if (empty) {
            return FinanceOverview(
              currency: 'EUR',
              month: month,
              target: null,
              allocations: const {},
              occurrences: const [],
            );
          }
          return FinanceOverview(
            currency: 'EUR',
            month: month,
            target: _plan(target),
            allocations: {
              for (final person in people)
                person.id: _plan(
                  person.id == _a ? 300000 : 300000,
                  member: person.id,
                ),
            },
            occurrences: [
              _dinner(month),
              if (spend != null) _rent(month, spend),
            ],
          );
        }),
        financeLedgerProvider.overrideWith((ref) async {
          if (ledgerError != null) throw ledgerError;
          if (empty) {
            return const DebtLedger(
              currency: 'EUR',
              first: _a,
              second: _b,
              months: [],
              debts: [],
              settlements: [],
            );
          }
          return DebtLedger(
            currency: 'EUR',
            first: _a,
            second: _b,
            months: [
              DebtMonth(
                month: DateTime(2026, 3),
                manualFirst: 6000,
                manualSecond: 2000,
              ),
            ],
            debts: const [],
            settlements: const [],
          );
        }),
        debtsIntroHiddenProvider.overrideWith((ref) async => introHidden),
        expenseCategoriesProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const FinanceView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _eur(int minor) => currencyText(minor, 'EUR', 'en');

Future<void> _openTab(
  WidgetTester tester,
  String label, {
  bool settle = true,
}) async {
  await tester.ensureVisible(find.text(label).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).first);
  // The Debts introduction pulses continuously, like `animate-pulse`.
  settle ? await tester.pumpAndSettle() : await _frames(tester);
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  testWidgets(
    'Finance shows four tabs with Debts between Expenses and Analysis',
    (tester) async {
      await _pump(tester);
      final labels = [
        for (final label in ['DASHBOARD', 'EXPENSES', 'DEBTS', 'ANALYSIS'])
          tester.getTopLeft(find.text(label).first).dx,
      ];
      expect(labels, orderedEquals([...labels]..sort()));
    },
  );

  testWidgets('Dashboard shows the target, member allocations and difference', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('5,800'), findsOneWidget);
    expect(find.text('ALEX'), findsOneWidget);
    expect(find.text('SAM'), findsOneWidget);
    expect(find.text('3,000'), findsNWidgets(2));
    expect(find.text('RECURRING'), findsNWidgets(3));
    // 3,000 + 3,000 against a 5,800 target gives a 200 overage.
    final warningButton = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Budget warnings',
    );
    expect(tester.widget<IconButton>(warningButton).color, AppColors.error);
    expect(find.textContaining('allocations exceed the target'), findsNothing);
    await tester.tap(warningButton);
    await tester.pumpAndSettle();
    final difference = find.textContaining('allocations exceed the target');
    expect(tester.widget<Text>(difference).style?.color, AppColors.error);
    expect(find.textContaining(_eur(20000)), findsOneWidget);
    expect(find.textContaining('over the household budget'), findsNothing);
    expect(find.text('•'), findsOneWidget);
  });

  testWidgets('An unmatched allocation requires confirmation before saving', (
    tester,
  ) async {
    final repository = _BudgetWarningRepository();
    await _pump(tester, repository: repository);
    await tester.tap(find.byTooltip('Edit').at(1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '2500');
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final warning = find.textContaining('left to allocate');
    expect(tester.widget<Text>(warning).style?.color, AppColors.error);
    expect(repository.savedPlans, isEmpty);
    await tester.tap(find.text('CANCEL').last);
    await tester.pumpAndSettle();
    expect(find.text('2500'), findsOneWidget);
    await tester.tap(find.text('SAVE CHANGES'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('SAVE ANYWAY'));
    await tester.pumpAndSettle();
    expect(repository.savedPlans, [250000]);
  });

  testWidgets('Expense editor validates and saves a new transaction', (
    tester,
  ) async {
    final repository = _BudgetWarningRepository();
    await _pump(tester, repository: repository);
    await _openTab(tester, 'EXPENSES');
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    final category = find.text('LEISURE');
    await tester.ensureVisible(category);
    await tester.tap(category);

    final next = find.text('CONTINUE');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(repository.savedExpenses, isEmpty);
    expect(next, findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, 'Train fare');
    await tester.pump();
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '18.75');
    final save = find.text('CONFIRM');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final saved = repository.savedExpenses.single;
    expect(saved.title, 'Train fare');
    expect(saved.payments.values.single, 1875);
  });

  testWidgets(
    'Expenses warn about combined spending and a single large expense',
    (tester) async {
      final repository = _BudgetWarningRepository();
      await _pump(tester, repository: repository);
      await _openTab(tester, 'EXPENSES');
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      final category = find.text('LEISURE');
      await tester.ensureVisible(category);
      await tester.tap(category);
      await tester.enterText(find.byType(TextFormField).first, 'New expense');
      await tester.pump();
      final next = find.text('CONTINUE');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
      final amount = find.byType(TextFormField).first;
      final confirm = find.text('CONFIRM');
      await tester.enterText(amount, '5701');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final monthlyWarning = find.textContaining(
        'Total spending for the month',
      );
      expect(tester.widget<Text>(monthlyWarning).style?.color, AppColors.error);
      expect(find.textContaining('on its own'), findsNothing);
      expect(repository.savedExpenses, isEmpty);
      await tester.tap(find.text('CANCEL').last);
      await tester.pumpAndSettle();
      await tester.enterText(amount, '5900');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final singleWarning = find.textContaining('on its own');
      expect(tester.widget<Text>(singleWarning).style?.color, AppColors.error);
      expect(repository.savedExpenses, isEmpty);
      await tester.tap(find.text('SAVE ANYWAY'));
      await tester.pumpAndSettle();
      expect(repository.savedExpenses.single.payments.values.single, 590000);
    },
  );

  testWidgets('Expenses lists one shared transaction with both payments', (
    tester,
  ) async {
    await _pump(tester);
    await _openTab(tester, 'EXPENSES');
    expect(find.text('Dinner out'), findsOneWidget);
    // One-line table amounts, like the reference ("60.00€").
    expect(find.text('60.00€'), findsOneWidget);
    expect(find.text('40.00€'), findsOneWidget);
  });

  testWidgets('A partner who did not pay shows 0.00 and rows have a menu', (
    tester,
  ) async {
    await _pump(tester, spend: 125000);
    await _openTab(tester, 'EXPENSES');
    // Rent is paid by Alex only: Sam's column shows 0.00€, not a dash.
    expect(find.text('1,250.00€'), findsOneWidget);
    expect(find.text('0.00€'), findsOneWidget);
    expect(find.text('—'), findsNothing);
    // The last column is a three-dot menu with Edit and Delete.
    expect(find.byTooltip('Actions'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Actions').first);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  test('Table amounts keep letter symbols apart', () {
    expect(tableAmount(1000000, 'LKR', 'en'), contains('10,000.00'));
    expect(tableAmount(1000000, 'LKR', 'en'), isNot(contains('\n')));
    expect(tableAmount(0, 'EUR', 'en'), '0.00€');
  });

  testWidgets('Overspending shows in red across Finance without overflow', (
    tester,
  ) async {
    // Spending of 2.5 times the budget used to overflow the chart by 83 px.
    await _pump(tester, target: 100000, spend: 240000);
    final warning = find.textContaining('over the household budget');
    final allocation = find.textContaining('allocations exceed the target');
    final icon = find.byTooltip('Budget warnings');
    for (final tab in ['DASHBOARD', 'EXPENSES', 'ANALYSIS']) {
      await _openTab(tester, tab);
      expect(warning, findsNothing);
      await tester.tap(icon);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(warning).style?.color, AppColors.error);
      expect(allocation, tab == 'EXPENSES' ? findsNothing : findsOneWidget);
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    expect(find.text('250%'), findsOneWidget);
    expect(find.text('MONTHLY SAVINGS'), findsOneWidget);
  });

  testWidgets('Debts shows the introduction, then the ledger and New Balance', (
    tester,
  ) async {
    await _pump(tester);
    await _openTab(tester, 'DEBTS', settle: false);
    expect(find.textContaining('NEVER FORGET'), findsOneWidget);
    expect(find.text("DON'T SHOW THIS MESSAGE AGAIN"), findsOneWidget);
    await tester.tap(find.text('CONTINUE'));
    await _frames(tester);
    expect(find.text(_eur(6000)), findsOneWidget);
    expect(find.text(_eur(2000)), findsOneWidget);
    expect(find.textContaining('NET'), findsOneWidget);
    expect(find.text('NEW BALANCE +'), findsOneWidget);
    await tester.tap(find.text('NEW BALANCE +'));
    await tester.pumpAndSettle();
    expect(find.text('ALEX OWES'), findsOneWidget);
    expect(find.text('SAM OWES'), findsOneWidget);
  });

  testWidgets('Single-member workspaces do not invent a partner', (
    tester,
  ) async {
    await _pump(
      tester,
      introHidden: true,
      people: const [(id: _a, name: 'Alex')],
    );
    expect(find.text('SAM'), findsNothing);
    await _openTab(tester, 'DEBTS');
    expect(find.text('INVITE YOUR PARTNER TO SHARE BALANCES.'), findsOneWidget);
  });

  group('Backend without the Finance migrations', () {
    // What production returned on 1 December 2026.
    const missingOverview = PostgrestException(
      message:
          'Could not find the function public.finance_overview(month, '
          'workspace_id) in the schema cache',
      code: 'PGRST202',
      details: 'Not Found',
    );
    const missingLedger = PostgrestException(
      message:
          'Could not find the function '
          'public.finance_debt_ledger(workspace_id) in the schema cache',
      code: 'PGRST202',
      details: 'Not Found',
    );
    const loadError = 'Could not load this information.';

    testWidgets('Dashboard, Expenses and Analysis show the load failure', (
      tester,
    ) async {
      await _pump(tester, overviewError: missingOverview);
      expect(find.text(loadError), findsOneWidget);
      for (final tab in ['EXPENSES', 'ANALYSIS']) {
        await _openTab(tester, tab);
        expect(find.text(loadError), findsOneWidget, reason: tab);
        // A failure is not reported as an empty month.
        expect(find.text('NO EXPENSES FOR THIS MONTH'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Debts shows the load failure, not an empty ledger', (
      tester,
    ) async {
      await _pump(tester, introHidden: true, ledgerError: missingLedger);
      await _openTab(tester, 'DEBTS');
      expect(find.text(loadError), findsOneWidget);
      expect(find.text('NO BALANCES YET'), findsNothing);
    });
  });

  testWidgets('An empty workspace shows empty states, not a load failure', (
    tester,
  ) async {
    await _pump(tester, empty: true, introHidden: true);
    expect(find.text('Could not load this information.'), findsNothing);
    for (final tab in ['EXPENSES', 'DEBTS', 'ANALYSIS']) {
      await _openTab(tester, tab);
      expect(
        find.text('Could not load this information.'),
        findsNothing,
        reason: tab,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('A request from Calendar opens Expenses on that month', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Dinner out'), findsNothing); // Dashboard first.
    ProviderScope.containerOf(tester.element(find.byType(FinanceView)))
        .read(financeTabRequestProvider.notifier)
        .open(FinanceTab.expenses, month: DateTime(2026, 3, 18));
    await tester.pumpAndSettle();
    expect(find.text('Dinner out'), findsOneWidget);
    expect(find.text('MARCH'), findsOneWidget);
  });
}
