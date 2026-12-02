import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'expense_editor.dart';
import 'finance_data.dart';
import 'finance_view.dart' show FinanceTab, financeTabRequestProvider;
import 'household_actions.dart';
import 'household_data.dart';

enum _Kind { finance, chore, event }

/// Calendar filter: everything, only events, or only payments (expenses).
enum _Filter { all, events, payments }

/// Which side of today the list shows.
enum _When { upcoming, expired }

/// How far ahead (Upcoming) or back (Expired) the list looks for payments.
/// Recurring expenses repeat without end, so the list needs a horizon.
const _agendaDays = 90;

typedef _Activity = ({
  _Kind kind,
  HouseholdRow row,
  ExpenseOccurrence? expense,
  String title,
  String? who,
  String? trailing,
  String? time,
});

const _pink = Color(0xfff472b6);
const _pinkLight = Color(0xfffdf2f8);

/// Production shared calendar in the original layout: gold add button,
/// month navigator, 7-column day grid with activity dots and the spring
/// day sheet. Events come from `calendar_events`; expenses and tasks of
/// the day are shown alongside them as in the original agenda.
class CalendarView extends ConsumerStatefulWidget {
  const CalendarView({super.key});

  @override
  ConsumerState<CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends ConsumerState<CalendarView>
    with HouseholdActions, SingleTickerProviderStateMixin {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  late DateTime _month = DateTime(_day.year, _day.month);
  // The day sheet starts closed: opening Calendar shows the month and the
  // Upcoming list. Tapping a day opens its sheet.
  late final _panel = AnimationController.unbounded(vsync: this, value: 0);
  _Filter _filter = _Filter.all;
  _When _when = _When.upcoming;

  /// The month grid is hidden until the calendar icon is tapped, so the
  /// list is easy to read.
  bool _showGrid = false;

  bool _shows(_Kind kind) => switch (_filter) {
    _Filter.all => true,
    _Filter.events => kind == _Kind.event,
    _Filter.payments => kind == _Kind.finance,
  };

  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 220,
    damping: 25,
  );

  void _sheet(bool open) {
    if (AppMotion.reduced(context)) {
      _panel.value = open ? 1 : 0;
      return;
    }
    _panel.animateWith(
      SpringSimulation(_spring, _panel.value, open ? 1 : 0, _panel.velocity),
    );
  }

  // Each time the Calendar tab is opened (bottom navigation or the Home
  // shortcut) it starts again on the Upcoming list: the tab stays alive in
  // the background, so a previous Expired view or open grid would remain.
  GoRouter? _router;
  bool _onCalendar = true;

  bool _routeIsCalendar() =>
      _router?.routerDelegate.currentConfiguration.uri.path == '/calendar';

