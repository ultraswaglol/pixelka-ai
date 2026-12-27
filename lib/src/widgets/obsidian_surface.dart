import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

enum ObsidianVariant {
  neutral,
  accent,
  profile,
  pill,
  stepPill,
  success,
  error,
}

class ObsidianColors {
  static const primary = Color(0xFF7C4DFF);
  static const primaryDeep = Color(0xFF651FFF);
  static const primaryGradTop = Color(0xFF8B5CF6);
  static const primaryGradBottom = Color(0xFF6D28D9);
  static const lavender = Color(0xFFA78BFA);
  static const tealDark = Color(0xFF03DAC6);
  static const tealLight = Color(0xFF00BFA5);
  static const emeraldDark = Color(0xFF34D399);
  static const emeraldLight = Color(0xFF059669);

  static const lightSoftBg = Color(0xFFF9F9FC);
  static const lightChatBg = Color(0xFFFFFFFF);
}

class _EllipticalGlowSpec {
  final double cxFactor;
  final double rxFactor;
  final double ryFactor;
  final double minRy;
  final double maxRy;
  final List<Color> colors;
  final List<double> stops;

  const _EllipticalGlowSpec({
    required this.cxFactor,
    required this.rxFactor,
    required this.ryFactor,
    required this.minRy,
    required this.maxRy,
    required this.colors,
    required this.stops,
  });
}

/// Pure AMOLED (#000000) Obsidian Rim card in dark mode,
/// and crisp Pearl Rim (#FFFFFF) card in light mode.
/// Uses a true elliptical radial gradient shader to match CSS radial-gradient
/// smoothly across any aspect ratio without circular spotlight artifacts.
class ObsidianSurface extends StatelessWidget {
  final Widget child;
  final ObsidianVariant variant;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Alignment glowAlignment;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  final double? strokeWidth;
  final double opacity;

  const ObsidianSurface({
    super.key,
    required this.child,
    this.variant = ObsidianVariant.neutral,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding,
    this.margin,
    this.glowAlignment = const Alignment(-0.7, -1.0),
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.strokeWidth,
    this.opacity = 1.0,
  });

