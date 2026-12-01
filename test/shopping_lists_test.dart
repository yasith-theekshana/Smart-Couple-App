import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/app/theme/app_theme.dart';
import 'package:smart_couple/features/couple/data/couple_workspace.dart';
import 'package:smart_couple/features/household/household_data.dart';
import 'package:smart_couple/features/household/shopping_view.dart';
import 'package:smart_couple/l10n/app_localizations.dart';

HouseholdRow _item(
  String title, {
  String? list,
  num quantity = 1,
  String unit = 'u',
  int price = 0,
  bool completed = false,
}) => {
  'id': title,
  'title': title,
  'list_id': list,
  'quantity': quantity,
  'unit': unit,
  'price_minor': price,
  'completed': completed,
  'notes': '',
  'category': 'Legacy',
};

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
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
        householdRowsProvider.overrideWith(
          (ref, query) async => [
            _item('potato', quantity: 2, unit: 'kg', price: 350),
            _item('bread', price: 120, completed: true),
            _item('cake', list: 'party', price: 1500),
          ],
        ),
        shoppingListsProvider.overrideWith(
          (ref) async => [
            (id: 'party', name: 'Party', createdAt: DateTime(2026, 12, 2)),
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
        home: const ShoppingView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Main list shows Total, To Buy and the estimated budget', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('EST. BUDGET'), findsOneWidget);
    expect(find.text('BOUGHT'), findsNothing);
    // 2 kg × 3.50 + 1 × 1.20 = 8.20 for the main list only.
    expect(find.text('8.20€'), findsOneWidget);
    expect(find.text('potato'), findsOneWidget);
    expect(find.text('cake'), findsNothing);
    // Line total and "quantity·unit • price/unit".
    expect(find.text('7.00€'), findsOneWidget);
    expect(find.textContaining('2kg • 3.50€/kg'), findsOneWidget);
    // Category is replaced by the estimated price field.
    expect(find.textContaining('EST. PRICE'), findsOneWidget);
    expect(find.text('CATEGORY'), findsNothing);
    // The three actions.
    expect(find.text('CREATE LIST'), findsOneWidget);
    expect(find.text('HISTORY'), findsOneWidget);
    expect(find.text('DELETE'), findsOneWidget);
  });

  testWidgets('The list filter switches to a named list', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('PARTY'));
    await tester.pumpAndSettle();
    expect(find.text('cake'), findsOneWidget);
    expect(find.text('potato'), findsNothing);
    expect(find.text('15.00€'), findsWidgets);
  });

  testWidgets('History lists the main and named lists with totals', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('HISTORY'));
    await tester.pumpAndSettle();
    expect(find.text('SHOPPING HISTORY'), findsOneWidget);
    expect(find.textContaining('2 ITEMS · 8.20€'), findsOneWidget);
    expect(find.textContaining('1 ITEM · 15.00€'), findsOneWidget);
    await tester.tap(find.text('Party'));
    await tester.pumpAndSettle();
    expect(find.text('cake'), findsOneWidget);
  });
}
