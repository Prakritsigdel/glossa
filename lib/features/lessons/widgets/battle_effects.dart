import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/core/animation/sprite_sheet_player.dart';

/// Plays one of the supplied combat effect clips.
///
/// The effect uses the same sprite-sheet runtime as the character clips, so
/// the frames, the impact cue and the completion callback all share one
/// clock. Effects never block the lesson: the clip simply finishes and the
/// widget disappears.
class CombatEffectClip extends StatelessWidget {
  const CombatEffectClip({
    super.key,
    required this.asset,
    required this.size,
    this.controller,
    this.onComplete,
    this.speed = 1,
    this.flipX = false,
  }) : assert(speed > 0, 'speed must be greater than zero');

  /// The decoded effect sheet.
  final SpriteSheetAsset asset;

  /// Size of the render box.
  final Size size;

  /// Optional controller used to observe the effect timeline.
  final SpriteSheetPlayerController? controller;

  /// Called once when the effect clip reaches its last frame.
  final VoidCallback? onComplete;

  /// Playback speed multiplier.
  final double speed;

  /// Whether the effect is mirrored.
  ///
  /// The supplied projectile artwork points to the right, so every effect
  /// travelling from the right-hand enemy towards the hero is mirrored.
  final bool flipX;

  @override
  Widget build(BuildContext context) {
    final player = SpriteSheetPlayer(
      metadata: asset.metadata,
      image: asset.image,
      size: size,
      speed: speed,
      controller: controller,
      onComplete: onComplete,
    );
    if (!flipX) return player;
    return Transform.flip(flipX: true, child: player);
  }
}

/// A travelling combat effect (projectile) that moves from the attacker to
/// the defender.
///
/// The supplied effect clip drives both the artwork and the travel: the
/// projectile position is sampled from the effect's own playback controller,
/// so the visual and the motion always share one clock.
class CombatProjectileClip extends StatefulWidget {
  const CombatProjectileClip({
    super.key,
    required this.asset,
    required this.from,
    required this.to,
    required this.size,
    this.flipX = false,
    this.speed = 1,
    this.onComplete,
  }) : assert(speed > 0, 'speed must be greater than zero');

  /// The decoded effect sheet.
  final SpriteSheetAsset asset;

  /// Where the projectile is released.
  final Offset from;

  /// Where the projectile reaches the defender.
  final Offset to;

  /// Size of the projectile render box.
  final Size size;

  /// Whether the projectile is mirrored.
  final bool flipX;

  /// Playback speed multiplier.
  final double speed;

  /// Called once when the projectile reaches the end of its travel.
  final VoidCallback? onComplete;

  @override
  State<CombatProjectileClip> createState() => _CombatProjectileClipState();
}

