import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'finance_models.dart';
import 'household_data.dart';

export 'finance_models.dart';

typedef OccurrenceRange = ({DateTime from, DateTime to});

/// Input for [FinanceRepository.saveExpense]. [id] is generated once per form
/// so a retried submission updates the same expense instead of duplicating it.
class ExpenseDraft {
  const ExpenseDraft({
    required this.id,
    required this.title,
    required this.category,
    required this.spentOn,
    required this.recurring,
    required this.payments,
    required this.responsibility,
    this.description = '',
    this.basisPoints,
    this.shareAmounts,
    this.responsibleMember,
    this.sourceExpenseId,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final DateTime spentOn;
  final bool recurring;

  /// Member identifier to positive amount paid.
  final Map<String, int> payments;
  final Responsibility responsibility;

  /// Member identifier to basis points (percentage split).
  final Map<String, int>? basisPoints;

  /// Member identifier to responsibility amount (amount split).
  final Map<String, int>? shareAmounts;
  final String? responsibleMember;
  final String? sourceExpenseId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'category': category,
    'spent_on': dayKey(spentOn),
    'recurrence': recurring ? 'monthly' : 'none',
    'responsibility': responsibility.name,
    'payments': [
      for (final entry in payments.entries)
        {'member_id': entry.key, 'amount_minor': entry.value},
    ],
    if (basisPoints != null)
      'shares': [
        for (final entry in basisPoints!.entries)
          {'member_id': entry.key, 'share_bp': entry.value},
      ],
    if (shareAmounts != null)
      'shares': [
        for (final entry in shareAmounts!.entries)
          {'member_id': entry.key, 'share_minor': entry.value},
      ],
    'responsible_member': ?responsibleMember,
    'source_expense_id': ?sourceExpenseId,
  };
}

/// What a recurring edit or delete applies to.
enum SeriesScope { all, occurrence, following }

class FinanceRepository {
  FinanceRepository(this.client);
  final SupabaseClient client;

  Future<T> _rpc<T>(
    HouseholdScope scope,
    String name,
    Map<String, dynamic> params,
  ) async {
    verifyHouseholdScope(client, scope);
    final result = await client.rpc<T>(
      name,
      params: {'workspace_id': scope.workspace.id, ...params},
    );
    verifyHouseholdScope(client, scope);
    return result;
  }

  Future<FinanceOverview> overview(
    HouseholdScope scope,
    DateTime month,
  ) async => FinanceOverview.fromJson(
    await _rpc<Map<String, dynamic>>(scope, 'finance_overview', {
      'month': dayKey(monthOf(month)),
    }),
  );

  Future<List<ExpenseOccurrence>> occurrences(
    HouseholdScope scope,
    OccurrenceRange range,
  ) async => [
    for (final row in await _rpc<List<dynamic>>(scope, 'finance_occurrences', {
      'from_day': dayKey(range.from),
      'to_day': dayKey(range.to),
    }))
      ExpenseOccurrence.fromJson(row as Map<String, dynamic>),
  ];

  Future<void> setPlan(
    HouseholdScope scope, {
    required DateTime month,
    required String? member,
    required int amountMinor,
    required bool recurring,
  }) => _rpc<dynamic>(scope, 'set_budget_plan', {
    'plan_month': dayKey(monthOf(month)),
    'plan_member': member,
    'amount': amountMinor,
    'is_recurring': recurring,
  });

  Future<void> saveExpense(
    HouseholdScope scope,
    ExpenseDraft draft, {
    SeriesScope applyTo = SeriesScope.all,
    DateTime? occurrenceMonth,
  }) => _rpc<dynamic>(scope, 'save_expense', {
    'expense': draft.toJson(),
    'apply_to': applyTo.name,
    'occurrence_month': occurrenceMonth == null
        ? null
        : dayKey(occurrenceMonth),
  });

  Future<void> deleteExpense(
    HouseholdScope scope,
    String id, {
    SeriesScope applyTo = SeriesScope.all,
    DateTime? occurrenceMonth,
  }) => _rpc<dynamic>(scope, 'delete_expense', {
    'expense_id': id,
    'apply_to': applyTo.name,
    'occurrence_month': occurrenceMonth == null
        ? null
        : dayKey(occurrenceMonth),
  });

  Future<List<String>> categories(HouseholdScope scope) async {
    verifyHouseholdScope(client, scope);
    final rows = await client
        .from('expense_categories')
        .select('name')
        .eq('couple_id', scope.workspace.id)
        .order('created_at')
        .order('id');
    verifyHouseholdScope(client, scope);
    return [for (final row in rows) row['name'] as String];
  }

  Future<void> addCategory(HouseholdScope scope, String name) async {
    verifyHouseholdScope(client, scope);
    await client.from('expense_categories').insert({
      'couple_id': scope.workspace.id,
      'name': name,
    });
    verifyHouseholdScope(client, scope);
  }

