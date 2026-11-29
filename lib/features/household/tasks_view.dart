import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'household_actions.dart';
import 'household_data.dart';

enum _TaskView { week, upcoming, completed }

/// Production household tasks in the original "Ménages" layout: the four
/// view buttons, week navigator, member filter tiles and striped task
/// cards, backed by `household_tasks`.
class TasksView extends ConsumerStatefulWidget {
  const TasksView({super.key});

  @override
  ConsumerState<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends ConsumerState<TasksView> with HouseholdActions {
  static const _query = (table: HouseholdTable.tasks, month: null);
  _TaskView _view = _TaskView.week;
  late DateTime _weekStart = _monday(DateTime.now());
  String? _person;

  static DateTime _monday(DateTime day) {
    final date = DateUtils.dateOnly(day);
    return date.subtract(Duration(days: date.weekday - 1));
  }

  List<HouseholdRow> _visible(List<HouseholdRow> rows) {
    final start = dayKey(_weekStart);
    final end = dayKey(_weekStart.add(const Duration(days: 6)));
    return rows.where((row) {
      if (_person != null && row['assigned_to'] != _person) return false;
      final done = row['completed'] == true;
      final due = row['due_on'] as String?;
      return switch (_view) {
        _TaskView.week =>
          due == null || (due.compareTo(start) >= 0 && due.compareTo(end) <= 0),
        _TaskView.upcoming => !done,
        _TaskView.completed => done,
      };
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final state = ref.watch(householdRowsProvider(_query));
    final people =
        ref.watch(workspacePeopleProvider).asData?.value ??
        const <WorkspacePerson>[];
    final rows = state.asData?.value;
    final visible = rows == null ? null : _visible(rows);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final ready = ref.watch(householdScopeProvider) != null && !busy;
    final weekEnd = _weekStart.add(const Duration(days: 6));
    final rangeFormat = DateFormat('dd MMMM', locale);

    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(title: s.tasks),
          _ViewButtons(
            selected: _view,
            onSelect: (view) => setState(() {
              _view = view;
              _person = null;
            }),
            onCreate: ready
                ? () => openEditor(
                    HouseholdTable.tasks,
                    day: _view == _TaskView.week ? _weekStart : null,
                  )
                : null,
          ),
          const SizedBox(height: 24),
          if (_view == _TaskView.week) ...[
            _WeekNavigator(
              label: s.tasksWeekRange(
                rangeFormat.format(_weekStart),
                rangeFormat.format(weekEnd),
              ),
              onPrevious: () => setState(
                () => _weekStart = _weekStart.subtract(const Duration(days: 7)),
              ),
              onNext: () => setState(
                () => _weekStart = _weekStart.add(const Duration(days: 7)),
              ),
            ),
            const SizedBox(height: 24),
            if (people.isNotEmpty) ...[
              AppSectionTitle(
                s.householdAssignee,
                trailing: _person == null
                    ? null
                    : Pressable(
                        onTap: () => setState(() => _person = null),
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: AppColors.goldA(0.3)),
                            ),
                          ),
                          child: AppLabel(
                            s.tasksClearFilter,
                            color: AppColors.gold,
                            size: 9,
                          ),
                        ),
                      ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = (constraints.maxWidth - 36) / 4;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (index, person) in people.indexed)
                        _MemberTile(
                          width: width,
                          name: person.name,
                          color: index.isEven ? AppColors.navy : AppColors.gold,
                          selected: _person == person.id,
                          onTap: () => setState(
                            () => _person = _person == person.id
                                ? null
                                : person.id,
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 32),
            ],
          ],
          AppSectionTitle(
            switch (_view) {
              _TaskView.week => s.tasksWeeklyTitle,
              _TaskView.upcoming => s.tasksTodo,
              _TaskView.completed => s.tasksDone,
            },
            trailing: visible == null
                ? null
                : AppLabel(
                    s.tasksCount(visible.length),
                    color: AppColors.navyA(0.4),
                    size: 9,
                  ),
          ),
          if (busy || (state.isLoading && rows == null))
            const AppLoadingIndicator(),
          if (state.hasError && !state.isLoading)
            HouseholdLoadFailure(
              onRetry: () => ref.invalidate(householdRowsProvider(_query)),
            ),
          if (visible != null && visible.isEmpty)
            AppEmptyState(
              message: s.tasksAllClean,
              faIcon: FontAwesomeIcons.wandMagicSparkles,
            ),
          for (final row in visible ?? const <HouseholdRow>[])
            _TaskCard(
              key: ValueKey(row['id']),
              row: row,
              assignee: row['assigned_to'] == null
                  ? null
                  : personName(
                      row['assigned_to'],
                      people,
                      s.householdFormerMember,
                    ),
              locale: locale,
              enabled: !busy,
              onToggle: (value) => setCompleted(
                HouseholdTable.tasks,
                row['id'] as String,
                value,
              ),
              onOpen: () => _details(row, people, locale),
            ),
        ],
      ),
    );
  }

  /// "Détails de la tâche" sheet with edit and delete actions.
  Future<void> _details(
    HouseholdRow row,
    List<WorkspacePerson> people,
    String locale,
  ) async {
    final s = context.strings;
    final action = await showAppSheet<String>(
      context: context,
      builder: (context) {
        final due = row['due_on'] as String?;
        final details = [
          (
            FontAwesomeIcons.solidUser,
            s.householdAssignee,
            row['assigned_to'] == null
                ? s.householdUnassigned
                : personName(
                    row['assigned_to'],
                    people,
                    s.householdFormerMember,
                  ),
          ),
          (
            FontAwesomeIcons.calendarDay,
            s.householdDue,
            due == null
                ? '—'
                : DateFormat.yMMMMd(locale).format(DateTime.parse(due)),
          ),
          (
            FontAwesomeIcons.solidFlag,
            s.householdPriority,
            _priority(row['priority'] as String),
          ),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSheetTitle(s.tasksDetails),
            Text(
              row['title'] as String,
              textAlign: TextAlign.center,
              style: AppTypography.heading(20),
            ),
            if ((row['description'] as String?)?.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              Text(
                row['description'] as String,
                textAlign: TextAlign.center,
                style: AppTypography.body(13, AppColors.gray500),
              ),
            ],
            const SizedBox(height: 24),
            for (final (icon, label, value) in details)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.goldA(0.1), width: 2),
                ),
                child: Row(
                  children: [
                    FaIcon(icon, size: 12, color: AppColors.gold),
                    const SizedBox(width: 12),
                    AppLabel(label, color: AppColors.gray400, size: 9),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.right,
                        style: AppTypography.body(
                          12,
                          AppColors.navy,
                          FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    s.householdDelete,
                    outlined: true,
                    onPressed: () => Navigator.pop(context, 'delete'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    s.householdEdit,
                    tone: AppButtonTone.gold,
                    onPressed: () => Navigator.pop(context, 'edit'),
                  ),
                ),
              ],
            ),
            AppSheetCancel(label: s.close),
          ],
        );
      },
    );
    if (!mounted) return;
    if (action == 'edit') {
      await openEditor(HouseholdTable.tasks, row: row);
    } else if (action == 'delete') {
      await deleteRecord(HouseholdTable.tasks, row['id'] as String);
    }
  }

  String _priority(String value) {
    final s = context.strings;
    return switch (value) {
      'low' => s.householdLow,
      'high' => s.householdHigh,
      _ => s.householdNormal,
    };
  }
}

