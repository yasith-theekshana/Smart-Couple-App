import 'package:flutter/material.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'household_data.dart';

typedef TaskCategory = ({String key, String? custom});

const defaultTaskCategory = (key: 'others', custom: null);

TaskCategory taskCategoryOf(HouseholdRow row) => (
  key: row['category'] as String? ?? 'others',
  custom: row['custom_category'] as String?,
);

String taskCategoryName(BuildContext context, TaskCategory category) {
  final s = context.strings;
  return category.custom ??
      switch (category.key) {
        'kitchen' => s.kitchen,
        'living_room' => s.livingRoom,
        'bedroom' => s.bedroom,
        'bathroom' => s.bathroom,
        'garden' => s.garden,
        'laundry' => s.tasksLaundry,
        _ => s.other,
      };
}

class TaskCategoryGrid extends StatelessWidget {
  const TaskCategoryGrid({
    required this.customCategories,
    required this.selected,
    required this.onSelect,
    this.editor = false,
    super.key,
  });

  static const builtIn = [
    ('kitchen', Icons.restaurant, Color(0xffff6800)),
    ('living_room', Icons.weekend, Color(0xff287cff)),
    ('bedroom', Icons.bed, Color(0xff5235f4)),
    ('bathroom', Icons.bathtub, Color(0xff00b5d1)),
    ('garden', Icons.eco, Color(0xff00c653)),
    ('laundry', Icons.checkroom, Color(0xfff52b94)),
    ('others', Icons.more_horiz, Color(0xff6c7486)),
  ];

