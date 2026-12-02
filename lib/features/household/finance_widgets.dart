import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../l10n/app_localizations.dart';
import 'finance_data.dart';
import 'household_data.dart';

Future<bool> confirmFinanceWarning(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final s = context.strings;
  return await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: title,
          icon: FontAwesomeIcons.triangleExclamation,
          accentColor: AppColors.error,
          actions: [
            AppButton(
              s.cancel,
              outlined: true,
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            AppButton(
              s.financeSaveAnyway,
              tone: AppButtonTone.gold,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
          child: Text(message, style: const TextStyle(color: AppColors.error)),
        ),
      ) ==
      true;
}

/// Labelled text input in the style of the record editor's fields
/// (`AppFieldLabel` above a bold navy `TextFormField`).
class FinanceField extends StatelessWidget {
  const FinanceField({
    required this.label,
    required this.controller,
    this.enabled = true,
    this.number = false,
    this.hint,
    this.suffix,
    this.maxLength = 100,
    this.lines = 1,
    this.validator,
    this.onChanged,
    this.bottom = 20,
    this.compact = false,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final bool number;
  final String? hint;
  final String? suffix;
  final int maxLength;
  final int lines;
  final String? Function(String)? validator;
  final ValueChanged<String>? onChanged;
  final double bottom;

  /// Smaller white input of the reference's inline debt form (`bg-white
  /// border-2 border-gold/20 rounded-lg px-3 py-2 text-[11px]`).
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppLabel(label, color: AppColors.gray400, size: 9),
          )
        else
          AppFieldLabel(label),
        TextFormField(
          controller: controller,
          enabled: enabled,
          maxLength: maxLength,
          maxLines: lines,
          minLines: 1,
          buildCounter: (
            _, {
            required currentLength,
            required isFocused,
            maxLength,
          }) => null,
          style: AppTypography.body(
            compact ? 11 : 14,
            AppColors.navy,
            FontWeight.w700,
          ),
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : lines > 1
              ? TextInputType.multiline
              : TextInputType.text,
          inputFormatters: number
              ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
              : null,
          decoration: InputDecoration(
            hintText: hint,
            semanticCounterText: label,
            suffixText: suffix,
            suffixStyle: AppTypography.body(
              compact ? 11 : 12,
              AppColors.gold,
              FontWeight.w700,
            ),
            filled: compact ? true : null,
            fillColor: compact ? AppColors.paper : null,
            isDense: compact ? true : null,
            contentPadding: compact
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
                : null,
            enabledBorder: compact
                ? _compactBorder(AppColors.goldA(0.2))
                : null,
            focusedBorder: compact ? _compactBorder(AppColors.gold) : null,
          ),
          onChanged: onChanged,
          validator: validator == null
              ? null
              : (value) => validator!(value?.trim() ?? ''),
        ),
      ],
    ),
  );
}

OutlineInputBorder _compactBorder(Color color) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(8),
  borderSide: BorderSide(color: color, width: 2),
);

/// Native select styled like the reference (`bg-white border-2 border-gold
/// rounded-xl px-4 py-3 text-[10px] font-bold uppercase`).
class GoldSelect<T> extends StatelessWidget {
  const GoldSelect({
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon = FontAwesomeIcons.chevronDown,
    super.key,
  });
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;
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
        onChanged: onChanged == null
            ? null
            : (value) {
                if (value != null) onChanged!(value);
              },
      ),
    ),
  );
}

