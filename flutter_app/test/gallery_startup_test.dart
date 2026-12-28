import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:extended_gallery/gallery_app.dart';
import 'package:extended_gallery/gallery_controller.dart';
import 'package:extended_gallery/gallery_design.dart';

import 'fake_backend.dart';

void main() {
  testWidgets(
    'startup shows frame, then plus, then rear frame and completes once',
    (tester) async {
      var completed = 0;
      Widget build() =>
          MaterialApp(home: GalleryStartup(onComplete: () => completed++));
      await tester.pumpWidget(build());
      GalleryMark mark() =>
          tester.widget<GalleryMark>(find.byType(GalleryMark));
      expect(mark().plusProgress, 0);
      expect(mark().frameProgress, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(mark().plusProgress, greaterThan(0));
      expect(mark().frameProgress, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(mark().plusProgress, 1);
      expect(mark().frameProgress, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(completed, 1);
      await tester.pumpWidget(build());
      await tester.pumpAndSettle();
      expect(completed, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion skips the startup delay', (tester) async {
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: GalleryStartup(onComplete: () => completed++),
      ),
    );
    await tester.pump();
    expect(completed, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'startup can be dismissed and does not replay on language changes',
    (tester) async {
      final controller = GalleryController(FakeBackend());
      await tester.pumpWidget(
        GalleryApplication(controller: controller, desktopIntegration: false),
      );
      expect(find.byType(GalleryStartup), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(GalleryStartup), findsNothing);
      await controller.setLanguage('en');
      await tester.pumpAndSettle();
      expect(find.byType(GalleryStartup), findsNothing);
      expect(find.text('Open your photos'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
