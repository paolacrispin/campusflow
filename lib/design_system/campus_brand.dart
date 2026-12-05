import 'package:flutter/material.dart';

import 'campus_theme.dart';
import 'campus_tokens.dart';

enum CampusLogoVariant { horizontal, square, monochrome, inverted }

/// Concepto de marca. El trazado puede escalar sin cambiar sus proporciones.
class CampusLogo extends StatelessWidget {
  const CampusLogo({
    super.key,
    this.variant = CampusLogoVariant.horizontal,
    this.size = 48,
  });

  final CampusLogoVariant variant;
  final double size;

  @override
  Widget build(BuildContext context) {
    final inverted = variant == CampusLogoVariant.inverted;
    final monochrome = variant == CampusLogoVariant.monochrome;
    final mark = CustomPaint(
      size: Size.square(size),
      painter: _CampusMark(
        background: inverted
            ? CampusColors.lime
            : monochrome
                ? CampusColors.forest
                : CampusColors.emerald,
        cap: inverted ? CampusColors.forest : CampusColors.surface,
        trail: inverted
            ? CampusColors.green
            : monochrome
                ? CampusColors.surface
                : CampusColors.lime,
      ),
    );
    return Semantics(
      image: true,
      label: 'CampusFlow',
      child: ExcludeSemantics(
        child: variant == CampusLogoVariant.square
            ? mark
            : Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: CampusSpace.sm,
                runSpacing: CampusSpace.xs,
                children: [
                  mark,
                  Text.rich(
                    TextSpan(
                      text: 'Campus',
                      children: [
                        TextSpan(
                          text: 'Flow',
                          style: TextStyle(
                            color: inverted
                                ? CampusColors.lime
                                : monochrome
                                    ? CampusColors.forest
                                    : CampusColors.green,
                          ),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      color:
                          inverted ? CampusColors.surface : CampusColors.forest,
                      fontFamily: CampusTheme.headingFont,
                      fontSize: size / 2,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _CampusMark extends CustomPainter {
  const _CampusMark({
    required this.background,
    required this.cap,
    required this.trail,
  });

  final Color background;
  final Color cap;
  final Color trail;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 64, size.height / 64);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 64, 64),
        const Radius.circular(16),
      ),
      Paint()..color = background,
    );
    final capPaint = Paint()..color = cap;
    canvas.drawPath(
      Path()
        ..moveTo(11, 26)
        ..lineTo(32, 15)
        ..lineTo(53, 26)
        ..lineTo(32, 37)
        ..close(),
      capPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(21, 34)
        ..lineTo(32, 40)
        ..lineTo(43, 34)
        ..lineTo(43, 39)
        ..quadraticBezierTo(32, 49, 21, 39)
        ..close(),
      capPaint,
    );
    canvas.drawLine(
      const Offset(50, 27),
      const Offset(50, 36),
      capPaint..strokeWidth = 2,
    );
    canvas.drawPath(
      Path()
        ..moveTo(11, 48)
        ..cubicTo(20, 43, 28, 55, 39, 50)
        ..cubicTo(45, 47, 49, 44, 53, 45),
      Paint()
        ..color = trail
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CampusMark oldDelegate) =>
      background != oldDelegate.background ||
      cap != oldDelegate.cap ||
      trail != oldDelegate.trail;
}