class _ViewButtons extends StatelessWidget {
  const _ViewButtons({
    required this.selected,
    required this.onSelect,
    required this.onCreate,
  });
  final _TaskView selected;
  final ValueChanged<_TaskView> onSelect;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final buttons = <(FaIconData, String, bool, VoidCallback?)>[
      (
        FontAwesomeIcons.calendarWeek,
        s.tasksWeek,
        selected == _TaskView.week,
        () => onSelect(_TaskView.week),
      ),
      (FontAwesomeIcons.plus, s.tasksCreate, false, onCreate),
      (
        FontAwesomeIcons.solidClock,
        s.tasksTodo,
        selected == _TaskView.upcoming,
        () => onSelect(_TaskView.upcoming),
      ),
      (
        FontAwesomeIcons.checkDouble,
        s.tasksDone,
        selected == _TaskView.completed,
        () => onSelect(_TaskView.completed),
      ),
    ];
    return Row(
      children: [
        for (final (index, (icon, label, active, onTap))
            in buttons.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              selected: active,
              child: Pressable(
                onTap: onTap,
                semanticLabel: label,
                child: AnimatedContainer(
                  duration: AppMotion.quick,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color: active ? AppColors.navy : AppColors.paper,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: active ? AppColors.navy : AppColors.gold,
                      width: 2,
                    ),
                    boxShadow: active ? AppShadows.md : AppShadows.sm,
                  ),
                  child: Column(
                    children: [
                      FaIcon(
                        icon,
                        size: 11,
                        color: active ? Colors.white : AppColors.navy,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label.toUpperCase(),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label(
                          active ? Colors.white : AppColors.gold,
                          7,
                          -0.05,
                        ).copyWith(height: 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekNavigator extends StatelessWidget {
  const _WeekNavigator({
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });
  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    Widget chevron(FaIconData icon, String tooltip, VoidCallback onTap) =>
        Tooltip(
          message: tooltip,
          child: Pressable(
            onTap: onTap,
            semanticLabel: tooltip,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FaIcon(icon, size: 14, color: AppColors.navyA(0.4)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldA(0.1), width: 2),
        boxShadow: AppShadows.soft,
      ),
      child: Row(
        children: [
          chevron(
            FontAwesomeIcons.chevronLeft,
            material.previousMonthTooltip,
            onPrevious,
          ),
          Expanded(
            child: AppLabel(label, size: 10, textAlign: TextAlign.center),
          ),
          chevron(
            FontAwesomeIcons.chevronRight,
            material.nextMonthTooltip,
            onNext,
          ),
        ],
      ),
    );
  }
}

/// Filter tile in the style of the original zone grid (`p-3 rounded-2xl`,
/// selected `bg-royal shadow-lg scale-105`).
class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.width,
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final double width;
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Pressable(
      onTap: onTap,
      semanticLabel: name,
      child: AnimatedScale(
        scale: selected ? 1.05 : 1,
        duration: AppMotion.quick,
        child: AnimatedContainer(
          duration: AppMotion.quick,
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.navy : AppColors.paper,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.navy : AppColors.goldA(0.1),
              width: 2,
            ),
            boxShadow: selected ? AppShadows.lg : AppShadows.soft,
          ),
          child: Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: AppShadows.sm,
                ),
                alignment: Alignment.center,
                child: const FaIcon(
                  FontAwesomeIcons.solidUser,
                  size: 12,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                name.toUpperCase(),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label(
                  selected ? Colors.white : AppColors.navyA(0.6),
                  8,
                  -0.05,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Task card: `border-2 border-gold/10 rounded-2xl`, royal stripe (gold when
/// done), gold assignee badge, priority and date line, and the "Terminé"
/// badge that appears on completion.
class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.row,
    required this.assignee,
    required this.locale,
    required this.enabled,
    required this.onToggle,
    required this.onOpen,
    super.key,
  });
  final HouseholdRow row;
  final String? assignee;
  final String locale;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final done = row['completed'] == true;
    final title = row['title'] as String;
    final due = row['due_on'] as String?;
    final overdue =
        !done && due != null && due.compareTo(dayKey(DateTime.now())) < 0;
    final priority = switch (row['priority']) {
      'low' => s.householdLow,
      'high' => s.householdHigh,
      _ => s.householdNormal,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppEntrance(
        vertical: true,
        offset: 12,
        duration: AppMotion.fade,
        child: Pressable(
          scale: 0.98,
          onTap: enabled ? onOpen : null,
          semanticLabel: title,
          child: AnimatedContainer(
            duration: AppMotion.quick,
            decoration: BoxDecoration(
              color: done ? const Color(0xfffdfbf3) : AppColors.paper,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.goldA(0.1), width: 2),
              boxShadow: AppShadows.soft,
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: AnimatedContainer(
                    duration: AppMotion.quick,
                    width: 6,
                    color: done ? AppColors.gold : AppColors.navy,
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, done ? 96 : 16, 16),
                  child: Row(
                    children: [
                      Semantics(
                        checked: done,
                        label: title,
                        child: Pressable(
                          scale: 0.85,
                          onTap: enabled ? () => onToggle(!done) : null,
                          child: AnimatedContainer(
                            duration: AppMotion.quick,
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: done ? AppColors.gold : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: done
                                    ? AppColors.gold
                                    : AppColors.goldA(0.3),
                                width: 2,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: AnimatedScale(
                              scale: done ? 1 : 0,
                              duration: AppMotion.quick,
                              child: const FaIcon(
                                FontAwesomeIcons.check,
                                size: 10,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: AnimatedOpacity(
                          opacity: done ? 0.6 : 1,
                          duration: AppMotion.quick,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body(
                                  12,
                                  AppColors.navy,
                                  FontWeight.w700,
                                ).copyWith(height: 1.25),
                              ),
                              const SizedBox(height: 4),
                              if (assignee != null)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.gold,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: AppLabel(
                                    assignee!,
                                    color: Colors.white,
                                    size: 9,
                                  ),
                                ),
                              Row(
                                children: [
                                  Text(
                                    priority.toUpperCase(),
                                    style: AppTypography.label(
                                      AppColors.gray400,
                                      8,
                                      0.1,
                                      FontWeight.w900,
                                    ),
                                  ),
                                  if (due != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      DateFormat(
                                        'dd/MM',
                                        locale,
                                      ).format(DateTime.parse(due)),
                                      style: AppTypography.body(
                                        8,
                                        overdue
                                            ? AppColors.error
                                            : AppColors.gold,
                                        FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                  if (overdue) ...[
                                    const SizedBox(width: 8),
                                    AppLabel(
                                      s.householdOverdue,
                                      color: AppColors.error,
                                      size: 8,
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 16,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: AppMotion.fade,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween(begin: 0.8, end: 1.0).animate(animation),
                          child: child,
                        ),
                      ),
                      child: done
                          ? Container(
                              key: const ValueKey('done'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.gold,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white),
                                boxShadow: AppShadows.sm,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    s.tasksDoneBadge.toUpperCase(),
                                    style: AppTypography.label(
                                      Colors.white,
                                      9,
                                      0.05,
                                      FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const FaIcon(
                                    FontAwesomeIcons.checkDouble,
                                    size: 10,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                            )
                          : const SizedBox.shrink(key: ValueKey('pending')),
                    ),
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
