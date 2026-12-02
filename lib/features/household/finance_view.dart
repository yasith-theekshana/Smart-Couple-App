import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'expense_editor.dart';
import 'finance_data.dart';
import 'finance_debts.dart';
import 'finance_widgets.dart';
import 'household_actions.dart';
import 'household_data.dart';
import 'record_editor.dart';

enum FinanceTab { dashboard, expenses, debts, analysis }

/// A request from another screen to open a Finance sub-tab, optionally on a
/// month. Calendar's "Add expense" opens Expenses on the month it shows.
typedef FinanceTabRequest = ({FinanceTab tab, DateTime? month});

class FinanceTabRequests extends Notifier<FinanceTabRequest?> {
  @override
  FinanceTabRequest? build() => null;

  void open(FinanceTab tab, {DateTime? month}) =>
      state = (tab: tab, month: month);

  /// Cleared once applied, so the same request can be made again.
  void consume() => state = null;
}

final financeTabRequestProvider =
    NotifierProvider<FinanceTabRequests, FinanceTabRequest?>(
      FinanceTabRequests.new,
    );

/// Production finance module in the original layout: the tab strip, the
/// target budget and allocation cards, the transaction table, the debts
/// ledger and the animated analysis charts, backed by the Supabase finance
/// RPCs.
class FinanceView extends ConsumerStatefulWidget {
  const FinanceView({super.key});