  Future<DebtLedger> ledger(HouseholdScope scope) async => DebtLedger.fromJson(
    await _rpc<Map<String, dynamic>>(scope, 'finance_debt_ledger', {}),
  );

  Future<void> addBalance(
    HouseholdScope scope, {
    required String requestId,
    required DateTime month,
    required int firstOwes,
    required int secondOwes,
  }) => _rpc<dynamic>(scope, 'add_debt_balance', {
    'request_id': requestId,
    'month': dayKey(monthOf(month)),
    'first_owes': firstOwes,
    'second_owes': secondOwes,
  });

  Future<void> updateDebt(
    HouseholdScope scope,
    String id, {
    required int amountMinor,
  }) async {
    verifyHouseholdScope(client, scope);
    await client
        .from('finance_debts')
        .update({'amount_minor': amountMinor})
        .eq('id', id)
        .eq('couple_id', scope.workspace.id)
        .select('id')
        .single();
    verifyHouseholdScope(client, scope);
  }

  Future<void> deleteDebt(HouseholdScope scope, String id) async {
    verifyHouseholdScope(client, scope);
    await client
        .from('finance_debts')
        .delete()
        .eq('id', id)
        .eq('couple_id', scope.workspace.id)
        .select('id')
        .single();
    verifyHouseholdScope(client, scope);
  }

  Future<void> settle(
    HouseholdScope scope, {
    required String id,
    required DateTime month,
    required String payer,
    required int amountMinor,
    required DateTime settledOn,
  }) => _rpc<dynamic>(scope, 'record_settlement', {
    'settlement_id': id,
    'month': dayKey(monthOf(month)),
    'payer': payer,
    'amount': amountMinor,
    'settled_on': dayKey(settledOn),
  });

  Future<void> reverse(
    HouseholdScope scope, {
    required String settlementId,
    required String reversalId,
  }) => _rpc<dynamic>(scope, 'reverse_settlement', {
    'settlement_id': settlementId,
    'reversal_id': reversalId,
  });

  Future<bool> introHidden(HouseholdScope scope) async {
    verifyHouseholdScope(client, scope);
    final row = await client
        .from('profiles')
        .select('finance_debts_intro_hidden')
        .eq('id', scope.session.uid)
        .maybeSingle();
    verifyHouseholdScope(client, scope);
    return row?['finance_debts_intro_hidden'] == true;
  }

  Future<void> hideIntro(HouseholdScope scope) async {
    verifyHouseholdScope(client, scope);
    await client
        .from('profiles')
        .update({'finance_debts_intro_hidden': true})
        .eq('id', scope.session.uid)
        .select('id')
        .single();
    verifyHouseholdScope(client, scope);
  }
}

final financeRepositoryProvider = Provider.autoDispose<FinanceRepository?>((
  ref,
) {
  final client = ref.watch(householdClientProvider);
  return client == null ? null : FinanceRepository(client);
});

final financeOverviewProvider = FutureProvider.autoDispose
    .family<FinanceOverview?, DateTime>((ref, month) async {
      final scope = ref.watch(householdScopeProvider);
      final repository = ref.watch(financeRepositoryProvider);
      if (scope == null || repository == null) return null;
      return _diagnosed(
        'finance_overview',
        () => repository.overview(scope, month),
      );
    }, retry: (_, _) => null);

final financeOccurrencesProvider = FutureProvider.autoDispose
    .family<List<ExpenseOccurrence>, OccurrenceRange>((ref, range) async {
      final scope = ref.watch(householdScopeProvider);
      final repository = ref.watch(financeRepositoryProvider);
      if (scope == null || repository == null) return const [];
      return _diagnosed(
        'finance_occurrences',
        () => repository.occurrences(scope, range),
      );
    }, retry: (_, _) => null);

final financeLedgerProvider = FutureProvider.autoDispose<DebtLedger?>((
  ref,
) async {
  final scope = ref.watch(householdScopeProvider);
  final repository = ref.watch(financeRepositoryProvider);
  if (scope == null || repository == null) return null;
  return _diagnosed('finance_debt_ledger', () => repository.ledger(scope));
}, retry: (_, _) => null);

final expenseCategoriesProvider = FutureProvider.autoDispose<List<String>>((
  ref,
) async {
  final scope = ref.watch(householdScopeProvider);
  final repository = ref.watch(financeRepositoryProvider);
  if (scope == null || repository == null) return const [];
  return _diagnosed('expense_categories', () => repository.categories(scope));
}, retry: (_, _) => null);

final debtsIntroHiddenProvider = FutureProvider.autoDispose<bool>((ref) async {
  final scope = ref.watch(householdScopeProvider);
  final repository = ref.watch(financeRepositoryProvider);
  if (scope == null || repository == null) return true;
  return _diagnosed(
    'profiles.finance_debts_intro_hidden',
    () => repository.introHidden(scope),
  );
}, retry: (_, _) => null);

/// Refreshes every shared finance result after a write or a Broadcast event.
void invalidateFinance(Ref ref) {
  ref
    ..invalidate(financeOverviewProvider)
    ..invalidate(financeOccurrencesProvider)
    ..invalidate(financeLedgerProvider)
    ..invalidate(expenseCategoriesProvider);
}

/// Same as [invalidateFinance] from a widget.
void invalidateFinanceFrom(WidgetRef ref) {
  ref
    ..invalidate(financeOverviewProvider)
    ..invalidate(financeOccurrencesProvider)
    ..invalidate(financeLedgerProvider)
    ..invalidate(expenseCategoriesProvider);
}

/// Error categories. The UI maps them to its existing localized messages;
/// [financeDiagnostic] reports them in debug builds.
enum FinanceError {
  invalid,
  duplicate,
  overpayment,

