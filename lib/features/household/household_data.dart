import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../authentication/application/auth_repository.dart';
import '../couple/application/partner_invitation_providers.dart';
import '../couple/application/supabase_workspace_providers.dart';
import '../couple/application/workspace_photo_provider.dart';
import '../couple/data/couple_workspace.dart';
import 'finance_data.dart';

enum HouseholdTable {
  expenses('expenses', 'spent_on'),
  budgets('household_budgets', 'month'),
  shopping('shopping_items', 'created_at'),
  tasks('household_tasks', 'due_on'),
  calendar('calendar_events', 'starts_at');

  const HouseholdTable(this.table, this.order);
  final String table;
  final String order;
}

typedef HouseholdQuery = ({HouseholdTable table, DateTime? month});
typedef HouseholdScope = ({AuthSession session, CoupleWorkspace workspace});
typedef HouseholdRow = Map<String, dynamic>;
typedef WorkspacePerson = ({String id, String name});

final householdClientProvider = Provider<SupabaseClient?>((ref) => null);
final householdScopeProvider = Provider<HouseholdScope?>((ref) {
  final session = ref.watch(invitationSessionProvider);
  final workspace = ref.watch(supabaseWorkspaceProvider).asData?.value;
  if (session == null || workspace?.hasMember(session.uid) != true) return null;
  return (session: session, workspace: workspace!);
});

final householdRowsProvider = FutureProvider.autoDispose
    .family<List<HouseholdRow>, HouseholdQuery>((ref, request) async {
      final scope = ref.watch(householdScopeProvider);
      final client = ref.watch(householdClientProvider);
      if (scope == null || client == null) return const [];
      return HouseholdRepository(client).load(scope, request);
    }, retry: (_, _) => null);

final workspacePeopleProvider =
    FutureProvider.autoDispose<List<WorkspacePerson>>((ref) async {
      final scope = ref.watch(householdScopeProvider);
      final client = ref.watch(householdClientProvider);
      if (scope == null || client == null) return const [];
      final rows = await client.rpc<List<dynamic>>(
        'workspace_member_names',
        params: {'workspace_id': scope.workspace.id},
      );
      return [
        for (final row in rows)
          (id: row['user_id'] as String, name: row['username'] as String),
      ];
    }, retry: (_, _) => null);

/// A named shopping list. Items without a list belong to the main list.
typedef ShoppingList = ({String id, String name, DateTime createdAt});

final shoppingListsProvider = FutureProvider.autoDispose<List<ShoppingList>>((
  ref,
) async {
  final scope = ref.watch(householdScopeProvider);
  final client = ref.watch(householdClientProvider);
  if (scope == null || client == null) return const [];
  return HouseholdRepository(client).shoppingLists(scope);
}, retry: (_, _) => null);

/// Broadcast event of the shopping lists table.
const shoppingListEvent = 'shopping_lists';
const taskCategoryEvent = 'task_categories';

final taskCategoriesProvider = FutureProvider.autoDispose<List<String>>((ref) {
  final scope = ref.watch(householdScopeProvider);
  final client = ref.watch(householdClientProvider);
  if (scope == null || client == null) return const [];
  return HouseholdRepository(client).taskCategories(scope);
}, retry: (_, _) => null);

/// Broadcast events of the finance tables (expenses and budgets are
/// [HouseholdTable] events) and of workspace membership and settings.
const financeEvents = [
  'expense_skips',
  'expense_categories',
  'finance_debts',
  'finance_settlements',
];
const membershipEvents = ['membership', 'workspace'];

