import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'household_actions.dart';
import 'household_data.dart';
import 'record_editor.dart';

enum _FinanceTab { dashboard, expenses, analysis }

/// Production finance module in the original layout: the tab strip, the
/// budget and allocation cards, the transaction table and the animated
/// analysis charts, all backed by `expenses` and `household_budgets`.
class FinanceView extends ConsumerStatefulWidget {
  const FinanceView({super.key});

  @override
  ConsumerState<FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends ConsumerState<FinanceView>
    with HouseholdActions {
  _FinanceTab _tab = _FinanceTab.dashboard;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _byName = false;

  HouseholdQuery get _expenseQuery =>
      (table: HouseholdTable.expenses, month: _month);
  HouseholdQuery get _budgetQuery =>
      (table: HouseholdTable.budgets, month: _month);

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final scope = ref.watch(householdScopeProvider);
    final expenses = ref.watch(householdRowsProvider(_expenseQuery));
    final budgets = ref.watch(householdRowsProvider(_budgetQuery));
    final people =
        ref.watch(workspacePeopleProvider).asData?.value ??
        const <WorkspacePerson>[];
    final rows = expenses.asData?.value;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final primary =
        budgets.asData?.value.firstOrNull?['currency'] as String? ??
        scope?.workspace.currency ??
        'EUR';
    final categories = {
      for (final row in rows ?? const <HouseholdRow>[])
        row['category'] as String,
    }.toList();

    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(title: s.finance),
          _FinanceTabs(
            selected: _tab,
            onSelect: (tab) => setState(() => _tab = tab),
          ),
          const SizedBox(height: 24),
          if (busy) const AppLoadingIndicator(),
          AppEntrance(
            trigger: _tab,
            offset: 20,
            child: switch (_tab) {
              _FinanceTab.dashboard => _dashboard(
                rows,
                expenses,
                budgets,
                people,
                primary,
                locale,
              ),
              _FinanceTab.expenses => _expensesTab(
                rows,
                expenses,
                people,
                categories,
                locale,
              ),
              _FinanceTab.analysis => _analysis(
                rows,
                budgets.asData?.value,
                people,
                primary,
                locale,
              ),
            },
          ),
        ],
      ),
    );
  }

  // -- Dashboard -----------------------------------------------------------

  Widget _dashboard(
    List<HouseholdRow>? rows,
    AsyncValue<List<HouseholdRow>> expenseState,
    AsyncValue<List<HouseholdRow>> budgetState,
    List<WorkspacePerson> people,
    String primary,
    String locale,
  ) {
    final s = context.strings;
    final budgetRows = budgetState.asData?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MonthSelect(
          month: _month,
          onChanged: (month) => setState(() => _month = month),
        ),
        const SizedBox(height: 24),
        if (budgetState.hasError)
          HouseholdLoadFailure(
            onRetry: () => ref.invalidate(householdRowsProvider(_budgetQuery)),
          ),
        AppCard(
          padding: const EdgeInsets.all(24),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 32, bottom: 24),
                    child: Text(
                      '${s.householdBudget} · ${DateFormat.MMMM(locale).format(_month)}'
                          .toUpperCase(),
                      style: AppTypography.section(AppColors.navy),
                    ),
                  ),
                  if (budgetState.isLoading && budgetRows == null)
                    const AppLoadingIndicator()
                  else if (budgetRows == null || budgetRows.isEmpty)
                    _BigAmount(text: '—', currency: null)
                  else
                    for (final budget in budgetRows)
                      Pressable(
                        scale: 0.98,
                        semanticLabel: s.householdEdit,
                        onTap: () => openEditor(
                          HouseholdTable.budgets,
                          row: budget,
                          day: _month,
                        ),
                        child: _BigAmount.minor(
                          budget['amount_minor'] as int,
                          budget['currency'] as String,
                          locale,
                        ),
                      ),
                ],
              ),
              Positioned(
                top: -8,
                right: -8,
                child: Tooltip(
                  message: s.householdEdit,
                  child: Pressable(
                    semanticLabel: s.householdBudget,
                    onTap: budgetState.isLoading
                        ? null
                        : () => openEditor(
                            HouseholdTable.budgets,
                            row: budgetRows?.firstOrNull,
                            day: _month,
                          ),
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
        ),
        const SizedBox(height: 32),
        AppSectionTitle(s.financeAllocation),
        if (expenseState.hasError)
          HouseholdLoadFailure(
            onRetry: () => ref.invalidate(householdRowsProvider(_expenseQuery)),
          )
        else if (rows == null)
          const AppLoadingIndicator()
        else
          for (final (index, person) in people.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _MemberCard(
                name: person.name,
                accent: index == 0 ? AppColors.navy : AppColors.gold,
                totals: currencyTotals(
                  rows.where((row) => row['paid_by'] == person.id),
                ),
                currency: primary,
                locale: locale,
              ),
            ),
      ],
    );
  }

  // -- Expenses ------------------------------------------------------------

  Widget _expensesTab(
    List<HouseholdRow>? rows,
    AsyncValue<List<HouseholdRow>> state,
    List<WorkspacePerson> people,
    List<String> categories,
    String locale,
  ) {
    final s = context.strings;
    final sorted = [...?rows]
      ..sort(
        (a, b) => _byName
            ? (a['title'] as String).toLowerCase().compareTo(
                (b['title'] as String).toLowerCase(),
              )
            : (a['spent_on'] as String).compareTo(b['spent_on'] as String),
      );
    final columns = people.take(2).toList();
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
                onTap: busy || ref.read(householdScopeProvider) == null
                    ? null
                    : () => openEditor(
                        HouseholdTable.expenses,
                        day: _defaultDay(),
                        categories: categories,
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
              child: _MonthSelect(
                month: _month,
                compact: true,
                onChanged: (month) => setState(() => _month = month),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _GoldSelect<bool>(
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
        if (state.hasError)
          HouseholdLoadFailure(
            onRetry: () => ref.invalidate(householdRowsProvider(_expenseQuery)),
          ),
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
                          width: 72,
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
                if (rows == null && !state.hasError)
                  const AppLoadingIndicator()
                else if (sorted.isEmpty)
                  AppEmptyState(message: s.financeNoExpenses)
                else
                  for (final row in sorted)
                    _ExpenseRow(
                      row: row,
                      columns: columns,
                      people: people,
                      locale: locale,
                      onTap: () => openEditor(
                        HouseholdTable.expenses,
                        row: row,
                        day: _month,
                        categories: categories,
                      ),
                      onDelete: busy
                          ? null
                          : () => deleteRecord(
                              HouseholdTable.expenses,
                              row['id'] as String,
                            ),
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
    List<HouseholdRow>? rows,
    List<HouseholdRow>? budgets,
    List<WorkspacePerson> people,
    String primary,
    String locale,
  ) {
    final s = context.strings;
    if (rows == null || budgets == null) return const AppLoadingIndicator();
    final primaryRows = rows.where((row) => row['currency'] == primary);
    final spent = primaryRows.fold<int>(
      0,
      (sum, row) => sum + (row['amount_minor'] as int),
    );
    final budget =
        budgets
                .where((row) => row['currency'] == primary)
                .firstOrNull?['amount_minor']
            as int?;
    String money(int minor) => currencyText(minor, primary, locale);
    final members = [
      for (final person in people.take(2))
        (
          person.name,
          primaryRows
              .where((row) => row['paid_by'] == person.id)
              .fold<int>(0, (sum, row) => sum + (row['amount_minor'] as int)),
        ),
    ];
    final memberTotal = members.fold<int>(0, (sum, member) => sum + member.$2);
    final others = currencyTotals(
      rows.where((row) => row['currency'] != primary),
    );
    final byCategory = <String, int>{};
    for (final row in primaryRows) {
      byCategory.update(
        row['category'] as String,
        (sum) => sum + (row['amount_minor'] as int),
        ifAbsent: () => row['amount_minor'] as int,
      );
    }
    final categories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MonthSelect(
          month: _month,
          onChanged: (month) => setState(() => _month = month),
        ),
        const SizedBox(height: 24),
        _ChartCard(
          title: s.financeBudgetVsSpent,
          bars: budget == null
              ? null
              : [
                  (s.financeBudgetLabel, 160.0, AppColors.success),
                  (
                    s.financeExpenses,
                    math.max(10, spent / math.max(budget, 1) * 160),
                    AppColors.error,
                  ),
                ],
          empty: budget == null
              ? Column(
                  children: [
                    AppEmptyState(
                      message: s.financeNoBudget,
                      faIcon: FontAwesomeIcons.chartColumn,
                    ),
                    AppButton(
                      s.householdBudget,
                      tone: AppButtonTone.gold,
                      onPressed: () =>
                          openEditor(HouseholdTable.budgets, day: _month),
                    ),
                    const SizedBox(height: 24),
                  ],
                )
              : null,
          footer: budget == null
              ? null
              : Row(
                  children: [
                    _StatBox(s.financeSavings, money(budget - spent)),
                    const SizedBox(width: 8),
                    _StatBox(
                      s.financeStatus,
                      '${((budget - spent) / budget * 100).round().abs()}%',
                      color: budget - spent > 0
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
          bars: memberTotal == 0
              ? null
              : [
                  for (final (index, (name, total)) in members.indexed)
                    (
                      name,
                      math.max(10.0, total / memberTotal * 160),
                      index == 0 ? AppColors.gold : AppColors.navy,
                    ),
                ],
          empty: memberTotal == 0
              ? AppEmptyState(message: s.financeNoExpenses)
              : null,
          footer: Column(
            children: [
              for (final (index, (name, total)) in members.indexed)
                _BreakdownRow(
                  label: name,
                  value: money(total),
                  percent: memberTotal == 0
                      ? 0
                      : (total / memberTotal * 100).round(),
                  percentColor: index == 0
                      ? AppColors.gold
                      : AppColors.navyA(0.4),
                ),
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

// ---------------------------------------------------------------------------

class _FinanceTabs extends StatelessWidget {
  const _FinanceTabs({required this.selected, required this.onSelect});
  final _FinanceTab selected;
  final ValueChanged<_FinanceTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final tabs = [
      (_FinanceTab.dashboard, s.financeDashboard),
      (_FinanceTab.expenses, s.financeExpenses),
      (_FinanceTab.analysis, s.financeAnalysis),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.goldA(0.3), width: 2),
        ),
      ),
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
                      style: AppTypography.label(
                        tab == selected ? AppColors.gold : AppColors.gray300,
                        10,
                        0.1,
                        tab == selected ? FontWeight.w800 : FontWeight.w700,
                      ),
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

/// Native select styled like the reference (`bg-white border-2 border-gold
/// rounded-xl px-4 py-3 text-[10px] font-bold uppercase`).
class _GoldSelect<T> extends StatelessWidget {
  const _GoldSelect({
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon = FontAwesomeIcons.chevronDown,
  });
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final FaIconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(left: 16, right: 12),
    decoration: BoxDecoration(
      color: AppColors.paper,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.gold, width: 2),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        borderRadius: BorderRadius.circular(16),
        dropdownColor: AppColors.paper,
        icon: FaIcon(icon, size: 8, color: AppColors.gold),
        style: AppTypography.label(AppColors.navy, 10),
        items: [
          for (final (option, label) in options)
            DropdownMenuItem(
              value: option,
              child: Text(
                label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      ),
    ),
  );
}

/// Month selector covering the past two years and the next month.
class _MonthSelect extends StatelessWidget {
  const _MonthSelect({
    required this.month,
    required this.onChanged,
    this.compact = false,
  });
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = DateTime.now();
    final months = {
      for (var offset = 1; offset >= -24; offset--)
        DateTime(now.year, now.month + offset),
      month,
    }.toList()..sort((a, b) => b.compareTo(a));
    return _GoldSelect<DateTime>(
      value: month,
      options: [
        for (final option in months)
          (
            option,
            compact
                ? DateFormat.MMMM(locale).format(option) +
                      (option.year == now.year ? '' : ' ${option.year}')
                : DateFormat.yMMMM(locale).format(option),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class _BigAmount extends StatelessWidget {
  const _BigAmount({required this.text, required this.currency});

  factory _BigAmount.minor(int minor, String currency, String locale) {
    final format = NumberFormat.currency(
      locale: locale,
      name: currency,
      symbol: '',
      decimalDigits: minor % 100 == 0 ? 0 : 2,
    );
    return _BigAmount(
      text: format.format(minor / 100).trim(),
      currency: NumberFormat.simpleCurrency(
        locale: locale,
        name: currency,
      ).currencySymbol,
    );
  }

  final String text;
  final String? currency;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Flexible(
        child: Text(
          text,
          style: AppTypography.heading(30)
              .copyWith(fontFeatures: const [FontFeature.liningFigures()]),
        ),
      ),
      if (currency != null) ...[
        const SizedBox(width: 8),
        Text(
          currency!,
          style: AppTypography.body(18, AppColors.gold, FontWeight.w700),
        ),
      ],
    ],
  );
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({
    required this.name,
    required this.accent,
    required this.totals,
    required this.currency,
    required this.locale,
  });
  final String name;
  final Color accent;
  final Map<String, int> totals;
  final String currency;
  final String locale;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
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
                name.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label(AppColors.navy, 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (totals.isEmpty)
          _BigAmount.minor(0, currency, locale)
        else
          for (final entry in totals.entries)
            _BigAmount.minor(entry.value, entry.key, locale),
      ],
    ),
  );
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
  final HouseholdRow row;
  final List<WorkspacePerson> columns;
  final List<WorkspacePerson> people;
  final String locale;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final amount = currencyText(
      row['amount_minor'] as int,
      row['currency'] as String,
      locale,
    );
    final payer = row['paid_by'] as String?;
    final known = columns.any((person) => person.id == payer);
    final details = [
      row['category'] as String,
      DateFormat.MMMd(locale).format(DateTime.parse(row['spent_on'] as String)),
      if (!known) personName(payer, people, s.householdFormerMember),
      if (row['split_minor'] case final int share)
        '${s.householdPartnerShare} ${currencyText(share, row['currency'] as String, locale)}',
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
                    Text(
                      row['title'] as String,
                      style: AppTypography.body(
                        12,
                        AppColors.navy,
                        FontWeight.w700,
                      ).copyWith(height: 1.25),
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
              for (final (index, person) in columns.indexed)
                SizedBox(
                  width: 72,
                  child: Text(
                    person.id == payer ? amount : '—',
                    textAlign: TextAlign.right,
                    style:
                        AppTypography.body(
                          11,
                          person.id == payer
                              ? (index == 0 ? AppColors.gold : AppColors.navy)
                              : AppColors.gray200,
                          FontWeight.w700,
                        ).copyWith(
                          fontFeatures: const [FontFeature.liningFigures()],
                        ),
                  ),
                ),
              if (columns.isEmpty || !known)
                Text(
                  amount,
                  style: AppTypography.body(
                    11,
                    AppColors.navy,
                    FontWeight.w700,
                  ),
                ),
              SizedBox(
                width: 28,
                child: Tooltip(
                  message: s.householdDelete,
                  child: Pressable(
                    onTap: onDelete,
                    semanticLabel: s.householdDelete,
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: FaIcon(
                        FontAwesomeIcons.solidTrashCan,
                        size: 10,
                        color: AppColors.gray300,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
          AppLabel(label, color: AppColors.gray400, size: 8),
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
  });
  final String label;
  final String value;
  final int percent;
  final Color percentColor;
  final (FaIconData, Color)? icon;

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
          style: AppTypography.body(10, AppColors.navy, FontWeight.w700),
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
