import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/design_system.dart';
import '../../authentication/application/auth_repository.dart';
import '../../household/household_data.dart';

const _maxBytes = 512 * 1024;
const _profileQuery = {'scope': 'profile'};

final profilePhotoProvider = FutureProvider.autoDispose<Uint8List?>((
  ref,
) async {
  final client = ref.watch(householdClientProvider);
  final session = ref.watch(authSessionProvider).asData?.value;
  if (client == null ||
      session?.verified != true ||
      client.auth.currentUser?.id != session?.uid) {
    return null;
  }
  try {
    final response = await client.functions.invoke(
      'workspace-photo',
      method: HttpMethod.get,
      queryParameters: _profileQuery,
    );
    return client.auth.currentUser?.id == session!.uid
        ? response.data as Uint8List
        : null;
  } on FunctionException catch (error) {
    if (error.status == 404) return null;
    rethrow;
  }
}, retry: (_, _) => null);

class ProfilePhotoEditor extends ConsumerStatefulWidget {
  const ProfilePhotoEditor({super.key});

  @override
  ConsumerState<ProfilePhotoEditor> createState() => _ProfilePhotoEditorState();
}

class _ProfilePhotoEditorState extends ConsumerState<ProfilePhotoEditor> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _change({required bool remove}) async {
    final client = ref.read(householdClientProvider);
    final userId = client?.auth.currentUser?.id;
    if (_busy || client == null || userId == null) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      if (remove) {
        await client.functions.invoke(
          'workspace-photo',
          method: HttpMethod.delete,
          queryParameters: _profileQuery,
        );
      } else {
        final image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 640,
          maxHeight: 640,
          imageQuality: 80,
          requestFullMetadata: false,
        );
        if (image == null || !mounted) return;
        if (await image.length() > _maxBytes) throw const FormatException();
        final bytes = await image.readAsBytes();
        final type = _imageType(bytes);
        if (bytes.length > _maxBytes || type == null) {
          throw const FormatException();
        }
        if (!mounted) return;
        final strings = context.strings;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(strings.profilePhoto),
            content: Image.memory(
              bytes,
              width: 160,
              height: 160,
              fit: BoxFit.contain,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(strings.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(strings.profileSaveChanges),
              ),
            ],
          ),
        );
        if (confirmed != true || client.auth.currentUser?.id != userId) return;
        await client.functions.invoke(
          'workspace-photo',
          method: HttpMethod.put,
          body: bytes,
          queryParameters: _profileQuery,
        );
      }
      if (mounted) ref.invalidate(profilePhotoProvider);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _imageType(Uint8List bytes) {
    if (bytes.length < 12) return null;
    if (bytes[0] == 255 && bytes[1] == 216 && bytes[2] == 255) {
      return 'image/jpeg';
    }
    final header = String.fromCharCodes(bytes.take(12));
    if (header.startsWith('\u0089PNG\r\n\u001a\n')) return 'image/png';
    if (header.startsWith('RIFF') && header.endsWith('WEBP')) {
      return 'image/webp';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.strings;
    final photo = ref.watch(profilePhotoProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          children: [
            TextButton(
              onPressed: _busy ? null : () => _change(remove: false),
              child: Text(
                photo.asData?.value != null
                    ? strings.choosePhoto
                    : strings.profilePhoto,
              ),
            ),
            if (photo.asData?.value != null)
              TextButton(
                onPressed: _busy ? null : () => _change(remove: true),
                child: Text(strings.removePhoto),
              ),
            if (photo.hasError)
              TextButton(
                onPressed: () => ref.invalidate(profilePhotoProvider),
                child: Text(strings.workspacePhotoLoadRetry),
              ),
          ],
        ),
        if (_busy) const AppLoadingIndicator(),
        if (_failed)
          Semantics(liveRegion: true, child: Text(strings.workspacePhotoError)),
      ],
    );
  }
}