  void _routeChanged() {
    final onCalendar = _routeIsCalendar();
    if (onCalendar && !_onCalendar && mounted) {
      setState(() {
        _when = _When.upcoming;
        _filter = _Filter.all;
        _showGrid = false;
      });
      _panel.value = 0;
    }
    _onCalendar = onCalendar;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (router != _router) {
      _router?.routerDelegate.removeListener(_routeChanged);
      _router = router?..routerDelegate.addListener(_routeChanged);
      _onCalendar = _routeIsCalendar();
    }
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_routeChanged);
    _panel.dispose();
    super.dispose();
  }

  List<_Activity> _activities(
    DateTime day,
    List<HouseholdRow> events,
    List<ExpenseOccurrence> expenses,
    List<HouseholdRow> tasks,
    List<WorkspacePerson> people,
    String locale,
  ) {
    final s = context.strings;
    final key = dayKey(day);
    return [
      // One-time expenses on their date and monthly expenses on each
      // occurrence date, once per occurrence.
      for (final occurrence in expenses.where(
        (row) => dayKey(row.occurrenceOn) == key,
      ))
        (
          kind: _Kind.finance,
          row: const <String, dynamic>{},
          expense: occurrence,
          title: occurrence.title,
          who: [
            for (final payment in occurrence.payments)
              personName(payment.memberId, people, s.householdFormerMember),
          ].join(' & '),
          trailing: currencyText(
            occurrence.amountMinor,
            occurrence.currency,
            locale,
          ),
          time: null,
        ),
      for (final row in tasks.where((row) => row['due_on'] == key))
        (
          kind: _Kind.chore,
          row: row,
          expense: null,
          title: row['title'] as String,
          who: row['assigned_to_both'] == true
              ? s.tasksBoth
              : row['assigned_to'] == null
              ? null
              : personName(row['assigned_to'], people, s.householdFormerMember),
          trailing: null,
          time: null,
        ),
      for (final row in events.where((row) => eventOnDay(row, day)))
        (
          kind: _Kind.event,
          row: row,
          expense: null,
          title: row['title'] as String,
          who: (row['category'] as String?)?.isNotEmpty == true
              ? row['category'] as String
              : null,
          trailing: null,
          time: row['all_day'] == true
              ? s.householdAllDay
              : '${DateFormat.Hm(locale).format(DateTime.parse(row['starts_at'] as String).toLocal())}'
                    ' – ${DateFormat.Hm(locale).format(DateTime.parse(row['ends_at'] as String).toLocal())}',
        ),
    ];
  }

  /// Events and payments on one side of today, after the type filter.
  /// Upcoming: events not yet ended and payments from today, soonest first.
  /// Expired: ended events and payments before today, most recent first.
  List<_Activity> _agenda(
    DateTime now,
    List<HouseholdRow> events,
    List<ExpenseOccurrence> expenses,
    List<WorkspacePerson> people,
    String locale, {
    required bool expired,
  }) {
    final s = context.strings;
    final today = DateUtils.dateOnly(now);
    final date = DateFormat.MMMEd(locale);
    final time = DateFormat.Hm(locale);
    DateTime start(HouseholdRow row) => row['all_day'] == true
        ? DateTime.parse(row['start_date'] as String)
        : DateTime.parse(row['starts_at'] as String).toLocal();
    final items = <(DateTime, _Activity)>[
      if (_shows(_Kind.finance))
        for (final occurrence in expenses.where(
          (row) => row.occurrenceOn.isBefore(today) == expired,
        ))
          (
            occurrence.occurrenceOn,
            (
              kind: _Kind.finance,
              row: const <String, dynamic>{},
              expense: occurrence,
              title: occurrence.title,
              who: [
                for (final payment in occurrence.payments)
                  personName(payment.memberId, people, s.householdFormerMember),
              ].join(' & '),
              trailing: currencyText(
                occurrence.amountMinor,
                occurrence.currency,
                locale,
              ),
              time: date.format(occurrence.occurrenceOn),
            ),
          ),
      if (_shows(_Kind.event))
        for (final row in events.where(
          (row) => eventIsUpcoming(row, now) != expired,
        ))
          (
            start(row),
            (
              kind: _Kind.event,
              row: row,
              expense: null,
              title: row['title'] as String,
              who: (row['category'] as String?)?.isNotEmpty == true
                  ? row['category'] as String
                  : null,
              trailing: null,
              time: row['all_day'] == true
                  ? '${date.format(start(row))} · ${s.householdAllDay}'
                  : '${date.format(start(row))} · ${time.format(start(row))}',
            ),
          ),
    ]..sort((a, b) => expired ? b.$1.compareTo(a.$1) : a.$1.compareTo(b.$1));
    return [for (final (_, activity) in items) activity];
  }

  void _open(_Activity activity) => activity.expense != null
      ? openExpenseEditor(context, ref, occurrence: activity.expense)
      : openEditor(
          activity.kind == _Kind.chore
              ? HouseholdTable.tasks
              : HouseholdTable.calendar,
          row: activity.row,
          day: _day,
        );

  /// Opens Finance on its Expenses tab, on the month shown here.
  void _openExpenses() {
    ref
        .read(financeTabRequestProvider.notifier)
        .open(FinanceTab.expenses, month: _day);
    context.go('/finance');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final eventQuery = (table: HouseholdTable.calendar, month: _month);
    // The month grid also shows days of the adjacent weeks.
    final expenseRange = (
      from: _month.subtract(const Duration(days: 7)),
      to: DateTime(_month.year, _month.month + 1, 14),
    );
    const taskQuery = (table: HouseholdTable.tasks, month: null);
    final eventState = ref.watch(householdRowsProvider(eventQuery));
    final events = eventState.asData?.value ?? const <HouseholdRow>[];
    final expenses =
        ref.watch(financeOccurrencesProvider(expenseRange)).asData?.value ??
        const <ExpenseOccurrence>[];
    final tasks =
        ref.watch(householdRowsProvider(taskQuery)).asData?.value ??
        const <HouseholdRow>[];
    final people =
        ref.watch(workspacePeopleProvider).asData?.value ??
        const <WorkspacePerson>[];
    final today = _activities(_day, events, expenses, tasks, people, locale);
    final ready = ref.watch(householdScopeProvider) != null && !busy;
    final now = DateTime.now();
    final todayDate = DateUtils.dateOnly(now);
    // The list: all events (any month) and the payments of the next or the
    // last [_agendaDays] days.
    final expiredView = _when == _When.expired;
    const allEventsQuery = (table: HouseholdTable.calendar, month: null);
    final agendaRange = expiredView
        ? (
            from: todayDate.subtract(const Duration(days: _agendaDays)),
            to: todayDate.subtract(const Duration(days: 1)),
          )
        : (
            from: todayDate,
            to: todayDate.add(const Duration(days: _agendaDays)),
          );
    final agendaEvents = ref.watch(householdRowsProvider(allEventsQuery));
    final agendaPayments = ref.watch(financeOccurrencesProvider(agendaRange));
    final agenda = _agenda(
      now,
      agendaEvents.asData?.value ?? const <HouseholdRow>[],
      agendaPayments.asData?.value ?? const <ExpenseOccurrence>[],
      people,
      locale,
      expired: expiredView,
    );
    final agendaLoading = agendaEvents.isLoading || agendaPayments.isLoading;
    final agendaFailed =
        (agendaEvents.hasError || agendaPayments.hasError) && !agendaLoading;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              children: [
                AppHeader(
                  title: s.calendar,
                  // Calendar icon (show or hide the month grid) and the add
                  // menu: a calendar event (existing form) or an expense,
                  // which opens Finance on its Expenses tab.
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _GridToggle(
                        open: _showGrid,
                        onTap: () => setState(() => _showGrid = !_showGrid),
                      ),
                      const SizedBox(width: 8),
                      _AddMenu(
                        enabled: ready,
                        onSelected: (choice) => switch (choice) {
                          _AddChoice.event => openEditor(
                            HouseholdTable.calendar,
                            day: _day,
                          ),
                          _AddChoice.expense => _openExpenses(),
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.gold,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: AppShadows.soft,
                          ),
                          alignment: Alignment.center,
                          child: const FaIcon(
                            FontAwesomeIcons.plus,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // Item type filter. Upcoming or expired is chosen from the
                // list heading below.
                AppChoiceChips<_Filter>(
                  options: [
                    (_Filter.all, s.calendarFilterAll),
                    (_Filter.events, s.calendarFilterEvents),
                    (_Filter.payments, s.calendarFilterPayments),
                  ],
                  value: _filter,
                  onChanged: (value) => setState(() => _filter = value),
                ),
                const SizedBox(height: 24),
                if (_showGrid) ...[
                  _MonthNavigator(
                    label: toBeginningOfSentenceCase(
                      DateFormat.yMMMM(locale).format(_month),
                    ),
                    onChange: (offset) => setState(() {
                      _month = DateTime(_month.year, _month.month + offset);
                      _day = _month;
                    }),
                  ),
                  const SizedBox(height: 24),
                  if (eventState.hasError && !eventState.isLoading)
                    HouseholdLoadFailure(
                      onRetry: () =>
                          ref.invalidate(householdRowsProvider(eventQuery)),
                    ),
                  _Weekdays(locale: locale),
                  const SizedBox(height: 8),
                  _MonthGrid(
                    month: _month,
                    selected: _day,
                    kinds: (day) => {
                      for (final activity in _activities(
                        day,
                        events,
                        expenses,
                        tasks,
                        people,
                        locale,
                      ))
                        if (_shows(activity.kind)) activity.kind,
                    },
                    today: todayDate,
                    onSelect: (day) {
                      setState(() {
                        _day = day;
                        if (day.month != _month.month) {
                          _month = DateTime(day.year, day.month);
                        }
                      });
                      _sheet(true);
                    },
                  ),
                  if (eventState.isLoading) const AppLoadingIndicator(),
                  const SizedBox(height: 12),
                  const _ExpiredLegend(),
                  const SizedBox(height: 28),
                ],
                if (busy) const AppLoadingIndicator(),
                _WhenSelect(
                  value: _when,
                  onChanged: (value) => setState(() => _when = value),
                ),
                if (agendaFailed)
                  HouseholdLoadFailure(
                    onRetry: () => ref
                      ..invalidate(householdRowsProvider(allEventsQuery))
                      ..invalidate(financeOccurrencesProvider(agendaRange)),
                  )
                else if (agenda.isEmpty && agendaLoading)
                  const AppLoadingIndicator()
                else if (agenda.isEmpty)
                  AppEmptyState(
                    message: expiredView
                        ? s.calendarNoExpired
                        : s.calendarNoUpcoming,
                    faIcon: FontAwesomeIcons.calendarCheck,
                  )
                else
                  for (final activity in agenda)
                    _ActivityCard(
                      activity: activity,
                      expired: expiredView,
                      onTap: () => _open(activity),
                      onDelete: activity.kind == _Kind.event && !busy
                          ? () => deleteRecord(
                              HouseholdTable.calendar,
                              activity.row['id'] as String,
                            )
                          : null,
                    ),
              ],
            ),
            Positioned.fill(
              top: 64,
              child: AnimatedBuilder(
                animation: _panel,
                builder: (context, child) => _panel.value <= 0.001
                    ? const SizedBox.shrink()
                    : FractionalTranslation(
                        translation: Offset(0, 1 - _panel.value),
                        child: child,
                      ),
                child: _DaySheet(
                  title: DateFormat.MMMMEEEEd(locale).format(_day),
                  count: s.calendarActivities(today.length),
                  activities: today,
                  onClose: () => _sheet(false),
                  onOpen: _open,
                  onDelete: busy
                      ? null
                      : (activity) => deleteRecord(
                          HouseholdTable.calendar,
                          activity.row['id'] as String,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthNavigator extends StatelessWidget {
  const _MonthNavigator({required this.label, required this.onChange});
  final String label;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    Widget chevron(FaIconData icon, String tooltip, int offset) => Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: () => onChange(offset),
        semanticLabel: tooltip,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FaIcon(icon, size: 14, color: AppColors.navy),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldA(0.1), width: 2),
      ),
      child: Row(
        children: [
          chevron(
            FontAwesomeIcons.chevronLeft,
            material.previousMonthTooltip,
            -1,
          ),
          Expanded(
            child: AppLabel(label, size: 11, textAlign: TextAlign.center),
          ),
          chevron(FontAwesomeIcons.chevronRight, material.nextMonthTooltip, 1),
        ],
      ),
    );
  }
}

class _Weekdays extends StatelessWidget {
  const _Weekdays({required this.locale});
  final String locale;

  @override
  Widget build(BuildContext context) {
    final monday = DateTime(2024, 1, 1);
    final format = DateFormat.E(locale);
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Text(
              toBeginningOfSentenceCase(
                format
                    .format(monday.add(Duration(days: i)))
                    .replaceAll('.', ''),
              ).toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTypography.label(AppColors.gold, 9, 0),
            ),
          ),
      ],
    );
  }
}

