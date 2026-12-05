import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/motion/motion_widgets.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/features/lessons/widgets/victory_asset_registry.dart';

/// Full-screen victory beat shown after the enemy defeat and before results.
///
/// The widget owns one finite timeline, signals completion exactly once, and
/// falls back to the level-correct hero artwork when the approved Lottie
/// composition cannot be shown or motion is reduced.
class VictoryCelebrationOverlay extends StatefulWidget {
  const VictoryCelebrationOverlay({
    super.key,
    required this.heroIndex,
    required this.heroLevel,
    required this.heroClassName,
    required this.creditedXp,
    this.isReplay = false,
    this.milestones = const <String>[],
    this.onFinished,
  });

  final int heroIndex;
  final int heroLevel;
  final String? heroClassName;
  final int creditedXp;
  final bool isReplay;
  final List<String> milestones;
  final VoidCallback? onFinished;

  @override
  State<VictoryCelebrationOverlay> createState() =>
      _VictoryCelebrationOverlayState();
}

class _VictoryCelebrationOverlayState
    extends State<VictoryCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timeline;
  late final CurvedAnimation _motion;
  late final HeroVictoryAssetDefinition _asset;
  Timer? _safetyTimer;
  bool _timelineStarted = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _asset = HeroVictoryAssetRegistry.resolve(
      heroClassName: widget.heroClassName,
      heroIndex: widget.heroIndex,
      heroLevel: widget.heroLevel,
    );
    _timeline = AnimationController(vsync: this);
    _motion = CurvedAnimation(parent: _timeline, curve: Curves.easeOutCubic);
    _timeline.addStatusListener(_handleTimelineStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = GlossaMotion.shouldReduceMotion(context);
    _timeline.duration = reduced
        ? const Duration(milliseconds: 180)
        : GlossaMotion.celebration;
    if (!_timelineStarted &&
        (reduced || !_asset.hasAnimatedAsset)) {
      // The static path does not need to wait for a Lottie composition.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startTimeline();
      });
      _timelineStarted = true;
    }
  }

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _timeline.removeStatusListener(_handleTimelineStatus);
    _motion.dispose();
    _timeline.dispose();
    super.dispose();
  }

  void _startTimeline() {
    if (!mounted || _timeline.isCompleted) return;
    _timeline.forward(from: 0);
    _safetyTimer?.cancel();
    _safetyTimer = Timer(
      (_timeline.duration ?? Duration.zero) + const Duration(milliseconds: 500),
      _signalFinished,
    );
  }

  void _handleTimelineStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _signalFinished();
  }

  void _signalFinished() {
    if (!mounted || _finished) return;
    setState(() => _finished = true);
    widget.onFinished?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = GlossaMotion.shouldReduceMotion(context);
    final milestones = widget.milestones.take(3).toList();

    return Material(
      color: GlossaColors.blueDeep,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.lg),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 380;
              final artSize = math.min(
                compact ? 220.0 : 300.0,
                constraints.maxHeight * .56,
              );
              return Center(
                child: FadeTransition(
                  opacity: _motion,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: .94, end: 1).animate(_motion),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Victory!',
                          style: GlossaTypography.displaySmall.copyWith(
                            color: GlossaColors.yellowPrimary,
                            fontSize: compact ? 30 : 38,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: Spacing.sm),
                        SizedBox.square(
                          dimension: artSize,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (!reduced)
                                const CelebrationParticles(size: 240),
                              _buildHeroArt(reduced: reduced),
                            ],
                          ),
                        ),
                        const SizedBox(height: Spacing.lg),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: _RewardCard(
                            creditedXp: widget.creditedXp,
                            isReplay: widget.isReplay,
                            milestones: milestones,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeroArt({required bool reduced}) {
    if (!_asset.hasAnimatedAsset || reduced) {
      return HeroAvatar(
        heroIndex: widget.heroIndex,
        level: widget.heroLevel,
        size: 168,
        showBorder: false,
        backgroundColor: Colors.transparent,
        showShadow: true,
      );
    }
    return Lottie.asset(
      _asset.assetPath,
      controller: _timeline,
      animate: false,
      repeat: false,
      fit: BoxFit.contain,
      onLoaded: (_) => _startTimeline(),
      errorBuilder: (context, error, stackTrace) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _startTimeline();
        });
        return HeroAvatar(
          heroIndex: widget.heroIndex,
          level: widget.heroLevel,
          size: 168,
          showBorder: false,
          backgroundColor: Colors.transparent,
          showShadow: true,
        );
      },
    );
  }
}

/// Credited reward presentation. The count-up only visualizes the backend's
/// committed number; it never computes or stores a new reward.
class _RewardCard extends StatelessWidget {
  const _RewardCard({
    required this.creditedXp,
    required this.isReplay,
    required this.milestones,
  });

  final int creditedXp;
  final bool isReplay;
  final List<String> milestones;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: GlossaColors.white,
        borderRadius: BorderRadius.circular(Spacing.cardRadius),
        border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
        boxShadow: const [GlossaColors.hardCardShadow],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: GlossaMotion.duration(
              context,
              GlossaMotion.xpFill,
            ),
            curve: Curves.easeOutCubic,
            builder: (context, progress, _) {
              final xp = (creditedXp * progress).round();
              return Text(
                isReplay ? 'Replay +$xp XP' : '+$xp XP credited',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlossaTypography.headlineLarge.copyWith(
                  color: GlossaColors.blueNavy,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              );
            },
          ),
          if (milestones.isNotEmpty) ...[
            const SizedBox(height: Spacing.xs),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: Spacing.xs,
              runSpacing: Spacing.xs,
              children: [
                for (final milestone in milestones)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.sm,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: GlossaColors.yellowPrimary,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: GlossaColors.blueNavy,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      milestone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GlossaTypography.labelSmall.copyWith(
                        color: GlossaColors.blueNavy,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