  @override
  ConsumerState<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends ConsumerState<FinanceView> {
  FinanceTab _tab = FinanceTab.dashboard;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _byName = false;

  void _setMonth(DateTime month) => setState(() => _month = monthOf(month));

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    // Also applies a request made before Finance was first opened.
    ref.listenManual<FinanceTabRequest?>(financeTabRequestProvider, (
      _,
      request,
    ) {
      if (request == null) return;
      void apply() {
        _tab = request.tab;
        if (request.month case final month?) _month = monthOf(month);
      }

      _initialized ? setState(apply) : apply();
      Future.microtask(() {
        if (mounted) ref.read(financeTabRequestProvider.notifier).consume();
      });
    }, fireImmediately: true);
    _initialized = true;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final state = ref.watch(financeOverviewProvider(_month));
    // Resolved without a backend session: show an empty month, not a spinner.
    final overview = state.hasValue
        ? (state.value ??
              FinanceOverview(
                currency:
                    ref.watch(householdScopeProvider)?.workspace.currency ??
                    'EUR',
                month: _month,
                target: null,
                allocations: const {},
                occurrences: const [],
              ))
        : null;
    final people =
        ref.watch(workspacePeopleProvider).asData?.value ??
        const <WorkspacePerson>[];
    final locale = Localizations.localeOf(context).toLanguageTag();
    final warnings = _budgetWarnings(
      state.hasError || overview?.month != _month ? null : overview,
      locale,
    );

    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: s.finance,
            action: warnings.isEmpty
                ? null
                : IconButton(
                    tooltip: s.financeBudgetWarnings,
                    color: AppColors.error,
                    icon: AppMotion.reduced(context)
                        ? const Icon(Icons.error, size: 26)
                        : const _PulsingWarningIcon(),
                    onPressed: () => _showBudgetWarnings(warnings),
                  ),
          ),
          _FinanceTabs(
            selected: _tab,
            onSelect: (tab) => setState(() => _tab = tab),
          ),
          const SizedBox(height: 24),
          AppEntrance(
            trigger: _tab,
            offset: 20,
            child: switch (_tab) {
              FinanceTab.dashboard => _dashboard(
                state,
                overview,
                people,
                locale,
              ),
              FinanceTab.expenses => _expensesTab(
                state,
                overview,
                people,
                locale,
              ),
              FinanceTab.debts => DebtsTab(people: people),
              FinanceTab.analysis => _analysis(state, overview, people, locale),
            },
          ),
        ],
      ),
    );
  }

  void _retry() => ref.invalidate(financeOverviewProvider(_month));

  // -- Dashboard -----------------------------------------------------------

  Future<void> _editPlan({
    required String title,
    required FinancePlan? plan,
    String? member,
  }) async {
    final scope = ref.read(householdScopeProvider);
    final repository = ref.read(financeRepositoryProvider);
    if (scope == null || repository == null) return;
    final saved = await showAppSheet<bool>(
      context: context,
      builder: (_) => _PlanEditor(
        title: title,
        scope: scope,
        repository: repository,
        month: _month,
        member: member,
        plan: plan,
      ),
    );
    if (saved == true && mounted) invalidateFinanceFrom(ref);
  }

  List<String> _budgetWarnings(FinanceOverview? overview, String locale) {
    if (overview == null || _tab == FinanceTab.debts) return const [];
    final s = context.strings;
    final summary = FinanceSummary(
      overview,
      overview.allocations.keys.toList(),
    );
    final gap = summary.allocationGap;
    final remaining = summary.remaining;
    String money(int amount) => currencyText(amount, overview.currency, locale);
    return [
      if (_tab != FinanceTab.expenses && gap != null && gap != 0)
        gap > 0
            ? s.financeAllocationsShort(
                money(summary.combinedAllocations!),
                money(summary.target!),
                money(gap),
              )
            : s.financeAllocationsOver(
                money(summary.combinedAllocations!),
                money(summary.target!),
                money(-gap),
              ),
      if (remaining != null && remaining < 0)
        s.financeCurrentSpendingOverBudget(money(-remaining)),
    ];
  }

  Future<void> _showBudgetWarnings(List<String> warnings) async {
    final s = context.strings;
    await showAppDialog<void>(
      context: context,
      backdropBlur: 3,
      backdropOpacity: 0.18,
      builder: (dialogContext) => AlertDialog(
        constraints: const BoxConstraints(maxWidth: 300),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: AppColors.paper,
        titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        scrollable: true,
        title: Row(
          children: [
            const Icon(Icons.error, color: AppColors.error, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.financeBudgetWarnings,
                style: AppTypography.heading(16)
                    .copyWith(color: AppColors.error),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: AppLabel(s.close),
          ),
        ],
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, warning) in warnings.indexed) ...[
              if (index > 0) const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      '•',
                      style: AppTypography.body(13, AppColors.error),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      warning,
                      style: AppTypography.body(13, AppColors.error),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dashboard(
    AsyncValue<FinanceOverview?> state,
    FinanceOverview? overview,
    List<WorkspacePerson> people,
    String locale,
  ) {
    final s = context.strings;
    final currency =
        overview?.currency ??
        ref.read(householdScopeProvider)?.workspace.currency ??
        'EUR';
    final loading = overview == null && !state.hasError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MonthSelect(month: _month, onChanged: _setMonth),
        const SizedBox(height: 24),
        if (state.hasError) HouseholdLoadFailure(onRetry: _retry),
        _PlanCard(
          title:
              '${s.financeTargetBudget} · ${DateFormat.MMMM(locale).format(_month)}',
          plan: overview?.target,
          currency: currency,
          locale: locale,
          loading: loading,
          onEdit: overview == null
              ? null
              : () => _editPlan(
                  title: s.financeTargetBudget,
                  plan: overview.target,
                ),
        ),
        const SizedBox(height: 32),
        AppSectionTitle(s.financeAllocation),
        for (final (index, person) in people.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _PlanCard(
              title: person.name,
              member: true,
              accent: index == 0 ? AppColors.navy : AppColors.gold,
              plan: overview?.allocations[person.id],
              currency: currency,
              locale: locale,
              loading: loading,
              onEdit: overview == null
                  ? null
                  : () => _editPlan(
                      title: '${s.financePlannedAllocation} · ${person.name}',
                      plan: overview.allocations[person.id],
                      member: person.id,
                    ),
            ),
          ),
      ],
    );
  }

  // -- Expenses ------------------------------------------------------------

  Widget _expensesTab(
    AsyncValue<FinanceOverview?> state,
    FinanceOverview? overview,
    List<WorkspacePerson> people,
    String locale,
  ) {
    final s = context.strings;
    final rows = overview?.occurrences;
    final sorted = [...?rows]
      ..sort(
        (a, b) => _byName
            ? a.title.toLowerCase().compareTo(b.title.toLowerCase())
            : a.occurrenceOn.compareTo(b.occurrenceOn),
      );
    final categories = {for (final row in sorted) row.category}.toList();
    final columns = people.take(2).toList();
    final ready = ref.watch(householdScopeProvider) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.financeFilters.toUpperCase(),
                style: AppTypography.section(),
              ),
            ),
            Tooltip(
              message: s.householdAdd,
              child: Pressable(
                scale: 0.9,
                semanticLabel: s.householdAdd,
                onTap: !ready
                    ? null
                    : () => openExpenseEditor(
                        context,
                        ref,
                        day: _defaultDay(),
                        extraCategories: categories,
                      ),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: AppShadows.lg,
                  ),
                  alignment: Alignment.center,
                  child: const FaIcon(
                    FontAwesomeIcons.plus,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: MonthSelect(
                month: _month,
                compact: true,
                onChanged: _setMonth,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GoldSelect<bool>(
                value: _byName,
                icon: FontAwesomeIcons.arrowUpWideShort,
                options: [
                  (false, s.financeSortDate),
                  (true, s.financeSortName),
                ],
                onChanged: (value) => setState(() => _byName = value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (state.hasError) HouseholdLoadFailure(onRetry: _retry),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.paper,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gray200, width: 2),
            boxShadow: AppShadows.soft,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.gray50,
                    border: Border(
                      bottom: BorderSide(color: AppColors.gray200, width: 2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: AppLabel(s.financeTransaction, size: 10)),
                      for (final (index, person) in columns.indexed)
                        SizedBox(
                          width: _amountColumnWidth,
                          child: Text(
                            person.name.toUpperCase(),
                            textAlign: TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.label(
                              index == 0 ? AppColors.gold : AppColors.navy,
                              10,
                            ),
                          ),
                        ),
                      const SizedBox(width: 28),
                    ],
                  ),
                ),
                // A failed load is reported by the card above; it is not an
                // empty month.
                if (rows == null)
                  state.hasError
                      ? const SizedBox.shrink()
                      : const AppLoadingIndicator()
                else if (sorted.isEmpty)
                  AppEmptyState(message: s.financeNoExpenses)
                else
                  for (final row in sorted)
                    _ExpenseRow(
                      row: row,
                      columns: columns,
                      people: people,
                      locale: locale,
                      onTap: () => openExpenseEditor(
                        context,
                        ref,
                        occurrence: row,
                        extraCategories: categories,
                      ),
                      onDelete: () =>
                          deleteExpenseOccurrence(context, ref, row),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  DateTime _defaultDay() {
    final now = DateTime.now();
    return now.year == _month.year && now.month == _month.month
        ? DateUtils.dateOnly(now)
        : _month;
  }

  // -- Analysis ------------------------------------------------------------

  Widget _analysis(
    AsyncValue<FinanceOverview?> state,
    FinanceOverview? overview,
    List<WorkspacePerson> people,
    String locale,
  ) {
    final s = context.strings;
    if (state.hasError) return HouseholdLoadFailure(onRetry: _retry);
    if (overview == null) return const AppLoadingIndicator();
    final members = people.take(2).toList();
    final summary = FinanceSummary(overview, [
      for (final person in members) person.id,
    ]);
    final currency = overview.currency;
    String money(int minor) => currencyText(minor, currency, locale);
    final spent = summary.spent;
    final budget = summary.target;
    final paid = [
      for (final person in members) (person.name, summary.paidBy(person.id)),
    ];
    final paidTotal = paid.fold<int>(0, (sum, member) => sum + member.$2);
    final savings = [
      for (final person in members)
        (person.name, summary.remainingAllocation(person.id)),
    ];
    final hasAllocations = savings.any((member) => member.$2 != null);
    final positiveSavings = savings.fold<int>(
      0,
      (sum, member) => sum + math.max(0, member.$2 ?? 0),
    );
    final categories = summary.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final others = summary.otherCurrencies;
    final utilization = summary.utilizationPercent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MonthSelect(month: _month, onChanged: _setMonth),
        const SizedBox(height: 24),
        _ChartCard(
          title: s.financeBudgetVsSpent,
          bars: budget == null
              ? null
              : _scaledBars([
                  (s.financeBudgetLabel, budget, AppColors.success),
                  (s.financeExpenses, spent, AppColors.error),
                ]),
          empty: budget == null
              ? Column(
                  children: [
                    AppEmptyState(
                      message: s.financeNoBudget,
                      faIcon: FontAwesomeIcons.chartColumn,
                    ),
                    AppButton(
                      s.financeTargetBudget,
                      tone: AppButtonTone.gold,
                      onPressed: () =>
                          _editPlan(title: s.financeTargetBudget, plan: null),
                    ),
                    const SizedBox(height: 24),
                  ],
                )
              : null,
          footer: budget == null
              ? null
              : Row(
                  children: [
                    _StatBox(
                      s.financeSavings,
                      money(budget - spent),
                      color: budget - spent < 0
                          ? AppColors.error
                          : AppColors.navy,
                    ),
                    const SizedBox(width: 8),
                    _StatBox(
                      s.financeStatus,
                      utilization == null ? '—' : '$utilization%',
                      color: spent <= budget
                          ? AppColors.success
                          : AppColors.error,
                    ),
                    const SizedBox(width: 8),
                    _StatBox(
                      s.financeMonth,
                      toBeginningOfSentenceCase(
                        DateFormat.MMMM(locale).format(_month),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 48),
        _ChartCard(
          title: s.financeMonthly,
          bars: paidTotal == 0
              ? null
              : _scaledBars([
                  for (final (index, (name, total)) in paid.indexed)
                    (name, total, index == 0 ? AppColors.gold : AppColors.navy),
                ]),
          empty: paidTotal == 0
              ? AppEmptyState(message: s.financeNoExpenses)
              : null,
          footer: Column(
            children: [
              for (final (index, (name, total)) in paid.indexed)
                _BreakdownRow(
                  label: name,
                  value: money(total),
                  percent: paidTotal == 0
                      ? 0
                      : (total / paidTotal * 100).round(),
                  percentColor: index == 0
                      ? AppColors.gold
                      : AppColors.navyA(0.4),
                ),
            ],
          ),
        ),
        const SizedBox(height: 48),
        _ChartCard(
          title: s.financeSavingsMonthly,
          bars: !hasAllocations
              ? null
              : _scaledBars([
                  for (final (index, (name, value)) in savings.indexed)
                    (
                      name,
                      math.max(0, value ?? 0),
                      index == 0 ? AppColors.gold : AppColors.navy,
                    ),
                ]),
          empty: !hasAllocations
              ? AppEmptyState(
                  message: s.financeNoAllocation,
                  faIcon: FontAwesomeIcons.piggyBank,
                )
              : null,
          footer: Column(
            children: [
              for (final (index, (name, value)) in savings.indexed)
                _BreakdownRow(
                  label: name,
                  value: value == null ? '—' : money(value),
                  valueColor: (value ?? 0) < 0 ? AppColors.error : null,
                  percent: value == null || value <= 0 || positiveSavings == 0
                      ? 0
                      : (value / positiveSavings * 100).round(),
                  percentColor: index == 0
                      ? AppColors.gold
                      : AppColors.navyA(0.4),
                ),
              if (summary.combinedAllocations != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    _StatBox(
                      s.financeAllocationTotal,
                      money(summary.combinedAllocations!),
                    ),
                    const SizedBox(width: 8),
                    _StatBox(
                      s.financeAllocationGap,
                      summary.allocationGap == null
                          ? '—'
                          : money(summary.allocationGap!),
                      color: (summary.allocationGap ?? 0) != 0
                          ? AppColors.error
                          : AppColors.navy,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 48),
          AppCard(
            radius: 24,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  s.householdCategories.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: AppTypography.label(AppColors.navy, 11),
                ),
                const SizedBox(height: 24),
                for (final entry in categories)
                  _BreakdownRow(
                    label: entry.key,
                    icon: expenseCategoryStyle(s, entry.key),
                    value: money(entry.value),
                    percent: spent == 0
                        ? 0
                        : (entry.value / spent * 100).round(),
                    percentColor: AppColors.gold,
                  ),
              ],
            ),
          ),
        ],
        if (others.isNotEmpty) ...[
          const SizedBox(height: 24),
          AppLabel(
            '${s.financeOtherCurrencies}: ${others.entries.map((e) => currencyText(e.value, e.key, locale)).join(' · ')}',
            color: AppColors.gray400,
            size: 9,
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );
  }
}

/// Bar heights for [_ChartCard]: the largest value fills the 160 px chart
/// and every bar keeps the reference's 10 px minimum, so values above the
/// budget can never overflow the chart (AUD-003).
List<(String, double, Color)> _scaledBars(List<(String, int, Color)> values) {
  final largest = values.fold<int>(0, (top, value) => math.max(top, value.$2));
  return [
    for (final (label, value, color) in values)
      (
        label,
        largest <= 0 ? 10.0 : math.max(10.0, value / largest * 160),
        color,
      ),
  ];
}

// ---------------------------------------------------------------------------

class _PulsingWarningIcon extends StatefulWidget {
  const _PulsingWarningIcon();

  @override
  State<_PulsingWarningIcon> createState() => _PulsingWarningIconState();
}

class _PulsingWarningIconState extends State<_PulsingWarningIcon>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat(reverse: true);
  late final _scale = CurvedAnimation(
    parent: _pulse,
    curve: Curves.easeInOut,
  ).drive(Tween<double>(begin: 1, end: 1.22));

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: const Icon(Icons.error, size: 26));
}

class _FinanceTabs extends StatelessWidget {
  const _FinanceTabs({required this.selected, required this.onSelect});
  final FinanceTab selected;
  final ValueChanged<FinanceTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final tabs = [
      (FinanceTab.dashboard, s.financeDashboard),
      (FinanceTab.expenses, s.financeExpenses),
      (FinanceTab.debts, s.financeDebts),
      (FinanceTab.analysis, s.financeAnalysis),
    ];
    // `flex justify-between overflow-x-auto`: spread across the width, and
    // scroll horizontally when the labels do not fit.
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.goldA(0.3), width: 2),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: IntrinsicWidth(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final (tab, label) in tabs)
                    Semantics(
                      selected: tab == selected,
                      button: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect(tab),
                        child: Transform.translate(
                          offset: const Offset(0, 2),
                          child: AnimatedContainer(
                            duration: AppMotion.quick,
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: tab == selected
                                      ? AppColors.gold
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Text(
                              label.toUpperCase(),
                              softWrap: false,
                              style: AppTypography.label(
                                tab == selected
                                    ? AppColors.gold
                                    : AppColors.gray300,
                                10,
                                0.1,
                                tab == selected
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BigAmount extends StatelessWidget {
  const _BigAmount({
    required this.text,
    required this.currency,
    this.size = 30,
  });

  factory _BigAmount.minor(
    int minor,
    String currency,
    String locale, {
    double size = 30,
  }) {
    final format = NumberFormat.currency(
      locale: locale,
      name: currency,
      symbol: '',
      decimalDigits: minor % 100 == 0 ? 0 : 2,
    );
    return _BigAmount(
      text: format.format(minor / 100).trim(),
      currency: currencySymbol(currency, locale),
      size: size,
    );
  }

  final String text;
  final String? currency;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Flexible(
        child: Text(
          text,
          style: AppTypography.heading(size)
              .copyWith(fontFeatures: const [FontFeature.liningFigures()]),
        ),
      ),
      if (currency != null) ...[
        const SizedBox(width: 8),
        Text(
          currency!,
          style: AppTypography.body(
            size * 0.6,
            AppColors.gold,
            FontWeight.w700,
          ),
        ),
      ],
    ],
  );
}

/// Target budget card (`border-2 border-gold p-6 rounded-2xl` with the
/// pencil control and the Recurring badge) or a member allocation card with
/// the round user icon.
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.plan,
    required this.currency,
    required this.locale,
    required this.loading,
    required this.onEdit,
    this.member = false,
    this.accent = AppColors.navy,
  });
  final String title;
  final FinancePlan? plan;
  final String currency;
  final String locale;
  final bool loading;
  final VoidCallback? onEdit;
  final bool member;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final header = member
        ? Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: FaIcon(
                  FontAwesomeIcons.solidUser,
                  size: 12,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.label(AppColors.navy, 12),
                ),
              ),
            ],
          )
        : Text(
            title.toUpperCase(),
            style: AppTypography.section(AppColors.navy),
          );
    return AppCard(
      padding: const EdgeInsets.all(24),
      onTap: onEdit,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(right: 24, bottom: member ? 16 : 24),
                child: Row(
                  children: [
                    Expanded(child: header),
                    if (plan?.recurring == true) ...[
                      const SizedBox(width: 8),
                      const RecurringPill(),
                    ],
                  ],
                ),
              ),
              if (loading)
                const AppLoadingIndicator()
              else if (plan == null)
                _BigAmount(text: '—', currency: null, size: member ? 24 : 30)
              else
                _BigAmount.minor(
                  plan!.amountMinor,
                  currency,
                  locale,
                  size: member ? 24 : 30,
                ),
            ],
          ),
          Positioned(
            top: -8,
            right: -8,
            child: Tooltip(
              message: s.householdEdit,
              child: Pressable(
                semanticLabel: '${s.householdEdit} · $title',
                onTap: onEdit,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: FaIcon(
                    FontAwesomeIcons.solidPenToSquare,
                    size: 12,
                    color: AppColors.gray300,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Budget or allocation editor in the original bottom-sheet style.
class _PlanEditor extends StatefulWidget {
  const _PlanEditor({
    required this.title,
    required this.scope,
    required this.repository,
    required this.month,
    required this.member,
    required this.plan,
  });
  final String title;
  final HouseholdScope scope;
  final FinanceRepository repository;
  final DateTime month;
  final String? member;
  final FinancePlan? plan;

  @override
  State<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<_PlanEditor> {
  late final _amount = TextEditingController(
    text: widget.plan == null
        ? ''
        : (widget.plan!.amountMinor / 100).toStringAsFixed(2),
  );
  late bool _recurring = widget.plan?.recurring ?? true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final amount = amountInMinorUnits(_amount.text, allowZero: true);
    if (amount == null) {
      setState(() => _error = s.householdInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final overview = await widget.repository.overview(
        widget.scope,
        widget.month,
      );
      if (!mounted) return;
      final member = widget.member;
      final target = member == null ? amount : overview.target?.amountMinor;
      final plans = overview.allocations;
      if (target != null &&
          (member != null || plans.values.any((plan) => plan != null))) {
        final combined = plans.entries
            .where((entry) => entry.key != member)
            .fold(
              member == null ? 0 : amount,
              (sum, entry) => sum + (entry.value?.amountMinor ?? 0),
            );
        if (combined != target) {
          String money(int value) =>
              currencyText(value, overview.currency, locale);
          final confirmed = await confirmFinanceWarning(
            context,
            title: s.financeAllocationMismatch,
            message: combined < target
                ? s.financeAllocationsShort(
                    money(combined),
                    money(target),
                    money(target - combined),
                  )
                : s.financeAllocationsOver(
                    money(combined),
                    money(target),
                    money(combined - target),
                  ),
          );
          if (!mounted || !confirmed) return;
        }
      }
      await widget.repository.setPlan(
        widget.scope,
        month: widget.month,
        member: widget.member,
        amountMinor: amount,
        recurring: _recurring,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = financeErrorText(s, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSheetTitle(
            widget.title,
            caption: DateFormat.yMMMM(locale).format(widget.month),
          ),
          FinanceField(
            label: s.householdAmount,
            controller: _amount,
            enabled: !_busy,
            number: true,
            maxLength: 12,
            suffix: currencySymbol(widget.scope.workspace.currency, locale),
          ),
          AppFieldLabel(s.financeRecurrence),
          AppChoiceChips<bool>(
            options: [
              (true, s.financeEveryMonth),
              (false, s.financeThisMonthOnly),
            ],
            value: _recurring,
            selectedColor: AppColors.gold,
            onChanged: _busy
                ? null
                : (value) => setState(() => _recurring = value),
          ),
          const SizedBox(height: 28),
          if (_busy) const AppLoadingIndicator(),
          if (_error != null) FinanceFormError(_error!),
          AppButton(
            s.profileSaveChanges,
            tone: AppButtonTone.gold,
            onPressed: _busy ? null : _save,
          ),
          AppSheetCancel(
            onPressed: _busy ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({
    required this.row,
    required this.columns,
    required this.people,
    required this.locale,
    required this.onTap,
    required this.onDelete,
  });
  final ExpenseOccurrence row;
  final List<WorkspacePerson> columns;
  final List<WorkspacePerson> people;
  final String locale;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    String money(int minor) => currencyText(minor, row.currency, locale);
    final known = {for (final person in columns) person.id};
    final others = [
      for (final payment in row.payments)
        if (!known.contains(payment.memberId))
          '${personName(payment.memberId, people, s.householdFormerMember)} '
              '${money(payment.amountMinor)}',
    ];
    final details = [
      row.category,
      DateFormat.MMMd(locale).format(row.occurrenceOn),
      ...others,
    ];
    return Material(
      color: AppColors.paper,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.gray100)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            row.title,
                            style: AppTypography.body(
                              12,
                              AppColors.navy,
                              FontWeight.w700,
                            ).copyWith(height: 1.25),
                          ),
                        ),
                        if (row.recurring) ...[
                          const SizedBox(width: 8),
                          const FaIcon(
                            FontAwesomeIcons.repeat,
                            size: 8,
                            color: AppColors.gold,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      details.join(' · ').toUpperCase(),
                      style: AppTypography.label(
                        AppColors.gray400,
                        9,
                        0.1,
                        FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              // One line per amount, like the reference table: the member's
              // payment, or 0.00 when they did not pay. Long amounts shrink
              // instead of wrapping.
              for (final (index, person) in columns.indexed)
                Container(
                  width: _amountColumnWidth,
                  padding: const EdgeInsets.only(left: 8),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      tableAmount(row.paidBy(person.id), row.currency, locale),
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.right,
                      style:
                          AppTypography.body(
                            11,
                            index == 0 ? AppColors.gold : AppColors.navy,
                            FontWeight.w700,
                          ).copyWith(
                            fontFeatures: const [FontFeature.liningFigures()],
                          ),
                    ),
                  ),
                ),
              if (columns.isEmpty)
                Text(
                  money(row.amountMinor),
                  style: AppTypography.body(
                    11,
                    AppColors.navy,
                    FontWeight.w700,
                  ),
                ),
              SizedBox(
                width: 28,
                child: _RowMenu(onEdit: onTap, onDelete: onDelete),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Width of each member's amount column, shared by the header and rows.
const double _amountColumnWidth = 84;

enum _RowAction { edit, delete }

/// Three-dot menu at the end of an expense row: Edit and Delete. Delete asks
/// for confirmation in [deleteExpenseOccurrence]; Edit opens the editor,
/// which confirms before saving.
class _RowMenu extends StatelessWidget {
  const _RowMenu({required this.onEdit, required this.onDelete});
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    PopupMenuItem<_RowAction> item(
      _RowAction value,
      FaIconData icon,
      String label,
      Color color, {
      bool enabled = true,
    }) => PopupMenuItem(
      value: value,
      enabled: enabled,
      height: 44,
      child: Row(
        children: [
          FaIcon(icon, size: 12, color: color),
          const SizedBox(width: 12),
          Text(label, style: AppTypography.body(12, color, FontWeight.w600)),
        ],
      ),
    );
    return PopupMenuButton<_RowAction>(
      tooltip: s.householdActions,
      padding: EdgeInsets.zero,
      iconSize: 12,
      color: AppColors.paper,
      elevation: 6,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.gray100),
      ),
      icon: const FaIcon(
        FontAwesomeIcons.ellipsisVertical,
        size: 12,
        color: AppColors.gray400,
      ),
      onSelected: (action) => switch (action) {
        _RowAction.edit => onEdit(),
        _RowAction.delete => onDelete?.call(),
      },
      itemBuilder: (_) => [
        item(
          _RowAction.edit,
          FontAwesomeIcons.pen,
          s.householdEdit,
          AppColors.navy,
        ),
        item(
          _RowAction.delete,
          FontAwesomeIcons.solidTrashCan,
          s.householdDelete,
          AppColors.danger,
          enabled: onDelete != null,
        ),
      ],
    );
  }
}

/// Analysis card (`rounded-3xl border-2 border-gold p-6`) with animated
/// bars that grow from 0 (`duration 1s, ease backOut`, second bar delayed
/// 0.2 s) above a `border-b-2 border-gold/20` baseline.
class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.bars,
    this.footer,
    this.empty,
  });
  final String title;
  final List<(String, double, Color)>? bars;
  final Widget? footer;
  final Widget? empty;

  @override
  Widget build(BuildContext context) => AppCard(
    radius: 24,
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        if (bars != null)
          Container(
            height: 224,
            margin: const EdgeInsets.only(bottom: 24),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppColors.goldA(0.2), width: 2),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (index, (label, height, color)) in bars!.indexed)
                  SizedBox(
                    width: 64,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _GrowBar(
                          height: height,
                          color: color,
                          delay: Duration(milliseconds: index * 200),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          label.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.label(AppColors.gray400, 9, 0),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          )
        else
          ?empty,
        Text(
          title.toUpperCase(),
          textAlign: TextAlign.center,
          style: AppTypography.label(AppColors.navy, 11).copyWith(height: 1.25),
        ),
        if (footer != null && bars != null) ...[
          const SizedBox(height: 24),
          footer!,
        ],
      ],
    ),
  );
}

class _GrowBar extends StatefulWidget {
  const _GrowBar({
    required this.height,
    required this.color,
    required this.delay,
  });
  final double height;
  final Color color;
  final Duration delay;

  @override
  State<_GrowBar> createState() => _GrowBarState();
}

class _GrowBarState extends State<_GrowBar>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppMotion.bars,
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.backOut,
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, _) => Container(
        height: math.max(0, widget.height * (reduced ? 1 : _curve.value)),
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          boxShadow: AppShadows.sm,
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox(this.label, this.value, {this.color = AppColors.navy});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.goldA(0.1), width: 2),
      ),
      child: Column(
        children: [
          AppLabel(
            label,
            color: color == AppColors.error ? color : AppColors.gray400,
            size: 8,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTypography.body(12, color, FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.value,
    required this.percent,
    required this.percentColor,
    this.icon,
    this.valueColor,
  });
  final String label;
  final String value;
  final int percent;
  final Color percentColor;
  final (FaIconData, Color)? icon;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.goldA(0.1), width: 2),
    ),
    child: Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: icon!.$2,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: FaIcon(icon!.$1, size: 10, color: Colors.white),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.label(AppColors.navy, 10, 0),
          ),
        ),
        Text(
          value,
          style: AppTypography.body(
            10,
            valueColor ?? AppColors.navy,
            FontWeight.w700,
          ),
        ),
        const SizedBox(width: 16),
        Text(
          '$percent%',
          style: AppTypography.body(10, percentColor, FontWeight.w700),
        ),
      ],
    ),
  );
}
