import 'dart:ffi';
import 'dart:io';

typedef _PositionNative = Double Function(
  Int64,
  Int64,
  Double,
  Double,
  Double,
  Double,
  Double,
  Double,
  Double,
);
typedef MotionPosition = double Function(
  int,
  int,
  double,
  double,
  double,
  double,
  double,
  double,
  double,
);

final class NativeMotion {
  NativeMotion._(DynamicLibrary library)
    : position = library.lookupFunction<_PositionNative, MotionPosition>(
        'gallery_position',
      ),
      periodScale = library
          .lookupFunction<
            Double Function(Int64, Int64, Double, Double),
            double Function(int, int, double, double)
          >('gallery_period_scale');

  static final NativeMotion? instance = _load();

  static NativeMotion? _load() {
    if (!Platform.isWindows) return null;
    final executable = File(Platform.resolvedExecutable);
    return tryOpen('${executable.parent.path}\\gallery_motion.dll');
  }

  static NativeMotion? tryOpen(String path) {
    try {
      final library = DynamicLibrary.open(path);
      final version = library.lookupFunction<Uint32 Function(), int Function()>(
        'gallery_motion_abi',
      );
      return version() == 1 ? NativeMotion._(library) : null;
    } on ArgumentError {
      return null;
    }
  }

  final MotionPosition position;
  final double Function(int, int, double, double) periodScale;
}