final householdRealtimeProvider = Provider.autoDispose<void>((ref) {
  final key = ref.watch(
    householdScopeProvider.select(
      (scope) => scope == null ? null : (scope.session.uid, scope.workspace.id),
    ),
  );
  final client = ref.watch(householdClientProvider);
  if (key == null || client == null) return;
  final channel = client.channel(
    'household:${key.$2}',
    opts: const RealtimeChannelConfig(private: true),
  );
  void refreshRecords() {
    if (!ref.mounted) return;
    ref
      ..invalidate(householdRowsProvider)
      ..invalidate(taskCategoriesProvider)
      ..invalidate(shoppingListsProvider);
    invalidateFinance(ref);
  }

  for (final event in [
    for (final table in HouseholdTable.values) table.table,
    ...financeEvents,
    shoppingListEvent,
    taskCategoryEvent,
  ]) {
    channel.onBroadcast(event: event, callback: (_) => refreshRecords());
  }
  channel.onBroadcast(
    event: 'workspace_photos',
    callback: (_) {
      if (ref.mounted) ref.invalidate(workspacePhotoProvider);
    },
  );
  // A partner joined, left or was renamed, or the workspace changed: reload
  // the roster and every result that depends on the member seats.
  for (final event in membershipEvents) {
    channel.onBroadcast(
      event: event,
      callback: (_) {
        if (!ref.mounted) return;
        ref
          ..invalidate(supabaseWorkspaceProvider)
          ..invalidate(connectedPartnerNameProvider)
          ..invalidate(workspacePeopleProvider)
          ..invalidate(outgoingInvitationsProvider)
          ..invalidate(workspaceActivityProvider);
        refreshRecords();
      },
    );
  }
  channel.subscribe((status, _) {
    if (ref.mounted && status == RealtimeSubscribeStatus.subscribed) {
      refreshRecords();
      ref.invalidate(workspacePhotoProvider);
    }
  });
  ref.onDispose(() => unawaited(client.removeChannel(channel)));
});

/// Rejects a request when the signed-in account or its membership changed
/// since [scope] was captured.
void verifyHouseholdScope(SupabaseClient client, HouseholdScope scope) {
  if (client.auth.currentUser?.id != scope.session.uid ||
      client.auth.currentUser?.emailConfirmedAt == null ||
      !scope.session.verified ||
      !scope.workspace.hasMember(scope.session.uid)) {
    throw StateError('Workspace session changed');
  }
}

class HouseholdRepository {
  HouseholdRepository(this.client);
  final SupabaseClient client;

  void _verify(HouseholdScope scope) => verifyHouseholdScope(client, scope);

  Future<List<String>> taskCategories(HouseholdScope scope) async {
    _verify(scope);
    final rows = await client
        .from(taskCategoryEvent)
        .select('name')
        .eq('couple_id', scope.workspace.id)
        .order('name');
    _verify(scope);
    return [for (final row in rows) row['name'] as String];
  }

  Future<void> addTaskCategory(HouseholdScope scope, String name) async {
    _verify(scope);
    await client.from(taskCategoryEvent).insert({
      'couple_id': scope.workspace.id,
      'name': name,
    });
    _verify(scope);
  }

  Future<List<HouseholdRow>> load(
    HouseholdScope scope,
    HouseholdQuery request,
  ) async {
    _verify(scope);
    final table = request.table;
    var query = client
        .from(table.table)
        .select()
        .eq('couple_id', scope.workspace.id);
    if (request.month case final month?) {
      final start = DateTime(month.year, month.month);
      final end = DateTime(month.year, month.month + 1);
      switch (table) {
        case HouseholdTable.expenses || HouseholdTable.budgets:
          query = query
              .gte(table.order, dayKey(start))
              .lt(table.order, dayKey(end));
        case HouseholdTable.calendar:
          query = query.or(
            'and(all_day.eq.true,start_date.lt.${dayKey(end)},end_date.gte.${dayKey(start)}),'
            'and(all_day.eq.false,starts_at.lt.${end.toUtc().toIso8601String()},'
            'ends_at.gt.${start.toUtc().toIso8601String()})',
          );
        case HouseholdTable.shopping || HouseholdTable.tasks:
          break;
      }
    }
    const pageSize = 500;
    final result = <HouseholdRow>[];
    for (var start = 0; ; start += pageSize) {
      final page = await query
          .order(
            table.order,
            ascending:
                table == HouseholdTable.calendar ||
                table == HouseholdTable.tasks,
          )
          .order('id')
          .range(start, start + pageSize - 1);
      _verify(scope);
      result.addAll(page);
      if (page.length < pageSize) return result;
    }
  }

