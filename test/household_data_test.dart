import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/household/household_data.dart';

void main() {
  test(
    'Expense amounts convert exactly and totals keep currencies separate',
    () {
      expect(amountInMinorUnits(' 12,03 '), 1203);
      expect(amountInMinorUnits('0.05'), 5);
      expect(amountInMinorUnits('1.001'), isNull);
      expect(amountInMinorUnits('-2'), isNull);
      expect(amountInMinorUnits('0'), isNull);
      expect(amountInMinorUnits('0', allowZero: true), 0);
      expect(
        currencyTotals([
          {'currency': 'EUR', 'amount_minor': 1203},
          {'currency': 'EUR', 'amount_minor': 5},
          {'currency': 'LKR', 'amount_minor': 2500},
        ]),
        {'EUR': 1208, 'LKR': 2500},
      );
    },
  );

  test(
    'Calendar handles inclusive all-day ranges and exclusive timed ends',
    () {
      final allDay = {
        'all_day': true,
        'start_date': '2026-11-28',
        'end_date': '2026-11-29',
      };
      final midnight = DateTime(2026, 11, 29);
      final timed = {
        'all_day': false,
        'starts_at': midnight
            .subtract(const Duration(hours: 1))
            .toUtc()
            .toIso8601String(),
        'ends_at': midnight.toUtc().toIso8601String(),
      };
      expect(eventOnDay(allDay, midnight), isTrue);
      expect(eventOnDay(timed, midnight), isFalse);
      expect(eventOnDay(timed, DateTime(2026, 11, 28)), isTrue);
      expect(eventIsUpcoming(allDay, midnight), isTrue);
      expect(eventIsUpcoming(timed, midnight), isFalse);
      expect(eventIsUpcoming(allDay, DateTime(2026, 11, 30)), isFalse);
    },
  );
}