class _CombatProjectileClipState extends State<CombatProjectileClip> {
  late final SpriteSheetPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = SpriteSheetPlayerController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final progress = Curves.linear.transform(_controller.progress);
        final position = Offset.lerp(widget.from, widget.to, progress)!;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: position.dx - widget.size.width / 2,
              top: position.dy - widget.size.height / 2,
              width: widget.size.width,
              height: widget.size.height,
              child: CombatEffectClip(
                asset: widget.asset,
                size: widget.size,
                controller: _controller,
                speed: widget.speed,
                flipX: widget.flipX,
                onComplete: widget.onComplete,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Small, deliberately hard-edged pixel effects used by the battle arena.
/// Every shape is drawn from axis-aligned rectangles so the effects retain
/// the same crisp visual language as the approved sprite sheets.
class PixelImpactBurst extends StatelessWidget {
  const PixelImpactBurst({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(52),
      painter: _ImpactBurstPainter(progress),
    );
  }
}

class _ImpactBurstPainter extends CustomPainter {
  const _ImpactBurstPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final center = size.center(Offset.zero);
    final fade = (1 - p).clamp(0.0, 1.0);
    final radius = 7 + 15 * p;

    final rayPaint = Paint()
      ..color = GlossaColors.yellowPrimary.withValues(alpha: fade);
    for (var index = 0; index < 8; index++) {
      final angle = index * math.pi / 4;
      final distance = radius + 4;
      final dx = math.cos(angle) * distance;
      final dy = math.sin(angle) * distance;
      final raySize = index.isEven ? 6.0 : 4.0;
      canvas.drawRect(
        Rect.fromCenter(
          center: center.translate(dx, dy),
          width: raySize,
          height: raySize,
        ),
        rayPaint,
      );
    }

    final corePaint = Paint()
      ..color = GlossaColors.white.withValues(alpha: fade);
    canvas.drawRect(
      Rect.fromCenter(center: center, width: 14 - 5 * p, height: 14 - 5 * p),
      corePaint,
    );

    final centerPaint = Paint()
      ..color = GlossaColors.yellowPrimary.withValues(alpha: fade);
    canvas.drawRect(
      Rect.fromCenter(center: center, width: 8 - 3 * p, height: 8 - 3 * p),
      centerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ImpactBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Dust puffs trailing a character during a horizontal dash.
class PixelDashDust extends StatelessWidget {
  const PixelDashDust({
    super.key,
    required this.progress,
    required this.direction,
  });

  final double progress;
  final double direction;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(44, 24),
      painter: _DashDustPainter(progress, direction),
    );
  }
}

class _DashDustPainter extends CustomPainter {
  const _DashDustPainter(this.progress, this.direction);

  final double progress;
  final double direction;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final fade = (1 - p * 0.7).clamp(0.0, 1.0);
    final paint = Paint()
      ..color = GlossaColors.creamPale.withValues(alpha: 0.72 * fade);

    for (var index = 0; index < 4; index++) {
      final phase = (p + index * 0.19) % 1;
      final x = direction >= 0 ? 4 + index * 7 : size.width - 8 - index * 7;
      final y = 8 + (index.isEven ? 0 : 4) - phase * 3;
      final pixelSize = index.isEven ? 5.0 : 3.0;
      canvas.drawRect(
        Rect.fromLTWH(
          x - pixelSize / 2,
          y - pixelSize / 2,
          pixelSize,
          pixelSize,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashDustPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.direction != direction;
}

/// A compact low dust cloud for a heavy landing.
class PixelLandingDust extends StatelessWidget {
  const PixelLandingDust({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(64, 22),
      painter: _LandingDustPainter(progress),
    );
  }
}

class _LandingDustPainter extends CustomPainter {
  const _LandingDustPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    final fade = (1 - p).clamp(0.0, 1.0);
    final paint = Paint()
      ..color = GlossaColors.creamPale.withValues(alpha: 0.82 * fade);
    final center = size.center(Offset.zero);

    for (var index = 0; index < 6; index++) {
      final side = index.isEven ? -1.0 : 1.0;
      final distance = 8 + p * 21 + (index % 2) * 3;
      final pixelSize = index.isEven ? 6.0 : 4.0;
      canvas.drawRect(
        Rect.fromCenter(
          center: center.translate(side * distance, -2 - (index % 2) * 2),
          width: pixelSize,
          height: pixelSize,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LandingDustPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Stepped ground shadow with no anti-aliased ellipse.
class PixelGroundShadow extends StatelessWidget {
  const PixelGroundShadow({
    super.key,
    required this.width,
    required this.scale,
    required this.opacity,
  });

  final double width;
  final double scale;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final safeScale = scale.clamp(0.35, 1.0);
    return SizedBox(
      width: width * safeScale,
      height: 8,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Container(
            width: width * safeScale,
            height: 4,
            color: GlossaColors.blueNavy.withValues(
              alpha: 0.22 * opacity.clamp(0.0, 1.0),
            ),
          ),
          Container(
            width: width * safeScale * 0.62,
            height: 3,
            color: GlossaColors.blueNavy.withValues(
              alpha: 0.16 * opacity.clamp(0.0, 1.0),
            ),
          ),
        ],
      ),
    );
  }
}

/// Layered pixel-art ground platform.
class PixelGroundPlatform extends StatelessWidget {
  const PixelGroundPlatform({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: const _GroundPlatformPainter());
  }
}

class _GroundPlatformPainter extends CustomPainter {
  const _GroundPlatformPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final navy = Paint()..color = GlossaColors.blueNavy;
    final deep = Paint()..color = GlossaColors.blueDeep;
    final gold = Paint()..color = GlossaColors.yellowPrimary;
    final pale = Paint()..color = GlossaColors.creamPale;

    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 7), gold);
    canvas.drawRect(Rect.fromLTWH(0, 7, size.width, 3), navy);
    canvas.drawRect(Rect.fromLTWH(0, 10, size.width, size.height - 10), navy);
    canvas.drawRect(Rect.fromLTWH(0, 10, size.width, 5), deep);

    // Deterministic pixel details keep the platform stable across rebuilds.
    for (var index = 0; index < 11; index++) {
      final x =
          7 + ((index * 37) % (size.width - 14).clamp(1, 10000).toDouble());
      final y =
          17 + ((index * 11) % (size.height - 22).clamp(1, 10000).toDouble());
      canvas.drawRect(Rect.fromLTWH(x, y, 3, 3), deep);
      if (index.isEven) {
        canvas.drawRect(Rect.fromLTWH(x + 4, y + 4, 2, 2), pale);
      }
    }

    for (var index = 0; index < 7; index++) {
      final x =
          14 + ((index * 53) % (size.width - 28).clamp(1, 10000).toDouble());
      canvas.drawRect(Rect.fromLTWH(x, 3, 4, 3), pale);
    }
  }

  @override
  bool shouldRepaint(covariant _GroundPlatformPainter oldDelegate) => false;
}

/// Quiet sky/backdrop pixels that keep the arena from feeling like a card.
class PixelArenaBackdrop extends StatelessWidget {
  const PixelArenaBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: const _ArenaBackdropPainter());
  }
}

class _ArenaBackdropPainter extends CustomPainter {
  const _ArenaBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = GlossaColors.creamPale.withValues(alpha: 0.58),
    );

    final paleBlue = Paint()
      ..color = GlossaColors.blueBright.withValues(alpha: 0.1);
    final gold = Paint()
      ..color = GlossaColors.yellowPrimary.withValues(alpha: 0.32);
    for (var index = 0; index < 9; index++) {
      final x =
          8 + ((index * 43) % (size.width - 16).clamp(1, 10000).toDouble());
      final y =
          18 + ((index * 29) % (size.height - 36).clamp(1, 10000).toDouble());
      canvas.drawRect(
        Rect.fromLTWH(x, y, 4, 4),
        index.isEven ? paleBlue : gold,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArenaBackdropPainter oldDelegate) => false;
}
