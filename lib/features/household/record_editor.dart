import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../couple/data/couple_workspace.dart';
import 'household_data.dart';

/// Preset expense categories of the original finance module, with their
/// Font Awesome icon and tile colour.
typedef CategoryPreset = ({
  String Function(AppLocalizations) label,
  FaIconData icon,
  Color color,
});

final List<CategoryPreset> expenseCategoryPresets = [
  (
    label: (s) => s.catRent,
    icon: FontAwesomeIcons.solidHouse,
    color: const Color(0xff3b82f6),
  ),
  (
    label: (s) => s.catGroceries,
    icon: FontAwesomeIcons.cartShopping,
    color: const Color(0xfff97316),
  ),
  (
    label: (s) => s.catSubscriptions,
    icon: FontAwesomeIcons.tv,
    color: const Color(0xffa855f7),
  ),
  (
    label: (s) => s.catFuel,
    icon: FontAwesomeIcons.gasPump,
    color: const Color(0xff06b6d4),
  ),
  (
    label: (s) => s.catLeisure,
    icon: FontAwesomeIcons.gamepad,
    color: const Color(0xff22c55e),
  ),
  (
    label: (s) => s.catOther,
    icon: FontAwesomeIcons.ellipsis,
    color: const Color(0xff6b7280),
  ),
];

/// Icon and colour for an expense category, matching presets in either
/// language and falling back to the gold tag used for custom categories.
(FaIconData, Color) expenseCategoryStyle(AppLocalizations s, String category) {
  final key = category.trim().toLowerCase();
  for (final preset in expenseCategoryPresets) {
    final names = {
      preset.label(s).toLowerCase(),
      preset.label(lookupAppLocalizations(const Locale('fr'))).toLowerCase(),
      preset.label(lookupAppLocalizations(const Locale('en'))).toLowerCase(),
    };
    if (names.contains(key)) return (preset.icon, preset.color);
  }
  return (FontAwesomeIcons.tag, AppColors.gold);
}

/// Create and edit form for household records, presented in the original
/// bottom-sheet design. Validation and payloads are unchanged from the
/// previous production editor.
class HouseholdRecordEditor extends StatefulWidget {
  const HouseholdRecordEditor({
    required this.table,
    required this.scope,
    required this.row,
    required this.day,
    required this.people,
    required this.repository,
    this.categories = const [],
    super.key,
  });
  final HouseholdTable table;
  final HouseholdScope scope;
  final HouseholdRow? row;
  final DateTime day;
  final List<WorkspacePerson> people;
  final HouseholdRepository repository;
  final List<String> categories;

  @override
  State<HouseholdRecordEditor> createState() => _HouseholdRecordEditorState();
}

