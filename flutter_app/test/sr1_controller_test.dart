import 'dart:async';
import 'dart:io';

import 'package:extended_gallery/backend.dart';
import 'package:extended_gallery/gallery_controller.dart';
import 'package:extended_gallery/sr1_controller.dart';
import 'package:extended_gallery/sr1_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

class GateAnalyzer implements ImageTagAnalyzer {
  final calls = <String>[];
  final gates = <String, Completer<List<ImageTag>>>{};

  @override
  Future<List<ImageTag>> analyze(String imagePath) {
    calls.add(imagePath);
    return gates.putIfAbsent(imagePath, Completer<List<ImageTag>>.new).future;
  }
}

Future<void> eventually(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) throw StateError('Timed out');
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  final taggerImage = Platform.environment['GALLERY_TEST_TAGGER_IMAGE'];
  test('WD Tagger reads the image fixture and delivers model tags', () async {
    final tags = await const WdImageTaggerAnalyzer().analyze(taggerImage!);
    expect(
      tags.firstWhere((tag) => tag.name == 'blue sky').score,
      closeTo(.40, .09),
    );
    final result = generateMotionFromTags(tags);
    expect(result.fromModel, isTrue);
    expect(result.contextHints, ['뚜렷한 인물·동작 없음']);
  }, skip: taggerImage == null ? 'Set GALLERY_TEST_TAGGER_IMAGE.' : false);

  test('prompt tags generate dynamic motion and obey explicit fallback', () {
    final mapped = generateMotionFromTags(const [
      ImageTag('standing'),
      ImageTag('rough motion'),
      ImageTag('full_body'),
    ]);
    expect(mapped.motion.energy, '강함');
    expect(mapped.motion.strokeWidth, greaterThan(.9));
    expect(mapped.bpm, greaterThanOrEqualTo(42));
    expect(mapped.poseTags, ['선 자세']);
    expect(mapped.poseTags, isNot(contains('rough motion')));
    expect(
      generateMotionFromTags(const [ImageTag('cowgirl_position')]).poseTags,
      ['카우걸'],
    );
    expect(
      mapped.motion.position(.5, 1, cycle: 1),
      isNot(mapped.motion.position(.5, 1, cycle: 2)),
    );
    expect(
      mapped.motion.periodScale(1, 1),
      isNot(mapped.motion.periodScale(2, 1)),
    );
    expect(Sr1Analysis.fallback.bpm, lessThanOrEqualTo(14));
  });

  test(
    'context changes tempo and range while weak tags have a small effect',
    () {
      const still = [
        ImageTag('lying'),
        ImageTag('closed_eyes'),
        ImageTag('close-up'),
      ];
      final calm = generateMotionFromTags(still, imageKey: 'still');
      final weak = generateMotionFromTags([
        ...still,
        const ImageTag('running', score: .21),
      ], imageKey: 'still');
      final action = generateMotionFromTags(const [
        ImageTag('running'),
        ImageTag('full_body'),
        ImageTag('standing'),
      ], imageKey: 'action');
      expect(calm.contextHints, ['정적인 장면', '클로즈업']);
      expect(action.contextHints, ['역동적 장면', '넓은 구도']);
      expect(action.bpm - calm.bpm, greaterThan(30));
      expect(
        action.motion.strokeWidth - calm.motion.strokeWidth,
        greaterThan(.40),
      );
      expect((weak.bpm - calm.bpm).abs(), lessThanOrEqualTo(1));
      expect(
        action.motion.seed,
        generateMotionFromTags(const [
          ImageTag('standing'),
        ], imageKey: 'action').motion.seed,
      );
      expect(
        action.motion.seed,
        isNot(
          generateMotionFromTags(const [
            ImageTag('standing'),
          ], imageKey: 'other').motion.seed,
        ),
      );
      for (var cycle = 0; cycle < 80; cycle++) {
        expect(
          action.stepDurationMs(cycle, 1, 18, 45),
          inInclusiveRange(15000 / 45, 15000 / 18),
        );
        expect(
          calm.stepDurationMs(cycle, 1, 18, 45),
          inInclusiveRange(15000 / 45, 15000 / 18),
        );
      }
    },
  );

  test('rapid navigation invalidates stale next-image analysis', () async {
    final backend = FakeBackend()
      ..files = const [
        GalleryFile('a', 'a.png'),
        GalleryFile('b', 'b.png'),
        GalleryFile('c', 'c.png'),
      ];
    final gallery = GalleryController(backend);
    final analyzer = GateAnalyzer();
    final sr1 = Sr1Controller(gallery, analyzer: analyzer);
    await gallery.connect();
    await gallery.loadFolders(['photos']);
    await eventually(() => gallery.image != null);
    sr1.setEnabled(true);
    await eventually(() => analyzer.calls.contains('a'));
    expect(sr1.current.fromModel, isFalse);
    analyzer.gates['a']!.complete(const [ImageTag('lying')]);
    await eventually(() => analyzer.calls.contains('b'));
    expect(sr1.current.poseTags, ['누운 자세']);
    gallery.step(1);
    await eventually(() => gallery.displayedPath == 'b');
    expect(sr1.nextPath, 'c');
    expect(sr1.next.fromModel, isFalse);
    analyzer.gates['b']!.complete(const [ImageTag('sitting')]);
    await eventually(() => analyzer.calls.contains('c'));
    expect(sr1.current.poseTags, ['앉은 자세']);
    expect(sr1.next.fromModel, isFalse);
    analyzer.gates['c']!.complete(const [ImageTag('standing')]);
    await eventually(() => sr1.next.fromModel);
    expect(sr1.nextPath, 'c');
    expect(sr1.next.poseTags, ['선 자세']);
    sr1.dispose();
    gallery.dispose();
  });

  test('mock adapter accepts bounded TCode positions', () async {
    final adapter = MockTCodeAdapter();
    await adapter.connect();
    await adapter.sendPosition(5000, 250);
    expect(adapter.sent.single, 'L05000I250');
    await adapter.emergencyStop();
    expect(adapter.connected, isFalse);
  });

  test('automatic motion remains gated until an image is displayed', () async {
    final gallery = GalleryController(FakeBackend());
    final sr1 = Sr1Controller(gallery, analyzer: GateAnalyzer());
    sr1.setEnabled(true);
    expect(sr1.connected, isFalse);
    expect(sr1.galleryReadyForMotion, isFalse);
    expect(sr1.automaticMotionActive, isFalse);
    sr1.dispose();
    gallery.dispose();
  });

  testWidgets('playback resumes SR1 on the same image after pausing', (
    tester,
  ) async {
    final backend = FakeBackend()..files = const [GalleryFile('a', 'a.png')];
    final gallery = GalleryController(backend);
    final adapter = MockTCodeAdapter();
    final sr1 = Sr1Controller(
      gallery,
      analyzer: GateAnalyzer(),
      adapter: adapter,
    );
    await gallery.connect();
    await gallery.loadFolders(['photos']);
    await tester.pump();
    await sr1.connect();
    sr1.setEnabled(true);
    expect(gallery.displayedPath, 'a');
    expect(adapter.sent, isEmpty);
    gallery.setInterval(3600);
    gallery.togglePlayback();
    await tester.pump();
    expect(adapter.sent, isNotEmpty);
    gallery.pause();
    final count = adapter.sent.length;
    await tester.pump(const Duration(seconds: 3));
    expect(adapter.sent, hasLength(count));
    gallery.togglePlayback();
    await tester.pump();
    expect(adapter.sent, hasLength(count + 1));
    sr1.dispose();
    gallery.dispose();
  });

  testWidgets('emergency stop cancels the second range-test step', (
    tester,
  ) async {
    final gallery = GalleryController(FakeBackend());
    final adapter = MockTCodeAdapter();
    final sr1 = Sr1Controller(gallery, adapter: adapter);
    await sr1.connect();
    final test = sr1.testStrokeRange();
    await tester.pump();
    expect(adapter.sent, ['L02000I1000']);
    await sr1.stop();
    await sr1.connect();
    await tester.pump(const Duration(seconds: 4));
    await test;
    expect(adapter.sent, ['L02000I1000']);
    expect(sr1.emergencyStopped, isTrue);
    expect(sr1.testingRange, isFalse);
    sr1.dispose();
    gallery.dispose();
  });

  test('minimum and maximum BPM remain ordered', () {
    final gallery = GalleryController(FakeBackend());
    final sr1 = Sr1Controller(gallery, analyzer: GateAnalyzer());
    sr1.setMinimumBpm(30);
    sr1.setMaximumBpm(20);
    expect(sr1.minimumBpm, 30);
    expect(sr1.maximumBpm, 30);
    sr1.setMinimumBpm(60);
    expect(sr1.minimumBpm, 30);
    sr1.setBpmRange(18, 52);
    expect(sr1.minimumBpm, 18);
    expect(sr1.maximumBpm, 52);
    sr1.dispose();
    gallery.dispose();
  });
}