/// 6 × 7 day grid (`grid-cols-7 gap-1.5`, `h-11 rounded-xl`): selected day
/// `bg-royal text-white shadow-lg scale-105`, others `border-4
/// border-gold/20`, adjacent months at `royal/20`.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.kinds,
    required this.today,
    required this.onSelect,
  });
  final DateTime month;
  final DateTime selected;
  final Set<_Kind> Function(DateTime) kinds;

  /// Days before this one are past: their events and payments are expired.
  final DateTime today;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final days = [
      for (var i = 0; i < 42; i++)
        DateTime(start.year, start.month, start.day + i),
    ];
    final locale = Localizations.localeOf(context).toLanguageTag();
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      childAspectRatio: 0.95,
      children: [
        for (final day in days)
          _DayCell(
            day: day,
            inMonth: day.month == month.month,
            selected: DateUtils.isSameDay(day, selected),
            kinds: kinds(day),
            past: day.isBefore(today),
            label: DateFormat.yMMMMEEEEd(locale).format(day),
            onTap: () => onSelect(day),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.kinds,
    required this.past,
    required this.label,
    required this.onTap,
  });
  final DateTime day;
  final bool inMonth;
  final bool selected;
  final Set<_Kind> kinds;

  /// A past day: its event and payment dots turn red (expired).
  final bool past;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = selected
        ? Colors.white
        : inMonth
        ? AppColors.navy
        : AppColors.navyA(0.2);
    Widget dot(Color color) => Container(
      width: 4,
      height: 4,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedScale(
          scale: selected ? 1.05 : 1,
          duration: AppMotion.quick,
          child: AnimatedContainer(
            duration: AppMotion.quick,
            decoration: BoxDecoration(
              color: selected ? AppColors.navy : AppColors.paper,
              borderRadius: BorderRadius.circular(12),
              border: selected
                  ? null
                  : Border.all(color: AppColors.goldA(0.2), width: 4),
              boxShadow: selected ? AppShadows.lg : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: AppTypography.body(11, text, FontWeight.w700),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: 4,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (kinds.contains(_Kind.finance))
                        dot(
                          past
                              ? AppColors.danger
                              : selected
                              ? Colors.white
                              : AppColors.gold,
                        ),
                      if (kinds.contains(_Kind.chore))
                        dot(selected ? AppColors.gold : AppColors.navy),
                      if (kinds.contains(_Kind.event))
                        dot(
                          past
                              ? AppColors.danger
                              : selected
                              ? Colors.white
                              : _pink,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Selected-day sheet (`bg-bgGray border-t border-gold/40 rounded-t-[40px]`)
/// with the double handle, date heading, count and "Fermer" pill.
class _DaySheet extends StatelessWidget {
  const _DaySheet({
    required this.title,
    required this.count,
    required this.activities,
    required this.onClose,
    required this.onOpen,
    required this.onDelete,
  });
  final String title;
  final String count;
  final List<_Activity> activities;
  final VoidCallback onClose;
  final ValueChanged<_Activity> onOpen;
  final ValueChanged<_Activity>? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(40)),
        border: Border(top: BorderSide(color: AppColors.goldA(0.4))),
        boxShadow: const [
          BoxShadow(
            color: Color(0x261f4e79),
            blurRadius: 36,
            offset: Offset(0, -12),
          ),
        ],
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.goldA(0.3),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 24,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.goldA(0.1),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.toUpperCase(),
                        style: AppTypography.heading(12)
                            .copyWith(letterSpacing: 0.6, height: 1.25),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        count.toUpperCase(),
                        style: AppTypography.label(
                          AppColors.gold,
                          8,
                          0.1,
                          FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Pressable(
                  onTap: onClose,
                  semanticLabel: s.close,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.navyA(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.close.toUpperCase(),
                          style: AppTypography.label(
                            AppColors.navy,
                            9,
                            0.05,
                            FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const FaIcon(
                          FontAwesomeIcons.xmark,
                          size: 9,
                          color: AppColors.navy,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: activities.isEmpty
                ? Opacity(
                    opacity: 0.45,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 64),
                      child: Column(
                        children: [
                          const FaIcon(
                            FontAwesomeIcons.calendarDay,
                            size: 36,
                            color: AppColors.navy,
                          ),
                          const SizedBox(height: 16),
                          AppLabel(s.calendarNoEvent, size: 10),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 96),
                    children: [
                      for (final activity in activities)
                        _ActivityCard(
                          activity: activity,
                          onTap: () => onOpen(activity),
                          onDelete:
                              activity.kind == _Kind.event && onDelete != null
                              ? () => onDelete!(activity)
                              : null,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({
    required this.activity,
    required this.onTap,
    required this.onDelete,
    this.expired = false,
  });
  final _Activity activity;

  /// Past item: the left stripe turns red.
  final bool expired;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final (color, tint, icon, kindLabel) = switch (activity.kind) {
      _Kind.finance => (
        AppColors.gold,
        AppColors.goldA(0.1),
        FontAwesomeIcons.wallet,
        s.calendarFinance,
      ),
      _Kind.chore => (
        AppColors.navy,
        AppColors.navyA(0.05),
        FontAwesomeIcons.broom,
        s.calendarChore,
      ),
      _Kind.event => (
        _pink,
        _pinkLight,
        FontAwesomeIcons.solidHeart,
        s.calendarSpecial,
      ),
    };
    final done =
        activity.kind == _Kind.chore && activity.row['completed'] == true;
    final subtitle = [?activity.who, ?activity.time, kindLabel].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppEntrance(
        vertical: true,
        offset: 12,
        duration: AppMotion.fade,
        child: Pressable(
          scale: 0.98,
          onTap: onTap,
          semanticLabel: activity.title,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldA(0.05), width: 2),
              boxShadow: AppShadows.soft,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 4,
                    color: expired ? AppColors.danger : color,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: FaIcon(icon, size: 14, color: color),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              activity.title,
                              style:
                                  AppTypography.body(
                                    13,
                                    AppColors.navy,
                                    FontWeight.w700,
                                  ).copyWith(
                                    height: 1.25,
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                            ),
                            Text(
                              subtitle.toUpperCase(),
                              style: AppTypography.label(AppColors.gray400, 9),
                            ),
                          ],
                        ),
                      ),
                      if (activity.trailing != null)
                        Text(
                          activity.trailing!,
                          style:
                              AppTypography.body(
                                12,
                                AppColors.navy,
                                FontWeight.w700,
                              ).copyWith(
                                fontFeatures: const [
                                  FontFeature.liningFigures(),
                                ],
                              ),
                        ),
                      if (onDelete != null)
                        Tooltip(
                          message: s.householdDelete,
                          child: Pressable(
                            onTap: onDelete,
                            semanticLabel: s.householdDelete,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: FaIcon(
                                FontAwesomeIcons.solidTrashCan,
                                size: 10,
                                color: AppColors.gray300,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _AddChoice { event, expense }

/// The gold + button: a menu with "Add event" and "Add expense".
class _AddMenu extends StatelessWidget {
  const _AddMenu({
    required this.enabled,
    required this.onSelected,
    required this.child,
  });
  final bool enabled;
  final ValueChanged<_AddChoice> onSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    PopupMenuItem<_AddChoice> item(
      _AddChoice value,
      FaIconData icon,
      String label,
    ) => PopupMenuItem(
      value: value,
      height: 48,
      child: Row(
        children: [
          FaIcon(icon, size: 13, color: AppColors.gold),
          const SizedBox(width: 12),
          Text(
            label,
            style: AppTypography.body(12, AppColors.navy, FontWeight.w700),
          ),
        ],
      ),
    );
    return PopupMenuButton<_AddChoice>(
      enabled: enabled,
      tooltip: s.householdAdd,
      padding: EdgeInsets.zero,
      color: AppColors.paper,
      elevation: 6,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.gray100),
      ),
      onSelected: onSelected,
      itemBuilder: (_) => [
        item(
          _AddChoice.event,
          FontAwesomeIcons.solidCalendarPlus,
          s.calendarNewEvent,
        ),
        item(_AddChoice.expense, FontAwesomeIcons.wallet, s.calendarAddExpense),
      ],
      child: Opacity(opacity: enabled ? 1 : 0.5, child: child),
    );
  }
}

/// Legend under the month grid: a red dot means expired.
class _ExpiredLegend extends StatelessWidget {
  const _ExpiredLegend();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(
          color: AppColors.danger,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 6),
      AppLabel(
        context.strings.calendarExpired,
        color: AppColors.gray400,
        size: 8,
      ),
    ],
  );
}

/// Calendar icon in the header: shows or hides the month grid. Navy when
/// the grid is open.
class _GridToggle extends StatelessWidget {
  const _GridToggle({required this.open, required this.onTap});
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final label = open ? s.calendarHideMonth : s.calendarShowMonth;
    return Tooltip(
      message: label,
      child: Semantics(
        toggled: open,
        child: Pressable(
          scale: 0.9,
          semanticLabel: label,
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.quick,
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: open ? AppColors.navy : AppColors.paper,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.gold, width: 2),
              boxShadow: AppShadows.soft,
            ),
            alignment: Alignment.center,
            child: FaIcon(
              FontAwesomeIcons.solidCalendarDays,
              size: 14,
              color: open ? Colors.white : AppColors.navy,
            ),
          ),
        ),
      ),
    );
  }
}

/// List heading that is also a dropdown: tapping it offers Upcoming and
/// Expired. Same type as a section title, with a gold chevron.
class _WhenSelect extends StatelessWidget {
  const _WhenSelect({required this.value, required this.onChanged});
  final _When value;
  final ValueChanged<_When> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    String label(_When when) => switch (when) {
      _When.upcoming => s.householdUpcoming,
      _When.expired => s.calendarExpired,
    };
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 16),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<_When>(
          tooltip: s.calendarChooseList,
          initialValue: value,
          padding: EdgeInsets.zero,
          color: AppColors.paper,
          elevation: 6,
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.gray100),
          ),
          onSelected: onChanged,
          itemBuilder: (_) => [
            for (final when in _When.values)
              PopupMenuItem(
                value: when,
                height: 44,
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      child: when == value
                          ? const FaIcon(
                              FontAwesomeIcons.check,
                              size: 11,
                              color: AppColors.gold,
                            )
                          : null,
                    ),
                    Text(
                      label(when),
                      style: AppTypography.body(
                        12,
                        when == _When.expired
                            ? AppColors.danger
                            : AppColors.navy,
                        FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label(value).toUpperCase(),
                  style: AppTypography.section(),
                ),
                const SizedBox(width: 8),
                const FaIcon(
                  FontAwesomeIcons.chevronDown,
                  size: 10,
                  color: AppColors.gold,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