class _HouseholdRecordEditorState extends State<HouseholdRecordEditor> {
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
  int _step = 1;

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
    String? hint,
    String? suffix,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label),
        TextFormField(
          controller: _controller(key),
          enabled: !_busy,
          maxLength: max,
          maxLines: lines,
          minLines: 1,
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            maxLength,
          }) => null,
          style: AppTypography.body(14, AppColors.navy, FontWeight.w700),
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : lines > 1
              ? TextInputType.multiline
              : TextInputType.text,
          decoration: InputDecoration(
            hintText: hint,
            semanticCounterText: label,
            suffixText: suffix,
            suffixStyle: AppTypography.body(
              12,
              AppColors.gold,
              FontWeight.w700,
            ),
          ),
          onChanged: (_) => setState(() {}),
          validator: (value) {
            final text = value?.trim() ?? '';
            return ((required && text.isEmpty) || text.runes.length > max)
                ? context.strings.householdInvalid
                : null;
          },
        ),
      ],
    ),
  );

  Widget _choices<T>(
    String label,
    T value,
    List<(T, String)> options,
    ValueChanged<T> onChange, {
    Color color = AppColors.navy,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label),
        AppChoiceChips<T>(
          options: options,
          value: value,
          selectedColor: color,
          onChanged: _busy ? null : (value) => setState(() => onChange(value)),
        ),
      ],
    ),
  );

  Widget _date(
    String label,
    DateTime? date, {
    bool end = false,
    bool timed = false,
  }) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final text = date == null
        ? context.strings.householdDateRequired
        : (timed ? DateFormat.yMMMd(locale).add_Hm() : DateFormat.yMMMd(locale))
              .format(date);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppFieldLabel(label),
          Semantics(
            button: true,
            label: '$label · $text',
            excludeSemantics: true,
            child: Pressable(
              scale: 0.98,
              onTap: _busy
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
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.goldA(0.2), width: 2),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        text,
                        style: AppTypography.body(
                          14,
                          date == null ? AppColors.gray400 : AppColors.navy,
                          FontWeight.w700,
                        ),
                      ),
                    ),
                    FaIcon(
                      timed
                          ? FontAwesomeIcons.solidClock
                          : FontAwesomeIcons.calendarDay,
                      size: 14,
                      color: AppColors.gold,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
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
    if (_busy || !_form.currentState!.validate()) {
      if (table == HouseholdTable.expenses &&
          (_value('title').isEmpty || _value('category').isEmpty)) {
        setState(() => _step = 1);
      }
      return;
    }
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

  List<(String, String)> _peopleOptions(AppLocalizations s) => [
    if (table == HouseholdTable.tasks || widget.row != null)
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

  Future<void> _customCategory() async {
    final s = context.strings;
    final controller = TextEditingController();
    final name = await showAppDialog<String>(
      context: context,
      builder: (context) => AppDialog(
        title: s.financeCategoryTitle,
        subtitle: s.finance,
        icon: FontAwesomeIcons.folderPlus,
        actions: [
          AppButton(
            s.cancel,
            outlined: true,
            onPressed: () => Navigator.pop(context),
          ),
          AppButton(
            s.financeAddShort,
            tone: AppButtonTone.gold,
            onPressed: () {
              final value = controller.text.trim();
              if (value.isNotEmpty) Navigator.pop(context, value);
            },
          ),
        ],
        child: Material(
          type: MaterialType.transparency,
          child: AppTextField(
            label: s.financeCategoryName,
            hint: s.financeCategoryPlaceholder,
            controller: controller,
          ),
        ),
      ),
    );
    controller.dispose();
    if (name != null && mounted) {
      setState(
        () => _controller('category').text = name.characters.take(60).string,
      );
    }
  }

  Widget _categoryGrid(AppLocalizations s) {
    final selected = _value('category');
    final presetNames = [
      for (final preset in expenseCategoryPresets) preset.label(s),
    ];
    final extra = {
      ...widget.categories,
      if (selected.isNotEmpty) selected,
    }.where((name) => !presetNames.contains(name)).toList();
    final tiles = <(String, FaIconData, Color)>[
      for (final preset in expenseCategoryPresets)
        (preset.label(s), preset.icon, preset.color),
      for (final name in extra) (name, FontAwesomeIcons.tag, AppColors.gold),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 36) / 4;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final (name, icon, color) in tiles)
                _CategoryTile(
                  width: width,
                  label: name,
                  icon: icon,
                  color: color,
                  selected: name == selected,
                  onTap: _busy
                      ? null
                      : () =>
                            setState(() => _controller('category').text = name),
                ),
              _CategoryTile(
                width: width,
                label: s.financeAddShort,
                icon: FontAwesomeIcons.plus,
                color: AppColors.gold,
                selected: false,
                dashed: true,
                onTap: _busy ? null : _customCategory,
              ),
            ],
          );
        },
      ),
    );
  }

  String _title(AppLocalizations s) => switch (table) {
    HouseholdTable.expenses =>
      _step == 1
          ? (widget.row == null
                ? s.financeNewTransaction
                : s.financeEditTransaction)
          : s.financePaymentAmount,
    HouseholdTable.budgets => s.householdBudget,
    HouseholdTable.shopping =>
      widget.row == null ? s.shoppingNewItem : s.shoppingEditItem,
    HouseholdTable.tasks => widget.row == null ? s.taskNew : s.taskEdit,
    HouseholdTable.calendar =>
      widget.row == null ? s.calendarNewEvent : s.calendarEditEvent,
  };

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final expense = table == HouseholdTable.expenses;
    final financial = expense || table == HouseholdTable.budgets;
    final firstStep = expense && _step == 1;
    final secondStep = !expense || _step == 2;
    final people = _peopleOptions(s);
    return PopScope(
      canPop: !_busy,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSheetTitle(
              _title(s),
              caption: expense
                  ? (_step == 1 ? s.financeStep1 : s.financeStep2)
                  : table == HouseholdTable.budgets
                  ? DateFormat.yMMMM(locale).format(widget.day)
                  : null,
            ),
            // Step 1 of an expense, or the main fields of other records.
            Offstage(
              offstage: !firstStep && expense,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (expense) _categoryGrid(s),
                  if (table != HouseholdTable.budgets)
                    _field(
                      'title',
                      expense ? s.financeTransactionName : s.householdTitle,
                      required: true,
                      hint: expense ? s.financeNamePlaceholder : null,
                    ),
                  if (expense)
                    Offstage(
                      child: _field(
                        'category',
                        s.householdCategory,
                        required: true,
                        max: 60,
                      ),
                    ),
                  if (expense ||
                      table == HouseholdTable.tasks ||
                      table == HouseholdTable.calendar)
                    _field(
                      'description',
                      s.householdDescription,
                      max: 2000,
                      lines: 3,
                    ),
                  if (table == HouseholdTable.shopping ||
                      table == HouseholdTable.calendar)
                    _field('category', s.householdCategory, max: 60),
                ],
              ),
            ),
            if (secondStep) ...[
              if (expense) ...[
                _date(s.financeTransactionDate, _start),
                _choices<String>(
                  s.financeResponsible,
                  _person,
                  people,
                  (value) => _person = value,
                ),
              ],
              if (financial) ...[
                _field(
                  'amount_minor',
                  s.householdAmount,
                  required: true,
                  max: 12,
                  number: true,
                  suffix: NumberFormat.simpleCurrency(
                    locale: locale,
                    name: _currency,
                  ).currencySymbol,
                ),
                _choices<String>(
                  s.privateCurrency,
                  _currency,
                  [for (final c in workspaceCurrencies) (c, c)],
                  (value) => _currency = value,
                  color: AppColors.gold,
                ),
              ],
              if (expense) ...[
                _choices<String>(s.householdSplit, _split, [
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
              if (table == HouseholdTable.shopping)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _field(
                        'quantity',
                        s.householdQuantity,
                        required: true,
                        max: 10,
                        number: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: _field('unit', s.householdUnit, max: 30)),
                  ],
                ),
              if (table == HouseholdTable.shopping)
                _field('notes', s.householdNotes, max: 1000, lines: 2),
              if (table == HouseholdTable.tasks) ...[
                _choices<String>(
                  s.householdAssignee,
                  _person,
                  people,
                  (value) => _person = value,
                ),
                _date(s.householdDue, _start),
                if (_start != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _start = null),
                      child: AppLabel(
                        s.householdClearDate,
                        color: AppColors.gold,
                        size: 9,
                      ),
                    ),
                  ),
                _choices<String>(s.householdPriority, _priorityValue, [
                  ('low', s.householdLow),
                  ('normal', s.householdNormal),
                  ('high', s.householdHigh),
                ], (value) => _priorityValue = value),
              ],
              if (table == HouseholdTable.calendar) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Pressable(
                    scale: 0.98,
                    onTap: _busy
                        ? null
                        : () => setState(() => _allDay = !_allDay),
                    semanticLabel: s.householdAllDay,
                    child: AnimatedContainer(
                      duration: AppMotion.quick,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: _allDay ? AppColors.gold : AppColors.background,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: _allDay ? AppShadows.md : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FaIcon(
                            FontAwesomeIcons.solidSun,
                            size: 12,
                            color: _allDay
                                ? Colors.white
                                : AppColors.navyA(0.4),
                          ),
                          const SizedBox(width: 8),
                          AppLabel(
                            s.householdAllDay,
                            size: 9,
                            color: _allDay
                                ? Colors.white
                                : AppColors.navyA(0.4),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                _date(s.householdStart, _start, timed: !_allDay),
                _date(s.householdEnd, _end, end: true, timed: !_allDay),
              ],
            ],
            if (_busy) const AppLoadingIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppTypography.body(
                    12,
                    AppColors.error,
                    FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (firstStep)
              AppButton(
                s.financeContinue,
                tone: AppButtonTone.gold,
                onPressed:
                    _busy ||
                        _value('title').isEmpty ||
                        _value('category').isEmpty
                    ? null
                    : () => setState(() => _step = 2),
              )
            else
              Row(
                children: [
                  if (expense) ...[
                    Expanded(
                      child: AppButton(
                        s.financeBack,
                        outlined: true,
                        onPressed: _busy
                            ? null
                            : () => setState(() => _step = 1),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: AppButton(
                      expense ? s.financeConfirm : s.profileSaveChanges,
                      tone: AppButtonTone.gold,
                      onPressed: _busy ? null : _save,
                    ),
                  ),
                ],
              ),
            AppSheetCancel(
              onPressed: _busy ? null : () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// Category tile from the original transaction sheet (`grid-cols-4`):
/// selected `bg-gold shadow-lg scale-105`, otherwise `bg-bgGray`.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.width,
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
    this.dashed = false,
  });
  final double width;
  final String label;
  final FaIconData icon;
  final Color color;
  final bool selected;
  final bool dashed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: AnimatedScale(
        scale: selected ? 1.05 : 1,
        duration: AppMotion.quick,
        child: AnimatedContainer(
          duration: AppMotion.quick,
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.gold : AppColors.background,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: dashed ? AppColors.gold : Colors.transparent,
              width: 2,
            ),
            boxShadow: selected ? AppShadows.lg : null,
          ),
          child: Column(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: selected || dashed ? Colors.white : color,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: AppShadows.sm,
                ),
                alignment: Alignment.center,
                child: FaIcon(
                  icon,
                  size: 12,
                  color: selected
                      ? AppColors.gold
                      : dashed
                      ? AppColors.gold
                      : Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label.toUpperCase(),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.label(
                  selected
                      ? Colors.white
                      : dashed
                      ? AppColors.gold
                      : AppColors.navyA(0.6),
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
