import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/household/calendar_view.dart';
import 'package:smart_couple/features/household/finance_data.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

final _today = DateUtils.dateOnly(DateTime.now());
final _past = _today.subtract(const Duration(days: 1));
final _future = _today.add(const Duration(days: 5));

HouseholdRow _event(String title, DateTime day) => {
  'id': title,
  'title': title,
  'category': '',
  'all_day': true,
  'start_date': dayKey(day),
  'end_date': dayKey(day),
};

ExpenseOccurrence _payment(String title, DateTime day) => ExpenseOccurrence(
  id: title,
  occurrenceOn: day,
  title: title,
  category: 'Rent',
  currency: 'EUR',
  amountMinor: 50000,
  spentOn: day,
  recurring: false,
  responsibility: Responsibility.none,
  payments: const [(memberId: 'member', amountMinor: 50000)],
  shares: const [],
);

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 4800);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        householdScopeProvider.overrideWithValue((
          session: (
            uid: 'member',
            email: 'member@example.test',
            name: 'Alex',
            verified: true,
            accountCreatedAt: null,
          ),
          workspace: CoupleWorkspace(
            id: 'workspace',
            name: 'Home',
            createdBy: 'member',
            memberIds: const ['member'],
            currency: 'EUR',
          ),
        )),
        workspacePeopleProvider.overrideWith(
          (ref) async => const [(id: 'member', name: 'Alex')],
        ),
        householdRowsProvider.overrideWith(
          (ref, query) async => query.table == HouseholdTable.calendar
              ? [_event('Past dinner', _past), _event('Birthday', _future)]
              : const [],
        ),
        financeOccurrencesProvider.overrideWith(
          (ref, range) async => [
            _payment('Old bill', _past),
            _payment('Rent due', _future),
          ],
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const CalendarView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

int _redDots(WidgetTester tester) => tester
    .widgetList<Container>(find.byType(Container))
    .where(
      (box) =>
          box.decoration is BoxDecoration &&
          (box.decoration! as BoxDecoration).color == AppColors.danger,
    )
    .length;

void main() {
  testWidgets('Calendar opens on the upcoming list, without the grid', (
    tester,
  ) async {
    await _pump(tester);
    // No day sheet and no month grid until the calendar icon is tapped.
    expect(find.text('CLOSE'), findsNothing);
    expect(find.text('MON'), findsNothing);
    expect(find.text('Birthday'), findsOneWidget);
    expect(find.text('Rent due'), findsOneWidget);
    expect(find.text('Past dinner'), findsNothing);
    expect(find.text('Old bill'), findsNothing);
  });

  testWidgets('Expired shows past events and payments', (tester) async {
    await _pump(tester);
    // The Upcoming/Expired chips are gone: the list heading is a dropdown.
    expect(find.text('EXPIRED'), findsNothing);
    await tester.tap(find.byTooltip('Choose what to show'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();
    expect(find.text('EXPIRED'), findsOneWidget); // The heading.
    expect(find.text('Past dinner'), findsOneWidget);
    expect(find.text('Old bill'), findsOneWidget);
    expect(find.text('Birthday'), findsNothing);
    expect(find.text('Rent due'), findsNothing);
    // Combined with the type filter.
    await tester.tap(find.text('PAYMENTS'));
    await tester.pumpAndSettle();
    expect(find.text('Old bill'), findsOneWidget);
    expect(find.text('Past dinner'), findsNothing);
  });

  testWidgets('The type filter keeps only payments or only events', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('PAYMENTS'));
    await tester.pumpAndSettle();
    expect(find.text('Rent due'), findsOneWidget);
    expect(find.text('Birthday'), findsNothing);
    await tester.tap(find.text('EVENTS'));
    await tester.pumpAndSettle();
    expect(find.text('Birthday'), findsOneWidget);
    expect(find.text('Rent due'), findsNothing);
  });

  testWidgets('The calendar icon shows the grid with red expired dots', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Show calendar'));
    await tester.pumpAndSettle();
    expect(find.text('MON'), findsOneWidget);
    // Yesterday is shown in the grid unless today is the first day of a
    // month that starts on a Monday.
    final yesterdayVisible = !(_today.day == 1 && _today.weekday == 1);
    // Legend dot plus yesterday's event and payment dots.
    expect(_redDots(tester), yesterdayVisible ? 3 : 1);
    await tester.tap(find.byTooltip('Hide calendar'));
    await tester.pumpAndSettle();
    expect(find.text('MON'), findsNothing);
  });
}
