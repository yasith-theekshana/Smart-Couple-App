import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../couple/data/couple_workspace.dart';
import 'household_data.dart';

class HouseholdScreen extends ConsumerStatefulWidget {
  const HouseholdScreen(this.table, {super.key});
  final HouseholdTable table;

  @override
  ConsumerState<HouseholdScreen> createState() => _HouseholdScreenState();
}

class _HouseholdScreenState extends ConsumerState<HouseholdScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  String _status = 'all';
  String? _person;
  bool _busy = false;

  HouseholdTable get table => widget.table;
  DateTime get _month => DateTime(_day.year, _day.month);

  bool get _dated =>
      table == HouseholdTable.expenses || table == HouseholdTable.calendar;
  HouseholdQuery get _query => (table: table, month: _dated ? _month : null);

  String _title(BuildContext context) {
    final s = context.strings;
    return switch (table) {
      HouseholdTable.expenses => s.finance,
      HouseholdTable.shopping => s.shopping,
      HouseholdTable.tasks => s.tasks,
      HouseholdTable.calendar => s.agenda,
      HouseholdTable.budgets => s.householdBudget,
    };
  }

  Future<void> _edit(HouseholdTable editingTable, [HouseholdRow? row]) async {
    final scope = ref.read(householdScopeProvider);
    final client = ref.read(householdClientProvider);
    if (scope == null || client == null) return;
    final people =
        ref.read(workspacePeopleProvider).asData?.value ??
        const <WorkspacePerson>[];
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _RecordEditor(
        table: editingTable,
        scope: scope,
        row: row,
        day: _day,
        people: people,
        repository: HouseholdRepository(client),
      ),
    );
    if (mounted && saved == true) ref.invalidate(householdRowsProvider);
  }

  Future<bool> _confirm(String message) async {
    final s = context.strings;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(s.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.householdDelete),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _mutate(
    Future<void> Function(HouseholdRepository, HouseholdScope) action,
  ) async {
    final scope = ref.read(householdScopeProvider);
    final client = ref.read(householdClientProvider);
    if (_busy || scope == null || client == null) return;
    setState(() => _busy = true);
    try {
      await action(HouseholdRepository(client), scope);
      if (mounted) ref.invalidate(householdRowsProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.householdSaveError)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changeMonth(int offset) =>
      setState(() => _day = DateTime(_day.year, _day.month + offset));

  List<HouseholdRow> _visible(List<HouseholdRow> rows) {
    if (table == HouseholdTable.calendar) {
      return rows.where((row) => eventOnDay(row, _day)).toList();
    }
    if (table != HouseholdTable.tasks) return rows;
    final today = dayKey(DateTime.now());
    return rows.where((row) {
      if (_person != null && row['assigned_to'] != _person) return false;
      final done = row['completed'] == true;
      final due = row['due_on'] as String?;
      return switch (_status) {
        'pending' => !done,
        'completed' => done,
        'overdue' => !done && due != null && due.compareTo(today) < 0,
        'upcoming' => !done && due != null && due.compareTo(today) >= 0,
        _ => true,
      };
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final scope = ref.watch(householdScopeProvider);
    final rows = ref.watch(householdRowsProvider(_query));
    final people =
        table == HouseholdTable.expenses || table == HouseholdTable.tasks
        ? ref.watch(workspacePeopleProvider).asData?.value ??
              const <WorkspacePerson>[]
        : const <WorkspacePerson>[];
    final budgets = table == HouseholdTable.expenses
        ? ref.watch(
            householdRowsProvider((
              table: HouseholdTable.budgets,
              month: _month,
            )),
          )
        : const AsyncData<List<HouseholdRow>>([]);
    final allRows = rows.asData?.value;
    final visible = allRows == null ? null : _visible(allRows);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final completed =
        allRows?.where((row) => row['completed'] == true).length ?? 0;
    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(title: _title(context), back: false),
          if (_dated)
            AppCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .previousMonthTooltip,
                    onPressed: () => _changeMonth(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(DateFormat.yMMMM(locale).format(_month)),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).nextMonthTooltip,
                    onPressed: () => _changeMonth(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          if (table == HouseholdTable.calendar)
            AppCard(
              child: CalendarDatePicker(
                key: ValueKey(_month),
                initialDate: _day,
                firstDate: DateTime(1900),
                lastDate: DateTime(2200),
                onDateChanged: (value) => setState(() => _day = value),
                onDisplayedMonthChanged: (value) {
                  if (value.year != _day.year || value.month != _day.month) {
                    setState(() => _day = value);
                  }
                },
              ),
            ),
          if (table == HouseholdTable.tasks)
            AppCard(
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    items: [
                      for (final item in [
                        ('all', s.householdAll),
                        ('pending', s.householdPending),
                        ('completed', s.householdComplete),
                        ('upcoming', s.householdUpcoming),
                        ('overdue', s.householdOverdue),
                      ])
                        DropdownMenuItem(value: item.$1, child: Text(item.$2)),
                    ],
                    onChanged: (value) => setState(() => _status = value!),
                  ),
                  DropdownButtonFormField<String>(
                    key: ValueKey(people.map((person) => person.id).join(',')),
                    initialValue: people.any((person) => person.id == _person)
                        ? _person
                        : '',
                    decoration: InputDecoration(labelText: s.householdAssignee),
                    items: [
                      DropdownMenuItem(value: '', child: Text(s.householdAll)),
                      for (final person in people)
                        DropdownMenuItem(
                          value: person.id,
                          child: Text(person.name),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _person = value == '' ? null : value),
                  ),
                ],
              ),
            ),
          if (table == HouseholdTable.shopping && allRows != null)
            AppCard(
              child: Column(
                children: [
                  Text(
                    '${s.householdPending} ${allRows.length - completed} · ${s.householdComplete} $completed',
                  ),
                  if (completed > 0)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              if (await _confirm(s.householdClearConfirm) &&
                                  mounted) {
                                await _mutate(
                                  (repository, current) =>
                                      repository.clearPurchased(current),
                                );
                              }
                            },
                      child: Text(s.householdClear),
                    ),
                ],
              ),
            ),
          if (table == HouseholdTable.expenses && allRows != null)
            _financeSummary(allRows, budgets, people, locale),
          const SizedBox(height: 12),
          AppButton(
            s.householdAdd,
            onPressed: scope == null || _busy ? null : () => _edit(table),
          ),
          if (_busy || rows.isLoading) const AppLoadingIndicator(),
          if (rows.hasError && !rows.isLoading)
            _LoadFailure(
              onRetry: () => ref.invalidate(householdRowsProvider(_query)),
            ),
          if (visible?.isEmpty == true)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(s.householdEmpty),
            ),
          for (final row in visible ?? const <HouseholdRow>[])
            _recordCard(row, people, locale),
          if (table == HouseholdTable.calendar && allRows != null) ...[
            const SizedBox(height: 16),
            AppLabel(s.householdUpcoming),
            for (final row in allRows.where(
              (row) =>
                  eventIsUpcoming(row, DateTime.now()) &&
                  !eventOnDay(row, _day),
            ))
              _recordCard(row, people, locale),
          ],
        ],
      ),
    );
  }

  Widget _financeSummary(
    List<HouseholdRow> rows,
    AsyncValue<List<HouseholdRow>> budgetState,
    List<WorkspacePerson> people,
    String locale,
  ) {
    final s = context.strings;
    final budgets = budgetState.asData?.value;
    final byCategory = <String, List<HouseholdRow>>{};
    final byPayer = <String, List<HouseholdRow>>{};
    for (final row in rows) {
      byCategory.putIfAbsent(row['category'] as String, () => []).add(row);
      final name = _personName(row['paid_by'], people, s.householdFormerMember);
      byPayer.putIfAbsent(name, () => []).add(row);
    }
    String display(Iterable<HouseholdRow> entries) =>
        currencyTotals(entries).entries
            .map((entry) => currencyText(entry.value, entry.key, locale))
            .join(' · ');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLabel(s.householdTotals),
          Text(rows.isEmpty ? s.householdEmpty : display(rows)),
          if (byCategory.isNotEmpty) ...[
            const SizedBox(height: 10),
            AppLabel(s.householdCategories),
            for (final entry in byCategory.entries)
              Text('${entry.key} · ${display(entry.value)}'),
            const SizedBox(height: 10),
            AppLabel(s.householdContributions),
            for (final entry in byPayer.entries)
              Text('${entry.key} · ${display(entry.value)}'),
          ],
          const SizedBox(height: 10),
          AppLabel(s.householdBudget),
          if (budgetState.isLoading) const AppLoadingIndicator(),
          if (budgetState.hasError)
            _LoadFailure(
              onRetry: () => ref.invalidate(
                householdRowsProvider((
                  table: HouseholdTable.budgets,
                  month: _month,
                )),
              ),
            ),
          for (final row in budgets ?? const <HouseholdRow>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                currencyText(
                  row['amount_minor'] as int,
                  row['currency'] as String,
                  locale,
                ),
              ),
              trailing: IconButton(
                tooltip: s.householdEdit,
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(HouseholdTable.budgets, row),
              ),
            ),
          if (budgets != null)
            TextButton(
              onPressed: () => _edit(HouseholdTable.budgets),
              child: Text(s.householdAdd),
            ),
        ],
      ),
    );
  }

  Widget _recordCard(
    HouseholdRow row,
    List<WorkspacePerson> people,
    String locale,
  ) {
    final s = context.strings;
    final id = row['id'] as String;
    final checkable =
        table == HouseholdTable.shopping || table == HouseholdTable.tasks;
    final done = row['completed'] == true;
    String date(String key) =>
        DateFormat.yMMMd(locale).format(DateTime.parse(row[key] as String));
    final subtitle = switch (table) {
      HouseholdTable.expenses =>
        '${currencyText(row['amount_minor'] as int, row['currency'] as String, locale)} · ${row['category']} · ${date('spent_on')}\n'
            '${s.householdPaidBy} · ${_personName(row['paid_by'], people, s.householdFormerMember)}'
            '${row['split_minor'] == null ? '' : '\n${s.householdPartnerShare} · ${currencyText(row['split_minor'] as int, row['currency'] as String, locale)}'}',
      HouseholdTable.shopping => [
        NumberFormat.decimalPattern(locale).format(row['quantity']),
        row['unit'],
        row['category'],
        row['notes'],
      ].where((value) => value != null && value != '').join(' · '),
      HouseholdTable.tasks => [
        _personName(row['assigned_to'], people, s.householdUnassigned),
        if (row['due_on'] != null) date('due_on'),
        if (!done &&
            row['due_on'] != null &&
            (row['due_on'] as String).compareTo(dayKey(DateTime.now())) < 0)
          s.householdOverdue,
        _priority(s, row['priority'] as String),
      ].join(' · '),
      HouseholdTable.calendar => [
        if (row['all_day'] == true)
          '${s.householdAllDay} · ${date('start_date')} – ${date('end_date')}'
        else
          '${DateFormat.yMMMd(locale).add_Hm().format(DateTime.parse(row['starts_at'] as String).toLocal())} – '
              '${DateFormat.yMMMd(locale).add_Hm().format(DateTime.parse(row['ends_at'] as String).toLocal())}',
        if (row['category'] != '') row['category'] as String,
      ].join(' · '),
      HouseholdTable.budgets => '',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (checkable)
                  Checkbox(
                    semanticLabel: row['title'] as String,
                    value: done,
                    onChanged: _busy
                        ? null
                        : (value) => _mutate(
                            (repository, scope) => repository.save(
                              scope,
                              table,
                              {'completed': value},
                              id: id,
                            ),
                          ),
                  ),
                Expanded(
                  child: Text(
                    row['title'] as String,
                    style: AppTypography.heading(18),
                  ),
                ),
                PopupMenuButton<String>(
                  enabled: !_busy,
                  onSelected: (action) async {
                    if (action == 'edit') {
                      await _edit(table, row);
                    } else if (await _confirm(s.householdDeleteConfirm) &&
                        mounted) {
                      await _mutate(
                        (repository, scope) =>
                            repository.remove(scope, table, id),
                      );
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'edit', child: Text(s.householdEdit)),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(s.householdDelete),
                    ),
                  ],
                ),
              ],
            ),
            Text(subtitle),
            if ((row['description'] as String?)?.isNotEmpty == true)
              Text(row['description'] as String),
          ],
        ),
      ),
    );
  }
}

