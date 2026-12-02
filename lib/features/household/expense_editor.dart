import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../l10n/app_localizations.dart';
import 'finance_data.dart';
import 'finance_widgets.dart';
import 'household_data.dart';
import 'record_editor.dart' show expenseCategoryPresets, expenseCategoryStyle;

/// Opens the two-step transaction sheet. Returns true after a confirmed save.
Future<bool> openExpenseEditor(
  BuildContext context,
  WidgetRef ref, {
  ExpenseOccurrence? occurrence,
  DateTime? day,
  List<String> extraCategories = const [],
}) async {
  final scope = ref.read(householdScopeProvider);
  final repository = ref.read(financeRepositoryProvider);
  if (scope == null || repository == null) return false;
  final people =
      ref.read(workspacePeopleProvider).asData?.value ??
      const <WorkspacePerson>[];
  final saved = await showAppSheet<bool>(
    context: context,
    builder: (_) => ExpenseEditor(
      scope: scope,
      repository: repository,
      people: people,
      occurrence: occurrence,
      day: day ?? DateUtils.dateOnly(DateTime.now()),
      extraCategories: extraCategories,
    ),
  );
  if (saved == true) invalidateFinanceFrom(ref);
  return saved == true;
}

/// Original two-step transaction sheet: category grid and name, then date,
/// payers and amounts, recurrence and the responsibility split. One logical
/// expense is saved atomically with its payments and shares.
class ExpenseEditor extends ConsumerStatefulWidget {
  const ExpenseEditor({
    required this.scope,
    required this.repository,
    required this.people,
    required this.day,
    this.occurrence,
    this.extraCategories = const [],
    super.key,
  });

  final HouseholdScope scope;
  final FinanceRepository repository;

  /// Current members in seat order.
  final List<WorkspacePerson> people;
  final DateTime day;
  final ExpenseOccurrence? occurrence;
  final List<String> extraCategories;

  @override
  ConsumerState<ExpenseEditor> createState() => _ExpenseEditorState();
}

