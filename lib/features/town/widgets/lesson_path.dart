import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/shared/models/course_models.dart';

/// A gently winding, interactive lesson path for a single unit.
class LessonPath extends StatelessWidget {
  const LessonPath({
    super.key,
    required this.lessons,
    required this.startIndex,
    required this.selectedLessonId,
    required this.isCardOpen,
    required this.onLessonTap,
    required this.nodeKeyFor,
  });

  final List<Lesson> lessons;
  final int startIndex;
  final String? selectedLessonId;
  final bool isCardOpen;
  final ValueChanged<Lesson> onLessonTap;
  final GlobalKey Function(String lessonId) nodeKeyFor;

  static const double _nodeSize = 64;
  static const double _labelHeight = 20;
  static const double _rowHeight = 118;

  @override
  Widget build(BuildContext context) {
    if (lessons.isEmpty) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final positions = <double>[];
        final centers = <Offset>[];

        for (var index = 0; index < lessons.length; index++) {
          // A slow sine wave keeps the path winding without large gaps.
          final fraction = 0.5 + 0.24 * math.sin((startIndex + index) * 1.15);
          final left = (width - _nodeSize) * fraction;
          positions.add(left);
          centers.add(
            Offset(
              left + _nodeSize / 2,
              index * _rowHeight + _labelHeight + _nodeSize / 2,
            ),
          );
        }

        return SizedBox(
          height: lessons.length * _rowHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _DottedTrailPainter(centers: centers),
                  ),
                ),
              ),
              for (var index = 0; index < lessons.length; index++)
                Positioned(
                  left: positions[index],
                  top: index * _rowHeight,
                  child: _LessonPathNode(
                    key: Key('lesson-node-${lessons[index].id}'),
                    anchorKey: nodeKeyFor(lessons[index].id),
                    lesson: lessons[index],
                    isSelected: selectedLessonId == lessons[index].id,
                    paused: isCardOpen && selectedLessonId == lessons[index].id,
                    onTap: () => onLessonTap(lessons[index]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DottedTrailPainter extends CustomPainter {
  _DottedTrailPainter({required this.centers});

  final List<Offset> centers;

  @override
  void paint(Canvas canvas, Size size) {
    if (centers.length < 2) return;

    final paint = Paint()
      ..color = GlossaColors.blueNavy.withValues(alpha: 0.28)
      ..style = PaintingStyle.fill;

    const spacing = 10.0;
    const radius = 2.1;

    for (var index = 0; index < centers.length - 1; index++) {
      final start = centers[index];
      final end = centers[index + 1];
      final distance = (end - start).distance;
      final steps = math.max(1, (distance / spacing).floor());

      for (var step = 1; step < steps; step++) {
        final offset = Offset.lerp(start, end, step / steps);
        if (offset == null) continue;
        canvas.drawCircle(offset, radius, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DottedTrailPainter oldDelegate) =>
      oldDelegate.centers != centers;
}

class _LessonPathNode extends StatefulWidget {
  const _LessonPathNode({
    super.key,
    required this.anchorKey,
    required this.lesson,
    required this.isSelected,
    required this.paused,
    required this.onTap,
  });

  final GlobalKey anchorKey;
  final Lesson lesson;
  final bool isSelected;
  final bool paused;
  final VoidCallback onTap;

  @override
  State<_LessonPathNode> createState() => _LessonPathNodeState();
}

class _LessonPathNodeState extends State<_LessonPathNode>
    with TickerProviderStateMixin {
  static const double _nodeSize = 64;
  static const double _labelHeight = 20;
  static const double _nodeBoxHeight = 92;

  late final AnimationController _bounceController;
  late final AnimationController _introController;
  late final Animation<double> _bounceOffset;
  late final Animation<double> _introScale;

  bool _pressed = false;
  bool _wasAvailable = false;
  bool _hasInitialized = false;

  bool get _isAvailable => widget.lesson.status == LessonStatus.available;

  bool get _isLocked =>
      widget.lesson.status == LessonStatus.locked ||
      widget.lesson.status == LessonStatus.unavailable;

  bool get _isCompleted => widget.lesson.status == LessonStatus.completed;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _bounceOffset = Tween<double>(begin: 0, end: -5).animate(
      CurvedAnimation(parent: _bounceController, curve: Curves.easeInOutSine),
    );
    _introScale = Tween<double>(begin: 0.86, end: 1).animate(
      CurvedAnimation(parent: _introController, curve: Curves.easeOutBack),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasInitialized) return;
    _hasInitialized = true;
    _syncAnimation(initial: true);
  }

  @override
  void didUpdateWidget(covariant _LessonPathNode oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lesson.status != widget.lesson.status ||
        oldWidget.paused != widget.paused) {
      _syncAnimation(initial: false);
    }
  }

  void _syncAnimation({required bool initial}) {
    final reduceMotion = GlossaMotion.shouldReduceMotion(context);

    if (!_isAvailable || reduceMotion) {
      _stopBounce();
      _introController.value = 1;
      _wasAvailable = _isAvailable;
      return;
    }

    if (widget.paused) {
      _stopBounce();
      _wasAvailable = true;
      return;
    }

    if (initial || !_wasAvailable) {
      _playIntroAndBounce();
    } else {
      _startBounce();
    }
    _wasAvailable = true;
  }

  Future<void> _playIntroAndBounce() async {
    _stopBounce();

    if (GlossaMotion.shouldPauseIdleBobbing) {
      _introController.value = 1;
      return;
    }

    _introController.value = 0;
    try {
      await _introController.forward().orCancel;
    } catch (_) {
      return;
    }

    if (!mounted || !_isAvailable || widget.paused) return;
    _startBounce();
  }

  void _startBounce() {
    if (GlossaMotion.shouldReduceMotion(context) ||
        GlossaMotion.shouldPauseIdleBobbing) {
      return;
    }
    if (!_bounceController.isAnimating) {
      _bounceController.repeat(reverse: true);
    }
  }

  void _stopBounce() {
    _bounceController.stop();
    _bounceController.value = 0;
  }

  @override
  void dispose() {
    _bounceController.dispose();
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = GlossaMotion.shouldReduceMotion(context);
    final bounce = _isAvailable && !widget.paused && !reduceMotion
        ? _bounceOffset.value
        : 0.0;
    final pressScale = _pressed && !reduceMotion ? 0.93 : 1.0;
    final scale = (reduceMotion ? 1.0 : _introScale.value) * pressScale;

    return Semantics(
      button: true,
      selected: widget.isSelected,
      label: _semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (!reduceMotion) setState(() => _pressed = true);
        },
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: SizedBox(
          key: widget.anchorKey,
          width: _nodeSize,
          height: _nodeBoxHeight,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // The ground shadow never moves, so the node feels airborne.
              Positioned(
                top: _labelHeight + _nodeSize - 2,
                child: Container(
                  width: 46,
                  height: 9,
                  decoration: BoxDecoration(
                    color: GlossaColors.blueNavy.withValues(alpha: 0.14),
                    borderRadius: const BorderRadius.all(
                      Radius.elliptical(23, 4.5),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                child: AnimatedBuilder(
                  animation: Listenable.merge([
                    _bounceController,
                    _introController,
                  ]),
                  builder: (context, child) {
                    return Transform.translate(
                      offset: Offset(0, bounce),
                      child: Transform.scale(
                        scale: scale,
                        alignment: Alignment.bottomCenter,
                        child: child,
                      ),
                    );
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_isAvailable)
                        const _StartLabel()
                      else
                        const SizedBox(height: _labelHeight),
                      _buildDisc(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _semanticLabel {
    final status = switch (widget.lesson.status) {
      LessonStatus.completed => 'completed',
      LessonStatus.available => 'available',
      LessonStatus.locked => 'locked',
      LessonStatus.unavailable => 'unavailable',
    };
    final kind = widget.lesson.isCheckpoint
        ? ', checkpoint'
        : widget.lesson.isCapstone
        ? ', final boss'
        : '';
    return '${widget.lesson.title}, $status$kind';
  }

  Widget _buildDisc() {
    final borderColor = _isLocked
        ? GlossaColors.disabledGray
        : GlossaColors.blueNavy;
    final outerColor = _isLocked
        ? GlossaColors.creamPale
        : GlossaColors.yellowPrimary;
    final iconColor = _isLocked
        ? GlossaColors.textSubtle
        : _isAvailable
        ? GlossaColors.white
        : GlossaColors.blueNavy;

    final icon = Icon(
      _nodeIcon,
      color: iconColor,
      size: _isAvailable ? 30 : 32,
    );

    return Container(
      width: _nodeSize,
      height: _nodeSize,
      decoration: BoxDecoration(
        color: outerColor,
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: 3),
        boxShadow: [
          BoxShadow(
            color: GlossaColors.blueNavy,
            offset: const Offset(4, 5),
            blurRadius: 0,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_isAvailable)
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: GlossaColors.redAction,
                shape: BoxShape.circle,
                border: Border.all(color: GlossaColors.blueNavy, width: 2),
              ),
              child: Center(child: icon),
            )
          else
            icon,
          if ((widget.lesson.isCheckpoint || widget.lesson.isCapstone) &&
              (_isCompleted || _isLocked))
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: GlossaColors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
                ),
                child: Icon(
                  _isCompleted ? Icons.check_rounded : Icons.lock_rounded,
                  color: _isCompleted
                      ? GlossaColors.redAction
                      : GlossaColors.textSubtle,
                  size: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }

  IconData get _nodeIcon {
    if (widget.lesson.isCheckpoint) return Icons.shield_rounded;
    if (widget.lesson.isCapstone) {
      return Icons.sports_martial_arts_rounded;
    }
    switch (widget.lesson.status) {
      case LessonStatus.completed:
        return Icons.check_rounded;
      case LessonStatus.available:
        return Icons.play_arrow_rounded;
      case LessonStatus.locked:
      case LessonStatus.unavailable:
        return Icons.lock_outline_rounded;
    }
  }
}

class _StartLabel extends StatelessWidget {
  const _StartLabel();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: GlossaColors.yellowPrimary,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: GlossaColors.blueNavy,
            offset: Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      ),
      child: Text(
        'START',
        style: GlossaTypography.labelSmall.copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: GlossaColors.blueNavy,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

/// Compact, contextual lesson details shown only after a node is tapped.
class LessonInfoCard extends StatelessWidget {
  const LessonInfoCard({
    super.key,
    required this.lesson,
    required this.lessonNumber,
    required this.userLevel,
    required this.onDismiss,
    required this.onBegin,
  });

  final Lesson lesson;
  final int lessonNumber;
  final int userLevel;
  final VoidCallback onDismiss;
  final VoidCallback onBegin;

  bool get _isLocked =>
      lesson.status == LessonStatus.locked ||
      lesson.status == LessonStatus.unavailable;

  bool get _isAvailable => lesson.status == LessonStatus.available;

  bool get _isCompleted => lesson.status == LessonStatus.completed;

  String get _lockedMessage {
    if (lesson.status == LessonStatus.unavailable) {
      return 'This lesson is coming soon.';
    }
    if (lesson.requiredLevel > userLevel) {
      return 'Reach level ${lesson.requiredLevel} to unlock this lesson.';
    }
    return 'Clear the previous lesson to unlock this one.';
  }

  @override
  Widget build(BuildContext context) {
    final enemy = LessonEnemy.forLesson(
      lesson.id,
      isCheckpoint: lesson.isCheckpoint,
      isCapstone: lesson.isCapstone,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Container(
        key: const Key('lesson-info-card'),
        padding: const EdgeInsets.all(Spacing.lg),
        decoration: BoxDecoration(
          color: GlossaColors.white,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
          boxShadow: const [GlossaColors.hardCardShadow],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: Spacing.xs,
                        runSpacing: Spacing.xs,
                        children: [
                          _InfoChip(
                            label: 'LESSON $lessonNumber',
                            color: GlossaColors.yellowPrimary,
                          ),
                          if (lesson.isCheckpoint)
                            const _InfoChip(
                              label: 'CHECKPOINT',
                              color: GlossaColors.redAction,
                              textColor: GlossaColors.white,
                            ),
                          if (lesson.isCapstone)
                            const _InfoChip(
                              label: 'FINAL BOSS',
                              color: GlossaColors.redAction,
                              textColor: GlossaColors.white,
                            ),
                          if (_isCompleted)
                            const _InfoChip(
                              label: 'CLEARED',
                              color: GlossaColors.yellowPrimary,
                            ),
                          if (_isLocked)
                            _InfoChip(
                              label: lesson.status == LessonStatus.unavailable
                                  ? 'COMING SOON'
                                  : 'LOCKED',
                              color: GlossaColors.creamPale,
                              textColor: GlossaColors.textSubtle,
                            ),
                        ],
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        lesson.title,
                        style: GlossaTypography.headlineMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    tooltip: 'Close lesson details',
                    onPressed: onDismiss,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: GlossaColors.blueNavy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            Row(
              children: [
                if (enemy != null) ...[
                  LessonEnemyPortrait(enemy: enemy, size: 42),
                  const SizedBox(width: Spacing.sm),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (enemy != null)
                        Text(
                          enemy.isFinalBoss
                              ? '${enemy.name} · Final Boss'
                              : enemy.isBoss
                              ? '${enemy.name} · Boss'
                              : enemy.name,
                          style: GlossaTypography.labelMedium,
                        ),
                      Text(
                        '${lesson.plannedExerciseCount} exercises · '
                        '${lesson.xpReward} XP',
                        style: GlossaTypography.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_isLocked) ...[
              const SizedBox(height: Spacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: Spacing.sm,
                ),
                decoration: BoxDecoration(
                  color: GlossaColors.creamPale,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: GlossaColors.blueNavy.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: GlossaColors.textSubtle,
                    ),
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      child: Text(
                        _lockedMessage,
                        style: GlossaTypography.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_isAvailable || _isCompleted) ...[
              const SizedBox(height: Spacing.md),
              GlossaButton(
                label: _isAvailable ? 'Begin battle' : 'Replay',
                onPressed: onBegin,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.label,
    required this.color,
    this.textColor = GlossaColors.textDark,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: textColor == GlossaColors.white
              ? GlossaColors.blueNavy
              : GlossaColors.blueNavy.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Text(
        label,
        style: GlossaTypography.labelSmall.copyWith(
          fontSize: 9,
          fontWeight: FontWeight.w900,
          color: textColor,
          letterSpacing: 0.7,
        ),
      ),
    );
  }
}