  LinearGradient _borderGradient(bool isDark) {
    if (isDark) {
      switch (variant) {
        case ObsidianVariant.neutral:
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.45, 1.0],
            colors: [
              Color(0x4AFFFFFF), // 29%
              Color(0x1CFFFFFF), // 11%
              Color(0x0AFFFFFF), // 4%
            ],
          );
        case ObsidianVariant.accent:
          return const LinearGradient(
            begin: Alignment(-0.9, -1.0),
            end: Alignment(0.9, 1.0),
            stops: [0.0, 0.55, 1.0],
            colors: [
              Color(0xDBA78BFA), // 86%
              Color(0x5E7C4DFF), // 37%
              Color(0x3B03DAC6), // 23%
            ],
          );
        case ObsidianVariant.profile:
          return const LinearGradient(
            begin: Alignment(-0.9, -1.0),
            end: Alignment(0.9, 1.0),
            stops: [0.0, 0.45, 1.0],
            colors: [
              Color(0xA3A78BFA), // 64%
              Color(0x28FFFFFF), // 16%
              Color(0x4003DAC6), // 25%
            ],
          );
        case ObsidianVariant.pill:
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x45FFFFFF), // 27%
              Color(0x4A7C4DFF), // 29%
            ],
          );
        case ObsidianVariant.stepPill:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.8, 1.0),
            colors: [
              Color(0x82A78BFA), // 51%
              Color(0x1FFFFFFF), // 12%
            ],
          );
        case ObsidianVariant.success:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.9, 1.0),
            colors: [
              Color(0xAD34D399), // 68%
              Color(0x1AFFFFFF), // 10%
            ],
          );
        case ObsidianVariant.error:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.9, 1.0),
            colors: [
              Color(0xB3EF9A9A), // 70%
              Color(0x1AFFFFFF), // 10%
            ],
          );
      }
    } else {
      switch (variant) {
        case ObsidianVariant.neutral:
          return const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x2618182A), // 15%
              Color(0x1418182A), // 8%
            ],
          );
        case ObsidianVariant.accent:
          return const LinearGradient(
            begin: Alignment(-0.9, -1.0),
            end: Alignment(0.9, 1.0),
            stops: [0.0, 0.55, 1.0],
            colors: [
              Color(0xD17C4DFF), // 82%
              Color(0x5C7C4DFF), // 36%
              Color(0x6B00BFA5), // 42%
            ],
          );
        case ObsidianVariant.profile:
          return const LinearGradient(
            begin: Alignment(-0.9, -1.0),
            end: Alignment(0.9, 1.0),
            stops: [0.0, 0.48, 1.0],
            colors: [
              Color(0x9E7C4DFF), // 62%
              Color(0x1F18182A), // 12%
              Color(0x6B00BFA5), // 42%
            ],
          );
        case ObsidianVariant.pill:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.9, 1.0),
            stops: [0.0, 0.65, 1.0],
            colors: [
              Color(0x737C4DFF), // 45%
              Color(0x2418182A), // 14%
              Color(0x4700BFA5), // 28%
            ],
          );
        case ObsidianVariant.stepPill:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.8, 1.0),
            colors: [
              Color(0x6B7C4DFF), // 42%
              Color(0x1F18182A), // 12%
            ],
          );
        case ObsidianVariant.success:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.9, 1.0),
            colors: [
              Color(0xA610B981), // 65%
              Color(0x1A18182A), // 10%
            ],
          );
        case ObsidianVariant.error:
          return const LinearGradient(
            begin: Alignment(-0.8, -1.0),
            end: Alignment(0.9, 1.0),
            colors: [
              Color(0xA6EF4444), // 65%
              Color(0x1A18182A), // 10%
            ],
          );
      }
    }
  }

  _EllipticalGlowSpec? _glowSpec(bool isDark) {
    final cxFromAlign = (glowAlignment.x * 0.5 + 0.5).clamp(0.08, 0.92);

    if (isDark) {
      switch (variant) {
        case ObsidianVariant.neutral:
          return const _EllipticalGlowSpec(
            cxFactor: 0.5,
            rxFactor: 0.95,
            ryFactor: 0.72,
            minRy: 24,
            maxRy: 68,
            colors: [
              Color(0x09FFFFFF), // ~3.5% subtle top sheen
              Color(0x04FFFFFF),
              Color(0x01FFFFFF),
              Color(0x00000000),
            ],
            stops: [0.0, 0.36, 0.72, 1.0],
          );
        case ObsidianVariant.accent:
          return _EllipticalGlowSpec(
            cxFactor: cxFromAlign,
            rxFactor: 0.85,
            ryFactor: 0.92,
            minRy: 44,
            maxRy: 118,
            colors: const [
              Color(0x247C4DFF), // ~14% smooth violet
              Color(0x107C4DFF),
              Color(0x047C4DFF),
              Color(0x00000000),
            ],
            stops: const [0.0, 0.36, 0.72, 1.0],
          );
        case ObsidianVariant.profile:
          return const _EllipticalGlowSpec(
            cxFactor: 0.16,
            rxFactor: 0.78,
            ryFactor: 0.34,
            minRy: 68,
            maxRy: 145,
            colors: [
              Color(0x1A7C4DFF), // ~10% soft header kiss
              Color(0x0B7C4DFF),
              Color(0x037C4DFF),
              Color(0x00000000),
            ],
            stops: [0.0, 0.36, 0.72, 1.0],
          );
        case ObsidianVariant.pill:
          return const _EllipticalGlowSpec(
            cxFactor: 0.5,
            rxFactor: 0.88,
            ryFactor: 0.98,
            minRy: 28,
            maxRy: 58,
            colors: [
              Color(0x157C4DFF), // ~8% full-width glass sheen
              Color(0x087C4DFF),
              Color(0x027C4DFF),
              Color(0x00000000),
            ],
            stops: [0.0, 0.38, 0.74, 1.0],
          );
        case ObsidianVariant.stepPill:
          return const _EllipticalGlowSpec(
            cxFactor: 0.28,
            rxFactor: 0.82,
            ryFactor: 0.95,
            minRy: 22,
            maxRy: 56,
            colors: [
              Color(0x177C4DFF),
              Color(0x097C4DFF),
              Color(0x027C4DFF),
              Color(0x00000000),
            ],
            stops: [0.0, 0.38, 0.74, 1.0],
          );
        case ObsidianVariant.success:
          return _EllipticalGlowSpec(
            cxFactor: cxFromAlign,
            rxFactor: 0.82,
            ryFactor: 0.86,
            minRy: 44,
            maxRy: 108,
            colors: const [
              Color(0x1C34D399),
              Color(0x0B34D399),
              Color(0x0334D399),
              Color(0x00000000),
            ],
            stops: const [0.0, 0.36, 0.72, 1.0],
          );
        case ObsidianVariant.error:
          return _EllipticalGlowSpec(
            cxFactor: cxFromAlign,
            rxFactor: 0.82,
            ryFactor: 0.86,
            minRy: 44,
            maxRy: 108,
            colors: const [
              Color(0x1FEF5350),
              Color(0x0CEF5350),
              Color(0x03EF5350),
              Color(0x00000000),
            ],
            stops: const [0.0, 0.36, 0.72, 1.0],
          );
      }
    } else {
      switch (variant) {
        case ObsidianVariant.neutral:
        case ObsidianVariant.pill:
          return null;
        case ObsidianVariant.accent:
          return _EllipticalGlowSpec(
            cxFactor: cxFromAlign,
            rxFactor: 0.85,
            ryFactor: 0.92,
            minRy: 44,
            maxRy: 118,
            colors: const [
              Color(0x147C4DFF),
              Color(0x087C4DFF),
              Color(0x027C4DFF),
              Color(0x00FFFFFF),
            ],
            stops: const [0.0, 0.36, 0.72, 1.0],
          );
        case ObsidianVariant.profile:
          return const _EllipticalGlowSpec(
            cxFactor: 0.16,
            rxFactor: 0.78,
            ryFactor: 0.34,
            minRy: 68,
            maxRy: 145,
            colors: [
              Color(0x0E7C4DFF),
              Color(0x067C4DFF),
              Color(0x017C4DFF),
              Color(0x00FFFFFF),
            ],
            stops: [0.0, 0.36, 0.72, 1.0],
          );
        case ObsidianVariant.stepPill:
          return const _EllipticalGlowSpec(
            cxFactor: 0.28,
            rxFactor: 0.82,
            ryFactor: 0.95,
            minRy: 22,
            maxRy: 56,
            colors: [
              Color(0x0F7C4DFF),
              Color(0x057C4DFF),
              Color(0x00FFFFFF),
            ],
            stops: [0.0, 0.48, 1.0],
          );
        case ObsidianVariant.success:
          return _EllipticalGlowSpec(
            cxFactor: cxFromAlign,
            rxFactor: 0.82,
            ryFactor: 0.86,
            minRy: 44,
            maxRy: 108,
            colors: const [
              Color(0x1410B981),
              Color(0x0710B981),
              Color(0x00FFFFFF),
            ],
            stops: const [0.0, 0.45, 1.0],
          );
        case ObsidianVariant.error:
          return _EllipticalGlowSpec(
            cxFactor: cxFromAlign,
            rxFactor: 0.82,
            ryFactor: 0.86,
            minRy: 44,
            maxRy: 108,
            colors: const [
              Color(0x12EF4444),
              Color(0x06EF4444),
              Color(0x00FFFFFF),
            ],
            stops: const [0.0, 0.45, 1.0],
          );
      }
    }
  }

  List<BoxShadow>? _shadows(bool isDark) {
    if (isDark) return null;
    switch (variant) {
      case ObsidianVariant.accent:
        return const [
          BoxShadow(
            color: Color(0x147C4DFF),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ];
      case ObsidianVariant.profile:
        return const [
          BoxShadow(
            color: Color(0x0C18182A),
            blurRadius: 18,
            offset: Offset(0, 4),
          ),
        ];
      case ObsidianVariant.pill:
        return const [
          BoxShadow(
            color: Color(0x0F18182A),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ];
      case ObsidianVariant.stepPill:
        return null;
      case ObsidianVariant.neutral:
      case ObsidianVariant.success:
      case ObsidianVariant.error:
        return const [
          BoxShadow(
            color: Color(0x0918182A),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    final effectiveStroke = strokeWidth ?? (isDark ? 0.85 : 1.0);

    Widget inner =
        padding != null ? Padding(padding: padding!, child: child) : child;

    if (onTap != null || onLongPress != null || onSecondaryTap != null) {
      inner = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onTap,
          onLongPress: onLongPress,
          onSecondaryTap: onSecondaryTap,
          child: inner,
        ),
      );
    }

    Widget surface = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: baseColor,
        borderRadius: borderRadius,
        boxShadow: _shadows(isDark),
      ),
      child: CustomPaint(
        painter: _EllipticalGlowPainter(
          borderRadius: borderRadius,
          spec: _glowSpec(isDark),
        ),
        foregroundPainter: _GradientBorderPainter(
          borderRadius: borderRadius,
          strokeWidth: effectiveStroke,
          gradient: _borderGradient(isDark),
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: inner,
        ),
      ),
    );

    if (opacity < 1.0) {
      surface = Opacity(opacity: opacity, child: surface);
    }
    return surface;
  }
}

