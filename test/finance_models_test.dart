import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/household/finance_data.dart';
import 'package:smart_couple/features/household/household_data.dart';

const _a = 'aaaaaaaa-0000-4000-8000-000000000001';
const _b = 'bbbbbbbb-0000-4000-8000-000000000002';

ExpenseOccurrence _expense({
  required Map<String, int> paid,
  Responsibility mode = Responsibility.none,
  Map<String, int> shares = const {},
  String currency = 'EUR',
  String category = 'Leisure',
  bool recurring = false,
  String day = '2026-04-10',
}) => ExpenseOccurrence.fromJson({
  'id': 'e-${paid.hashCode}-$day',
  'occurrence_on': day,
  'occurrence_month': '${day.substring(0, 8)}01',
  'title': 'Dinner',
  'description': '',
  'category': category,
  'currency': currency,
  'amount_minor': paid.values.fold(0, (a, b) => a + b),
  'spent_on': day,
  'recurrence': recurring ? 'monthly' : 'none',
  'recurrence_until': null,
  'responsibility': mode.name,
  'source_expense_id': null,
  'payments': [
    for (final entry in paid.entries)
      {'member_id': entry.key, 'amount_minor': entry.value},
  ],
  'shares': [
    for (final entry in shares.entries)
      {'member_id': entry.key, 'share_minor': entry.value, 'share_bp': null},
  ],
});

FinanceOverview _overview({
  int? target,
  Map<String, int?> allocations = const {_a: null, _b: null},
  List<ExpenseOccurrence> occurrences = const [],
}) => FinanceOverview(
  currency: 'EUR',
  month: DateTime(2026, 4),
  target: target == null
      ? null
      : FinancePlan(
          amountMinor: target,
          recurring: true,
          month: DateTime(2026, 3),
        ),
  allocations: {
    for (final entry in allocations.entries)
      entry.key: entry.value == null
          ? null
          : FinancePlan(
              amountMinor: entry.value!,
              recurring: true,
              month: DateTime(2026, 3),
              memberId: entry.key,
            ),
  },
  occurrences: occurrences,
);

