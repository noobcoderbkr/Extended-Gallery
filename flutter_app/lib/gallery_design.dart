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
          fontSize: 13,
          color: foreground,
        ),
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 550),
        textStyle: TextStyle(
          fontFamily: 'Segoe UI',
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
  });
  final double size;
  final bool tile;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Extended Gallery',
    image: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _FramePainter(tile, color, background)),
    ),
  );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.tile, this.color, this.background);
  final bool tile;
  final Color color;
  final Color background;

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
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(12, 12, 29, 29),
        const Radius.circular(4.5),
      ),
      stroke,
    );
    final front = RRect.fromRectAndRadius(
      const Rect.fromLTWH(23, 23, 29, 29),
      const Radius.circular(4.5),
    );
    canvas.drawRRect(front.inflate(2), Paint()..color = fill);
    canvas.drawRRect(front, stroke);
    stroke.strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(32, 37.5), const Offset(43, 37.5), stroke);
    canvas.drawLine(const Offset(37.5, 32), const Offset(37.5, 43), stroke);
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      tile != old.tile || color != old.color || background != old.background;
}
