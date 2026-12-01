import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'household_data.dart';
import 'record_editor.dart';

/// Shared production behaviour for the household module screens: opening
/// the record editor, confirmed deletes and serialized repository writes.
/// The logic is unchanged from the previous generic household screen.
mixin HouseholdActions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;

  Future<void> openEditor(
    HouseholdTable table, {
    HouseholdRow? row,
    DateTime? day,
    List<String> categories = const [],
  }) async {
    final scope = ref.read(householdScopeProvider);
    final client = ref.read(householdClientProvider);
    if (scope == null || client == null) return;
    final people =
        ref.read(workspacePeopleProvider).asData?.value ??
        const <WorkspacePerson>[];
    final saved = await showAppSheet<bool>(
      context: context,
      builder: (_) => HouseholdRecordEditor(
        table: table,
        scope: scope,
        row: row,
        day: day ?? DateUtils.dateOnly(DateTime.now()),
        people: people,
        categories: categories,
        repository: HouseholdRepository(client),
      ),
    );
    if (mounted && saved == true) ref.invalidate(householdRowsProvider);
  }

  Future<bool> confirmAction(String message, {String? action}) async {
    final s = context.strings;
    return await showAppDialog<bool>(
          context: context,
          builder: (context) => AppDialog(
            title: action ?? s.householdDelete,
            icon: FontAwesomeIcons.solidTrashCan,
            actions: [
              AppButton(
                s.cancel,
                outlined: true,
                onPressed: () => Navigator.pop(context, false),
              ),
              AppButton(
                action ?? s.householdDelete,
                tone: AppButtonTone.gold,
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
            child: Text(message),
          ),
        ) ??
        false;
  }

  /// Runs one repository write at a time. Returns true only when the write
  /// was confirmed, so callers can keep user input after a failure.
  Future<bool> mutate(
    Future<void> Function(HouseholdRepository, HouseholdScope) action,
  ) async {
    final scope = ref.read(householdScopeProvider);
    final client = ref.read(householdClientProvider);
    if (busy || scope == null || client == null) return false;
    setState(() => busy = true);
    try {
      await action(HouseholdRepository(client), scope);
      if (mounted) ref.invalidate(householdRowsProvider);
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.householdSaveError)),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deleteRecord(HouseholdTable table, String id) async {
    if (await confirmAction(context.strings.householdDeleteConfirm) &&
        mounted) {
      await mutate((repository, scope) => repository.remove(scope, table, id));
    }
  }

  Future<void> setCompleted(HouseholdTable table, String id, bool value) =>
      mutate(
        (repository, scope) =>
            repository.save(scope, table, {'completed': value}, id: id),
      );
}

String personName(Object? id, List<WorkspacePerson> people, String fallback) =>
    people
        .where((person) => person.id == id)
        .map((person) => person.name)
        .firstOrNull ??
    fallback;

/// Inline load failure with retry, in the original card style.
class HouseholdLoadFailure extends StatelessWidget {
  const HouseholdLoadFailure({required this.onRetry, super.key});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: AppCard(
      border: AppColors.goldA(0.2),
      child: Column(
        children: [
          const FaIcon(
            FontAwesomeIcons.triangleExclamation,
            color: AppColors.gold,
            size: 20,
          ),
          const SizedBox(height: 12),
          Text(
            context.strings.householdLoadError,
            textAlign: TextAlign.center,
            style: AppTypography.body(12, AppColors.navy, FontWeight.w600),
          ),
          const SizedBox(height: 12),
          AppButton(context.strings.authRetry, onPressed: onRetry),
        ],
      ),
    ),
  );
}
