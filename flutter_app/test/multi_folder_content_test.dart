import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:extended_gallery/backend.dart';
import 'package:extended_gallery/gallery_controller.dart';

Future<String> fileIdentity(String path) async {
  final canonical = await File(path).resolveSymbolicLinks();
  final uri = File(canonical).uri.toString();
  return Platform.isWindows ? uri.toLowerCase() : uri;
}

Future<Uint8List> photoBytes(int red, int green) async {
  final pixels = Uint8List(24 * 16 * 4);
  for (var offset = 0; offset < pixels.length; offset += 4) {
    pixels[offset] = red;
    pixels[offset + 1] = green;
    pixels[offset + 2] = 60;
    pixels[offset + 3] = 255;
  }
  final ready = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    24,
    16,
    ui.PixelFormat.rgba8888,
    ready.complete,
  );
  final image = await ready.future;
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  final bytes = Uint8List.fromList(png.buffer.asUint8List());
  image.dispose();
  return bytes;
}

Future<void> waitForPhoto(GalleryController controller) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (controller.busy || controller.image == null) {
    if (!controller.ready || DateTime.now().isAfter(deadline)) {
      fail('Photo did not become ready: ${controller.problem}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final executable = Platform.environment['GALLERY_TEST_WORKER'];
  test(
    'all photos in twenty folders are displayed, including repeated file names',
    () async {
      final root = await Directory.systemTemp.createTemp('gallery-all-photos-');
      addTearDown(() => root.delete(recursive: true));
      final folders = <String>[];
      final expected = <String, (int, int)>{};
      for (var index = 0; index < 20; index++) {
        final folder = await Directory(
          '${root.path}/folder-${index.toString().padLeft(2, '0')}',
        ).create();
        folders.add(folder.path);
        for (var photo = 0; photo < 3; photo++) {
          final file = File('${folder.path}/photo-$photo.png');
          await file.writeAsBytes(await photoBytes(index * 12, photo * 80));
          expected[await fileIdentity(file.path)] = (index * 12, photo * 80);
        }
      }
      final controller = GalleryController(
        PythonBackend(executable: executable),
      );
      addTearDown(controller.close);
      await controller.connect();
      await controller.loadFolders(folders);
      expect(controller.folders.length, 20);
      expect(controller.files.length, 60);
      final visited = <String>{};
      for (var index = 0; index < 60; index++) {
        await waitForPhoto(controller);
        final path = controller.current!.path;
        final codec = await ui.instantiateImageCodec(controller.image!);
        final frame = await codec.getNextFrame();
        final pixels = (await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final identity = await fileIdentity(path);
        expect(
          expected,
          contains(identity),
          reason: 'The scanned photo must match a generated fixture',
        );
        final color = expected[identity]!;
        expect(
          (pixels.getUint8(0), pixels.getUint8(1)),
          color,
          reason: 'The displayed photo must come from its own folder',
        );
        frame.image.dispose();
        codec.dispose();
        visited.add(identity);
        controller.step(1);
      }
      expect(visited, expected.keys.toSet());
      expect(controller.failed, isEmpty);
      await waitForPhoto(controller);
      expect(controller.current!.path, controller.files.first.path);
    },
    skip: executable == null
        ? 'Set GALLERY_TEST_WORKER to the packaged worker.'
        : false,
  );
}
