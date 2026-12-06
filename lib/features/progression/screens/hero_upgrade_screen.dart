import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/motion/motion_widgets.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

class HeroUpgradeScreen extends ConsumerStatefulWidget {
  const HeroUpgradeScreen({super.key});

  @override
  ConsumerState<HeroUpgradeScreen> createState() => _HeroUpgradeScreenState();
}

class _HeroUpgradeScreenState extends ConsumerState<HeroUpgradeScreen> {
  bool _navigating = false;

  Future<void> _continue() async {
    if (_navigating || !mounted) return;
    setState(() => _navigating = true);
    ref.read(gameStateProvider.notifier).resetLesson();
    if (mounted) context.go(AppRoutes.townLoading);
  }

  @override
  Widget build(BuildContext context) {
    final gs = ref.watch(gameStateProvider);
    final user = gs.user;
    final oldLevel = gs.lastOldLevel;
    final newLevel = gs.lastNewLevel;
    int? nextLookLevel;
    for (final milestone in const [3, 5, 10]) {
      if (milestone > newLevel) {
        nextLookLevel = milestone;
        break;
      }
    }
    final nextLookXp = nextLookLevel == null ? 0 : _xpAtLevel(nextLookLevel);
    final nextLookProgress = nextLookLevel == null
        ? 1.0
        : (user.xp / nextLookXp).clamp(0.0, 1.0);

    return Scaffold(
      backgroundColor: GlossaColors.blueDeep,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(
              child: Center(child: CelebrationParticles(size: 260)),
            ),
            Positioned.fill(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.pagePadding,
                  Spacing.lg,
                  Spacing.pagePadding,
                  Spacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'LEVEL UP!',
                      textAlign: TextAlign.center,
                      style: GlossaTypography.displaySmall.copyWith(
                        color: GlossaColors.yellowPrimary,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.md,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: GlossaColors.redAction,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: GlossaColors.blueNavy,
                            width: 2.5,
                          ),
                          boxShadow: const [GlossaColors.hardCardShadow],
                        ),
                        child: Text(
                          'Level $newLevel reached',
                          style: GlossaTypography.labelLarge.copyWith(
                            color: GlossaColors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: Spacing.md),
                    _HeroTransformation(
                      heroIndex: user.heroIndex,
                      oldLevel: oldLevel,
                      newLevel: newLevel,
                      newTitle: '${user.levelTitle} of Words',
                    ),
                    const SizedBox(height: Spacing.md),
                    _StatsCard(stats: user.heroStats),
                    const SizedBox(height: Spacing.md),
                    _NextLookCard(
                      heroIndex: user.heroIndex,
                      nextLevel: nextLookLevel,
                      nextTitle: nextLookLevel == null
                          ? 'All hero looks unlocked'
                          : '${_classAtLevel(nextLookLevel)} of Words',
                      currentXp: user.xp,
                      targetXp: nextLookXp,
                      progress: nextLookProgress,
                    ),
                    const SizedBox(height: Spacing.md),
                    _ActionButton(
                      label: 'Equip and continue',
                      onTap: () => unawaited(_continue()),
                    ),
                    const SizedBox(height: Spacing.sm),
                    TextButton(
                      onPressed: () => context.go(AppRoutes.profile),
                      child: Text(
                        'View my hero',
                        style: GlossaTypography.labelLarge.copyWith(
                          color: GlossaColors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

int _xpAtLevel(int level) {
  var total = 0;
  for (var current = 1; current < level; current++) {
    total += 100 + 25 * (current - 1);
  }
  return total;
}

String _classAtLevel(int level) {
  if (level <= 2) return 'Traveler';
  if (level <= 4) return 'Speaker';
  if (level <= 6) return 'Guardian';
  return 'Master';
}

class _HeroTransformation extends StatelessWidget {
  const _HeroTransformation({
    required this.heroIndex,
    required this.oldLevel,
    required this.newLevel,
    required this.newTitle,
  });

  final int heroIndex;
  final int oldLevel;
  final int newLevel;
  final String newTitle;

  @override
  Widget build(BuildContext context) {
    final reduced = GlossaMotion.shouldReduceMotion(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : .94, end: 1),
      duration: GlossaMotion.duration(context, GlossaMotion.celebration),
      curve: Curves.easeOutCubic,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child!),
      child: _transformation,
    );
  }

  Widget get _transformation => SizedBox(
    height: 246,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 198,
          height: 198,
          decoration: BoxDecoration(
            color: GlossaColors.yellowPrimary,
            shape: BoxShape.circle,
            border: Border.all(color: GlossaColors.blueNavy, width: 3),
          ),
          child: HeroAvatar(
            heroIndex: heroIndex,
            level: newLevel,
            size: 176,
            showBorder: false,
            backgroundColor: Colors.transparent,
          ),
        ),
        // Positioned(
        //   left: 12,
        //   bottom: 42,
        //   child: Column(
        //     children: [
        //       HeroAvatar(
        //         heroIndex: heroIndex,
        //         level: oldLevel,
        //         size: 54,
        //         showBorder: false,
        //         backgroundColor: Colors.transparent,
        //       ),
        //       _ClassTitlePill(title: _classAtLevel(oldLevel)),
        //     ],
        //   ),
        // ),
        // const Positioned(
        //   left: 78,
        //   bottom: 58,
        //   child: Icon(
        //     Icons.keyboard_double_arrow_right_rounded,
        //     color: GlossaColors.creamPale,
        //     size: 34,
        //   ),
        // ),
        Positioned(
          bottom: 8,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 250),
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: GlossaColors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
              boxShadow: const [GlossaColors.hardCardShadow],
            ),
            child: Text(
              newTitle,
              textAlign: TextAlign.center,
              style: GlossaTypography.labelLarge.copyWith(
                color: GlossaColors.blueNavy,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});

  final Map<String, int> stats;

  @override
  Widget build(BuildContext context) => _UpgradeCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your stats', style: _cardTitle),
        const SizedBox(height: Spacing.sm),
        Row(
          children: [
            _StatTile('HP', stats['hp'] ?? 100),
            _StatTile('ATK', stats['attack'] ?? 10),
            _StatTile('DEF', stats['defense'] ?? 8),
            _StatTile('SPD', stats['speed'] ?? 8),
            _StatTile('MAG', stats['magic'] ?? 10),
          ],
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Your stats grow as you complete lessons.',
          style: GlossaTypography.bodySmall.copyWith(
            color: GlossaColors.textSubtle,
            fontSize: 11,
          ),
        ),
      ],
    ),
  );

  static final _cardTitle = GlossaTypography.labelLarge.copyWith(
    color: GlossaColors.blueNavy,
    fontWeight: FontWeight.w900,
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: GlossaColors.creamPale,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: GlossaColors.blueNavy, width: 2),
      ),
      child: Column(
        children: [
          Text(label, style: GlossaTypography.labelSmall.copyWith(fontSize: 9)),
          Text(
            '$value',
            style: GlossaTypography.labelLarge.copyWith(
              color: GlossaColors.blueNavy,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    ),
  );
}

class _NextLookCard extends StatelessWidget {
  const _NextLookCard({
    required this.heroIndex,
    required this.nextLevel,
    required this.nextTitle,
    required this.currentXp,
    required this.targetXp,
    required this.progress,
  });

  final int heroIndex;
  final int? nextLevel;
  final String nextTitle;
  final int currentXp;
  final int targetXp;
  final double progress;

  @override
  Widget build(BuildContext context) => _UpgradeCard(
    padding: const EdgeInsets.all(Spacing.sm),
    child: Row(
      children: [
        HeroAvatar(
          heroIndex: heroIndex,
          level: nextLevel ?? 10,
          size: 42,
          showBorder: false,
          backgroundColor: Colors.transparent,
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                nextLevel == null ? nextTitle : 'Next look at Lv $nextLevel',
                style: GlossaTypography.labelLarge.copyWith(
                  color: GlossaColors.blueNavy,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (nextLevel != null) ...[
                Text(nextTitle, style: GlossaTypography.bodySmall),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: GlossaColors.creamBackground,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      GlossaColors.redAction,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (nextLevel != null) ...[
          const SizedBox(width: Spacing.xs),
          Text(
            '$currentXp / $targetXp XP',
            style: GlossaTypography.labelSmall.copyWith(
              color: GlossaColors.textSubtle,
            ),
          ),
        ],
      ],
    ),
  );
}

class _UpgradeCard extends StatelessWidget {
  const _UpgradeCard({
    required this.child,
    this.padding = const EdgeInsets.all(Spacing.md),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: GlossaColors.white,
      borderRadius: BorderRadius.circular(Spacing.cardRadius + 2),
      border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
      boxShadow: const [GlossaColors.hardCardShadow],
    ),
    child: child,
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Spacing.cardRadius + 2);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [GlossaColors.hardCardShadow],
      ),
      child: Material(
        color: GlossaColors.redAction,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
            ),
            child: Text(
              label,
              style: GlossaTypography.labelLarge.copyWith(
                color: GlossaColors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
