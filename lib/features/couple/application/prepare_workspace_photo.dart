import 'dart:typed_data';
import 'dart:ui' as ui;

import 'workspace_photo_provider.dart';

/// Keeps the encoded photo within the private storage bucket's size limit.
Future<Uint8List> prepareWorkspacePhoto(Uint8List source) async {
  // Even an uncompressed 320 × 320 RGBA image is under 512 KiB.
  const maxSide = 320;
  final buffer = await ui.ImmutableBuffer.fromUint8List(source);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      if (width <= maxSide && height <= maxSide) {
        return const ui.TargetImageSize();
      }
      return width >= height
          ? const ui.TargetImageSize(width: maxSide)
          : const ui.TargetImageSize(height: maxSide);
    },
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null || png.lengthInBytes > maxWorkspacePhotoBytes) {
        throw const FormatException('Could not encode workspace photo');
      }
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
