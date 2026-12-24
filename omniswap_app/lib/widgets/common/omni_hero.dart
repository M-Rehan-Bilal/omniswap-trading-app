// lib/widgets/common/omni_hero.dart
import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// How far the bottom edge of every header dips. The sides sit this far above
/// the centre. It equals the standard screen padding, so content that starts
/// under the header clears the dip exactly.
const double kHeaderCurveDepth = AppSpacing.lg;

/// The outline of a header: full width, with the bottom edge curved. The
/// centre reaches the bottom of the box, and the sides rise by [depth].
Path omniHeaderPath(Size size, {double depth = kHeaderCurveDepth}) {
  final w = size.width;
  final h = size.height;
  return Path()
    ..moveTo(0, 0)
    ..lineTo(w, 0)
    ..lineTo(w, h - depth)
  // The control point sits below the box, so the curve's midpoint is at h.
    ..quadraticBezierTo(w / 2, h + depth, 0, h - depth)
    ..close();
}

/// Paints the shared hero background: a two-colour gradient with soft glows.
/// The app bar and the hero cards both use it, so the look lives in one place.
///
/// With [curveDepth] above zero the shape is the curved header. Otherwise it
/// is a plain rectangle, and the parent clips the corners.
class OmniHeroPainter extends CustomPainter {
  const OmniHeroPainter({
    required this.gradient,
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
    this.curveDepth = 0,
    this.glowTop,
    this.glowBottom,
    this.drawShadow = false,
  });

  final List<Color> gradient;
  final AlignmentGeometry begin;
  final AlignmentGeometry end;

  /// Above zero draws the curved header shape.
  final double curveDepth;

  /// Soft glow at the top-right.
  final Color? glowTop;

  /// Soft glow at the bottom-left.
  final Color? glowBottom;

  /// Draws a soft shadow under the shape. Used by the app bar.
  final bool drawShadow;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = curveDepth > 0
        ? omniHeaderPath(size, depth: curveDepth)
        : (Path()..addRect(rect));

    if (drawShadow) {
      canvas.drawShadow(shape, Colors.black.withValues(alpha: 0.35), 6, false);
    }

    canvas.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: begin,
          end: end,
          colors: gradient,
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipPath(shape);
    final top = glowTop;
    if (top != null) {
      _glow(
        canvas,
        Offset(size.width * 0.9, -size.height * 0.15),
        size.width * 0.5,
        top,
      );
    }
    final bottom = glowBottom;
    if (bottom != null) {
      _glow(
        canvas,
        Offset(-size.width * 0.05, size.height * 1.05),
        size.width * 0.45,
        bottom,
      );
    }
    canvas.restore();
  }

  static void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant OmniHeroPainter old) =>
      old.curveDepth != curveDepth ||
          old.begin != begin ||
          old.end != end ||
          old.drawShadow != drawShadow ||
          old.glowTop != glowTop ||
          old.glowBottom != glowBottom ||
          old.gradient.first != gradient.first ||
          old.gradient.last != gradient.last;
}

/// A rounded hero surface with the shared gradient and glows. Put the content
/// inside [child]. Used by the YOUR TRADING card and the Create a post card.
class OmniHeroBackground extends StatelessWidget {
  const OmniHeroBackground({
    super.key,
    required this.child,
    this.radius = AppRadius.xl,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final colors = context.colors;
    final onHero = semantic.onMedia;
    final corners = BorderRadius.circular(radius);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: semantic.heroEnd.withValues(alpha: 0.30),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: CustomPaint(
          painter: OmniHeroPainter(
            gradient: [semantic.heroStart, semantic.heroEnd],
            glowTop: onHero.withValues(alpha: 0.10),
            glowBottom: colors.secondary.withValues(alpha: 0.18),
          ),
          child: child,
        ),
      ),
    );
  }
}