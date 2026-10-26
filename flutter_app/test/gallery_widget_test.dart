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
    await tester.tap(find.text('폴더 열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('폴더 추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 폴더로 열기'));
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
      expect(find.text('사진을 모아, 편하게 감상하세요'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await controller.setLanguage('en');
      await tester.pumpAndSettle();
      expect(find.text('Make room for your photos'), findsOneWidget);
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