String _personName(Object? id, List<WorkspacePerson> people, String fallback) =>
    people
        .where((person) => person.id == id)
        .map((person) => person.name)
        .firstOrNull ??
    fallback;

String _priority(dynamic s, String priority) => switch (priority) {
  'low' => s.householdLow as String,
  'high' => s.householdHigh as String,
  _ => s.householdNormal as String,
};

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      children: [
        Text(context.strings.householdLoadError),
        TextButton(onPressed: onRetry, child: Text(context.strings.authRetry)),
      ],
    ),
  );
}

class _RecordEditor extends StatefulWidget {
  const _RecordEditor({
    required this.table,
    required this.scope,
    required this.row,
    required this.day,
    required this.people,
    required this.repository,
  });
  final HouseholdTable table;
  final HouseholdScope scope;
  final HouseholdRow? row;
  final DateTime day;
  final List<WorkspacePerson> people;
  final HouseholdRepository repository;

  @override
  State<_RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<_RecordEditor> {
  final _form = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  late String _currency;
  late String _person;
  late String _priorityValue;
  late String _split;
  late DateTime? _start;
  late DateTime? _end;
  late bool _allDay;
  bool _busy = false;
  String? _error;

  HouseholdTable get table => widget.table;
  HouseholdRow get row => widget.row ?? const {};

  @override
  void initState() {
    super.initState();
    _currency = row['currency'] as String? ?? widget.scope.workspace.currency;
    _person =
        (row[table == HouseholdTable.tasks ? 'assigned_to' : 'paid_by']
            as String?) ??
        (table == HouseholdTable.expenses && widget.row == null
            ? widget.scope.session.uid
            : '');
    _priorityValue = row['priority'] as String? ?? 'normal';
    _split = row['split_minor'] == null ? 'none' : 'custom';
    _allDay = row['all_day'] as bool? ?? false;
    _start = switch (table) {
      HouseholdTable.expenses => _parse('spent_on') ?? widget.day,
      HouseholdTable.tasks => _parse('due_on'),
      HouseholdTable.calendar =>
        _parse(_allDay ? 'start_date' : 'starts_at') ??
            DateTime(widget.day.year, widget.day.month, widget.day.day, 9),
      _ => null,
    };
    _end =
        _parse(_allDay ? 'end_date' : 'ends_at') ??
        _start?.add(const Duration(hours: 1));
  }

  DateTime? _parse(String key) {
    final value = row[key] as String?;
    return value == null ? null : DateTime.parse(value).toLocal();
  }

  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, () {
        final value = row[key];
        final initial = value == null
            ? (key == 'quantity' ? '1' : '')
            : key == 'amount_minor' || key == 'split_minor'
            ? ((value as int) / 100).toStringAsFixed(2)
            : '$value';
        return TextEditingController(text: initial);
      });

