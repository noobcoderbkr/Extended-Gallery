import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:extended_gallery/backend.dart';

void main() {
  final executable = Platform.environment['GALLERY_TEST_WORKER'];
  test(
    'packaged engine accepts twenty folders and rejects twenty-one',
    () async {
      final root = await Directory.systemTemp.createTemp('gallery-20-');
      addTearDown(() => root.delete(recursive: true));
      final folders = <String>[];
      for (var index = 0; index < 21; index++) {
        final folder = await Directory('${root.path}/$index').create();
        await File('test/fixtures/photo.png').copy('${folder.path}/photo.png');
        folders.add(folder.path);
      }
      final backend = PythonBackend(executable: executable);
      addTearDown(backend.close);
      await backend.start();
      final selected = await backend.scan(folders.take(20).toList());
      expect(selected.folders.length, 20);
      expect(selected.files.length, 20);
      await expectLater(
        backend.scan(folders),
        throwsA(
          isA<BackendException>().having(
            (error) => error.code,
            'code',
            'invalid_argument',
          ),
        ),
      );
      expect(
        await backend.render(selected.files.last.path, 80, 80),
        isNotEmpty,
      );
    },
    skip: executable == null
        ? 'Set GALLERY_TEST_WORKER to the packaged worker.'
        : false,
  );
  test(
    'Dart communicates with the packaged Python worker for a Unicode TIFF path',
    () async {
      final folder = await Directory.systemTemp.createTemp('gallery 한글 ');
      addTearDown(() => folder.delete(recursive: true));
      final photo = await File('test/fixtures/photo.tiff')
          .copy('${folder.path}/사진.tiff');
      final backend = PythonBackend(executable: executable);
      addTearDown(backend.close);
      await backend.start();
      final selected = await backend.scan([folder.path]);
      expect(selected.files.single.name, '사진.tiff');
      final png = await backend.render(photo.path, 80, 80);
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, 80);
      expect(frame.image.height, 40);
      frame.image.dispose();
      codec.dispose();
      final forbidden = await File('test/fixtures/photo.png')
          .copy('${folder.parent.path}/not-selected-${folder.hashCode}.png');
      addTearDown(forbidden.delete);
      await expectLater(
        backend.render(forbidden.path, 80, 80),
        throwsA(
          isA<BackendException>().having(
            (error) => error.code,
            'code',
            'path_not_selected',
          ),
        ),
      );
      await backend.close();
      await expectLater(
        backend.loadLanguage(),
        throwsA(isA<BackendException>()),
      );
    },
    skip: executable == null
        ? 'Set GALLERY_TEST_WORKER to the packaged worker.'
        : false,
  );

  test(
    'worker crash rejects requests and can be restarted without an orphan',
    () async {
      final backend = PythonBackend(executable: executable);
      addTearDown(backend.close);
      await backend.start();
      final lost = backend.errors.first;
      Process.killPid(backend.processId!);
      expect(
        (await lost.timeout(const Duration(seconds: 5))).code,
        'worker_exited',
      );
      await backend.start();
      expect(await backend.loadLanguage(), anyOf('ko', 'en'));
    },
    skip: executable == null
        ? 'Set GALLERY_TEST_WORKER to the packaged worker.'
        : false,
  );
}
