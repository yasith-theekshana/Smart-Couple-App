import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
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

class _ShoppingViewState extends ConsumerState<ShoppingView>
    with HouseholdActions {
  static const _query = (table: HouseholdTable.shopping, month: null);
  final _name = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _category = TextEditingController();
  String _unit = 'u';

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _category.dispose();
    super.dispose();
  }

  /// Quick add uses the same field rules as the record editor.
  Future<void> _add() async {
    final title = _name.text.trim();
    final quantity = num.tryParse(_quantity.text.trim().replaceAll(',', '.'));
    final category = _category.text.trim();
    if (title.isEmpty ||
        title.runes.length > 100 ||
        category.runes.length > 60 ||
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
    final saved = await mutate(
      (repository, scope) => repository.save(scope, HouseholdTable.shopping, {
        'title': title,
        'quantity': quantity,
        'unit': _unit,
        'category': category,
        'notes': '',
      }),
    );
    // Keep what was typed when the save fails, so it can be retried (AUD-004).
    if (saved && mounted) {
      _name.clear();
      _quantity.text = '1';
      _category.clear();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final state = ref.watch(householdRowsProvider(_query));
    final rows = state.asData?.value;
    final total = rows?.length ?? 0;
    final completed =
        rows?.where((row) => row['completed'] == true).length ?? 0;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final ready = ref.watch(householdScopeProvider) != null && !busy;

    return Scaffold(
      body: AppPage(
        children: [
          AppHeader(
            title: s.shopping,
            subtitle: s.shoppingMainList,
            subtitleIcon: FontAwesomeIcons.basketShopping,
          ),
          _CounterBand(
            total: total,
            pending: total - completed,
            completed: completed,
          ),
          const SizedBox(height: 16),
          _ActionTile(
            icon: FontAwesomeIcons.solidTrashCan,
            label: s.householdClear,
            danger: true,
            onTap: !ready || completed == 0
                ? null
                : () async {
                    if (await confirmAction(
                          s.householdClearConfirm,
                          action: s.householdClear,
                        ) &&
                        mounted) {
                      await mutate(
                        (repository, scope) => repository.clearPurchased(scope),
                      );
                    }
                  },
          ),
          const SizedBox(height: 24),
          _QuickAdd(
            name: _name,
            quantity: _quantity,
            category: _category,
            unit: _unit,
            enabled: ready,
            onUnit: (unit) => setState(() => _unit = unit),
            onAdd: _add,
          ),
          const SizedBox(height: 24),
          if (busy || (state.isLoading && rows == null))
            const AppLoadingIndicator(),
          if (state.hasError && !state.isLoading)
            HouseholdLoadFailure(
              onRetry: () => ref.invalidate(householdRowsProvider(_query)),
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

/// `h-20 rounded-2xl border border-gold`: royal / gold / royal thirds.
class _CounterBand extends StatelessWidget {
  const _CounterBand({
    required this.total,
    required this.pending,
    required this.completed,
  });
  final int total;
  final int pending;
  final int completed;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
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
          cell(
            s.shoppingBought,
            completed,
            AppColors.navy,
            AppColors.gold,
            divider: true,
          ),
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
/// plus button and the quantity / unit / category row.
class _QuickAdd extends StatelessWidget {
  const _QuickAdd({
    required this.name,
    required this.quantity,
    required this.category,
    required this.unit,
    required this.enabled,
    required this.onUnit,
    required this.onAdd,
  });
  final TextEditingController name;
  final TextEditingController quantity;
  final TextEditingController category;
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
                s.householdCategory,
                TextField(
                  controller: category,
                  enabled: enabled,
                  maxLength: 60,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) => null,
                  style: small,
                  decoration: _small(),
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
    required this.enabled,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });
  final HouseholdRow row;
  final int index;
  final String locale;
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
    final details = [
      '$quantity${row['unit']}',
      if ((row['notes'] as String?)?.isNotEmpty == true) row['notes'],
    ].join(' • ');
    final category = row['category'] as String? ?? '';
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
                                      if (category.isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 8,
                                          ),
                                          child: Text(
                                            category,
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