  String _value(String key) => _controller(key).text.trim();

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(
    String key,
    String label, {
    bool required = false,
    int max = 100,
    bool number = false,
  }) => TextFormField(
    controller: _controller(key),
    enabled: !_busy,
    decoration: InputDecoration(labelText: label),
    maxLength: max,
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    validator: (value) {
      final text = value?.trim() ?? '';
      return ((required && text.isEmpty) || text.runes.length > max)
          ? context.strings.householdInvalid
          : null;
    },
  );

  Widget _select(
    String label,
    String value,
    List<(String, String)> options,
    ValueChanged<String> onChange,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final option in options)
        DropdownMenuItem(value: option.$1, child: Text(option.$2)),
    ],
    onChanged: _busy ? null : (value) => setState(() => onChange(value!)),
  );

  Widget _date(
    String label,
    DateTime? date, {
    bool end = false,
    bool timed = false,
  }) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return TextButton(
      onPressed: _busy
          ? null
          : () async {
              final seed = date ?? widget.day;
              final selected = await showDatePicker(
                context: context,
                initialDate: seed,
                firstDate: DateTime(1900),
                lastDate: DateTime(2200),
              );
              if (!mounted || selected == null) return;
              var result = selected;
              if (timed) {
                final time = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(seed),
                );
                if (!mounted || time == null) return;
                result = DateTime(
                  selected.year,
                  selected.month,
                  selected.day,
                  time.hour,
                  time.minute,
                );
              }
              setState(() {
                if (end) {
                  _end = result;
                } else {
                  _start = result;
                }
              });
            },
      child: Text(
        '$label · ${date == null ? context.strings.householdDateRequired : (timed ? DateFormat.yMMMd(locale).add_Hm() : DateFormat.yMMMd(locale)).format(date)}',
      ),
    );
  }

  HouseholdRow? _payload() {
    final amount =
        table == HouseholdTable.expenses || table == HouseholdTable.budgets
        ? amountInMinorUnits(_value('amount_minor'))
        : null;
    if ((table == HouseholdTable.expenses || table == HouseholdTable.budgets) &&
        amount == null) {
      return null;
    }
    switch (table) {
      case HouseholdTable.expenses:
        final share = switch (_split) {
          'equal' => amount! ~/ 2,
          'custom' => amountInMinorUnits(
            _value('split_minor'),
            allowZero: true,
          ),
          _ => null,
        };
        if ((_split == 'custom' && share == null) ||
            (share != null && share > amount!)) {
          return null;
        }
        if (_person.isEmpty && widget.row == null) return null;
        return {
          'title': _value('title'),
          'description': _value('description'),
          'category': _value('category'),
          'amount_minor': amount,
          'currency': _currency,
          'spent_on': dayKey(_start!),
          'paid_by': _person.isEmpty ? null : _person,
          'split_minor': share,
        };
      case HouseholdTable.budgets:
        return {
          'month': dayKey(DateTime(widget.day.year, widget.day.month)),
          'currency': _currency,
          'amount_minor': amount,
        };
      case HouseholdTable.shopping:
        final quantity = num.tryParse(_value('quantity').replaceAll(',', '.'));
        if (quantity == null ||
            !quantity.isFinite ||
            quantity <= 0 ||
            quantity > 100000) {
          return null;
        }
        return {
          'title': _value('title'),
          'quantity': quantity,
          'unit': _value('unit'),
          'category': _value('category'),
          'notes': _value('notes'),
        };
      case HouseholdTable.tasks:
        return {
          'title': _value('title'),
          'description': _value('description'),
          'assigned_to': _person.isEmpty ? null : _person,
          'due_on': _start == null ? null : dayKey(_start!),
          'priority': _priorityValue,
        };
      case HouseholdTable.calendar:
        final start = _start!;
        final end = _end!;
        if (_allDay
            ? dayKey(end).compareTo(dayKey(start)) < 0
            : !end.isAfter(start)) {
          return null;
        }
        return {
          'title': _value('title'),
          'description': _value('description'),
          'category': _value('category'),
          'all_day': _allDay,
          'starts_at': _allDay ? null : start.toUtc().toIso8601String(),
          'ends_at': _allDay ? null : end.toUtc().toIso8601String(),
          'start_date': _allDay ? dayKey(start) : null,
          'end_date': _allDay ? dayKey(end) : null,
        };
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final data = _payload();
    if (data == null) {
      setState(
        () => _error = table == HouseholdTable.calendar
            ? context.strings.householdInvalidDates
            : context.strings.householdInvalid,
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.save(
        widget.scope,
        table,
        data,
        id: row['id'] as String?,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) setState(() => _error = context.strings.householdSaveError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final financial =
        table == HouseholdTable.expenses || table == HouseholdTable.budgets;
    final people = [
      ('', s.householdUnassigned),
      for (final person in widget.people) (person.id, person.name),
      if (_person.isNotEmpty &&
          !widget.people.any((person) => person.id == _person))
        (
          _person,
          _person == widget.scope.session.uid
              ? widget.scope.session.name ?? s.username
              : s.householdFormerMember,
        ),
    ];
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(widget.row == null ? s.householdAdd : s.householdEdit),
        scrollable: true,
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (table != HouseholdTable.budgets)
                _field('title', s.householdTitle, required: true),
              if (table == HouseholdTable.expenses ||
                  table == HouseholdTable.tasks ||
                  table == HouseholdTable.calendar)
                _field('description', s.householdDescription, max: 2000),
              if (table == HouseholdTable.expenses ||
                  table == HouseholdTable.shopping ||
                  table == HouseholdTable.calendar)
                _field(
                  'category',
                  s.householdCategory,
                  required: table == HouseholdTable.expenses,
                  max: 60,
                ),
              if (financial) ...[
                _field(
                  'amount_minor',
                  s.householdAmount,
                  required: true,
                  max: 12,
                  number: true,
                ),
                _select(s.privateCurrency, _currency, [
                  for (final c in workspaceCurrencies) (c, c),
                ], (value) => _currency = value),
              ],
              if (table == HouseholdTable.expenses) ...[
                _date(s.householdDate, _start),
                _select(
                  s.householdPaidBy,
                  _person,
                  people,
                  (value) => _person = value,
                ),
                _select(s.householdSplit, _split, [
                  ('none', s.householdSplitNone),
                  ('equal', s.householdSplitEqual),
                  ('custom', s.householdSplitCustom),
                ], (value) => _split = value),
                if (_split == 'custom')
                  _field(
                    'split_minor',
                    s.householdPartnerShare,
                    required: true,
                    max: 12,
                    number: true,
                  ),
              ],
              if (table == HouseholdTable.shopping) ...[
                _field(
                  'quantity',
                  s.householdQuantity,
                  required: true,
                  max: 10,
                  number: true,
                ),
                _field('unit', s.householdUnit, max: 30),
                _field('notes', s.householdNotes, max: 1000),
              ],
              if (table == HouseholdTable.tasks) ...[
                _select(
                  s.householdAssignee,
                  _person,
                  people,
                  (value) => _person = value,
                ),
                _date(s.householdDue, _start),
                if (_start != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() => _start = null),
                    child: Text(s.householdClearDate),
                  ),
                _select(s.householdPriority, _priorityValue, [
                  ('low', s.householdLow),
                  ('normal', s.householdNormal),
                  ('high', s.householdHigh),
                ], (value) => _priorityValue = value),
              ],
              if (table == HouseholdTable.calendar) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.householdAllDay),
                  value: _allDay,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _allDay = value),
                ),
                _date(s.householdStart, _start, timed: !_allDay),
                _date(s.householdEnd, _end, end: true, timed: !_allDay),
              ],
              if (_busy) const AppLoadingIndicator(),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(s.profileSaveChanges),
          ),
        ],
      ),
    );
  }
}