class _ExpenseEditorState extends ConsumerState<ExpenseEditor> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _paid = <String, TextEditingController>{};
  final _percent = <String, TextEditingController>{};
  final _share = <String, TextEditingController>{};

  /// Identifier for a new expense (also a split occurrence or series).
  final _newId = newRequestId();
  int _step = 1;
  String _category = '';
  late DateTime _date;
  late Set<String> _payers;
  bool _monthly = false;
  Responsibility _mode = Responsibility.none;
  String? _fullMember;
  SeriesScope _applyTo = SeriesScope.all;
  bool _busy = false;
  String? _error;

  ExpenseOccurrence? get _source => widget.occurrence;
  List<WorkspacePerson> get _people => widget.people;
  bool get _twoMembers => _people.length >= 2;
  String get _currency => _source?.currency ?? widget.scope.workspace.currency;

  TextEditingController _field(
    Map<String, TextEditingController> fields,
    String member,
  ) => fields.putIfAbsent(member, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    final source = _source;
    _date = source?.occurrenceOn ?? widget.day;
    if (source == null) {
      _payers = {widget.scope.session.uid};
      _category = '';
      return;
    }
    _title.text = source.title;
    _description.text = source.description;
    _category = source.category;
    _monthly = source.recurring;
    _payers = {
      for (final payment in source.payments)
        if (_people.any((person) => person.id == payment.memberId))
          payment.memberId!,
    };
    if (_payers.isEmpty) _payers = {widget.scope.session.uid};
    for (final payment in source.payments) {
      if (payment.memberId case final member? when _payers.contains(member)) {
        _field(_paid, member).text = _decimal(payment.amountMinor);
      }
    }
    _mode = _twoMembers ? source.responsibility : Responsibility.none;
    for (final share in source.shares) {
      final member = share.memberId;
      if (member == null) continue;
      if (share.shareBp case final bp?) {
        _field(_percent, member).text = _decimal(bp);
      }
      _field(_share, member).text = _decimal(share.shareMinor);
      if (share.shareMinor == source.amountMinor) _fullMember = member;
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _description,
      ..._paid.values,
      ..._percent.values,
      ..._share.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  static String _decimal(int hundredths) {
    final whole = hundredths ~/ 100;
    final cents = hundredths % 100;
    return cents == 0 ? '$whole' : '$whole.${cents.toString().padLeft(2, '0')}';
  }

  // -- Values ---------------------------------------------------------------

  List<String> get _payerOrder => [
    for (final person in _people)
      if (_payers.contains(person.id)) person.id,
  ];

  /// Member to amount for the selected payers, or null when one is invalid.
  Map<String, int>? get _payments {
    final result = <String, int>{};
    for (final member in _payerOrder) {
      final amount = amountInMinorUnits(_field(_paid, member).text);
      if (amount == null) return null;
      result[member] = amount;
    }
    return result.isEmpty ? null : result;
  }

  int? get _total {
    final payments = _payments;
    if (payments == null) return null;
    final total = payments.values.fold(0, (a, b) => a + b);
    return total <= 999999999 ? total : null;
  }

  /// Responsibility shares in seat order, mirroring the server rounding.
  List<int>? _shares(int total) {
    final seats = _people.length;
    return switch (_mode) {
      Responsibility.none => null,
      Responsibility.equal => responsibilityShares(
        total: total,
        mode: _mode,
        seats: seats,
      ),
      Responsibility.full => responsibilityShares(
        total: total,
        mode: _mode,
        seats: seats,
        fullSeat: _people.indexWhere((person) => person.id == _fullMember),
      ),
      Responsibility.percent => () {
        final basis = [
          for (final person in _people)
            percentToBasisPoints(_field(_percent, person.id).text),
        ];
        return basis.contains(null)
            ? null
            : responsibilityShares(
                total: total,
                mode: _mode,
                seats: seats,
                basisPoints: basis.cast<int>(),
              );
      }(),
      Responsibility.amount => () {
        final amounts = [
          for (final person in _people)
            amountInMinorUnits(_field(_share, person.id).text, allowZero: true),
        ];
        return amounts.contains(null)
            ? null
            : responsibilityShares(
                total: total,
                mode: _mode,
                seats: seats,
                amounts: amounts.cast<int>(),
              );
      }(),
    };
  }

  String? _validate(AppLocalizations s, String locale) {
    if (_title.text.trim().isEmpty || _category.trim().isEmpty) {
      return s.householdInvalid;
    }
    final total = _total;
    if (total == null) return s.householdInvalid;
    if (_mode != Responsibility.none && _shares(total) == null) {
      return switch (_mode) {
        Responsibility.percent => s.financePercentInvalid,
        Responsibility.amount => s.financeSplitInvalid(
          currencyText(total, _currency, locale),
        ),
        _ => s.householdInvalid,
      };
    }
    return null;
  }

  ExpenseDraft _draft() {
    final source = _source;
    final scoped = source != null && source.recurring;
    final splitting = scoped && _applyTo != SeriesScope.all;
    // Editing a whole series keeps its first date unless a new date was chosen.
    final spentOn =
        scoped && _applyTo == SeriesScope.all && _date == source.occurrenceOn
        ? source.spentOn
        : _date;
    return ExpenseDraft(
      id: splitting || source == null ? _newId : source.id,
      title: _title.text.trim(),
      description: _description.text.trim(),
      category: _category.trim(),
      spentOn: spentOn,
      recurring: switch (_applyTo) {
        SeriesScope.occurrence when scoped => false,
        SeriesScope.following when scoped => true,
        _ => _monthly,
      },
      payments: _payments!,
      responsibility: _mode,
      basisPoints: _mode == Responsibility.percent
          ? {
              for (final person in _people)
                person.id: percentToBasisPoints(
                  _field(_percent, person.id).text,
                )!,
            }
          : null,
      shareAmounts: _mode == Responsibility.amount
          ? {
              for (final person in _people)
                person.id: amountInMinorUnits(
                  _field(_share, person.id).text,
                  allowZero: true,
                )!,
            }
          : null,
      responsibleMember: _mode == Responsibility.full ? _fullMember : null,
      sourceExpenseId: splitting ? source.id : null,
    );
  }

  Future<void> _save() async {
    if (_busy) return;
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final problem = _validate(s, locale);
    if (problem != null) {
      setState(() {
        _error = problem;
        if (_title.text.trim().isEmpty || _category.trim().isEmpty) _step = 1;
      });
      return;
    }
    final source = _source;
    final draft = _draft();
    setState(() {
      _busy = true;
      _error = null;
    });
    final scoped = source != null && source.recurring;
    try {
      final scope = scoped ? _applyTo : SeriesScope.all;
      final month = monthOf(draft.recurring ? _date : draft.spentOn);
      final overview = await widget.repository.overview(widget.scope, month);
      if (!mounted) return;
      final target = overview.target?.amountMinor;
      if (target != null && _currency == overview.currency) {
        final amount = draft.payments.values.fold(
          0,
          (sum, value) => sum + value,
        );
        final existing = overview.primary
            .where((row) {
              if (row.id == draft.id) return false;
              if (source == null || row.id != source.id) return true;
              return switch (scope) {
                SeriesScope.all => false,
                SeriesScope.occurrence =>
                  row.occurrenceMonth != source.occurrenceMonth,
                SeriesScope.following => row.occurrenceMonth.isBefore(
                  source.occurrenceMonth,
                ),
              };
            })
            .fold(0, (sum, row) => sum + row.amountMinor);
        final projected = existing + amount;
        if (projected > target) {
          String money(int value) =>
              currencyText(value, overview.currency, locale);
          final confirmed = await confirmFinanceWarning(
            context,
            title: s.financeBudgetExceeded,
            message: amount > target
                ? s.financeExpenseOverBudget(
                    money(amount),
                    money(target),
                    money(projected),
                  )
                : s.financeSpendingOverBudget(
                    money(projected),
                    money(target),
                    money(projected - target),
                  ),
          );
          if (!mounted || !confirmed) return;
        } else if (source != null && !await _confirmChanges(s)) {
          return;
        }
      } else if (source != null && !await _confirmChanges(s)) {
        return;
      }
      if (!mounted) return;
      await widget.repository.saveExpense(
        widget.scope,
        draft,
        applyTo: scope,
        occurrenceMonth: scoped && scope != SeriesScope.all
            ? source.occurrenceMonth
            : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      // The entered values stay in the form so the user can retry.
      if (mounted) setState(() => _error = financeErrorText(s, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks before an existing expense is changed. New expenses save directly.
  Future<bool> _confirmChanges(AppLocalizations s) async =>
      await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: s.financeSaveChangesTitle,
          icon: FontAwesomeIcons.pen,
          actions: [
            AppButton(
              s.cancel,
              outlined: true,
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            AppButton(
              s.financeConfirm,
              tone: AppButtonTone.gold,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
          child: Text(s.financeSaveChangesConfirm),
        ),
      ) ==
      true;

  // -- Categories -----------------------------------------------------------

  Future<void> _addCategory() async {
    final s = context.strings;
    final controller = TextEditingController();
    String? problem;
    final name = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) => AppDialog(
          title: s.financeCategoryTitle,
          subtitle: s.finance,
          icon: FontAwesomeIcons.folderPlus,
          actions: [
            AppButton(
              s.cancel,
              outlined: true,
              onPressed: () => Navigator.pop(dialogContext),
            ),
            AppButton(
              s.financeAddShort,
              tone: AppButtonTone.gold,
              onPressed: () {
                final value = controller.text.trim();
                final duplicate = _categoryNames(s)
                    .any((name) => name.toLowerCase() == value.toLowerCase());
                if (value.isEmpty || value.characters.length > 60) {
                  setDialog(() => problem = s.householdInvalid);
                } else if (duplicate) {
                  setDialog(() => problem = s.financeCategoryExists);
                } else {
                  Navigator.pop(dialogContext, value);
                }
              },
            ),
          ],
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppTextField(
                  label: s.financeCategoryName,
                  hint: s.financeCategoryPlaceholder,
                  controller: controller,
                ),
                if (problem != null) ...[
                  const SizedBox(height: 12),
                  FinanceFormError(problem!),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.addCategory(widget.scope, name);
      ref.invalidate(expenseCategoriesProvider);
      if (mounted) setState(() => _category = name);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = financeError(error) == FinanceError.duplicate
              ? s.financeCategoryExists
              : financeErrorText(s, error),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<String> _categoryNames(AppLocalizations s) {
    final presets = [
      for (final preset in expenseCategoryPresets) preset.label(s),
    ];
    final custom =
        ref.watch(expenseCategoriesProvider).asData?.value ?? const [];
    final seen = <String>{for (final name in presets) name.toLowerCase()};
    return [
      ...presets,
      for (final name in [...custom, ...widget.extraCategories, _category])
        if (name.trim().isNotEmpty && seen.add(name.toLowerCase())) name,
    ];
  }

  Widget _categoryGrid(AppLocalizations s) {
    final names = _categoryNames(s);
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 36) / 4;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final name in names)
                () {
                  final (icon, color) = expenseCategoryStyle(s, name);
                  return CategoryTile(
                    width: width,
                    label: name,
                    icon: icon,
                    color: color,
                    selected: name == _category,
                    onTap: _busy
                        ? null
                        : () => setState(() {
                            _category = name;
                            _error = null;
                          }),
                  );
                }(),
              CategoryTile(
                width: width,
                label: s.financeAddShort,
                icon: FontAwesomeIcons.plus,
                color: AppColors.gold,
                selected: false,
                dashed: true,
                onTap: _busy ? null : _addCategory,
              ),
            ],
          );
        },
      ),
    );
  }

  // -- Layout ---------------------------------------------------------------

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
          onChanged: _busy
              ? null
              : (value) => setState(() {
                  onChange(value);
                  _error = null;
                }),
        ),
      ],
    ),
  );

  /// Two side-by-side fields, one per member (`grid-cols-2 gap-4`).
  Widget _memberFields(
    List<String> members,
    Map<String, TextEditingController> fields,
    String Function(String name) label, {
    String? suffix,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (index, member) in members.indexed) ...[
        if (index > 0) const SizedBox(width: 16),
        Expanded(
          child: FinanceField(
            label: label(memberName(context.strings, member, _people)),
            controller: _field(fields, member),
            enabled: !_busy,
            number: true,
            maxLength: 12,
            suffix: suffix,
            onChanged: (_) => setState(() => _error = null),
          ),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final symbol = currencySymbol(_currency, locale);
    final source = _source;
    final scoped = source != null && source.recurring;
    final payerChoice = switch (_payerOrder) {
      final payers when payers.length > 1 => 'both',
      [final single] => single,
      _ => '',
    };

    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSheetTitle(
            _step == 1
                ? (source == null
                      ? s.financeNewTransaction
                      : s.financeEditTransaction)
                : s.financePaymentAmount,
            caption: _step == 1 ? s.financeStep1 : s.financeStep2,
          ),
          if (_step == 1) ...[
            _categoryGrid(s),
            FinanceField(
              label: s.financeTransactionName,
              controller: _title,
              enabled: !_busy,
              hint: s.financeNamePlaceholder,
              onChanged: (_) => setState(() => _error = null),
            ),
            FinanceField(
              label: s.householdDescription,
              controller: _description,
              enabled: !_busy,
              maxLength: 2000,
              lines: 3,
            ),
          ] else ...[
            FinanceDateField(
              label: s.financeTransactionDate,
              date: _date,
              onChanged: _busy
                  ? null
                  : (date) => setState(() => _date = DateUtils.dateOnly(date)),
            ),
            if (_people.length > 1)
              _choices<String>(
                s.financeResponsible,
                payerChoice,
                [
                  for (final person in _people) (person.id, person.name),
                  ('both', s.financeBoth),
                ],
                (value) {
                  // Hidden payer fields are cleared and excluded from the total.
                  final next = value == 'both'
                      ? {for (final person in _people) person.id}
                      : {value};
                  for (final member in _payers.difference(next)) {
                    _field(_paid, member).clear();
                  }
                  _payers = next;
                },
              ),
            _memberFields(
              _payerOrder,
              _paid,
              s.financeAmountOf,
              suffix: symbol,
            ),
            if (!scoped || _applyTo == SeriesScope.all) ...[
              AppFieldLabel(s.financeRecurrence),
              RecurrenceToggle(
                monthly: _monthly,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _monthly = value),
              ),
              const SizedBox(height: 20),
            ],
            // The form only asks who paid and how much. New expenses have no
            // responsibility split; an existing expense keeps its stored
            // rule when edited.
            if (scoped)
              _choices<SeriesScope>(s.financeApplyTo, _applyTo, [
                (SeriesScope.occurrence, s.financeThisOccurrence),
                if (!source.isSeriesStart)
                  (SeriesScope.following, s.financeFollowing),
                (SeriesScope.all, s.financeWholeSeries),
              ], (value) => _applyTo = value),
          ],
          if (_busy) const AppLoadingIndicator(),
          if (_error != null) FinanceFormError(_error!),
          const SizedBox(height: 8),
          if (_step == 1)
            AppButton(
              s.financeContinue,
              tone: AppButtonTone.gold,
              onPressed:
                  _busy || _title.text.trim().isEmpty || _category.isEmpty
                  ? null
                  : () => setState(() {
                      _step = 2;
                      _error = null;
                    }),
            )
          else
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    s.financeBack,
                    outlined: true,
                    onPressed: _busy ? null : () => setState(() => _step = 1),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton(
                    s.financeConfirm,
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
    );
  }
}

