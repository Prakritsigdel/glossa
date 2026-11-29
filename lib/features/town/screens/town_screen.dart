import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/glossa_card.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

class TownScreen extends ConsumerStatefulWidget {
  const TownScreen({super.key});

  @override
  ConsumerState<TownScreen> createState() => _TownScreenState();
}

class _TownScreenState extends ConsumerState<TownScreen> {
  bool _isExpanded = false;
  bool _isStartingLesson = false;

  Future<void> _startLesson(Lesson lesson) async {
    if (_isStartingLesson) return;
    setState(() => _isStartingLesson = true);
    try {
      await ref.read(gameStateProvider.notifier).startLesson(lesson.id);
      if (mounted) context.go(AppRoutes.battleLoading);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _isStartingLesson = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final gs = ref.watch(gameStateProvider);
    final user = gs.user;
    final lessonsAsync = ref.watch(townMapProvider);

    if (gs.isLoading) {
      return const Scaffold(
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.pagePadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: Spacing.lg),
                    // Player header
                    Row(
                      children: [
                        HeroAvatar(
                          heroIndex: user.heroIndex,
                          level: user.level,
                          size: 50,
                          animateIdle: true,
                          showShadow: true,
                        ),
                        const SizedBox(width: Spacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Lv ${user.level} ${user.heroClassName}',
                                style: GlossaTypography.labelMedium.copyWith(
                                  color: GlossaColors.blueDeep,
                                ),
                              ),
                              Text(
                                'Ready, ${user.name}?',
                                style: GlossaTypography.headlineLarge,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        SizedBox(
                          width: 58,
                          height: 62,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Lottie.asset(
                                user.streak == 0
                                    ? 'assets/animations/Freezing.json'
                                    : 'assets/animations/Fire.json',
                                width: 58,
                                height: 62,
                                repeat: true,
                                fit: BoxFit.contain,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.md),
                    const SizedBox(height: Spacing.xl),
                    lessonsAsync.when(
                      data: _buildLessonSections,
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) =>
                          Center(child: Text('Error loading lessons: $error')),
                      skipLoadingOnRefresh: false,
                    ),
                    const SizedBox(height: Spacing.xxl),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLessonSections(List<Lesson> lessons) {
    if (lessons.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.xl),
        decoration: BoxDecoration(
          color: GlossaColors.creamPale,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: GlossaColors.blueNavy, width: 2),
          boxShadow: const [GlossaColors.hardCardShadow],
        ),
        child: Column(
          children: [
            const Icon(
              Icons.school_rounded,
              size: 48,
              color: GlossaColors.textSubtle,
            ),
            const SizedBox(height: Spacing.md),
            Text(
              'No lessons available yet. Check back soon!',
              style: GlossaTypography.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Spacing.md),
            GlossaButton(
              label: 'Back to Town',
              onPressed: () => context.go(AppRoutes.town),
            ),
          ],
        ),
      );
    }

    final lessonsByUnit = <int, List<Lesson>>{};
    for (final lesson in lessons) {
      lessonsByUnit.putIfAbsent(lesson.unitId ?? 0, () => []).add(lesson);
    }

    final sections = lessonsByUnit.entries.toList()
      ..sort((first, second) => first.key.compareTo(second.key));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final section in sections)
          _UnitSection(
            unitId: section.key,
            unitTitle: section.value.first.unitTitle,
            clearedInUnit: section.value
                .where((lesson) => lesson.status == LessonStatus.completed)
                .length,
            totalInUnit: section.value.length,
            lessons: _isExpanded
                ? section.value
                : section.value.take(3).toList(),
            onStart: _startLesson,
          ),
        if (lessons.length > 3)
          Center(
            child: GestureDetector(
              onTap: () => setState(() => _isExpanded = !_isExpanded),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: GlossaColors.yellowPrimary,
                  shape: BoxShape.circle,
                  border: Border.all(color: GlossaColors.blueNavy, width: 2),
                ),
                child: Icon(
                  _isExpanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: GlossaColors.textDark,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LessonPathItem extends StatelessWidget {
  final Lesson lesson;
  final bool isLast;
  final void Function(Lesson)? onStart;

  const _LessonPathItem({
    required this.lesson,
    required this.isLast,
    this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Path node
          SizedBox(
            width: 50,
            child: Column(
              children: [
                _statusNode,
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: GlossaColors.blueNavy.withValues(alpha: 0.3),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.sm),
          // Lesson card
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: Spacing.lg),
              child: GlossaCard(
                backgroundColor:
                    lesson.status == LessonStatus.locked ||
                        lesson.status == LessonStatus.unavailable
                    ? GlossaColors.creamPale
                    : GlossaColors.white,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lesson.title,
                            style: GlossaTypography.headlineSmall.copyWith(
                              color:
                                  lesson.status == LessonStatus.locked ||
                                      lesson.status == LessonStatus.unavailable
                                  ? GlossaColors.textSubtle
                                  : GlossaColors.textDark,
                            ),
                          ),
                          if (lesson.isCheckpoint || lesson.isCapstone)
                            Text(
                              lesson.isCapstone ? 'CAPSTONE' : 'CHECKPOINT',
                              style: GlossaTypography.labelSmall.copyWith(
                                color: GlossaColors.redAction,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            '${lesson.plannedExerciseCount} exercises · ${lesson.xpReward} XP',
                            style: GlossaTypography.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    _statusBadge,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget get _statusNode {
    switch (lesson.status) {
      case LessonStatus.completed:
        return Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: GlossaColors.yellowPrimary,
            shape: BoxShape.circle,
            border: Border.all(color: GlossaColors.blueNavy, width: 3),
          ),
          child: const Icon(
            Icons.check_rounded,
            color: GlossaColors.blueNavy,
            size: 30,
          ),
        );
      case LessonStatus.available:
        return Container(
          width: 46,
          height: 46,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: GlossaColors.yellowPrimary,
            shape: BoxShape.circle,
            border: Border.all(color: GlossaColors.blueNavy, width: 3),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: GlossaColors.redAction,
              shape: BoxShape.circle,
              border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
            ),
            child: Center(
              child: Text(
                'GO',
                style: GlossaTypography.labelSmall.copyWith(
                  color: GlossaColors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 10,
                ),
              ),
            ),
          ),
        );
      case LessonStatus.locked:
        return Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: GlossaColors.creamPale,
            shape: BoxShape.circle,
            border: Border.all(color: GlossaColors.disabledGray, width: 2.5),
          ),
          child: Center(
            child: Icon(
              Icons.lock_outline_rounded,
              color: GlossaColors.textSubtle,
              size: 19,
            ),
          ),
        );
      case LessonStatus.unavailable:
        return Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: GlossaColors.creamPale,
            shape: BoxShape.circle,
            border: Border.all(color: GlossaColors.disabledGray, width: 2.5),
          ),
          child: const Icon(
            Icons.lock_outline_rounded,
            color: GlossaColors.textSubtle,
            size: 19,
          ),
        );
    }
  }

  Widget get _statusBadge {
    switch (lesson.status) {
      case LessonStatus.completed:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: GlossaColors.yellowPrimary,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
          ),
          child: Text(
            'Cleared',
            style: GlossaTypography.labelSmall.copyWith(
              color: GlossaColors.textDark,
              fontWeight: FontWeight.w900,
            ),
          ),
        );
      case LessonStatus.available:
        return GestureDetector(
          onTap: onStart == null ? null : () => onStart!(lesson),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: GlossaColors.redAction,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
            ),
            child: Text(
              'Go!',
              style: GlossaTypography.labelSmall.copyWith(
                color: GlossaColors.white,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        );
      case LessonStatus.locked:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFE1E5E5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GlossaColors.textSubtle, width: 2),
          ),
          child: Text(
            'Lv ${lesson.requiredLevel}',
            style: GlossaTypography.labelSmall,
          ),
        );
      case LessonStatus.unavailable:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFE1E5E5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GlossaColors.textSubtle, width: 2),
          ),
          child: Text('Coming soon', style: GlossaTypography.labelSmall),
        );
    }
  }
}

