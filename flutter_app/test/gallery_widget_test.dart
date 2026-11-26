import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:extended_gallery/backend.dart';
import 'package:extended_gallery/gallery_app.dart';
import 'package:extended_gallery/gallery_controller.dart';
import 'package:extended_gallery/window_bridge.dart';

import 'fake_backend.dart';

class FolderTestWindow extends WindowBridge {
  FolderTestWindow(this.selections);
  final List<List<String>> selections;
  @override
  Future<List<String>> chooseFolders(String title) async =>
      selections.removeAt(0);
}

void main() {
  testWidgets('SR1 panel starts off and keeps emergency stop visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = GalleryController(FakeBackend());
    await tester.pumpWidget(
      GalleryApplication(controller: controller, desktopIntegration: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('더 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SR1 자동 제어'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    final stop = find.widgetWithText(FilledButton, '비상정지');
    final initialPosition = tester.getCenter(stop);
    await tester.drag(find.byType(ListView), const Offset(0, -750));
    await tester.pumpAndSettle();
    expect(tester.getCenter(stop), initialPosition);
    await tester.tap(stop);
    await tester.pumpAndSettle();
    expect(find.text('안전 확인 후 수동 재개'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('fullscreen chrome hides without moving or resizing the photo', (
    tester,
  ) async {
    final backend = FakeBackend();
    backend.files = const [GalleryFile('a', 'photo.png')];
    final controller = GalleryController(backend);
    await tester.pumpWidget(
      GalleryApplication(controller: controller, desktopIntegration: false),
    );
    await tester.pumpAndSettle();
    await controller.loadFolders(['photos']);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    final before = tester.getRect(find.byType(Image));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Image)), before);
    for (final name in ['fullscreen-header', 'fullscreen-footer']) {
      expect(
        tester.widget<AnimatedOpacity>(find.byKey(ValueKey(name))).opacity,
        0,
      );
    }
    expect(tester.takeException(), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('fullscreen-header')),
          )
          .opacity,
      1,
    );
    expect(tester.getRect(find.byType(Image)), before);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('폴더 열기'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  testWidgets('folders from different locations can be combined', (
    tester,
  ) async {
    final backend = FakeBackend();
    final controller = GalleryController(backend);
    final bridge = FolderTestWindow([
      ['C:/photos'],
      ['D:/travel'],
    ]);
    await tester.pumpWidget(
      GalleryApplication(
        controller: controller,
        bridge: bridge,
        desktopIntegration: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '폴더 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('폴더 추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2개 폴더 열기'));
    await tester.pumpAndSettle();
    expect(controller.folders, ['C:/photos', 'D:/travel']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  testWidgets(
    'both languages fit a narrow window and editing does not navigate',
    (tester) async {
      tester.view.physicalSize = const Size(720, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = FakeBackend();
      backend.files = const [
        GalleryFile('a', 'photo.png'),
        GalleryFile('b', 'next.png'),
      ];
      final controller = GalleryController(backend);
      await tester.pumpWidget(
        GalleryApplication(controller: controller, desktopIntegration: false),
      );
      await tester.pumpAndSettle();
      expect(find.text('사진을 열어보세요'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await controller.setLanguage('en');
      await tester.pumpAndSettle();
      expect(find.text('Open your photos'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await controller.loadFolders(['photos']);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.enterText(find.byType(TextField), '2.5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(controller.current!.path, 'a');
      expect(controller.interval, 2.5);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(controller.current!.path, 'b');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
