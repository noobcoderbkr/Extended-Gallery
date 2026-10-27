import 'package:flutter/material.dart';

/// Quiet application chrome; the photograph supplies the color.
abstract final class GalleryStyle {
  static const paper = Color(0xfffaf9f7);
  static const chrome = Color(0xfff4f3f1);
  static const ink = Color(0xff252527);
  static const secondary = Color(0xff68686c);
  static const line = Color(0xffdedddb);
  static const canvas = Color(0xff111112);

  static ThemeData theme({bool dark = false}) {
    final foreground = dark ? const Color(0xfff5f5f7) : ink;
    final background = dark ? const Color(0xff242426) : chrome;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: ink,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: foreground,
          onPrimary: dark ? ink : Colors.white,
          surface: background,
          onSurface: foreground,
          onSurfaceVariant: dark ? const Color(0xffb0b0b5) : secondary,
          outline: dark ? const Color(0xff555559) : line,
          surfaceTint: Colors.transparent,
        );
    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: paper,
      fontFamily: 'Segoe UI',
      fontFamilyFallback: const ['Malgun Gothic'],
      splashFactory: NoSplash.splashFactory,
      hoverColor: foreground.withValues(alpha: .06),
      dividerColor: scheme.outline,
      textTheme: TextTheme(
        bodyMedium: TextStyle(fontSize: 13, color: foreground),
        bodySmall: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      ),
      iconTheme: IconThemeData(size: 20, color: foreground),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(36, 36),
          padding: const EdgeInsets.all(8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          foregroundColor: foreground,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: 'Segoe UI',
            fontFamilyFallback: ['Malgun Gothic'],
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          textStyle: const TextStyle(
            fontFamily: 'Segoe UI',
            fontFamilyFallback: ['Malgun Gothic'],
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark ? background : paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: TextStyle(
          fontFamily: 'Segoe UI',
          fontFamilyFallback: const ['Malgun Gothic'],
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark ? background : paper,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: TextStyle(
          fontFamily: 'Segoe UI',
          fontFamilyFallback: const ['Malgun Gothic'],
          fontSize: 13,
          color: foreground,
        ),
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 550),
        textStyle: TextStyle(
          fontFamily: 'Segoe UI',
          fontFamilyFallback: ['Malgun Gothic'],
          fontSize: 12,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Offset Frame: two original, square photographic frames sharing one axis.
/// Geometry matches assets/brand/logo.svg and scripts/generate_brand.py.
class GalleryMark extends StatelessWidget {
  const GalleryMark({
    super.key,
    this.size = 32,
    this.tile = true,
    this.color = GalleryStyle.ink,
    this.background = GalleryStyle.paper,
    this.plusProgress = 1,
    this.frameProgress = 1,
  });
  final double size;
  final bool tile;
  final Color color;
  final Color background;
  final double plusProgress;
  final double frameProgress;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Extended Gallery',
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _FramePainter(
          tile,
          color,
          background,
          plusProgress,
          frameProgress,
        ),
      ),
    ),
  );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(
    this.tile,
    this.color,
    this.background,
    this.plusProgress,
    this.frameProgress,
  );
  final bool tile;
  final Color color;
  final Color background;
  final double plusProgress;
  final double frameProgress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64, size.height / 64);
    final fill = tile ? GalleryStyle.ink : background;
    final stroke = Paint()
      ..color = tile ? GalleryStyle.paper : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round;
    if (tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 64, 64),
          const Radius.circular(15),
        ),
        Paint()..color = fill,
      );
    }
    final spread = frameProgress.clamp(0.0, 1.0);
    final frontOrigin = 17.5 + 5.5 * spread;
    final backOrigin = 17.5 - 5.5 * spread;
    if (spread > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(backOrigin, backOrigin, 29, 29),
          const Radius.circular(4.5),
        ),
        Paint.from(stroke)..color = stroke.color.withValues(alpha: spread),
      );
    }
    final front = RRect.fromRectAndRadius(
      Rect.fromLTWH(frontOrigin, frontOrigin, 29, 29),
      const Radius.circular(4.5),
    );
    canvas.drawRRect(front.inflate(2), Paint()..color = fill);
    canvas.drawRRect(front, stroke);
    final plus = plusProgress.clamp(0.0, 1.0);
    if (plus > 0) {
      final center = frontOrigin + 14.5;
      canvas.save();
      canvas.translate(center, center);
      final scale = .7 + .3 * plus;
      canvas.scale(scale, scale);
      stroke.strokeCap = StrokeCap.round;
      stroke.color = stroke.color.withValues(alpha: plus);
      canvas.drawLine(const Offset(-5.5, 0), const Offset(5.5, 0), stroke);
      canvas.drawLine(const Offset(0, -5.5), const Offset(0, 5.5), stroke);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      tile != old.tile ||
      color != old.color ||
      background != old.background ||
      plusProgress != old.plusProgress ||
      frameProgress != old.frameProgress;
}

/// One opening sequence: a centered frame, the plus, then the second frame.
class GalleryStartup extends StatefulWidget {
  const GalleryStartup({super.key, required this.onComplete});
  final VoidCallback onComplete;

  @override
  State<GalleryStartup> createState() => _GalleryStartupState();
}

class _GalleryStartupState extends State<GalleryStartup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1000),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });
  bool _started = false;
  bool _finished = false;
  bool _skipScheduled = false;

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onComplete();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (!_skipScheduled) {
        _skipScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _animation.stop();
          _finish();
        });
      }
    } else if (!_started && !_finished) {
      _started = true;
      _animation.forward();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) {
      final time = _animation.value;
      final plus = const Interval(
        .18,
        .43,
        curve: Curves.easeOutCubic,
      ).transform(time);
      final spread = const Interval(
        .40,
        .78,
        curve: Curves.easeOutCubic,
      ).transform(time);
      final fade =
          1 - const Interval(.82, 1, curve: Curves.easeInOut).transform(time);
      final wordmark = const Interval(
        .35,
        .65,
        curve: Curves.easeOut,
      ).transform(time);
      return Opacity(
        opacity: fade,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _finish,
          child: ColoredBox(
            color: GalleryStyle.paper,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GalleryMark(
                    size: 96,
                    tile: false,
                    plusProgress: plus,
                    frameProgress: spread,
                  ),
                  const SizedBox(height: 14),
                  Opacity(
                    opacity: wordmark,
                    child: const Text(
                      'ExtendedGallery',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Segoe UI',
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -.4,
                        color: GalleryStyle.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
