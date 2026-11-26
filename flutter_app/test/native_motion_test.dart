import 'dart:io';

import 'package:extended_gallery/native_motion.dart';
import 'package:extended_gallery/sr1_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final path = Platform.environment['GALLERY_TEST_MOTION_DLL'];
  test(
    'packaged Rust waveform matches the Dart fallback',
    () {
      final native = NativeMotion.tryOpen(path!)!;
      expect(NativeMotion.instance, isNull);
      final profiles = [
        Sr1Analysis.fallback.motion,
        generateMotionFromTags(const [
          ImageTag('standing'),
          ImageTag('running'),
        ]).motion,
        generateMotionFromTags(const [
          ImageTag('lying'),
          ImageTag('face focus'),
        ]).motion,
      ];
      for (final motion in profiles) {
        for (final scale in [0.0, .55, 1.0]) {
          for (var cycle = 0; cycle < 16; cycle++) {
            expect(
              native.periodScale(
                motion.seed,
                cycle,
                motion.periodVariation,
                scale,
              ),
              closeTo(motion.periodScale(cycle, scale), 1e-10),
            );
            for (var index = 0; index <= 16; index++) {
              final phase = index / 16;
              expect(
                native.position(
                  motion.seed,
                  cycle,
                  phase,
                  scale,
                  motion.irregularity,
                  motion.riseRatio,
                  motion.strokeWidth,
                  motion.center,
                  motion.peakVariation,
                ),
                closeTo(motion.position(phase, scale, cycle: cycle), 1e-10),
              );
            }
          }
        }
      }
    },
    skip: path == null
        ? 'Set GALLERY_TEST_MOTION_DLL to the packaged DLL.'
        : false,
  );
}
