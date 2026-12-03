import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../authentication/application/auth_repository.dart';
import '../../authentication/application/supabase_auth_repository.dart';
import '../../profile/application/supabase_profile_providers.dart';
import '../data/couple_workspace.dart';
import '../data/supabase_workspace_repository.dart';

final supabaseWorkspaceRepositoryProvider =
    Provider<SupabaseWorkspaceRepository>(
      (ref) => throw StateError('Supabase workspace repository is unavailable'),
    );

final supabaseWorkspaceProvider =
    AsyncNotifierProvider.autoDispose<
      SupabaseWorkspaceController,
      CoupleWorkspace?
    >(SupabaseWorkspaceController.new, retry: (_, _) => null);

class SupabaseWorkspaceController extends AsyncNotifier<CoupleWorkspace?> {
  int _generation = 0;

  @override
  FutureOr<CoupleWorkspace?> build() {
    _generation++;
    final session = ref.watch(authSessionProvider).asData?.value;
    final stage = ref.watch(
      supabaseAuthFlowProvider.select((flow) => flow.stage),
    );
    final uid = ref.watch(
      supabaseProfileProvider.select((profile) => profile.asData?.value?.uid),
    );
    if (session?.verified != true ||
        uid != session?.uid ||
        stage != AuthLinkStage.idle) {
      return null;
    }
    return ref.watch(supabaseWorkspaceRepositoryProvider).load(session!);
  }

  Future<void> save(
    String uid,
    CoupleWorkspace? workspace,
    String name,
    String currency, {
    Uint8List? photo,
    void Function()? onOptionalPhotoFailure,
  }) async {
    final session = ref.read(authSessionProvider).asData?.value;
    if (session?.verified != true ||
        session!.uid != uid ||
        ref.read(supabaseAuthFlowProvider).stage != AuthLinkStage.idle) {
      throw StateError('Workspace session changed');
    }
    final generation = _generation;
    final repository = ref.read(supabaseWorkspaceRepositoryProvider);
    bool stillCurrent() =>
        ref.mounted &&
        generation == _generation &&
        ref.read(authSessionProvider).asData?.value?.uid == uid &&
        ref.read(supabaseAuthFlowProvider).stage == AuthLinkStage.idle;
    try {
      final saved = workspace == null
          ? await repository.create(session, name, currency)
          : await repository.update(
              session,
              workspace,
              name,
              currency,
              photo: photo,
            );
      if (stillCurrent() && workspace == null && photo != null) {
        try {
          await repository.savePhoto(session, saved.id, photo);
        } catch (_) {
          if (stillCurrent()) onOptionalPhotoFailure?.call();
        }
      }
      if (stillCurrent()) state = AsyncData(saved);
    } on PostgrestException catch (error) {
      if (workspace == null && error.code == '23505' && stillCurrent()) {
        final existing = await repository.load(session);
        if (existing != null && stillCurrent()) {
          state = AsyncData(existing);
          return;
        }
      }
      rethrow;
    }
  }
}