class _EllipticalGlowPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final _EllipticalGlowSpec? spec;

  const _EllipticalGlowPainter({
    required this.borderRadius,
    required this.spec,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = spec;
    if (s == null || size.isEmpty) return;

    final rect = Offset.zero & size;
    final rrect = borderRadius.toRRect(rect);

    final cx = size.width * s.cxFactor;
    final rx = (size.width * s.rxFactor).clamp(1.0, double.infinity);
    final ry = (size.height * s.ryFactor).clamp(s.minRy, s.maxRy);
    final scaleY = (ry / rx).clamp(0.05, 20.0);

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.translate(cx, 0);
    canvas.scale(1.0, scaleY);

    final paint = Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        rx,
        s.colors,
        s.stops,
      );

    canvas.drawRect(
      Rect.fromLTRB(
        -cx,
        0,
        size.width - cx,
        size.height / scaleY,
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EllipticalGlowPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius || oldDelegate.spec != spec;
  }
}

class _GradientBorderPainter extends CustomPainter {
  final BorderRadius borderRadius;
  final double strokeWidth;
  final Gradient gradient;

  const _GradientBorderPainter({
    required this.borderRadius,
    required this.strokeWidth,
    required this.gradient,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final inset = strokeWidth / 2;
    final rrect = borderRadius.toRRect(rect).deflate(inset);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = gradient.createShader(rect);

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GradientBorderPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.gradient != gradient;
  }
}

/// Frameless Seamless Bot Response container (Hybrid D × B):
/// No outer box — opens with a razor-thin top gradient light-beam and a soft
/// elliptical ambient glow dissolving smoothly into pure #000000 / #FFFFFF.
class ObsidianSeamlessBotContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  const ObsidianSeamlessBotContainer({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.padding = const EdgeInsets.fromLTRB(6, 12, 6, 4),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final glowSpec = isDark
        ? const _EllipticalGlowSpec(
            cxFactor: 0.20,
            rxFactor: 0.85,
            ryFactor: 0.42,
            minRy: 52,
            maxRy: 96,
            colors: [
              Color(0x1C7C4DFF), // 11% violet kiss at top-left
              Color(0x0B7C4DFF),
              Color(0x0503DAC6), // hint of teal
              Color(0x00000000),
            ],
            stops: [0.0, 0.35, 0.68, 1.0],
          )
        : const _EllipticalGlowSpec(
            cxFactor: 0.20,
            rxFactor: 0.85,
            ryFactor: 0.42,
            minRy: 52,
            maxRy: 96,
            colors: [
              Color(0x117C4DFF), // 6.5% soft lavender wash
              Color(0x077C4DFF),
              Color(0x0400BFA5),
              Color(0x00FFFFFF),
            ],
            stops: [0.0, 0.35, 0.68, 1.0],
          );

    final topLineGradient = isDark
        ? const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: [0.0, 0.38, 0.66, 1.0],
            colors: [
              Color(0xADA78BFA), // 68%
              Color(0x477C4DFF), // 28%
              Color(0x2903DAC6), // 16%
              Color(0x00000000),
            ],
          )
        : const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: [0.0, 0.38, 0.66, 1.0],
            colors: [
              Color(0x9E7C4DFF), // 62%
              Color(0x3D7C4DFF), // 24%
              Color(0x3800BFA5), // 22%
              Color(0x00FFFFFF),
            ],
          );

    return Container(
      margin: margin,
      child: CustomPaint(
        painter: _EllipticalGlowPainter(
          borderRadius: BorderRadius.circular(16),
          spec: glowSpec,
        ),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 6,
              right: 26,
              height: isDark ? 1.0 : 1.2,
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: topLineGradient),
              ),
            ),
            Padding(
              padding: padding,
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Branded glowing pixel dot + subtle "ПИКСЕЛЬКА · 4.2 с" label.
class ObsidianPixelBadge extends StatelessWidget {
  final String? durationLabel;

  const ObsidianPixelBadge({super.key, this.durationLabel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ObsidianPixelDot(size: 7.5),
        const SizedBox(width: 7),
        Text(
          isEnglish ? 'PIXELKA' : 'ПИКСЕЛЬКА',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: isDark ? const Color(0xFFA8A8B8) : const Color(0xFF4F4F62),
          ),
        ),
        if (durationLabel != null && durationLabel!.isNotEmpty) ...[
          const SizedBox(width: 6),
          Text(
            '· $durationLabel',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFF6E6E7E) : const Color(0xFF86869A),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

/// Signature Pixelka glowing gradient pixel square (#A78BFA → #03DAC6).
class ObsidianPixelDot extends StatelessWidget {
  final double size;

  const ObsidianPixelDot({super.key, this.size = 8});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? const [ObsidianColors.lavender, ObsidianColors.tealDark]
              : const [ObsidianColors.primary, ObsidianColors.tealLight],
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: ObsidianColors.primary.withAlpha(165),
                  blurRadius: 8,
                ),
              ]
            : null,
      ),
    );
  }
}

/// Sleek purple gradient primary button matching Obsidian/Pearl Rim CTA buttons.
class ObsidianPrimaryButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final double? minHeight;

  const ObsidianPrimaryButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.padding = const EdgeInsets.symmetric(horizontal: 15, vertical: 6.5),
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.minHeight,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null;

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    ObsidianColors.primaryGradTop,
                    ObsidianColors.primaryGradBottom,
                  ]
                : const [
                    ObsidianColors.primaryGradTop,
                    ObsidianColors.primaryDeep,
                  ],
          ),
          border: Border.all(
            color: Colors.white.withAlpha(isDark ? 65 : 40),
            width: 0.7,
          ),
          boxShadow: [
            BoxShadow(
              color: ObsidianColors.primary.withAlpha(isDark ? 85 : 70),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: borderRadius,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight ?? 0),
              child: Padding(
                padding: padding,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.2,
                  ),
                  child: IconTheme.merge(
                    data: const IconThemeData(color: Colors.white),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