  final List<String> customCategories;
  final TaskCategory? selected;
  final ValueChanged<TaskCategory> onSelect;
  final bool editor;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth < 260 ? 3 : 4;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (category, icon, color) in [
            for (final (key, icon, color) in builtIn)
              ((key: key, custom: null as String?), icon, color),
            for (final name in customCategories)
              ((key: 'others', custom: name), Icons.label, AppColors.navy),
          ])
            Semantics(
              selected: selected == category,
              child: Pressable(
                onTap: () => onSelect(category),
                semanticLabel: taskCategoryName(context, category),
                child: Container(
                  width: width,
                  constraints: const BoxConstraints(minHeight: 76),
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected == category
                        ? AppColors.navy
                        : editor
                        ? AppColors.background
                        : AppColors.paper,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.goldA(editor ? 0 : .12),
                    ),
                    boxShadow: editor ? const [] : AppShadows.soft,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, color: Colors.white, size: 17),
                      ),
                      const SizedBox(height: 7),
                      AppLabel(
                        taskCategoryName(context, category),
                        color: selected == category
                            ? Colors.white
                            : AppColors.navyA(.65),
                        size: 8,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class TaskEditor extends StatefulWidget {
  const TaskEditor({
    required this.row,
    required this.initialDay,
    required this.initialCategory,
    required this.customCategories,
    required this.people,
    required this.currentUser,
    required this.onCancel,
    required this.onSave,
    super.key,
  });

  final HouseholdRow? row;
  final DateTime initialDay;
  final TaskCategory? initialCategory;
  final List<String> customCategories;
  final List<WorkspacePerson> people;
  final String currentUser;
  final VoidCallback onCancel;
  final Future<bool> Function(HouseholdRow) onSave;

  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.row?['title'] as String?,
  );
  late final _description = TextEditingController(
    text: widget.row?['description'] as String?,
  );
  late String _priority = widget.row?['priority'] as String? ?? 'normal';
  late TaskCategory? _category = widget.row == null
      ? widget.initialCategory
      : taskCategoryOf(widget.row!);
  late String? _assignee = widget.row == null
      ? widget.currentUser
      : widget.row?['assigned_to'] as String?;
  late bool _both = widget.row?['assigned_to_both'] == true;
  late DateTime? _day = widget.row == null
      ? widget.initialDay
      : DateTime.tryParse(widget.row?['due_on'] as String? ?? '');
  late String _recurrence = widget.row?['recurrence'] as String? ?? 'once';
  bool _second = false;
  bool _saving = false;
  bool _saveFailed = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final initial = _day ?? widget.initialDay;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 100),
      lastDate: DateTime(initial.year + 100, 12, 31),
    );
    if (mounted && selected != null) setState(() => _day = selected);
  }

  Future<void> _save() async {
    if (_saving ||
        _category == null ||
        (_day == null && _recurrence != 'once')) {
      return;
    }
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    final saved = await widget.onSave({
      'title': _name.text.trim(),
      'category': _category!.key,
      'custom_category': _category!.custom,
      'assigned_to': _both ? null : _assignee,
      'assigned_to_both': _both,
      'due_on': _day == null ? null : dayKey(_day!),
      'recurrence': _recurrence,
      if (widget.row != null) ...{
        'description': _description.text.trim(),
        'priority': _priority,
      },
    });
    if (!mounted) return;
    if (saved) {
      widget.onCancel();
    } else {
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final people = widget.people;
    final dateLabel = _day == null
        ? s.householdDue
        : MaterialLocalizations.of(context).formatCompactDate(_day!);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _saving) return;
        if (_second) {
          setState(() => _second = false);
        } else {
          widget.onCancel();
        }
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.gold,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          boxShadow: AppShadows.lg,
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Material(
            color: AppColors.paper,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: AppPage(
              key: ValueKey(_second),
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 6,
                    decoration: BoxDecoration(
                      color: AppColors.navyA(.07),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                AppSheetTitle(
                  _second
                      ? s.tasksWhoWhenTitle
                      : widget.row == null
                      ? s.taskNew
                      : s.taskEdit,
                  caption: _second ? s.tasksWhoWhenStep : s.tasksCategoryStep,
                ),
                if (!_second) ...[
                  TaskCategoryGrid(
                    customCategories: widget.customCategories,
                    selected: _category,
                    onSelect: (category) =>
                        setState(() => _category = category),
                    editor: true,
                  ),
                  const SizedBox(height: 32),
                  Form(
                    key: _form,
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _name,
                          label: s.taskName,
                          hint: s.tasksNameHint,
                          validator: (value) {
                            final length = (value ?? '').trim().runes.length;
                            return length < 1 || length > 100
                                ? s.tasksNameRequired
                                : null;
                          },
                        ),
                        if (widget.row != null)
                          ExpansionTile(
                            title: Text(s.tasksDetails),
                            children: [
                              AppTextField(
                                controller: _description,
                                label: s.householdDescription,
                                lines: 2,
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String>(
                                decoration: InputDecoration(
                                  labelText: s.householdPriority,
                                ),
                                initialValue: _priority,
                                items: [
                                  DropdownMenuItem(
                                    value: 'low',
                                    child: Text(s.householdLow),
                                  ),
                                  DropdownMenuItem(
                                    value: 'normal',
                                    child: Text(s.householdNormal),
                                  ),
                                  DropdownMenuItem(
                                    value: 'high',
                                    child: Text(s.householdHigh),
                                  ),
                                ],
                                onChanged: (value) =>
                                    setState(() => _priority = value!),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  AppButton(
                    s.continueLabel,
                    tone: AppButtonTone.gold,
                    onPressed: _category == null
                        ? null
                        : () {
                            if (_form.currentState!.validate()) {
                              FocusScope.of(context).unfocus();
                              setState(() => _second = true);
                            }
                          },
                  ),
                ] else ...[
                  AppFieldLabel(s.householdAssignee),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final person in people)
                        ChoiceChip(
                          label: Text(person.name),
                          selected: !_both && _assignee == person.id,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() {
                                  _both = false;
                                  _assignee = person.id;
                                }),
                        ),
                      if (people.length == 2)
                        ChoiceChip(
                          label: Text(
                            people.map((person) => person.name).join(' & '),
                          ),
                          selected: _both,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _both = true),
                        ),
                      if (widget.row != null &&
                          !_both &&
                          !people.any((person) => person.id == _assignee))
                        Chip(
                          label: Text(
                            _assignee == null
                                ? s.householdUnassigned
                                : s.householdFormerMember,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppFieldLabel(s.householdDue),
                            OutlinedButton.icon(
                              onPressed: _saving ? null : _pickDate,
                              icon: const Icon(Icons.calendar_today, size: 14),
                              label: Text(dateLabel),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppFieldLabel(s.tasksRecurrence),
                            DropdownButtonFormField<String>(
                              initialValue: _recurrence,
                              isExpanded: true,
                              items: [
                                for (final (value, label) in [
                                  ('once', s.tasksOnce),
                                  ('daily', s.tasksDaily),
                                  ('weekly', s.tasksWeek),
                                ])
                                  DropdownMenuItem(
                                    value: value,
                                    child: Text(label),
                                  ),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) => setState(() {
                                      _recurrence = value!;
                                      if (value != 'once') {
                                        _day ??= widget.initialDay;
                                      }
                                    }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  if (_saveFailed) ...[
                    Text(
                      s.householdSaveError,
                      style: const TextStyle(color: AppColors.error),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          s.back,
                          outlined: true,
                          onPressed: _saving
                              ? null
                              : () => setState(() => _second = false),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppButton(
                          s.tasksConfirm,
                          tone: AppButtonTone.gold,
                          onPressed: _saving ? null : _save,
                        ),
                      ),
                    ],
                  ),
                  if (_saving) const AppLoadingIndicator(),
                ],
                if (!_saving) AppSheetCancel(onPressed: widget.onCancel),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
