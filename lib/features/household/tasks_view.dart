import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'household_actions.dart';
import 'household_data.dart';
import 'task_editor.dart';

enum _TaskView { week, upcoming, completed }

class TasksView extends ConsumerStatefulWidget {
  const TasksView({super.key});

  @override
  ConsumerState<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends ConsumerState<TasksView> with HouseholdActions {
  static const _query = (table: HouseholdTable.tasks, month: null);
  _TaskView _view = _TaskView.week;
  late DateTime _weekStart = mondayOf(DateTime.now());
  TaskCategory? _category;
  ({HouseholdRow? row, DateTime day, HouseholdScope scope})? _editor;

  void _openTaskEditor([HouseholdRow? row]) {
    final scope = ref.read(householdScopeProvider);
    if (scope == null) return;
    final today = DateUtils.dateOnly(DateTime.now());
    final withinWeek =
        !today.isBefore(_weekStart) &&
        today.isBefore(addCalendarDays(_weekStart, 7));
    setState(
      () => _editor = (
        row: row,
        scope: scope,
        day: _view == _TaskView.week && !withinWeek ? _weekStart : today,
      ),
    );
  }

  Future<void> _addCategory() async {
    final name = await showAppDialog<String>(
      context: context,
      builder: (_) => const _AddTaskCategoryDialog(),
    );
    if (!mounted || name == null) return;
    if (await mutate(
          (repository, scope) => repository.addTaskCategory(scope, name),
        ) &&
        mounted) {
      ref.invalidate(taskCategoriesProvider);
    }
  }

  List<HouseholdRow> _visible(List<HouseholdRow> rows) {
    final start = dayKey(_weekStart);
    final end = dayKey(addCalendarDays(_weekStart, 6));
    return rows.where((row) {
      if (_category != null && taskCategoryOf(row) != _category) return false;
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
    final categoryState = ref.watch(taskCategoriesProvider);
    final categories = categoryState.value ?? const <String>[];
    final scope = ref.watch(householdScopeProvider);
    final rows = state.asData?.value;
    final visible = rows == null ? null : _visible(rows);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final ready = scope != null && !busy;
    final weekEnd = addCalendarDays(_weekStart, 6);
    final rangeFormat = DateFormat('dd MMMM', locale);

    return Scaffold(
      body: Stack(
        children: [
          AppPage(
            children: [
              AppHeader(title: s.tasks),
              _ViewButtons(
                selected: _view,
                onSelect: (view) => setState(() {
                  _view = view;
                  _category = null;
                }),
                onCreate: ready ? () => _openTaskEditor() : null,
              ),
              const SizedBox(height: 24),
              if (_view == _TaskView.week) ...[
                _WeekNavigator(
                  label: s.tasksWeekRange(
                    rangeFormat.format(_weekStart),
                    rangeFormat.format(weekEnd),
                  ),
                  onPrevious: () => setState(
                    () => _weekStart = addCalendarDays(_weekStart, -7),
                  ),
                  onNext: () => setState(
                    () => _weekStart = addCalendarDays(_weekStart, 7),
                  ),
                ),
                const SizedBox(height: 24),
                AppSectionTitle(
                  s.tasksRooms,
                  trailing: _category == null
                      ? null
                      : TextButton(
                          onPressed: () => setState(() => _category = null),
                          child: AppLabel(
                            s.tasksClearFilter,
                            color: AppColors.gold,
                            size: 9,
                          ),
                        ),
                ),
                TaskCategoryGrid(
                  customCategories: categories,
                  selected: _category,
                  onSelect: (category) => setState(() => _category = category),
                ),
                const SizedBox(height: 16),
                CustomPaint(
                  painter: const _DashedCategoryBorder(),
                  child: TextButton(
                    onPressed: ready ? _addCategory : null,
                    child: AppLabel(
                      s.tasksAddCategory,
                      color: AppColors.navyA(.45),
                      size: 9,
                    ),
                  ),
                ),
                if (categoryState.hasError)
                  HouseholdLoadFailure(
                    onRetry: () => ref.invalidate(taskCategoriesProvider),
                  ),
                const SizedBox(height: 32),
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
                  message: _category == null
                      ? s.tasksAllClean
                      : s.tasksNoCategoryTasks(
                          taskCategoryName(context, _category!),
                        ),
                  faIcon: FontAwesomeIcons.wandMagicSparkles,
                ),
              for (final row in visible ?? const <HouseholdRow>[])
                _TaskCard(
                  key: ValueKey(row['id'] as String),
                  row: row,
                  assignee: row['assigned_to_both'] == true
                      ? s.tasksBoth
                      : row['assigned_to'] == null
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
                  onDelete: () =>
                      deleteRecord(HouseholdTable.tasks, row['id'] as String),
                ),
            ],
          ),
          if (_editor case final editor?
              when scope != null &&
                  scope.workspace.id == editor.scope.workspace.id &&
                  scope.session.uid == editor.scope.session.uid)
            Positioned.fill(
              child: ColoredBox(
                color: AppColors.navyA(.35),
                child: Padding(
                  padding: EdgeInsets.only(
                    top: MediaQuery.paddingOf(context).top + 8,
                  ),
                  child: TaskEditor(
                    key: ValueKey((scope.workspace.id, editor)),
                    row: editor.row,
                    initialDay: editor.day,
                    initialCategory: _category,
                    people: people,
                    currentUser: scope.session.uid,
                    customCategories: categories,
                    onCancel: () => setState(() => _editor = null),
                    onSave: (fields) => mutate(
                      (repository, writeScope) => repository.save(
                        writeScope,
                        HouseholdTable.tasks,
                        fields,
                        id: editor.row?['id'] as String?,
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
            row['assigned_to_both'] == true
                ? s.tasksBoth
                : row['assigned_to'] == null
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
      _openTaskEditor(row);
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

class _DashedCategoryBorder extends CustomPainter {
  const _DashedCategoryBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(16),
        ),
      );
    final paint = Paint()
      ..color = AppColors.goldA(.45)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 10) {
        canvas.drawPath(metric.extractPath(start, start + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedCategoryBorder oldDelegate) => false;
}

class _AddTaskCategoryDialog extends StatefulWidget {
  const _AddTaskCategoryDialog();

  @override
  State<_AddTaskCategoryDialog> createState() => _AddTaskCategoryDialogState();
}

class _AddTaskCategoryDialogState extends State<_AddTaskCategoryDialog> {
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AppDialog(
      title: s.tasksAddCategory,
      icon: FontAwesomeIcons.plus,
      actions: [
        AppButton(
          s.cancel,
          outlined: true,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          s.save,
          tone: AppButtonTone.gold,
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _name.text.trim());
            }
          },
        ),
      ],
      child: Form(
        key: _form,
        child: AppTextField(
          label: s.tasksCategoryName,
          controller: _name,
          validator: (value) {
            final length = (value ?? '').trim().runes.length;
            return length < 1 || length > 40 ? s.tasksCategoryRequired : null;
          },
        ),
      ),
    );
  }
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
    required this.onDelete,
    super.key,
  });
  final HouseholdRow row;
  final String? assignee;
  final String locale;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final done = row['completed'] == true;
    final title = row['title'] as String;
    final due = row['due_on'] as String?;
    final overdue =
        !done && due != null && due.compareTo(dayKey(DateTime.now())) < 0;
    final category = taskCategoryName(context, taskCategoryOf(row));
    final recurring =
        row['recurrence'] == 'daily' || row['recurrence'] == 'weekly';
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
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
                                  Flexible(
                                    child: Text(
                                      category.toUpperCase(),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: AppTypography.label(
                                        AppColors.gray400,
                                        8,
                                        0.1,
                                        FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  if (recurring) ...[
                                    const SizedBox(width: 5),
                                    const Icon(
                                      Icons.repeat,
                                      size: 11,
                                      color: AppColors.gold,
                                    ),
                                  ],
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
                      const SizedBox(width: 8),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: s.householdDelete,
                            onPressed: enabled ? onDelete : null,
                            icon: const FaIcon(
                              FontAwesomeIcons.solidTrashCan,
                              size: 14,
                            ),
                            color: AppColors.error,
                          ),
                          AnimatedSwitcher(
                            duration: AppMotion.fade,
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: ScaleTransition(
                                    scale: Tween(
                                      begin: 0.8,
                                      end: 1.0,
                                    ).animate(animation),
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
                                : const SizedBox.shrink(
                                    key: ValueKey('pending'),
                                  ),
                          ),
                        ],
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