/// Month selector covering the past two years and the next month.
class MonthSelect extends StatelessWidget {
  const MonthSelect({
    required this.month,
    required this.onChanged,
    this.compact = false,
    super.key,
  });
  final DateTime month;
  final ValueChanged<DateTime>? onChanged;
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
    return GoldSelect<DateTime>(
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

/// Gold "Recurring" badge of the reference budget cards (`bg-gold/10
/// rounded-full` with the repeat icon).
class RecurringPill extends StatelessWidget {
  const RecurringPill({super.key});

  @override
  Widget build(BuildContext context) =>
      AppPill(context.strings.financeRecurring, icon: FontAwesomeIcons.repeat);
}

/// Full-width recurrence toggle of the reference transaction sheet:
/// gold with white text when monthly, `bg-bgGray text-royal/40` otherwise.
class RecurrenceToggle extends StatelessWidget {
  const RecurrenceToggle({
    required this.monthly,
    required this.onChanged,
    this.monthlyLabel,
    this.onceLabel,
    super.key,
  });

  final bool monthly;
  final ValueChanged<bool>? onChanged;
  final String? monthlyLabel;
  final String? onceLabel;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final color = monthly ? Colors.white : AppColors.navyA(0.4);
    return Pressable(
      scale: 0.98,
      onTap: onChanged == null ? null : () => onChanged!(!monthly),
      semanticLabel: s.financeRecurrence,
      child: AnimatedContainer(
        duration: AppMotion.quick,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: monthly ? AppColors.gold : AppColors.background,
          borderRadius: BorderRadius.circular(16),
          boxShadow: monthly ? AppShadows.md : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FaIcon(FontAwesomeIcons.repeat, size: 10, color: color),
            const SizedBox(width: 8),
            AppLabel(
              monthly
                  ? monthlyLabel ?? s.financeEveryMonth
                  : onceLabel ?? s.financeOneTime,
              size: 9,
              color: color,
            ),
          ],
        ),
      ),
    );
  }
}

/// Category tile from the original transaction sheet (`grid-cols-4`):
/// selected `bg-gold shadow-lg scale-105`, otherwise `bg-bgGray`.
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    required this.width,
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
    this.dashed = false,
    super.key,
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

/// Inline form error in the editor style (centred red text).
class FinanceFormError extends StatelessWidget {
  const FinanceFormError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: AppTypography.body(12, AppColors.error, FontWeight.w600),
    ),
  );
}

/// Date selector in the editor style: `bg-bgGray border-2 border-gold/20
/// rounded-2xl` with a gold calendar icon.
class FinanceDateField extends StatelessWidget {
  const FinanceDateField({
    required this.label,
    required this.date,
    required this.onChanged,
    super.key,
  });
  final String label;
  final DateTime date;
  final ValueChanged<DateTime>? onChanged;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final text = DateFormat.yMMMd(locale).format(date);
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
              onTap: onChanged == null
                  ? null
                  : () async {
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2200),
                      );
                      if (selected != null) onChanged!(selected);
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
                          AppColors.navy,
                          FontWeight.w700,
                        ),
                      ),
                    ),
                    const FaIcon(
                      FontAwesomeIcons.calendarDay,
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
}

String currencySymbol(String currency, String locale) =>
    NumberFormat.simpleCurrency(locale: locale, name: currency).currencySymbol;

/// Compact amount for the expense table, like the reference ("1,250.00€",
/// "0.00€"). Letter symbols such as "Rs" are separated by a space.
String tableAmount(int minor, String currency, String locale) {
  final number = NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: 2,
  ).format(minor / 100);
  final symbol = currencySymbol(currency, locale);
  return RegExp(r'[A-Za-z]').hasMatch(symbol)
      ? '$number $symbol'
      : '$number$symbol';
}

/// Localized message for a failed finance request.
String financeErrorText(AppLocalizations s, Object error) =>
    switch (financeError(error)) {
      FinanceError.overpayment => s.financeOverpayment,
      FinanceError.duplicate => s.financeDuplicate,
      FinanceError.denied || FinanceError.auth => s.financeDenied,
      FinanceError.network => s.financeNetwork,
      FinanceError.invalid => s.householdInvalid,
      FinanceError.missingBackend ||
      FinanceError.invalidResponse ||
      FinanceError.unknown => s.householdSaveError,
    };

/// Shows a finance failure as a snackbar (list actions outside a form).
void showFinanceError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(financeErrorText(context.strings, error))),
  );
}

/// Name of [id] among the workspace people, or the former-member label.
String memberName(
  AppLocalizations s,
  String? id,
  List<WorkspacePerson> people,
) =>
    people.where((person) => person.id == id).firstOrNull?.name ??
    s.householdFormerMember;
