import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/features/household/tasks_view.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

void main() {
  testWidgets('Weekly filters by saved room and confirms card deletion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(342, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          householdRowsProvider.overrideWith(
            (ref, query) async => [
              {
                'id': 'kitchen-task',
                'title': 'Wipe counters',
                'category': 'kitchen',
              },
              {
                'id': 'laundry-task',
                'title': 'Clean kitchen',
                'category': 'laundry',
                'completed': true,
              },
            ],
          ),
        ],
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: TasksView(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wipe counters'), findsOneWidget);
    expect(find.text('Clean kitchen'), findsOneWidget);

    final kitchen = find.text('KITCHEN').hitTestable().first;
    await tester.tap(kitchen);
    await tester.pumpAndSettle();
    expect(find.text('Wipe counters'), findsOneWidget);
    expect(find.text('Clean kitchen'), findsNothing);
    await tester.tap(kitchen);
    await tester.pumpAndSettle();
    expect(find.text('Clean kitchen'), findsNothing);

    await tester.tap(find.text('GARDEN'));
    await tester.pumpAndSettle();
    expect(find.text('NO GARDEN TASKS FOR THIS WEEK.'), findsOneWidget);
    await tester.tap(find.text('CLEAR'));
    await tester.pumpAndSettle();
    final completedCard = find.byKey(const ValueKey('laundry-task'));
    final deleteButton = find.descendant(
      of: completedCard,
      matching: find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Delete',
      ),
    );
    await tester.scrollUntilVisible(deleteButton, 100);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(find.text('Delete this record?'), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(find.text('Clean kitchen'), findsOneWidget);
  });
}
