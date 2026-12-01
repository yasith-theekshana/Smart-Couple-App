import 'dart:math' as math;

/// Finance values exchanged with the Supabase finance RPCs, plus the pure
/// calculations shared by the Finance screens. Amounts are integer minor
/// units; nothing authoritative is computed with floating point.

DateTime _date(Object? value) => DateTime.parse(value as String);
DateTime? _optionalDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

DateTime monthOf(DateTime day) => DateTime(day.year, day.month);

/// Random RFC 4122 version 4 identifier for idempotent requests.
String newRequestId([math.Random? random]) {
  final source = random ?? math.Random.secure();
  final bytes = List<int>.generate(16, (_) => source.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
  return '${hex.sublist(0, 4).join()}-${hex.sublist(4, 6).join()}-'
      '${hex.sublist(6, 8).join()}-${hex.sublist(8, 10).join()}-'
      '${hex.sublist(10).join()}';
}

class FinancePlan {
  const FinancePlan({
    required this.amountMinor,
    required this.recurring,
    required this.month,
    this.memberId,
  });

  factory FinancePlan.fromJson(Map<String, dynamic> json) => FinancePlan(
    amountMinor: json['amount_minor'] as int,
    recurring: json['recurring'] as bool,
    month: _date(json['month']),
    memberId: json['member_id'] as String?,
  );

  final int amountMinor;
  final bool recurring;

  /// Month the value was entered for; it carries forward when recurring.
  final DateTime month;
  final String? memberId;
}

typedef ExpensePayment = ({String? memberId, int amountMinor});
typedef ExpenseShare = ({String? memberId, int shareMinor, int? shareBp});

enum Responsibility { none, equal, percent, amount, full }

class ExpenseOccurrence {
  const ExpenseOccurrence({
    required this.id,
    required this.occurrenceOn,
    required this.title,
    required this.category,
    required this.currency,
    required this.amountMinor,
    required this.spentOn,
    required this.recurring,
    required this.responsibility,
    required this.payments,
    required this.shares,
    this.description = '',
    this.recurrenceUntil,
    this.sourceExpenseId,
  });

  factory ExpenseOccurrence.fromJson(Map<String, dynamic> json) =>
      ExpenseOccurrence(
        id: json['id'] as String,
        occurrenceOn: _date(json['occurrence_on']),
        title: json['title'] as String,
        description: json['description'] as String? ?? '',
        category: json['category'] as String,
        currency: json['currency'] as String,
        amountMinor: json['amount_minor'] as int,
        spentOn: _date(json['spent_on']),
        recurring: json['recurrence'] == 'monthly',
        recurrenceUntil: _optionalDate(json['recurrence_until']),
        responsibility: Responsibility.values.byName(
          json['responsibility'] as String? ?? 'none',
        ),
        sourceExpenseId: json['source_expense_id'] as String?,
        payments: [
          for (final payment in json['payments'] as List<dynamic>)
            (
              memberId: payment['member_id'] as String?,
              amountMinor: payment['amount_minor'] as int,
            ),
        ],
        shares: [
          for (final share in json['shares'] as List<dynamic>? ?? const [])
            (
              memberId: share['member_id'] as String?,
              shareMinor: share['share_minor'] as int,
              shareBp: share['share_bp'] as int?,
            ),
        ],
      );

  /// Expense identifier. Every occurrence of a monthly series shares it.
  final String id;
  final DateTime occurrenceOn;
  final String title;
  final String description;
  final String category;
  final String currency;
  final int amountMinor;

  /// Stored date: the transaction date, or the first date of a series.
  final DateTime spentOn;
  final bool recurring;
  final DateTime? recurrenceUntil;
  final Responsibility responsibility;
  final String? sourceExpenseId;
  final List<ExpensePayment> payments;
  final List<ExpenseShare> shares;

  DateTime get occurrenceMonth => monthOf(occurrenceOn);

  /// Whether this occurrence is the first month of its series.
  bool get isSeriesStart => monthOf(spentOn) == occurrenceMonth;

  int paidBy(String? member) => payments
      .where((payment) => payment.memberId == member)
      .fold(0, (sum, payment) => sum + payment.amountMinor);

  int shareOf(String? member) => shares
      .where((share) => share.memberId == member)
      .fold(0, (sum, share) => sum + share.shareMinor);

  /// Positive: [second] owes [first]. Negative: [first] owes [second].
  int balanceFor(String first) => responsibility == Responsibility.none
      ? 0
      : paidBy(first) - shareOf(first);
}

class FinanceOverview {
  const FinanceOverview({
    required this.currency,
    required this.month,
    required this.target,
    required this.allocations,
    required this.occurrences,
  });

  factory FinanceOverview.fromJson(Map<String, dynamic> json) =>
      FinanceOverview(
        currency: json['currency'] as String,
        month: _date(json['month']),
        target: json['target'] == null
            ? null
            : FinancePlan.fromJson(json['target'] as Map<String, dynamic>),
        allocations: {
          for (final entry in json['allocations'] as List<dynamic>)
            entry['member_id'] as String: entry['plan'] == null
                ? null
                : FinancePlan.fromJson(entry['plan'] as Map<String, dynamic>),
        },
        occurrences: [
          for (final row in json['occurrences'] as List<dynamic>)
            ExpenseOccurrence.fromJson(row as Map<String, dynamic>),
        ],
      );

  final String currency;
  final DateTime month;
  final FinancePlan? target;

  /// Current members in seat order (owner first) with their applicable plan.
  final Map<String, FinancePlan?> allocations;
  final List<ExpenseOccurrence> occurrences;

  /// Occurrences in the workspace currency; others are reported separately.
  Iterable<ExpenseOccurrence> get primary =>
      occurrences.where((row) => row.currency == currency);
}

/// Monthly figures for the Analysis tab and the dashboard.
class FinanceSummary {
  FinanceSummary(this.overview, List<String> members)
    : members = List.unmodifiable(members);

  final FinanceOverview overview;
  final List<String> members;

  int get spent =>
      overview.primary.fold(0, (sum, row) => sum + row.amountMinor);
  int? get target => overview.target?.amountMinor;
  int? get remaining => target == null ? null : target! - spent;

  /// Spending as a percentage of the target, or null without a positive target.
  int? get utilizationPercent =>
      target == null || target! <= 0 ? null : (spent * 100 / target!).round();

  int paidBy(String member) =>
      overview.primary.fold(0, (sum, row) => sum + row.paidBy(member));
  int? allocationOf(String member) => overview.allocations[member]?.amountMinor;

  /// Allocation minus payments: the original contribution-versus-payment figure.
  int? remainingAllocation(String member) {
    final allocation = allocationOf(member);
    return allocation == null ? null : allocation - paidBy(member);
  }

  int? get combinedAllocations {
    final values = [for (final member in members) allocationOf(member)];
    if (values.every((value) => value == null)) return null;
    return values.fold<int>(0, (sum, value) => sum + (value ?? 0));
  }

  /// Target minus combined allocations, when both are set.
  int? get allocationGap {
    final combined = combinedAllocations;
    return target == null || combined == null ? null : target! - combined;
  }

  Map<String, int> get byCategory {
    final totals = <String, int>{};
    for (final row in overview.primary) {
      totals.update(
        row.category,
        (sum) => sum + row.amountMinor,
        ifAbsent: () => row.amountMinor,
      );
    }
    return totals;
  }

  /// Totals of legacy expenses recorded in another currency.
  Map<String, int> get otherCurrencies {
    final totals = <String, int>{};
    for (final row in overview.occurrences) {
      if (row.currency == overview.currency) continue;
      totals.update(
        row.currency,
        (sum) => sum + row.amountMinor,
        ifAbsent: () => row.amountMinor,
      );
    }
    return totals;
  }
}

/// Responsibility shares in seat order, rounded exactly like the database:
/// equal and percentage remainders go to the earliest seats first.
List<int>? responsibilityShares({
  required int total,
  required Responsibility mode,
  required int seats,
  List<int>? basisPoints,
  List<int>? amounts,
  int? fullSeat,
}) {
  if (mode == Responsibility.none) return null;
  if (seats < 2 || total < 1) return null;
  switch (mode) {
    case Responsibility.none:
      return null;
    case Responsibility.equal:
      return [
        for (var i = 0; i < seats; i++)
          total ~/ seats + (i < total % seats ? 1 : 0),
      ];
    case Responsibility.full:
      if (fullSeat == null || fullSeat < 0 || fullSeat >= seats) return null;
      return [for (var i = 0; i < seats; i++) i == fullSeat ? total : 0];
    case Responsibility.amount:
      if (amounts == null ||
          amounts.length != seats ||
          amounts.any((value) => value < 0) ||
          amounts.fold(0, (a, b) => a + b) != total) {
        return null;
      }
      return List.of(amounts);
    case Responsibility.percent:
      if (basisPoints == null ||
          basisPoints.length != seats ||
          basisPoints.any((value) => value < 0 || value > 10000) ||
          basisPoints.fold(0, (a, b) => a + b) != 10000) {
        return null;
      }
      final shares = [for (final bp in basisPoints) total * bp ~/ 10000];
      var remainder = total - shares.fold(0, (a, b) => a + b);
      for (var i = 0; remainder > 0; i = (i + 1) % seats) {
        if (basisPoints[i] > 0) {
          shares[i]++;
          remainder--;
        }
      }
      return shares;
  }
}

/// Parses a percentage with up to two decimals into basis points.
int? percentToBasisPoints(String input) {
  final match = RegExp(r'^(\d{1,3})(?:[.,](\d{1,2}))?$')
      .firstMatch(input.trim());
  if (match == null) return null;
  final value =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return value <= 10000 ? value : null;
}

class DebtMonth {
  const DebtMonth({
    required this.month,
    this.manualFirst = 0,
    this.manualSecond = 0,
    this.autoFirst = 0,
    this.autoSecond = 0,
    this.firstPaid = 0,
    this.secondPaid = 0,
  });

  factory DebtMonth.fromJson(Map<String, dynamic> json) => DebtMonth(
    month: _date(json['month']),
    manualFirst: json['manual_first'] as int,
    manualSecond: json['manual_second'] as int,
    autoFirst: json['auto_first'] as int,
    autoSecond: json['auto_second'] as int,
    firstPaid: json['first_paid'] as int,
    secondPaid: json['second_paid'] as int,
  );

  final DateTime month;
  final int manualFirst;
  final int manualSecond;
  final int autoFirst;
  final int autoSecond;
  final int firstPaid;
  final int secondPaid;

  /// What the first seat owes the second (manual plus expense-based).
  int get firstOwes => manualFirst + autoFirst;

  /// What the second seat owes the first.
  int get secondOwes => manualSecond + autoSecond;

  /// Net debt before settlements. Positive: the first seat pays the second.
  int get net => firstOwes - secondOwes;

  /// Net debt after settlements. Positive: the first seat still pays.
  int get balance => net - firstPaid + secondPaid;

  bool get hasDebt => firstOwes + secondOwes > 0;

  /// Settled when debts were recorded and nothing remains to pay, including
  /// months where opposing debts cancel out without any payment.
  bool get settled => hasDebt && balance == 0;

  bool get hasPayments => firstPaid + secondPaid > 0;

  /// Amount [firstSeat] (true) or the second seat still owes.
  int outstandingFor({required bool firstSeat}) =>
      math.max(0, firstSeat ? balance : -balance);
}

class ManualDebt {
  const ManualDebt({
    required this.id,
    required this.month,
    required this.debtor,
    required this.creditor,
    required this.amountMinor,
  });

  factory ManualDebt.fromJson(Map<String, dynamic> json) => ManualDebt(
    id: json['id'] as String,
    month: _date(json['month']),
    debtor: json['debtor'] as String?,
    creditor: json['creditor'] as String?,
    amountMinor: json['amount_minor'] as int,
  );

  final String id;
  final DateTime month;
  final String? debtor;
  final String? creditor;
  final int amountMinor;
}

class Settlement {
  const Settlement({
    required this.id,
    required this.month,
    required this.payer,
    required this.payee,
    required this.amountMinor,
    required this.settledOn,
    required this.createdAt,
    this.reverses,
    this.reversed = false,
  });

  factory Settlement.fromJson(Map<String, dynamic> json) => Settlement(
    id: json['id'] as String,
    month: _date(json['month']),
    payer: json['payer'] as String?,
    payee: json['payee'] as String?,
    amountMinor: json['amount_minor'] as int,
    settledOn: _date(json['settled_on']),
    createdAt: _date(json['created_at']),
    reverses: json['reverses'] as String?,
    reversed: json['reversed'] as bool? ?? false,
  );

  final String id;
  final DateTime month;
  final String? payer;
  final String? payee;
  final int amountMinor;
  final DateTime settledOn;
  final DateTime createdAt;

  /// Set on a reversal record: the settlement it cancels.
  final String? reverses;

  /// Whether a later reversal cancelled this settlement.
  final bool reversed;

  bool get active => reverses == null && !reversed;
}

class DebtLedger {
  const DebtLedger({
    required this.currency,
    required this.first,
    required this.second,
    required this.months,
    required this.debts,
    required this.settlements,
  });

  factory DebtLedger.fromJson(Map<String, dynamic> json) => DebtLedger(
    currency: json['currency'] as String,
    first: json['first'] as String?,
    second: json['second'] as String?,
    months: [
      for (final row in json['months'] as List<dynamic>)
        DebtMonth.fromJson(row as Map<String, dynamic>),
    ],
    debts: [
      for (final row in json['debts'] as List<dynamic>)
        ManualDebt.fromJson(row as Map<String, dynamic>),
    ],
    settlements: [
      for (final row in json['settlements'] as List<dynamic>)
        Settlement.fromJson(row as Map<String, dynamic>),
    ],
  );

  final String currency;
  final String? first;
  final String? second;

  /// Latest month first.
  final List<DebtMonth> months;
  final List<ManualDebt> debts;
  final List<Settlement> settlements;

  bool get hasPartner => first != null && second != null;

  DebtMonth monthOrEmpty(DateTime month) =>
      months.where((row) => row.month == month).firstOrNull ??
      DebtMonth(month: month);
}
