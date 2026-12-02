import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/features/household/task_editor.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

void main() {
  testWidgets('creates a weekly task assigned to both partners', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(342, 645);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    HouseholdRow? saved;
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: TaskEditor(
            row: null,
            initialDay: DateTime(2026, 12, 2),
            initialCategory: null,
            customCategories: const ['Garage'],
            people: const [
              (id: 'first', name: 'Florian'),
              (id: 'second', name: 'Sophie'),
            ],
            currentUser: 'first',
            onCancel: () => closed = true,
            onSave: (row) async {
              saved = row;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('GARAGE'));
    await tester.enterText(find.byType(TextFormField), 'Sweep the garage');
    final next = find.text('CONTINUE');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Florian & Sophie'));
    await tester.tap(find.text('Once'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly').last);
    await tester.pumpAndSettle();
    final confirm = find.text('CONFIRM');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pump();

    expect(closed, isTrue);
    expect(saved, {
      'title': 'Sweep the garage',
      'category': 'others',
      'custom_category': 'Garage',
      'assigned_to': null,
      'assigned_to_both': true,
      'due_on': '2026-12-02',
      'recurrence': 'weekly',
    });
  });
}
