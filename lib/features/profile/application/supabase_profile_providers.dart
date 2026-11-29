import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../authentication/application/auth_repository.dart';
import '../../authentication/application/supabase_auth_repository.dart';
import '../data/supabase_profile_repository.dart';
import '../data/user_profile.dart';

final supabaseProfileRepositoryProvider = Provider<SupabaseProfileRepository>(
  (ref) => throw StateError('Supabase profile repository is unavailable'),
);

final supabaseProfileProvider =
    AsyncNotifierProvider.autoDispose<SupabaseProfileController, UserProfile?>(
      SupabaseProfileController.new,
      retry: (_, _) => null,
    );

class SupabaseProfileController extends AsyncNotifier<UserProfile?> {
  int _generation = 0;

  @override
  FutureOr<UserProfile?> build() {
    _generation++;
    final session = ref.watch(authSessionProvider).asData?.value;
    final flow = ref.watch(supabaseAuthFlowProvider);
    if (session?.verified != true || flow.stage != AuthLinkStage.idle) {
      return null;
    }
    return ref.watch(supabaseProfileRepositoryProvider).load(session!);
  }

  Future<void> save(
    UserProfile current,
    String username,
    String language,
  ) async {
    final session = ref.read(authSessionProvider).asData?.value;
    final flow = ref.read(supabaseAuthFlowProvider);
    if (session?.verified != true ||
        session!.uid != current.uid ||
        flow.stage != AuthLinkStage.idle) {
      throw StateError('Profile session changed');
    }
    final name = normalizeSupabaseUsername(username);
    if (name == null || !profileLanguages.contains(language)) {
      throw ArgumentError('Invalid username or preferred language');
    }
    final generation = _generation;
    final updated = await ref
        .read(supabaseProfileRepositoryProvider)
        .update(
          session,
          username: name == current.username ? null : name,
          language: language == current.preferredLanguage ? null : language,
        );
    if (ref.mounted &&
        generation == _generation &&
        ref.read(authSessionProvider).asData?.value?.uid == session.uid) {
      state = AsyncData(updated);
    }
  }
}