/// Asks what a delete applies to and deletes the expense. Returns true when
/// something was deleted.
Future<bool> deleteExpenseOccurrence(
  BuildContext context,
  WidgetRef ref,
  ExpenseOccurrence occurrence,
) async {
  final s = context.strings;
  final scope = ref.read(householdScopeProvider);
  final repository = ref.read(financeRepositoryProvider);
  if (scope == null || repository == null) return false;
  var applyTo = occurrence.recurring ? SeriesScope.occurrence : SeriesScope.all;
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialog) => AppDialog(
        title: s.householdDelete,
        icon: FontAwesomeIcons.solidTrashCan,
        actions: [
          AppButton(
            s.cancel,
            outlined: true,
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          AppButton(
            s.householdDelete,
            tone: AppButtonTone.gold,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
        child: occurrence.recurring
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s.financeDeleteRecurring),
                  const SizedBox(height: 16),
                  Material(
                    type: MaterialType.transparency,
                    child: AppChoiceChips<SeriesScope>(
                      options: [
                        (SeriesScope.occurrence, s.financeThisOccurrence),
                        (SeriesScope.following, s.financeFollowing),
                        (SeriesScope.all, s.financeWholeSeries),
                      ],
                      value: applyTo,
                      onChanged: (value) => setDialog(() => applyTo = value),
                    ),
                  ),
                ],
              )
            : Text(s.householdDeleteConfirm),
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await repository.deleteExpense(
      scope,
      occurrence.id,
      applyTo: applyTo,
      occurrenceMonth: applyTo == SeriesScope.all
          ? null
          : occurrence.occurrenceMonth,
    );
    invalidateFinanceFrom(ref);
    return true;
  } on PostgrestException catch (error) {
    if (context.mounted) showFinanceError(context, error);
  } catch (error) {
    if (context.mounted) showFinanceError(context, error);
  }
  return false;
}