class _UnitSection extends StatelessWidget {
  final int unitId;
  final String? unitTitle;
  final int clearedInUnit;
  final int totalInUnit;
  final List<Lesson> lessons;
  final void Function(Lesson) onStart;

  const _UnitSection({
    required this.unitId,
    required this.unitTitle,
    required this.clearedInUnit,
    required this.totalInUnit,
    required this.lessons,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Spacing.sm,
          runSpacing: Spacing.xs,
          children: [
            Text(
              unitTitle ?? _unitName(unitId),
              style: GlossaTypography.headlineMedium,
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: GlossaColors.yellowPrimary,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: GlossaColors.blueNavy, width: 3),
              ),
              child: Text(
                '$clearedInUnit / $totalInUnit cleared',
                style: GlossaTypography.labelMedium.copyWith(
                  color: GlossaColors.textDark,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.xl),
        ...lessons.map(
          (lesson) => _LessonPathItem(
            lesson: lesson,
            isLast: lessons.last == lesson,
            onStart: onStart,
          ),
        ),
      ],
    );
  }

  String _unitName(int unitId) {
    switch (unitId) {
      case 1:
        return 'Greetings';
      case 2:
        return 'Family';
      case 3:
        return 'Numbers & Colors';
      case 4:
        return 'Food & Drinks';
      case 5:
        return 'Home & Routines';
      default:
        return 'Unit $unitId';
    }
  }
}
