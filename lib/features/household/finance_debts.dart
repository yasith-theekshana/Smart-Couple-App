import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../l10n/app_localizations.dart';
import 'finance_data.dart';
import 'finance_widgets.dart';
import 'household_actions.dart';
import 'household_data.dart';

/// Original Debts tab: the introductory card, the horizontally scrollable
/// monthly ledger with its settlement checkmarks, and the inline New Balance
/// form. Manual balances, expense-based debts and settlements come from the
/// Supabase ledger.
class DebtsTab extends ConsumerStatefulWidget {
  const DebtsTab({required this.people, super.key});

  /// Current members in seat order.
  final List<WorkspacePerson> people;

  @override
  ConsumerState<DebtsTab> createState() => _DebtsTabState();
}

class _DebtsTabState extends ConsumerState<DebtsTab> {
  bool _introDismissed = false;
  bool _adding = false;
  bool _busy = false;
  String? _error;
  DateTime _formMonth = monthOf(DateTime.now());
  final _firstOwes = TextEditingController();
  final _secondOwes = TextEditingController();

  /// Identifier of the pending balance so a retry cannot add it twice.
  String _request = newRequestId();

  @override
  void dispose() {
    _firstOwes.dispose();
    _secondOwes.dispose();
    super.dispose();
  }

  void _resetForm({bool close = true}) {
    _firstOwes.clear();
    _secondOwes.clear();
    _request = newRequestId();
    _error = null;
    _formMonth = monthOf(DateTime.now());
    if (close) _adding = false;
  }

  Future<void> _hideIntro() async {
    setState(() => _introDismissed = true);
    final scope = ref.read(householdScopeProvider);
    final repository = ref.read(financeRepositoryProvider);
    if (scope == null || repository == null) return;
    try {
      await repository.hideIntro(scope);
      ref.invalidate(debtsIntroHiddenProvider);
    } catch (error) {
      if (mounted) showFinanceError(context, error);
    }
  }

