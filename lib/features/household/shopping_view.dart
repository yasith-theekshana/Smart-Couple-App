import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'finance_widgets.dart' show GoldSelect, currencySymbol, tableAmount;
import 'household_actions.dart';
import 'household_data.dart';

const _units = ['u', 'kg', 'g', 'L', 'ml', 'paq'];

/// Production shopping list in the original layout: the three-part counter
/// band, quick-add card and striped item cards, backed by `shopping_items`.
class ShoppingView extends ConsumerStatefulWidget {
  const ShoppingView({super.key});

  @override
  ConsumerState<ShoppingView> createState() => _ShoppingViewState();
}

/// Estimated cost of an item: unit price × quantity, in minor units.
int shoppingLineMinor(HouseholdRow row) =>
    (((row['price_minor'] as num?) ?? 0) * ((row['quantity'] as num?) ?? 1))
        .round();

class _ShoppingViewState extends ConsumerState<ShoppingView>
    with HouseholdActions {
  static const _query = (table: HouseholdTable.shopping, month: null);
  final _name = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _price = TextEditingController();
  String _unit = 'u';

  /// Selected list; null is the main list (items without a named list).
  String? _listId;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  /// Quick add uses the same field rules as the record editor.
  Future<void> _add() async {
    final title = _name.text.trim();
    final quantity = num.tryParse(_quantity.text.trim().replaceAll(',', '.'));
    final priceText = _price.text.trim();
    final price = priceText.isEmpty
        ? 0
        : amountInMinorUnits(priceText, allowZero: true);
    if (title.isEmpty ||
        title.runes.length > 100 ||
        price == null ||
        quantity == null ||
        !quantity.isFinite ||
        quantity <= 0 ||
        quantity > 100000) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.strings.householdInvalid)));
      return;
    }
    FocusScope.of(context).unfocus();
    final listId = _listId;
    final saved = await mutate(
      (repository, scope) => repository.save(scope, HouseholdTable.shopping, {
        'title': title,
        'quantity': quantity,
        'unit': _unit,
        'price_minor': price,
        'list_id': listId,
        'notes': '',
      }),
    );
    // Keep what was typed when the save fails, so it can be retried (AUD-004).
    if (saved && mounted) {
      _name.clear();
      _quantity.text = '1';
      _price.clear();
      setState(() {});
    }
  }

  Future<void> _createList(List<ShoppingList> lists) async {
    final s = context.strings;
    final name = await showAppDialog<String>(
      context: context,
      builder: (_) => _ListNameDialog(
        existing: {for (final list in lists) list.name.trim().toLowerCase()},
      ),
    );
    if (name == null || !mounted) return;
    String? created;
    final saved = await mutate((repository, scope) async {
      created = await repository.createShoppingList(scope, name);
    });
    if (!mounted) return;
    ref.invalidate(shoppingListsProvider);
    if (saved && created != null) {
      setState(() => _listId = created);
    } else if (!saved) {
      // The name may have been taken by the partner meanwhile.
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.shoppingListExists)));
    }
  }

  Future<void> _renameList(ShoppingList list, List<ShoppingList> lists) async {
    final s = context.strings;
    final name = await showAppDialog<String>(
      context: context,
      builder: (_) => _ListNameDialog(
        title: s.shoppingRenameList,
        action: s.save,
        initial: list.name,
        existing: {
          for (final other in lists)
            if (other.id != list.id) other.name.trim().toLowerCase(),
        },
      ),
    );
    if (name == null || name == list.name || !mounted) return;
    final saved = await mutate(
      (repository, scope) =>
          repository.renameShoppingList(scope, list.id, name),
    );
    if (!mounted) return;
    ref.invalidate(shoppingListsProvider);
    if (!saved) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.shoppingListExists)));
    }
  }

  Future<void> _deleteList(String? id, String name) async {
    final s = context.strings;
    final confirmed = await confirmAction(
      id == null
          ? s.shoppingDeleteMainConfirm
          : s.shoppingDeleteListConfirm(name),
    );
    if (!confirmed || !mounted) return;
    final deleted = await mutate(
      (repository, scope) => id == null
          ? repository.clearMainList(scope)
          : repository.deleteShoppingList(scope, id),
    );
    if (!mounted) return;
    ref.invalidate(shoppingListsProvider);
    if (deleted && id != null && _listId == id) setState(() => _listId = null);
  }

  Future<void> _openHistory(
    List<ShoppingList> lists,
    List<HouseholdRow> rows,
    String currency,
    String locale,
  ) async {
    final s = context.strings;
    final picked = await showAppSheet<_ListChoice>(
      context: context,
      builder: (sheetContext) => _HistorySheet(
        mainName: s.shoppingMainList,
        lists: lists,
        rows: rows,
        currency: currency,
        locale: locale,
        selected: _listId,
      ),
    );
    if (picked == null || !mounted) return;
    if (picked.delete) {
      await _deleteList(picked.id, picked.name);
    } else {
      setState(() => _listId = picked.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final state = ref.watch(householdRowsProvider(_query));
    final allRows = state.asData?.value;
    final listsState = ref.watch(shoppingListsProvider);
    final lists = listsState.asData?.value ?? const <ShoppingList>[];
    final selected = lists.where((list) => list.id == _listId).firstOrNull;
    // A list that was just created may not be loaded yet: keep it selected
    // while the lists refresh. Only a settled result without the list (it
    // was deleted elsewhere) falls back to the main list.
    final settled = listsState.hasValue && !listsState.isLoading;
    final listId = selected?.id ?? (settled ? null : _listId);
    if (_listId != null && selected == null && settled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _listId = null);
      });
    }
    final rows = allRows
        ?.where((row) => row['list_id'] == listId)
        .toList(growable: false);
    final total = rows?.length ?? 0;
    final completed =
        rows?.where((row) => row['completed'] == true).length ?? 0;
    final budget =
        rows?.fold<int>(0, (sum, row) => sum + shoppingLineMinor(row)) ?? 0;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final scope = ref.watch(householdScopeProvider);
    final currency = scope?.workspace.currency ?? 'EUR';
    final ready = scope != null && !busy;
    final listName = selected?.name ?? s.shoppingMainList;

    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: s.shopping,
            subtitle: listName,
            subtitleIcon: FontAwesomeIcons.basketShopping,
          ),
          _CounterBand(
            total: total,
            pending: total - completed,
            budget: tableAmount(budget, currency, locale),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ActionTile(
                  icon: FontAwesomeIcons.folderPlus,
                  label: s.shoppingCreateList,
                  onTap: ready ? () => _createList(lists) : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionTile(
                  icon: FontAwesomeIcons.clockRotateLeft,
                  label: s.shoppingHistory,
                  onTap: ready
                      ? () => _openHistory(
                          lists,
                          allRows ?? const [],
                          currency,
                          locale,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionTile(
                  icon: FontAwesomeIcons.solidTrashCan,
                  label: s.householdDelete,
                  danger: true,
                  onTap: !ready || (listId == null && total == 0)
                      ? null
                      : () => _deleteList(listId, listName),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Dropdown of all lists (main list first) and the rename button.
          // The dropdown value must be one of its options, so a list that
          // is still loading shows the main list until it arrives.
          Row(
            children: [
              Expanded(
                child: GoldSelect<String?>(
                  value: selected?.id,
                  icon: FontAwesomeIcons.chevronDown,
                  options: [
                    (null, s.shoppingMainList),
                    for (final list in lists) (list.id, list.name),
                  ],
                  onChanged: busy ? null : (id) => setState(() => _listId = id),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: s.shoppingRenameList,
                child: Opacity(
                  opacity: selected == null || !ready ? 0.4 : 1,
                  child: Pressable(
                    scale: 0.9,
                    semanticLabel: s.shoppingRenameList,
                    onTap: selected == null || !ready
                        ? null
                        : () => _renameList(selected, lists),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.paper,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold, width: 2),
                      ),
                      alignment: Alignment.center,
                      child: const FaIcon(
                        FontAwesomeIcons.pen,
                        size: 12,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _QuickAdd(
            name: _name,
            quantity: _quantity,
            price: _price,
            priceSuffix: currencySymbol(currency, locale),
            unit: _unit,
            enabled: ready,
            onUnit: (unit) => setState(() => _unit = unit),
            onAdd: _add,
          ),
          const SizedBox(height: 24),
          if (busy || (state.isLoading && allRows == null))
            const AppLoadingIndicator(),
          if (state.hasError && !state.isLoading)
            HouseholdLoadFailure(
              onRetry: () => ref
                ..invalidate(householdRowsProvider(_query))
                ..invalidate(shoppingListsProvider),
            ),
          if (rows != null && rows.isEmpty)
            AppEmptyState(
              message: s.shoppingEmpty,
              faIcon: FontAwesomeIcons.basketShopping,
            ),
          for (final (index, row) in (rows ?? const <HouseholdRow>[]).indexed)
            _ItemCard(
              key: ValueKey(row['id']),
              row: row,
              index: index,
              locale: locale,
              currency: currency,
              enabled: !busy,
              onToggle: (value) => setCompleted(
                HouseholdTable.shopping,
                row['id'] as String,
                value,
              ),
              onEdit: () => openEditor(HouseholdTable.shopping, row: row),
              onDelete: () =>
                  deleteRecord(HouseholdTable.shopping, row['id'] as String),
            ),
        ],
      ),
    );
  }
}

/// What the History sheet returns: open a list, or delete it.
typedef _ListChoice = ({String? id, String name, bool delete});

/// Asks for a new list name and rejects names already used in the workspace.
class _ListNameDialog extends StatefulWidget {
  const _ListNameDialog({
    required this.existing,
    this.title,
    this.action,
    this.initial = '',
  });
  final Set<String> existing;

  /// Dialog title and button; default to Create list / Create.
  final String? title;
  final String? action;
  final String initial;

  @override
  State<_ListNameDialog> createState() => _ListNameDialogState();
}

class _ListNameDialogState extends State<_ListNameDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final s = context.strings;
    final name = _controller.text.trim();
    if (name.isEmpty || name.runes.length > 60) {
      setState(() => _error = s.householdInvalid);
    } else if (widget.existing.contains(name.toLowerCase())) {
      setState(() => _error = s.shoppingListExists);
    } else {
      Navigator.pop(context, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AppDialog(
      title: widget.title ?? s.shoppingCreateList,
      icon: FontAwesomeIcons.folderPlus,
      actions: [
        AppButton(
          s.cancel,
          outlined: true,
          onPressed: () => Navigator.pop(context),
        ),
        AppButton(
          widget.action ?? s.shoppingCreate,
          tone: AppButtonTone.gold,
          onPressed: _submit,
        ),
      ],
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              label: s.shoppingListName,
              controller: _controller,
              hint: s.shoppingListNameHint,
              textInputAction: TextInputAction.done,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: AppTypography.body(
                    11,
                    AppColors.danger,
                    FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet listing the main list and every named list with its item
/// count and estimated total. Tap opens a list; the trash icon deletes it.
class _HistorySheet extends StatelessWidget {
  const _HistorySheet({
    required this.mainName,
    required this.lists,
    required this.rows,
    required this.currency,
    required this.locale,
    required this.selected,
  });
  final String mainName;
  final List<ShoppingList> lists;
  final List<HouseholdRow> rows;
  final String currency;
  final String locale;
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    Widget entry(String? id, String name, DateTime? created) {
      final items = rows.where((row) => row['list_id'] == id).toList();
      final total = items.fold<int>(
        0,
        (sum, row) => sum + shoppingLineMinor(row),
      );
      final active = id == selected;
      final summary = s.shoppingListSummary(
        items.length,
        tableAmount(total, currency, locale),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Pressable(
          onTap: () => Navigator.pop<_ListChoice>(context, (
            id: id,
            name: name,
            delete: false,
          )),
          semanticLabel: name,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: active ? AppColors.gold : AppColors.gray100,
                width: active ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.body(
                          13,
                          AppColors.navy,
                          FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AppLabel(
                        [
                          if (created != null)
                            DateFormat.yMMMd(locale).format(created),
                          summary,
                        ].join(' · '),
                        color: AppColors.gray400,
                        size: 8,
                      ),
                    ],
                  ),
                ),
                _IconAction(
                  icon: FontAwesomeIcons.solidTrashCan,
                  label: s.householdDelete,
                  color: AppColors.red400,
                  onTap: () => Navigator.pop<_ListChoice>(context, (
                    id: id,
                    name: name,
                    delete: true,
                  )),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSheetTitle(s.shoppingHistoryTitle, caption: s.shoppingHistoryHint),
        entry(null, mainName, null),
        for (final list in lists) entry(list.id, list.name, list.createdAt),
        const AppSheetCancel(),
      ],
    );
  }
}

/// `h-20 rounded-2xl border border-gold`: royal / gold / royal thirds.
class _CounterBand extends StatelessWidget {
  const _CounterBand({
    required this.total,
    required this.pending,
    required this.budget,
  });
  final int total;
  final int pending;

  /// Formatted estimated budget of the selected list.
  final String budget;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    Widget amount(String label, String value) => Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.navy,
          border: Border(left: BorderSide(color: AppColors.goldA(0.2))),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLabel(label, color: AppColors.gold, size: 8),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: AppTypography.heading(16, Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
    Widget cell(
      String label,
      int value,
      Color color,
      Color labelColor, {
      bool divider = false,
    }) => Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: color,
          border: divider
              ? Border(left: BorderSide(color: AppColors.goldA(0.2)))
              : null,
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLabel(label, color: labelColor, size: 8),
            const SizedBox(height: 4),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value.toDouble()),
              duration: AppMotion.fade,
              builder: (context, animated, _) => Text(
                '${animated.round()}',
                style: AppTypography.heading(20, Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      height: 80,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold),
        boxShadow: AppShadows.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          cell(
            s.shoppingTotal,
            total,
            AppColors.navy,
            Colors.white.withValues(alpha: 0.6),
          ),
          cell(
            s.shoppingToBuy,
            pending,
            AppColors.gold,
            Colors.white.withValues(alpha: 0.6),
          ),
          amount(s.shoppingEstBudget, budget),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });
  final FaIconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.red500 : AppColors.gold;
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.paper,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: danger ? const Color(0xfffecaca) : AppColors.gold,
            ),
          ),
          child: Column(
            children: [
              FaIcon(icon, size: 11, color: danger ? color : AppColors.navy),
              const SizedBox(height: 4),
              AppLabel(label, color: color, size: 8),
            ],
          ),
        ),
      ),
    );
  }
}

/// Quick-add card (`border border-gold p-4 rounded-3xl`): name input, royal
/// plus button and the quantity / unit / estimated price row.
class _QuickAdd extends StatelessWidget {
  const _QuickAdd({
    required this.name,
    required this.quantity,
    required this.price,
    required this.priceSuffix,
    required this.unit,
    required this.enabled,
    required this.onUnit,
    required this.onAdd,
  });
  final TextEditingController name;
  final TextEditingController quantity;
  final TextEditingController price;
  final String priceSuffix;
  final String unit;
  final bool enabled;
  final ValueChanged<String> onUnit;
  final VoidCallback onAdd;

  InputDecoration _small([String? hint]) => InputDecoration(
    isDense: true,
    hintText: hint,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: AppColors.goldA(0.1)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: AppColors.goldA(0.1)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppColors.gold),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final small = AppTypography.body(11, AppColors.navy, FontWeight.w700);
    Widget column(String label, Widget child) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: AppLabel(label, color: AppColors.gray400, size: 8),
          ),
          child,
        ],
      ),
    );
    return AppCard(
      radius: 24,
      borderWidth: 1,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: name,
                  enabled: enabled,
                  maxLength: 100,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onAdd(),
                  style: AppTypography.body(
                    12,
                    AppColors.navy,
                    FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    hintText: s.shoppingNewPlaceholder,
                    hintStyle: AppTypography.body(
                      12,
                      AppColors.gray400,
                      FontWeight.w700,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.goldA(0.1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.goldA(0.1)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.gold),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: s.householdAdd,
                child: Pressable(
                  scale: 0.9,
                  semanticLabel: s.householdAdd,
                  onTap: enabled ? onAdd : null,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: AppShadows.md,
                    ),
                    alignment: Alignment.center,
                    child: const FaIcon(
                      FontAwesomeIcons.plus,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              column(
                s.shoppingQty,
                TextField(
                  controller: quantity,
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: small,
                  decoration: _small(),
                ),
              ),
              const SizedBox(width: 8),
              column(
                s.householdUnit,
                Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.goldA(0.1)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: unit,
                      isExpanded: true,
                      style: small,
                      icon: const FaIcon(
                        FontAwesomeIcons.chevronDown,
                        size: 10,
                        color: AppColors.navy,
                      ),
                      items: [
                        for (final option in _units)
                          DropdownMenuItem(value: option, child: Text(option)),
                      ],
                      onChanged: enabled
                          ? (value) => onUnit(value ?? unit)
                          : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              column(
                '${s.shoppingEstPrice} ($priceSuffix)',
                TextField(
                  controller: price,
                  enabled: enabled,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: small,
                  decoration: _small('0'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Item card with the left colour stripe (`w-1.5`, royal/gold alternating,
/// gray when bought), the gold checkbox and fading purchased state.
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.row,
    required this.index,
    required this.locale,
    required this.currency,
    required this.enabled,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });
  final HouseholdRow row;
  final int index;
  final String locale;
  final String currency;
  final bool enabled;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final done = row['completed'] == true;
    final title = row['title'] as String;
    final quantity = NumberFormat.decimalPattern(locale)
        .format(row['quantity']);
    final unit = row['unit'] as String? ?? '';
    final unitPrice = tableAmount(
      (row['price_minor'] as num?)?.toInt() ?? 0,
      currency,
      locale,
    );
    // "1L • 0.00€/L", as in the reference.
    final details = [
      '$quantity$unit',
      unit.isEmpty ? unitPrice : '$unitPrice/$unit',
      if ((row['notes'] as String?)?.isNotEmpty == true) row['notes'],
    ].join(' • ');
    final lineTotal = tableAmount(shoppingLineMinor(row), currency, locale);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppEntrance(
        vertical: true,
        offset: 12,
        duration: AppMotion.fade,
        child: AnimatedOpacity(
          opacity: done ? 0.4 : 1,
          duration: AppMotion.quick,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.gold),
              boxShadow: AppShadows.soft,
            ),
            clipBehavior: Clip.antiAlias,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedContainer(
                    duration: AppMotion.quick,
                    width: 6,
                    constraints: const BoxConstraints(minHeight: 70),
                    color: done
                        ? AppColors.gray200
                        : index.isEven
                        ? AppColors.navy
                        : AppColors.gold,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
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
                                  color: done
                                      ? AppColors.gold
                                      : Colors.transparent,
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
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: enabled ? onEdit : null,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              AppTypography.body(
                                                12,
                                                AppColors.navy.withValues(
                                                  alpha: done ? 0.55 : 1,
                                                ),
                                                FontWeight.w700,
                                              ).copyWith(
                                                height: 1.25,
                                                decoration: done
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                              ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.only(left: 8),
                                        child: Text(
                                          lineTotal,
                                          style: AppTypography.body(
                                            11,
                                            AppColors.gold,
                                            FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    details,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body(
                                      9,
                                      AppColors.gray400,
                                      FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _IconAction(
                            icon: FontAwesomeIcons.pen,
                            label: s.householdEdit,
                            color: AppColors.gray300,
                            onTap: enabled ? onEdit : null,
                          ),
                          _IconAction(
                            icon: FontAwesomeIcons.solidTrashCan,
                            label: s.householdDelete,
                            color: AppColors.gray200,
                            onTap: enabled ? onDelete : null,
                          ),
                        ],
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

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final FaIconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: FaIcon(icon, size: 12, color: color),
      ),
    ),
  );
}
