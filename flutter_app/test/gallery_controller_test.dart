import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:extended_gallery/backend.dart';
import 'package:extended_gallery/gallery_controller.dart';

import 'fake_backend.dart';

Future<void> waitUntil(bool Function() ready) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!ready()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Timed out waiting for controller');
    }
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  late FakeBackend backend;
  late GalleryController controller;
  setUp(() {
    backend = FakeBackend();
    controller = GalleryController(backend);
  });
  tearDown(() async {
    await controller.close();
    controller.dispose();
  });

  test(
    'rapid navigation discards stale render results and coalesces pending work',
    () async {
      backend.files = const [
        GalleryFile('a', 'a.png'),
        GalleryFile('b', 'b.png'),
        GalleryFile('c', 'c.png'),
      ];
      backend.gates['a'] = Completer<Uint8List>();
      backend.gates['c'] = Completer<Uint8List>();
      await controller.connect();
      await controller.loadFolders(['photos']);
      controller.step(1);
      controller.step(1);
      backend.gates['a']!.complete(Uint8List.fromList([1]));
      await waitUntil(() => backend.calls.contains('c'));
      expect(controller.image, isNull);
      backend.gates['c']!.complete(Uint8List.fromList([3]));
      await waitUntil(() => !controller.busy);
      expect(controller.current!.path, 'c');
      expect(controller.image, orderedEquals([3]));
      expect(backend.calls, ['a', 'c']);
    },
  );

  test('all corrupt images stop playback and reopening allows retry', () async {
    backend.files = const [
      GalleryFile('a', 'a.png'),
      GalleryFile('b', 'b.png'),
    ];
    backend.broken.addAll(['a', 'b']);
    await controller.connect();
    await controller.loadFolders(['photos']);
    controller.togglePlayback();
    await waitUntil(() => !controller.busy);
    expect(controller.problem, 'unreadable');
    expect(controller.failed.length, 2);
    expect(controller.playing, isFalse);
    backend.broken.clear();
    await controller.loadFolders(['photos']);
    await waitUntil(() => !controller.busy);
    expect(controller.image, isNotNull);
    expect(controller.failed, isEmpty);
  });

  test('failed folder replacement preserves the previous selection', () async {
    backend.files = const [GalleryFile('a', 'a.png')];
    await controller.connect();
    await controller.loadFolders(['photos']);
    await waitUntil(() => !controller.busy);
    backend.failScan = true;
    await controller.loadFolders(['missing']);
    await waitUntil(() => !controller.busy);
    expect(controller.folders, ['photos']);
    expect(controller.current!.path, 'a');
    expect(controller.problem, 'folders');
  });

  test(
    'language and shuffle changes preserve the current image and playback',
    () async {
      backend.files = const [
        GalleryFile('a', 'a.png'),
        GalleryFile('b', 'b.png'),
      ];
      await controller.connect();
      await controller.loadFolders(['photos']);
      await waitUntil(() => !controller.busy);
      controller.togglePlayback();
      controller.toggleShuffle();
      await controller.setLanguage('en');
      expect(controller.current!.path, 'a');
      expect(controller.playing, isTrue);
      expect(backend.language, 'en');
    },
  );

  test(
    'worker loss stops playback and reconnect restores authorization',
    () async {
      backend.files = const [GalleryFile('a', 'a.png')];
      await controller.connect();
      await controller.loadFolders(['photos']);
      await waitUntil(() => !controller.busy);
      controller.togglePlayback();
      backend.errorEvents.add(
        const BackendException('worker_exited', 'Stopped'),
      );
      await waitUntil(() => !controller.ready);
      expect(controller.playing, isFalse);
      expect(controller.problem, 'engine');
      await controller.connect();
      await waitUntil(() => !controller.busy);
      expect(controller.ready, isTrue);
      expect(controller.current!.path, 'a');
      expect(backend.starts, 2);
    },
  );
}
