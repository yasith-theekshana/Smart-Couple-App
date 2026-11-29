import 'package:flutter/material.dart';

import 'calendar_view.dart';
import 'finance_view.dart';
import 'household_data.dart';
import 'shopping_view.dart';
import 'tasks_view.dart';

/// Production household module for one table. The router keeps opening
/// this entry point; each table now renders its original SmartCouple
/// screen (the earlier generic list layout is superseded).
class HouseholdScreen extends StatelessWidget {
  const HouseholdScreen(this.table, {super.key});
  final HouseholdTable table;

  @override
  Widget build(BuildContext context) => switch (table) {
    HouseholdTable.expenses || HouseholdTable.budgets => const FinanceView(),
    HouseholdTable.shopping => const ShoppingView(),
    HouseholdTable.tasks => const TasksView(),
    HouseholdTable.calendar => const CalendarView(),
  };
}
