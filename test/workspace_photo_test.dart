import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_couple/features/couple/application/prepare_workspace_photo.dart';
import 'package:smart_couple/features/couple/application/workspace_photo_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'large gallery photos fit the upload limit and keep their proportions',
    () async {
      const width = 640;
      const height = 360;
      final random = Random(12);
      final pixels = Uint8List(width * height * 4);
      for (var i = 0; i < pixels.length; i += 4) {
        pixels[i] = random.nextInt(256);
        pixels[i + 1] = random.nextInt(256);
        pixels[i + 2] = random.nextInt(256);
        pixels[i + 3] = 255;
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: width,
        height: height,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      final codec = await descriptor.instantiateCodec();
      final frame = await codec.getNextFrame();
      final data = (await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!;
      frame.image.dispose();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      expect(data.lengthInBytes, greaterThan(maxWorkspacePhotoBytes));

      final result = await prepareWorkspacePhoto(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      expect(result.lengthInBytes, lessThan(maxWorkspacePhotoBytes));
      final resultCodec = await ui.instantiateImageCodec(result);
      final resultFrame = await resultCodec.getNextFrame();
      expect(resultFrame.image.width, 320);
      expect(resultFrame.image.height, 180);
      resultFrame.image.dispose();
      resultCodec.dispose();
    },
  );
}