  Future<void> save(
    HouseholdScope scope,
    HouseholdTable table,
    HouseholdRow data, {
    String? id,
  }) async {
    _verify(scope);
    final rows = client.from(table.table);
    if (id == null) {
      await rows.insert({...data, 'couple_id': scope.workspace.id});
    } else {
      await rows
          .update(data)
          .eq('id', id)
          .eq('couple_id', scope.workspace.id)
          .select('id')
          .single();
    }
    _verify(scope);
  }

  Future<void> remove(
    HouseholdScope scope,
    HouseholdTable table,
    String id,
  ) async {
    _verify(scope);
    await client
        .from(table.table)
        .delete()
        .eq('id', id)
        .eq('couple_id', scope.workspace.id);
    _verify(scope);
  }

  Future<List<ShoppingList>> shoppingLists(HouseholdScope scope) async {
    _verify(scope);
    final rows = await client
        .from('shopping_lists')
        .select('id, name, created_at')
        .eq('couple_id', scope.workspace.id)
        .order('created_at', ascending: false)
        .order('id');
    _verify(scope);
    return [
      for (final row in rows)
        (
          id: row['id'] as String,
          name: row['name'] as String,
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
        ),
    ];
  }

  /// Creates a named list and returns its identifier.
  Future<String> createShoppingList(HouseholdScope scope, String name) async {
    _verify(scope);
    final row = await client
        .from('shopping_lists')
        .insert({'couple_id': scope.workspace.id, 'name': name})
        .select('id')
        .single();
    _verify(scope);
    return row['id'] as String;
  }

  /// Renames a named list. Names stay unique per workspace (database index).
  Future<void> renameShoppingList(
    HouseholdScope scope,
    String id,
    String name,
  ) async {
    _verify(scope);
    await client
        .from('shopping_lists')
        .update({'name': name})
        .eq('id', id)
        .eq('couple_id', scope.workspace.id)
        .select('id')
        .single();
    _verify(scope);
  }

  /// Deletes a named list; the database deletes its items with it.
  Future<void> deleteShoppingList(HouseholdScope scope, String id) async {
    _verify(scope);
    await client
        .from('shopping_lists')
        .delete()
        .eq('id', id)
        .eq('couple_id', scope.workspace.id);
    _verify(scope);
  }

  /// Deletes every item of the main list (items without a named list).
  Future<void> clearMainList(HouseholdScope scope) async {
    _verify(scope);
    await client
        .from(HouseholdTable.shopping.table)
        .delete()
        .eq('couple_id', scope.workspace.id)
        .isFilter('list_id', null);
    _verify(scope);
  }

  Future<void> clearPurchased(HouseholdScope scope) async {
    _verify(scope);
    await client
        .from(HouseholdTable.shopping.table)
        .delete()
        .eq('couple_id', scope.workspace.id)
        .eq('completed', true);
    _verify(scope);
  }
}

/// [day] moved by [days] calendar days at local midnight. Unlike adding a
/// `Duration`, this stays on midnight across daylight-saving changes.
DateTime addCalendarDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// Monday of the calendar week containing [day].
DateTime mondayOf(DateTime day) =>
    addCalendarDays(DateTime(day.year, day.month, day.day), 1 - day.weekday);

String dayKey(DateTime date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).toIso8601String().split('T').first;

int? amountInMinorUnits(String input, {bool allowZero = false}) {
  final match = RegExp(r'^(\d{1,7})(?:[.,](\d{1,2}))?$')
      .firstMatch(input.trim());
  if (match == null) return null;
  final minor =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return minor > 0 || allowZero ? minor : null;
}