  /// Signed in, but row-level security or a membership check refused.
  denied,

  /// The session is missing, expired or rejected.
  auth,

  /// The backend lacks a Finance function, table or column: the database is
  /// behind the app's migrations (PostgREST schema cache miss or undefined
  /// object).
  missingBackend,

  /// The backend answered with a shape the app cannot decode.
  invalidResponse,
  network,
  unknown,
}

/// PostgREST and PostgreSQL codes for a function, table or column that does
/// not exist in the connected database.
const _missingBackendCodes = {
  'PGRST202', // function not in the schema cache
  'PGRST204', // column not in the schema cache
  'PGRST205', // table not in the schema cache
  '42883', // undefined_function
  '42P01', // undefined_table
  '42703', // undefined_column
};

/// The database or PostgREST code of [error]. Some failures (for example a
/// `maybeSingle` read of an undefined column) arrive with the HTTP status as
/// the code and the PostgREST error body as the message; the inner code is
/// used then.
String postgrestCode(PostgrestException error) {
  final code = error.code ?? '';
  if (RegExp(r'^\d{3}$').hasMatch(code) && error.message.startsWith('{')) {
    try {
      final body = jsonDecode(error.message);
      if (body is Map && body['code'] is String) return body['code'] as String;
    } on FormatException {
      // Not a PostgREST body; keep the HTTP status.
    }
  }
  return code;
}

FinanceError financeError(Object error) {
  if (error is PostgrestException) {
    if (error.message.contains('exceeds the outstanding')) {
      return FinanceError.overpayment;
    }
    final code = postgrestCode(error);
    if (_missingBackendCodes.contains(code)) return FinanceError.missingBackend;
    if (code.startsWith('PGRST3') || code == '401') return FinanceError.auth;
    return switch (code) {
      '23505' => FinanceError.duplicate,
      '23514' || '22023' || '23502' || '22P02' => FinanceError.invalid,
      '42501' => FinanceError.denied,
      _ => FinanceError.unknown,
    };
  }
  if (error is AuthException) return FinanceError.auth;
  if (error is TypeError || error is FormatException) {
    return FinanceError.invalidResponse;
  }
  final text = '$error';
  if (text.contains('SocketException') ||
      text.contains('ClientException') ||
      text.contains('TimeoutException')) {
    return FinanceError.network;
  }
  return FinanceError.unknown;
}

final _secretPattern = RegExp(
  r'(eyJ[\w-]+\.[\w-]+\.[\w-]+)|(sb_(publishable|secret)_[\w-]+)|'
  r'(Bearer\s+\S+)',
);

/// One sanitized line describing [error] for debug logs: category, code and
/// a shortened message with anything resembling a token removed. Never shown
/// to users.
String financeDiagnostic(Object error) {
  final category = financeError(error).name;
  final String detail;
  if (error is PostgrestException) {
    detail = 'code=${postgrestCode(error)} message=${error.message}';
  } else if (error is AuthException) {
    detail = 'status=${error.statusCode} code=${error.code}';
  } else {
    detail = '${error.runtimeType}: $error';
  }
  final line = '$category ${detail.replaceAll(_secretPattern, '<redacted>')}';
  return line.length > 300 ? '${line.substring(0, 300)}…' : line;
}

/// Runs a Finance read and, in debug builds, logs a sanitized diagnostic
/// when it fails. The error is rethrown unchanged so the UI keeps its
/// existing load-failure state.
Future<T> _diagnosed<T>(String operation, Future<T> Function() read) async {
  try {
    return await read();
  } catch (error) {
    if (kDebugMode) {
      debugPrint('[finance] $operation failed: ${financeDiagnostic(error)}');
    }
    rethrow;
  }
}