  Future<void> _addBalance() async {
    final s = context.strings;
    final first = _firstOwes.text.trim().isEmpty
        ? 0
        : amountInMinorUnits(_firstOwes.text, allowZero: true);
    final second = _secondOwes.text.trim().isEmpty
        ? 0
        : amountInMinorUnits(_secondOwes.text, allowZero: true);
    if (first == null || second == null) {
      setState(() => _error = s.householdInvalid);
      return;
    }
    if (first + second == 0) {
      setState(() => _error = s.financeBalanceInvalid);
      return;
    }
    final scope = ref.read(householdScopeProvider);
    final repository = ref.read(financeRepositoryProvider);
    if (_busy || scope == null || repository == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repository.addBalance(
        scope,
        requestId: _request,
        month: _formMonth,
        firstOwes: first,
        secondOwes: second,
      );
      invalidateFinanceFrom(ref);
      if (mounted) setState(_resetForm);
    } catch (error) {
      if (mounted) setState(() => _error = financeErrorText(s, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Checkmark: settles the remaining balance, or reopens a settled month
  /// with explicit reversals of its payments.
  Future<void> _toggle(DebtLedger ledger, DebtMonth month) async {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final scope = ref.read(householdScopeProvider);
    final repository = ref.read(financeRepositoryProvider);
    final first = ledger.first;
    final second = ledger.second;
    if (_busy || scope == null || repository == null) return;
    if (first == null || second == null) return;
    String name(String id) => memberName(s, id, widget.people);
    if (month.balance != 0) {
      final payer = month.balance > 0 ? first : second;
      final payee = month.balance > 0 ? second : first;
      final amount = month.balance.abs();
      final confirmed = await _confirm(
        s.financeSettle,
        s.financeSettleConfirm(
          name(payer),
          name(payee),
          currencyText(amount, ledger.currency, locale),
        ),
      );
      if (!confirmed) return;
      await _run(
        () => repository.settle(
          scope,
          id: newRequestId(),
          month: month.month,
          payer: payer,
          amountMinor: amount,
          settledOn: DateUtils.dateOnly(DateTime.now()),
        ),
      );
    } else if (month.hasPayments) {
      if (!await _confirm(s.financeReverse, s.financeReopenConfirm)) return;
      final active = ledger.settlements.where(
        (row) => row.month == month.month && row.active,
      );
      await _run(() async {
        for (final settlement in active) {
          await repository.reverse(
            scope,
            settlementId: settlement.id,
            reversalId: newRequestId(),
          );
        }
      });
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: title,
          icon: FontAwesomeIcons.handHoldingDollar,
          actions: [
            AppButton(
              context.strings.cancel,
              outlined: true,
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            AppButton(
              context.strings.financeConfirm,
              tone: AppButtonTone.gold,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
          child: Text(message),
        ),
      ) ??
      false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) showFinanceError(context, error);
    } finally {
      invalidateFinanceFrom(ref);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final hidden = ref.watch(debtsIntroHiddenProvider);
    if (!_introDismissed && hidden.asData?.value != true) {
      if (hidden.isLoading) return const AppLoadingIndicator();
      return _IntroCard(
        onContinue: () => setState(() => _introDismissed = true),
        onHide: _hideIntro,
      );
    }
    if (widget.people.length < 2) {
      return AppEmptyState(
        message: s.financeNeedPartner,
        faIcon: FontAwesomeIcons.userPlus,
      );
    }
    final state = ref.watch(financeLedgerProvider);
    final ledger = state.asData?.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.hasError)
          HouseholdLoadFailure(
            onRetry: () => ref.invalidate(financeLedgerProvider),
          )
        else if (ledger == null)
          state.isLoading
              ? const AppLoadingIndicator()
              : AppEmptyState(
                  message: s.financeNoDebts,
                  faIcon: FontAwesomeIcons.scaleBalanced,
                )
        else
          _LedgerTable(
            ledger: ledger,
            people: widget.people,
            onOpen: (month) => showAppSheet<void>(
              context: context,
              builder: (_) =>
                  DebtMonthSheet(month: month.month, people: widget.people),
            ),
            onToggle: _busy ? null : (month) => _toggle(ledger, month),
          ),
        if (_busy) const AppLoadingIndicator(),
        const SizedBox(height: 32),
        AnimatedSwitcher(
          duration: AppMotion.quick,
          child: _adding
              ? _balanceForm(s)
              : Pressable(
                  key: const ValueKey('new-balance'),
                  scale: 0.98,
                  semanticLabel: s.financeNewBalance,
                  onTap: () => setState(() => _adding = true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.gold, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: AppLabel(
                      s.financeNewBalance,
                      size: 12,
                      color: AppColors.navy,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _balanceForm(AppLocalizations s) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final symbol = currencySymbol(
      ref.read(householdScopeProvider)?.workspace.currency ?? 'EUR',
      locale,
    );
    final first = widget.people[0].name;
    final second = widget.people[1].name;
    return Container(
      key: const ValueKey('balance-form'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppLabel(s.financeMonth, color: AppColors.gray400, size: 9),
          ),
          MonthSelect(
            month: _formMonth,
            onChanged: _busy
                ? null
                : (month) => setState(() => _formMonth = month),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FinanceField(
                  label: s.financeOwes(first),
                  controller: _firstOwes,
                  enabled: !_busy,
                  number: true,
                  compact: true,
                  hint: '0',
                  suffix: symbol,
                  maxLength: 12,
                  bottom: 16,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: FinanceField(
                  label: s.financeOwes(second),
                  controller: _secondOwes,
                  enabled: !_busy,
                  number: true,
                  compact: true,
                  hint: '0',
                  suffix: symbol,
                  maxLength: 12,
                  bottom: 16,
                ),
              ),
            ],
          ),
          if (_error != null) FinanceFormError(_error!),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  s.cancel,
                  outlined: true,
                  compact: true,
                  onPressed: _busy ? null : () => setState(_resetForm),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  s.financeAddShort,
                  tone: AppButtonTone.gold,
                  compact: true,
                  onPressed: _busy ? null : _addBalance,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Introductory card (`border-2 border-gold p-8 rounded-[40px]` with the
/// gold top stripe and the pulsing heart).
class _IntroCard extends StatefulWidget {
  const _IntroCard({required this.onContinue, required this.onHide});
  final VoidCallback onContinue;
  final VoidCallback onHide;

  @override
  State<_IntroCard> createState() => _IntroCardState();
}

class _IntroCardState extends State<_IntroCard>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: AppColors.gold, width: 2),
        boxShadow: AppShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 6, color: AppColors.gold),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 26, 32, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppColors.goldA(0.05),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: FadeTransition(
                      opacity: Tween(begin: 1.0, end: 0.5).animate(
                        CurvedAnimation(
                          parent: _pulse,
                          curve: const Cubic(0.4, 0, 0.6, 1),
                        ),
                      ),
                      child: const FaIcon(
                        FontAwesomeIcons.solidHeart,
                        color: AppColors.gold,
                        size: 24,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  s.financeDebtsIntro.toUpperCase(),
                  textAlign: TextAlign.justify,
                  style: AppTypography.body(
                    11,
                    AppColors.navy,
                    FontWeight.w500,
                  ).copyWith(height: 1.625, letterSpacing: 0.55),
                ),
                const SizedBox(height: 40),
                AppButton(s.financeContinue, onPressed: widget.onContinue),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: widget.onHide,
                  child: AppLabel(
                    s.financeDontShowAgain,
                    color: AppColors.gray400,
                    size: 9,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Monthly ledger table (`overflow-x-auto`, header `border-b-2
/// border-gold/20`, rows `border-b border-gold/10 py-5`).
class _LedgerTable extends StatelessWidget {
  const _LedgerTable({
    required this.ledger,
    required this.people,
    required this.onOpen,
    required this.onToggle,
  });
  final DebtLedger ledger;
  final List<WorkspacePerson> people;
  final ValueChanged<DebtMonth> onOpen;
  final ValueChanged<DebtMonth>? onToggle;

  static const _monthWidth = 104.0;
  static const _amountWidth = 112.0;
  static const _settleWidth = 72.0;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final first = memberName(s, ledger.first, people);
    final second = memberName(s, ledger.second, people);
    final header = AppTypography.label(AppColors.navy, 9);

    Widget owes(String debtor, String creditor) => SizedBox(
      width: _amountWidth,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: debtor.toUpperCase()),
            TextSpan(
              text: ' ${s.financeOwesWord.toUpperCase()} ',
              style: header.copyWith(color: AppColors.gold),
            ),
            TextSpan(text: creditor.toUpperCase()),
          ],
        ),
        style: header,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: AppColors.goldA(0.2), width: 2),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SizedBox(
                        width: _monthWidth,
                        child: Row(
                          children: [
                            AppLabel(
                              s.financeMonth,
                              color: AppColors.gold,
                              size: 9,
                            ),
                            const SizedBox(width: 4),
                            const FaIcon(
                              FontAwesomeIcons.chevronDown,
                              size: 7,
                              color: AppColors.gold,
                            ),
                          ],
                        ),
                      ),
                      owes(first, second),
                      owes(second, first),
                      SizedBox(
                        width: _settleWidth,
                        child: AppLabel(
                          s.financeSettle,
                          color: AppColors.gold,
                          size: 9,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
                if (ledger.months.isEmpty)
                  AppEmptyState(
                    message: s.financeNoDebts,
                    faIcon: FontAwesomeIcons.scaleBalanced,
                  )
                else
                  for (final month in ledger.months)
                    _LedgerRow(
                      month: month,
                      currency: ledger.currency,
                      locale: locale,
                      first: first,
                      second: second,
                      onOpen: () => onOpen(month),
                      onToggle: onToggle == null
                          ? null
                          : () => onToggle!(month),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({
    required this.month,
    required this.currency,
    required this.locale,
    required this.first,
    required this.second,
    required this.onOpen,
    required this.onToggle,
  });
  final DebtMonth month;
  final String currency;
  final String locale;
  final String first;
  final String second;
  final VoidCallback onOpen;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final amount = AppTypography.body(
      11,
      AppColors.navy,
      FontWeight.w700,
    ).copyWith(fontFeatures: const [FontFeature.liningFigures()]);
    final status = month.settled
        ? s.financeSettled
        : month.balance == 0
        ? null
        : '${s.financeNet} · ${currencyText(month.balance.abs(), currency, locale)}';
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.goldA(0.1))),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(
                width: _LedgerTable._monthWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      toBeginningOfSentenceCase(
                        DateFormat.yMMM(locale).format(month.month),
                      ),
                      style: AppTypography.body(
                        11,
                        AppColors.navy,
                        FontWeight.w700,
                      ),
                    ),
                    if (status != null)
                      AppLabel(status, color: AppColors.gold, size: 7),
                  ],
                ),
              ),
              SizedBox(
                width: _LedgerTable._amountWidth,
                child: Text(
                  currencyText(month.firstOwes, currency, locale),
                  style: amount,
                ),
              ),
              SizedBox(
                width: _LedgerTable._amountWidth,
                child: Text(
                  currencyText(month.secondOwes, currency, locale),
                  style: amount,
                ),
              ),
              SizedBox(
                width: _LedgerTable._settleWidth,
                child: Center(
                  child: Semantics(
                    checked: month.settled,
                    button: true,
                    label: s.financeSettle,
                    child: Pressable(
                      onTap: onToggle,
                      child: AnimatedContainer(
                        duration: AppMotion.quick,
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: month.settled
                              ? AppColors.navy
                              : AppColors.goldA(0.1),
                          borderRadius: BorderRadius.circular(6),
                          border: month.settled
                              ? null
                              : Border.all(
                                  color: AppColors.goldA(0.2),
                                  width: 2,
                                ),
                          boxShadow: AppShadows.sm,
                        ),
                        alignment: Alignment.center,
                        child: AnimatedOpacity(
                          duration: AppMotion.quick,
                          opacity: month.settled ? 1 : 0,
                          child: const FaIcon(
                            FontAwesomeIcons.check,
                            size: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Month details: directional debts by source, the net payment, settlement
/// history with reversals, manual entry corrections and partial payments.
class DebtMonthSheet extends ConsumerStatefulWidget {
  const DebtMonthSheet({required this.month, required this.people, super.key});
  final DateTime month;
  final List<WorkspacePerson> people;

  @override
  ConsumerState<DebtMonthSheet> createState() => _DebtMonthSheetState();
}

class _DebtMonthSheetState extends ConsumerState<DebtMonthSheet> {
  final _amount = TextEditingController();
  DateTime _paidOn = DateUtils.dateOnly(DateTime.now());
  String _request = newRequestId();
  bool _busy = false;
  String? _error;
  int? _prefilled;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _run(
    Future<void> Function() action, {
    bool resetPayment = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (resetPayment) {
        _request = newRequestId();
        _prefilled = null;
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = financeErrorText(context.strings, error));
      }
    } finally {
      invalidateFinanceFrom(ref);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String message, FaIconData icon) async =>
      await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppDialog(
          title: title,
          icon: icon,
          actions: [
            AppButton(
              context.strings.cancel,
              outlined: true,
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            AppButton(
              context.strings.financeConfirm,
              tone: AppButtonTone.gold,
              onPressed: () => Navigator.pop(dialogContext, true),
            ),
          ],
          child: Text(message),
        ),
      ) ??
      false;

  Future<void> _editDebt(
    ManualDebt debt,
    String currency,
    String locale,
  ) async {
    final s = context.strings;
    final controller = TextEditingController(
      text: (debt.amountMinor / 100).toStringAsFixed(2),
    );
    final amount = await showAppDialog<int>(
      context: context,
      builder: (dialogContext) => AppDialog(
        title: s.financeEditBalance,
        icon: FontAwesomeIcons.solidPenToSquare,
        actions: [
          AppButton(
            s.cancel,
            outlined: true,
            onPressed: () => Navigator.pop(dialogContext),
          ),
          AppButton(
            s.profileSaveChanges,
            tone: AppButtonTone.gold,
            onPressed: () {
              final value = amountInMinorUnits(controller.text);
              if (value != null) Navigator.pop(dialogContext, value);
            },
          ),
        ],
        child: Material(
          type: MaterialType.transparency,
          child: FinanceField(
            label: s
                .financeOwesAmount(
                  memberName(s, debt.debtor, widget.people),
                  memberName(s, debt.creditor, widget.people),
                  '',
                )
                .trim(),
            controller: controller,
            number: true,
            maxLength: 12,
            suffix: currencySymbol(currency, locale),
            bottom: 0,
          ),
        ),
      ),
    );
    controller.dispose();
    if (amount == null || !mounted) return;
    final scope = ref.read(householdScopeProvider);
    final repository = ref.read(financeRepositoryProvider);
    if (scope == null || repository == null) return;
    await _run(
      () => repository.updateDebt(scope, debt.id, amountMinor: amount),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final ledger = ref.watch(financeLedgerProvider).asData?.value;
    final overview = ref
        .watch(financeOverviewProvider(widget.month))
        .asData
        ?.value;
    final scope = ref.watch(householdScopeProvider);
    final repository = ref.watch(financeRepositoryProvider);
    if (ledger == null || scope == null || repository == null) {
      return const AppLoadingIndicator();
    }
    final first = ledger.first;
    final second = ledger.second;
    if (first == null || second == null) {
      return AppEmptyState(message: s.financeNeedPartner);
    }
    final currency = ledger.currency;
    String money(int minor) => currencyText(minor, currency, locale);
    String name(String? id) => memberName(s, id, widget.people);
    final month = ledger.monthOrEmpty(widget.month);
    final debts = ledger.debts.where((debt) => debt.month == widget.month);
    final settlements = ledger.settlements.where(
      (row) => row.month == widget.month,
    );
    final sources = [
      for (final row in overview?.occurrences ?? const <ExpenseOccurrence>[])
        if (row.currency == currency && row.balanceFor(first) != 0) row,
    ];
    final payer = month.balance > 0 ? first : second;
    final payee = month.balance > 0 ? second : first;
    final outstanding = month.balance.abs();
    if (outstanding > 0 && _prefilled != outstanding && !_busy) {
      _prefilled = outstanding;
      _amount.text = (outstanding / 100).toStringAsFixed(2);
    }
    final netPayer = month.net >= 0 ? first : second;
    final netPayee = month.net >= 0 ? second : first;
    final overpaid =
        month.balance != 0 &&
        month.net != 0 &&
        month.balance.sign != month.net.sign;

    Widget direction(
      String debtor,
      String creditor,
      int manual,
      int automatic,
    ) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.goldA(0.1), width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLabel(
                  s.financeOwesAmount(name(debtor), name(creditor), '').trim(),
                  size: 10,
                ),
                const SizedBox(height: 4),
                AppLabel(
                  '${s.financeManual} ${money(manual)} · ${s.financeAutomatic} ${money(automatic)}',
                  color: AppColors.gray400,
                  size: 8,
                ),
              ],
            ),
          ),
          Text(
            money(manual + automatic),
            style: AppTypography.body(12, AppColors.navy, FontWeight.w700),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !_busy,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSheetTitle(
            toBeginningOfSentenceCase(
              DateFormat.yMMMM(locale).format(widget.month),
            ),
            caption: month.settled
                ? s.financeSettled
                : outstanding > 0
                ? '${s.financeOutstanding} · ${money(outstanding)}'
                : null,
          ),
          direction(first, second, month.manualFirst, month.autoFirst),
          direction(second, first, month.manualSecond, month.autoSecond),
          const SizedBox(height: 8),
          AppLabel(
            month.net == 0
                ? s.financeNoReimbursement
                : '${s.financeNet} · ${s.financePays(name(netPayer), name(netPayee), money(month.net.abs()))}',
            color: AppColors.gold,
            size: 9,
            textAlign: TextAlign.center,
          ),
          if (overpaid) ...[
            const SizedBox(height: 8),
            AppLabel(
              s.financeCredit(name(payee), name(payer), money(outstanding)),
              color: AppColors.error,
              size: 8,
              textAlign: TextAlign.center,
            ),
          ],
          if (sources.isNotEmpty) ...[
            const SizedBox(height: 24),
            AppSectionTitle(s.financeAutomatic),
            for (final row in sources)
              _LineItem(
                title: row.title,
                detail: row.balanceFor(first) > 0
                    ? s.financeOwesAmount(
                        name(second),
                        name(first),
                        money(row.balanceFor(first)),
                      )
                    : s.financeOwesAmount(
                        name(first),
                        name(second),
                        money(-row.balanceFor(first)),
                      ),
              ),
          ],
          if (debts.isNotEmpty) ...[
            const SizedBox(height: 24),
            AppSectionTitle(s.financeManual),
            for (final debt in debts)
              _LineItem(
                title: s.financeOwesAmount(
                  name(debt.debtor),
                  name(debt.creditor),
                  money(debt.amountMinor),
                ),
                actions: [
                  (
                    FontAwesomeIcons.solidPenToSquare,
                    s.householdEdit,
                    _busy ? null : () => _editDebt(debt, currency, locale),
                  ),
                  (
                    FontAwesomeIcons.solidTrashCan,
                    s.householdDelete,
                    _busy
                        ? null
                        : () async {
                            if (await _confirm(
                              s.householdDelete,
                              s.financeDeleteBalance,
                              FontAwesomeIcons.solidTrashCan,
                            )) {
                              await _run(
                                () => repository.deleteDebt(scope, debt.id),
                              );
                            }
                          },
                  ),
                ],
              ),
          ],
          if (settlements.isNotEmpty) ...[
            const SizedBox(height: 24),
            AppSectionTitle(s.financePaymentHistory),
            for (final row in settlements)
              _LineItem(
                title:
                    '${row.reverses != null ? '${s.financeReversal} · ' : ''}'
                    '${s.financePays(name(row.payer), name(row.payee), money(row.amountMinor))}',
                detail:
                    DateFormat.yMMMd(locale).format(row.settledOn) +
                    (row.reversed ? ' · ${s.financeReversed}' : ''),
                muted: !row.active,
                actions: [
                  if (row.active)
                    (
                      FontAwesomeIcons.rotateLeft,
                      s.financeReverse,
                      _busy
                          ? null
                          : () async {
                              if (await _confirm(
                                s.financeReverse,
                                s.financeReverseConfirm,
                                FontAwesomeIcons.rotateLeft,
                              )) {
                                await _run(
                                  () => repository.reverse(
                                    scope,
                                    settlementId: row.id,
                                    reversalId: newRequestId(),
                                  ),
                                );
                              }
                            },
                    ),
                ],
              ),
          ],
          if (outstanding > 0) ...[
            const SizedBox(height: 24),
            AppSectionTitle(s.financeRecordPayment),
            AppLabel(
              s.financePays(name(payer), name(payee), money(outstanding)),
              color: AppColors.gray400,
              size: 9,
            ),
            const SizedBox(height: 16),
            FinanceField(
              label: s.householdAmount,
              controller: _amount,
              enabled: !_busy,
              number: true,
              maxLength: 12,
              suffix: currencySymbol(currency, locale),
            ),
            FinanceDateField(
              label: s.financePaymentDate,
              date: _paidOn,
              onChanged: _busy
                  ? null
                  : (date) =>
                        setState(() => _paidOn = DateUtils.dateOnly(date)),
            ),
            if (_error != null) FinanceFormError(_error!),
            AppButton(
              s.financeRecordPayment,
              tone: AppButtonTone.gold,
              onPressed: _busy
                  ? null
                  : () {
                      final amount = amountInMinorUnits(_amount.text);
                      if (amount == null) {
                        setState(() => _error = s.householdInvalid);
                        return;
                      }
                      if (amount > outstanding) {
                        setState(() => _error = s.financeOverpayment);
                        return;
                      }
                      _run(
                        () => repository.settle(
                          scope,
                          id: _request,
                          month: widget.month,
                          payer: payer,
                          amountMinor: amount,
                          settledOn: _paidOn,
                        ),
                        resetPayment: true,
                      );
                    },
            ),
          ] else if (_error != null)
            FinanceFormError(_error!),
          if (_busy) const AppLoadingIndicator(),
          AppSheetCancel(
            label: s.close,
            onPressed: _busy ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }
}

/// Row in the month details (`bg-bgGray border-2 border-gold/10 p-3
/// rounded-xl`), with optional icon actions.
class _LineItem extends StatelessWidget {
  const _LineItem({
    required this.title,
    this.detail,
    this.actions = const [],
    this.muted = false,
  });
  final String title;
  final String? detail;
  final List<(FaIconData, String, VoidCallback?)> actions;
  final bool muted;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: muted ? 0.4 : 1,
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.goldA(0.1), width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.body(
                    11,
                    AppColors.navy,
                    FontWeight.w700,
                  ),
                ),
                if (detail != null)
                  AppLabel(detail!, color: AppColors.gray400, size: 8),
              ],
            ),
          ),
          for (final (icon, label, onTap) in actions)
            Tooltip(
              message: label,
              child: Pressable(
                onTap: onTap,
                semanticLabel: label,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: FaIcon(icon, size: 11, color: AppColors.gray300),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