String currencyText(int minor, String currency, String locale) =>
    NumberFormat.currency(
      locale: locale,
      name: currency,
      decimalDigits: 2,
    ).format(minor / 100);

Map<String, int> currencyTotals(Iterable<HouseholdRow> entries) {
  final totals = <String, int>{};
  for (final entry in entries) {
    final currency = entry['currency'] as String;
    totals.update(
      currency,
      (sum) => sum + (entry['amount_minor'] as int),
      ifAbsent: () => entry['amount_minor'] as int,
    );
  }
  return totals;
}

bool eventOnDay(HouseholdRow event, DateTime day) {
  if (event['all_day'] == true) {
    final key = dayKey(day);
    return (event['start_date'] as String).compareTo(key) <= 0 &&
        (event['end_date'] as String).compareTo(key) >= 0;
  }
  final start = DateTime(day.year, day.month, day.day);
  final end = DateTime(day.year, day.month, day.day + 1);
  return DateTime.parse(event['starts_at'] as String).isBefore(end) &&
      DateTime.parse(event['ends_at'] as String).isAfter(start);
}

bool eventIsUpcoming(HouseholdRow event, DateTime now) {
  if (event['all_day'] == true) {
    return (event['end_date'] as String).compareTo(dayKey(now)) >= 0;
  }
  return DateTime.parse(event['ends_at'] as String).isAfter(now);
}

final workspaceActivityProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final uid = ref.watch(invitationSessionProvider.select((s) => s?.uid));
      final client = ref.watch(householdClientProvider);
      if (uid == null || client == null || client.auth.currentUser?.id != uid) {
        return const {};
      }
      try {
        return await client.rpc<Map<String, dynamic>>(
          'load_workspace_activity',
        );
      } on PostgrestException catch (error) {
        if (error.code == 'PGRST202') return const {};
        rethrow;
      }
    }, retry: (_, _) => null);

final workspaceUserRealtimeProvider = Provider.autoDispose<void>((ref) {
  final uid = ref.watch(invitationSessionProvider.select((s) => s?.uid));
  final client = ref.watch(householdClientProvider);
  if (uid == null || client == null || client.auth.currentUser?.id != uid) {
    return;
  }
  final channel = client.channel(
    'workspace-user:$uid',
    opts: const RealtimeChannelConfig(private: true),
  );

  void refresh() {
    if (!ref.mounted || client.auth.currentUser?.id != uid) return;
    ref
      ..invalidate(supabaseWorkspaceProvider)
      ..invalidate(workspaceActivityProvider)
      ..invalidate(connectedPartnerNameProvider)
      ..invalidate(outgoingInvitationsProvider)
      ..invalidate(incomingInvitationsProvider);
  }

  // A catch-up read can discover a workspace deletion even when its
  // broadcast was missed. Refresh membership so routing follows the deletion.
  ref.listen(workspaceActivityProvider, (previous, next) {
    if (client.auth.currentUser?.id != uid) return;
    final oldNotices = previous?.value?['notices'] as List? ?? const [];
    final knownIds = {for (final notice in oldNotices) notice['id']};
    final notices = next.asData?.value['notices'] as List? ?? const [];
    if (notices.any(
      (notice) =>
          !knownIds.contains(notice['id']) &&
          (notice['event'] == 'deleted' ||
              notice['event'] == 'workspace_and_account_deleted'),
    )) {
      ref.invalidate(supabaseWorkspaceProvider);
    }
  });

  channel.onBroadcast(event: 'workspace_access', callback: (_) => refresh());
  channel.subscribe((status, _) {
    if (status == RealtimeSubscribeStatus.subscribed) refresh();
  });
  final catchUp = Timer.periodic(const Duration(seconds: 15), (_) {
    if (ref.mounted &&
        client.auth.currentUser?.id == uid &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      ref.invalidate(workspaceActivityProvider);
    }
  });
  ref.onDispose(() {
    catchUp.cancel();
    unawaited(client.removeChannel(channel));
  });
});
