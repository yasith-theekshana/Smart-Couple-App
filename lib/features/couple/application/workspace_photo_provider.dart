import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../authentication/application/auth_repository.dart';
import 'supabase_workspace_providers.dart';

const maxWorkspacePhotoBytes = 512 * 1024;

final workspacePhotoClientProvider = Provider<SupabaseClient?>((ref) => null);

final workspacePhotoProvider = FutureProvider.autoDispose<Uint8List?>((
  ref,
) async {
  final client = ref.watch(workspacePhotoClientProvider);
  final workspace = ref.watch(supabaseWorkspaceProvider).asData?.value;
  final uid = ref.watch(
    authSessionProvider.select((state) {
      final session = state.asData?.value;
      return session?.verified == true ? session!.uid : null;
    }),
  );
  if (client == null ||
      workspace == null ||
      uid == null ||
      !workspace.hasMember(uid) ||
      client.auth.currentUser?.id != uid) {
    return null;
  }
  try {
    final response = await client.functions.invoke(
      'workspace-photo',
      method: HttpMethod.get,
      queryParameters: {'workspace': workspace.id},
    );
    return client.auth.currentUser?.id == uid
        ? response.data as Uint8List
        : null;
  } on FunctionException catch (error) {
    if (error.status != 404) rethrow;
  }
  final photo = await client
      .from('workspace_photos')
      .select('photo_base64')
      .eq('couple_id', workspace.id)
      .maybeSingle();
  if (photo == null || client.auth.currentUser?.id != uid) return null;
  return base64Decode(photo['photo_base64'] as String);
}, retry: (_, _) => null);
