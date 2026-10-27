import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:extended_gallery/backend.dart';
import 'package:extended_gallery/gallery_app.dart';
import 'package:extended_gallery/gallery_controller.dart';
import 'package:extended_gallery/window_bridge.dart';

import 'fake_backend.dart';

class SelectionWindow extends WindowBridge {
  SelectionWindow(this.batches);
  final List<List<String>> batches;
  @override
  Future<List<String>> chooseFolders(String title) async => batches.removeAt(0);
}

Future<GalleryController> start(
  WidgetTester tester, {
  required List<List<String>> batches,
  List<String> existing = const [],
  bool english = false,
}) async {
  final backend = FakeBackend()..language = english ? 'en' : 'ko';
  backend.files = const [GalleryFile('photo', 'photo.png')];
  final controller = GalleryController(backend)..setInterval(3600);
  await tester.pumpWidget(
    GalleryApplication(
      controller: controller,
      bridge: SelectionWindow(batches),
      desktopIntegration: false,
    ),
  );
  await tester.pumpAndSettle();
  if (existing.isNotEmpty) {
    await controller.loadFolders(existing);
    await tester.pumpAndSettle();
  }
  return controller;
}

Future<void> open(WidgetTester tester, {bool english = false}) async {
  await tester.tap(
    find.widgetWithText(TextButton, english ? 'Open folders' : '폴더 열기'),
  );
  await tester.pumpAndSettle();
}

Future<void> finish(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('open all combines existing and newly selected folders', (
    tester,
  ) async {
    final controller = await start(
      tester,
      batches: [
        ['D:/new'],
      ],
      existing: ['C:/old'],
    );
    await open(tester);
    await tester.tap(find.text('2개 폴더 열기'));
    await tester.pumpAndSettle();
    expect(controller.folders, ['C:/old', 'D:/new']);
    await finish(tester);
  });

  testWidgets('remove excludes a folder and latest-only action is absent', (
    tester,
  ) async {
    final controller = await start(
      tester,
      batches: [
        ['D:/new-a', 'D:/new-b'],
      ],
      existing: ['C:/old'],
      english: true,
    );
    await open(tester, english: true);
    expect(find.text('Open latest selection only'), findsNothing);
    await tester.tap(find.byTooltip('Remove from list').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open 2 folders'));
    await tester.pumpAndSettle();
    expect(controller.folders, ['D:/new-a', 'D:/new-b']);
    await finish(tester);
  });

  testWidgets(
    'cancel keeps the previous folders and resumes previous playback',
    (tester) async {
      final controller = await start(
        tester,
        batches: [
          ['D:/new'],
        ],
        existing: ['C:/old'],
      );
      controller.togglePlayback();
      final before = (controller.backend as FakeBackend).scans.length;
      await open(tester);
      await tester.tap(find.byTooltip('목록에서 제거').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(controller.folders, ['C:/old']);
      expect(controller.playing, isTrue);
      expect((controller.backend as FakeBackend).scans.length, before);
      await finish(tester);
    },
  );

  testWidgets(
    'cancelling an additional native picker returns to review without opening folders',
    (tester) async {
      final controller = await start(
        tester,
        batches: [
          ['D:/new'],
          [],
        ],
        existing: ['C:/old'],
      );
      await open(tester);
      await tester.tap(find.text('폴더 추가'));
      await tester.pumpAndSettle();
      expect(find.text('2개 폴더 열기'), findsOneWidget);
      expect(controller.folders, ['C:/old']);
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      await finish(tester);
    },
  );

  for (final english in [false, true]) {
    testWidgets('20-folder review fits a 720x480 window, English=$english', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(720, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final folders = List.generate(
        20,
        (i) => 'C:/a very long collection path/$i holiday photos',
      );
      final controller = await start(
        tester,
        batches: [folders],
        english: english,
      );
      await open(tester, english: english);
      expect(find.text(english ? '20 folders' : '20개'), findsOneWidget);
      final add = tester.widget<TextButton>(
        find.widgetWithText(TextButton, english ? 'Add folders' : '폴더 추가'),
      );
      expect(add.onPressed, isNotNull);
      await tester.tap(find.text(english ? 'Open 20 folders' : '20개 폴더 열기'));
      await tester.pumpAndSettle();
      expect(controller.folders, folders);
      await finish(tester);
    });
  }

  testWidgets('more than twenty folders can be combined and opened', (
    tester,
  ) async {
    final old = List.generate(25, (i) => 'C:/old/$i');
    final added = List.generate(30, (i) => 'D:/new/$i');
    final controller = await start(
      tester,
      existing: old,
      batches: [added],
      english: true,
    );
    await open(tester, english: true);
    await tester.tap(find.text('Open 55 folders'));
    await tester.pumpAndSettle();
    expect(controller.folders, [...old, ...added]);
    await finish(tester);
  });

  testWidgets('interval arrows change the value by one second', (tester) async {
    final controller = await start(tester, existing: ['C:/old'], batches: []);
    controller.setInterval(3);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('1초 늘리기'));
    await tester.pumpAndSettle();
    expect(controller.interval, 4);
    await tester.tap(find.byTooltip('1초 줄이기'));
    await tester.pumpAndSettle();
    expect(controller.interval, 3);
    await finish(tester);
  });

  testWidgets(
    'removal survives adding another batch and empty list cannot open',
    (tester) async {
      final controller = await start(
        tester,
        existing: ['C:/old'],
        batches: [
          ['D:/new'],
          ['E:/extra'],
          [],
        ],
      );
      await open(tester);
      await tester.tap(find.byTooltip('목록에서 제거').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('폴더 추가'));
      await tester.pumpAndSettle();
      expect(find.text('2개 폴더 열기'), findsOneWidget);
      await tester.tap(find.byTooltip('목록에서 제거').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('목록에서 제거').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '0개 폴더 열기'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('폴더 추가'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();
      expect(controller.folders, ['C:/old']);
      await finish(tester);
    },
  );

  testWidgets('case and slash variations do not count the same folder twice', (
    tester,
  ) async {
    final controller = await start(
      tester,
      batches: [
        [r'c:\PHOTOS\'],
      ],
      existing: ['C:/Photos'],
    );
    await open(tester);
    expect(find.text('1개 폴더 열기'), findsOneWidget);
    await tester.tap(find.text('1개 폴더 열기'));
    await tester.pumpAndSettle();
    expect(controller.folders, ['C:/Photos']);
    await finish(tester);
  });
}