void main() {
  group('Responsibility splits', () {
    test('Equal split gives the odd cent to the owner seat first', () {
      expect(
        responsibilityShares(
          total: 10001,
          mode: Responsibility.equal,
          seats: 2,
        ),
        [5001, 5000],
      );
    });

    test('Percentage split matches the database rounding', () {
      expect(
        responsibilityShares(
          total: 1001,
          mode: Responsibility.percent,
          seats: 2,
          basisPoints: [3333, 6667],
        ),
        [334, 667],
      );
      expect(
        responsibilityShares(
          total: 100,
          mode: Responsibility.percent,
          seats: 2,
          basisPoints: [5000, 4000],
        ),
        isNull,
      );
    });

    test('Amount split must equal the total; full split assigns one seat', () {
      expect(
        responsibilityShares(
          total: 100,
          mode: Responsibility.amount,
          seats: 2,
          amounts: [30, 60],
        ),
        isNull,
      );
      expect(
        responsibilityShares(
          total: 100,
          mode: Responsibility.amount,
          seats: 2,
          amounts: [30, 70],
        ),
        [30, 70],
      );
      expect(
        responsibilityShares(
          total: 100,
          mode: Responsibility.full,
          seats: 2,
          fullSeat: 1,
        ),
        [0, 100],
      );
      expect(
        responsibilityShares(total: 100, mode: Responsibility.none, seats: 2),
        isNull,
      );
    });

    test('Percentages parse to basis points', () {
      expect(percentToBasisPoints('50'), 5000);
      expect(percentToBasisPoints('33,33'), 3333);
      expect(percentToBasisPoints('100'), 10000);
      expect(percentToBasisPoints('100.01'), isNull);
      expect(percentToBasisPoints('-5'), isNull);
    });
  });

  group('Expense-based debts', () {
    test('A pays 100, equal responsibility: B owes A 50', () {
      final row = _expense(
        paid: {_a: 10000},
        mode: Responsibility.equal,
        shares: {_a: 5000, _b: 5000},
      );
      expect(row.balanceFor(_a), 5000);
    });

    test('A pays 60, B pays 40, equal responsibility: B owes A 10', () {
      final row = _expense(
        paid: {_a: 6000, _b: 4000},
        mode: Responsibility.equal,
        shares: {_a: 5000, _b: 5000},
      );
      expect(row.amountMinor, 10000);
      expect(row.balanceFor(_a), 1000);
    });

    test('A pays 60, B pays 40, 60/40 responsibility: nothing owed', () {
      final row = _expense(
        paid: {_a: 6000, _b: 4000},
        mode: Responsibility.percent,
        shares: {_a: 6000, _b: 4000},
      );
      expect(row.balanceFor(_a), 0);
    });

    test('Without a responsibility rule no debt is generated', () {
      expect(_expense(paid: {_a: 10000}).balanceFor(_a), 0);
    });
  });

  group('Debt ledger month', () {
    test('Net debt keeps both directions', () {
      final month = DebtMonth(
        month: DateTime(2026, 4),
        manualFirst: 6000,
        manualSecond: 2000,
      );
      expect(month.firstOwes, 6000);
      expect(month.secondOwes, 2000);
      expect(month.net, 4000);
      expect(month.outstandingFor(firstSeat: true), 4000);
      expect(month.outstandingFor(firstSeat: false), 0);
      expect(month.settled, isFalse);
    });

    test('Partial then full settlement', () {
      final partial = DebtMonth(
        month: DateTime(2026, 4),
        manualFirst: 10000,
        firstPaid: 3000,
      );
      expect(partial.outstandingFor(firstSeat: true), 7000);
      expect(partial.settled, isFalse);
      final full = DebtMonth(
        month: DateTime(2026, 4),
        manualFirst: 10000,
        firstPaid: 10000,
      );
      expect(full.outstandingFor(firstSeat: true), 0);
      expect(full.settled, isTrue);
      expect(full.firstOwes, 10000, reason: 'Original debt stays visible');
    });

    test('Opposing debts that cancel out need no payment', () {
      final month = DebtMonth(
        month: DateTime(2026, 4),
        manualFirst: 2000,
        autoSecond: 2000,
      );
      expect(month.settled, isTrue);
      expect(month.hasPayments, isFalse);
    });

    test('A corrected debt below the payments becomes a credit', () {
      final month = DebtMonth(
        month: DateTime(2026, 4),
        manualFirst: 1000,
        manualSecond: 2000,
        firstPaid: 1500,
      );
      expect(month.outstandingFor(firstSeat: true), 0);
      expect(month.outstandingFor(firstSeat: false), 2500);
    });
  });

  group('Finance analysis', () {
    test('Shared and recurring expenses are counted once', () {
      final summary = FinanceSummary(
        _overview(
          target: 580000,
          allocations: {_a: 300000, _b: 280000},
          occurrences: [
            _expense(paid: {_a: 6000, _b: 4000}),
            _expense(
              paid: {_a: 120000},
              category: 'Rent',
              recurring: true,
              day: '2026-04-30',
            ),
          ],
        ),
        [_a, _b],
      );
      expect(summary.spent, 130000);
      expect(summary.paidBy(_a), 126000);
      expect(summary.paidBy(_b), 4000);
      expect(summary.remaining, 450000);
      expect(summary.utilizationPercent, 22);
      expect(summary.remainingAllocation(_a), 174000);
      expect(summary.remainingAllocation(_b), 276000);
      expect(summary.combinedAllocations, 580000);
      expect(summary.allocationGap, 0);
      expect(summary.byCategory, {'Leisure': 10000, 'Rent': 120000});
    });

    test('A raised target keeps allocations and shows the difference', () {
      final summary = FinanceSummary(
        _overview(target: 600000, allocations: {_a: 300000, _b: 280000}),
        [_a, _b],
      );
      expect(summary.allocationGap, 20000);
    });

    test('Overspending stays negative and zero budgets are safe', () {
      final over = FinanceSummary(
        _overview(
          target: 10000,
          occurrences: [
            _expense(paid: {_a: 25000}),
          ],
        ),
        [_a, _b],
      );
      expect(over.remaining, -15000);
      expect(over.utilizationPercent, 250);
      final zero = FinanceSummary(
        _overview(
          target: 0,
          occurrences: [
            _expense(paid: {_a: 100}),
          ],
        ),
        [_a, _b],
      );
      expect(zero.utilizationPercent, isNull);
      expect(zero.remaining, -100);
    });

    test('Historical currencies are reported separately', () {
      final summary = FinanceSummary(
        _overview(
          occurrences: [
            _expense(paid: {_a: 1000}),
            _expense(paid: {_a: 500000}, currency: 'LKR'),
          ],
        ),
        [_a, _b],
      );
      expect(summary.spent, 1000);
      expect(summary.otherCurrencies, {'LKR': 500000});
    });
  });

  test('Request identifiers are random version 4 UUIDs', () {
    final first = newRequestId();
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(first),
      isTrue,
    );
    expect(newRequestId(), isNot(first));
  });

  test('Expense drafts serialize payments and responsibility for the RPC', () {
    final draft = ExpenseDraft(
      id: 'id',
      title: 'Dinner',
      category: 'Leisure',
      spentOn: DateTime(2026, 4, 10),
      recurring: true,
      payments: {_a: 6000, _b: 4000},
      responsibility: Responsibility.percent,
      basisPoints: {_a: 6000, _b: 4000},
    ).toJson();
    expect(draft['spent_on'], '2026-04-10');
    expect(draft['recurrence'], 'monthly');
    expect(draft['responsibility'], 'percent');
    expect(draft['payments'], hasLength(2));
    expect((draft['shares'] as List).first, {
      'member_id': _a,
      'share_bp': 6000,
    });
    expect(draft.containsKey('responsible_member'), isFalse);
  });

  group('Calendar week arithmetic (AUD-002)', () {
    test('Weeks stay Monday to Sunday at midnight across 2026 and 2027', () {
      var monday = mondayOf(DateTime(2026, 1, 7));
      expect(monday, DateTime(2026, 1, 5));
      for (var week = 0; week < 110; week++) {
        expect(monday.weekday, DateTime.monday);
        expect((monday.hour, monday.minute), (0, 0));
        final sunday = addCalendarDays(monday, 6);
        expect(sunday.weekday, DateTime.sunday);
        monday = addCalendarDays(monday, 7);
      }
      // The Europe/Paris daylight-saving weeks of 2026.
      expect(addCalendarDays(DateTime(2026, 3, 23), 7), DateTime(2026, 3, 30));
      expect(
        addCalendarDays(DateTime(2026, 10, 26), -7),
        DateTime(2026, 10, 19),
      );
      expect(mondayOf(DateTime(2026, 3, 29, 23, 59)), DateTime(2026, 3, 23));
    });
  });
}
