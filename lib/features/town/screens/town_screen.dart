import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/features/town/widgets/lesson_path.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

class TownScreen extends ConsumerStatefulWidget {
  const TownScreen({super.key});

  @override
  ConsumerState<TownScreen> createState() => _TownScreenState();
}

class _TownScreenState extends ConsumerState<TownScreen> {
  bool _isStartingLesson = false;
  String? _selectedLessonId;
  bool _isCardOpen = false;
  Timer? _cardCloseTimer;

  final Map<String, GlobalKey> _nodeKeys = {};
  final GlobalKey _bodyKey = GlobalKey(debugLabel: 'town-body');
  final GlobalKey _headerKey = GlobalKey(debugLabel: 'town-header');

  @override
  void dispose() {
    _cardCloseTimer?.cancel();
    super.dispose();
  }

  GlobalKey _nodeKeyFor(String lessonId) => _nodeKeys.putIfAbsent(
    lessonId,
    () => GlobalKey(debugLabel: 'lesson-node-$lessonId'),
  );

  Future<void> _startLesson(Lesson lesson) async {
    if (_isStartingLesson) return;
    _dismissCard(immediate: true);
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

  void _handleLessonTap(Lesson lesson) {
    if (_selectedLessonId == lesson.id && _isCardOpen) {
      _dismissCard();
      return;
    }
    _cardCloseTimer?.cancel();
    setState(() {
      _selectedLessonId = lesson.id;
      _isCardOpen = true;
    });
  }

  void _dismissCard({bool immediate = false}) {
    if (_selectedLessonId == null || (!_isCardOpen && !immediate)) return;
    _cardCloseTimer?.cancel();

    if (immediate) {
      setState(() {
        _isCardOpen = false;
        _selectedLessonId = null;
      });
      return;
    }

    setState(() => _isCardOpen = false);
    _cardCloseTimer = Timer(GlossaMotion.modal, () {
      if (!mounted || _isCardOpen) return;
      setState(() => _selectedLessonId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final gs = ref.watch(gameStateProvider);
    final user = gs.user;
    final lessonsAsync = ref.watch(townMapProvider);
    final lessons = lessonsAsync.valueOrNull ?? const <Lesson>[];
    final selectedLesson = _selectedLessonIn(lessons);

    if (gs.isLoading) {
      return const Scaffold(
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => _dismissCard(),
          child: Stack(
            key: _bodyKey,
            children: [
              Positioned.fill(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification is ScrollStartNotification) {
                      _dismissCard();
                    }
                    return false;
                  },
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.pagePadding,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: Spacing.lg),
                        Row(
                          key: _headerKey,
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
                                    style: GlossaTypography.labelMedium
                                        .copyWith(color: GlossaColors.blueDeep),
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
                          error: (error, _) => Center(
                            child: Text('Error loading lessons: $error'),
                          ),
                          skipLoadingOnRefresh: false,
                        ),
                        const SizedBox(height: Spacing.xxl),
                      ],
                    ),
                  ),
                ),
              ),
              if (selectedLesson != null)
                _buildLessonCardOverlay(selectedLesson, lessons),
            ],
          ),
        ),
      ),
    );
  }

  Lesson? _selectedLessonIn(List<Lesson> lessons) {
    if (_selectedLessonId == null) return null;
    for (final lesson in lessons) {
      if (lesson.id == _selectedLessonId) return lesson;
    }
    return null;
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

    final children = <Widget>[];
    var startIndex = 0;
    for (final section in sections) {
      children.add(
        _UnitSection(
          unitId: section.key,
          unitTitle: section.value.first.unitTitle,
          clearedInUnit: section.value
              .where((lesson) => lesson.status == LessonStatus.completed)
              .length,
          totalInUnit: section.value.length,
          lessons: section.value,
          startIndex: startIndex,
          selectedLessonId: _selectedLessonId,
          isCardOpen: _isCardOpen,
          onLessonTap: _handleLessonTap,
          nodeKeyFor: _nodeKeyFor,
        ),
      );
      startIndex += section.value.length;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _buildLessonCardOverlay(Lesson lesson, List<Lesson> lessons) {
    final bodyBox = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    final anchorBox =
        _nodeKeys[lesson.id]?.currentContext?.findRenderObject() as RenderBox?;
    if (bodyBox == null ||
        anchorBox == null ||
        !bodyBox.hasSize ||
        !anchorBox.hasSize) {
      return const SizedBox.shrink();
    }

    final bodySize = bodyBox.size;
    final nodeTopLeft = bodyBox.globalToLocal(
      anchorBox.localToGlobal(Offset.zero),
    );
    final nodeSize = anchorBox.size;

    double headerBottom = 0;
    final headerBox =
        _headerKey.currentContext?.findRenderObject() as RenderBox?;
    if (headerBox != null && headerBox.hasSize) {
      headerBottom =
          bodyBox.globalToLocal(headerBox.localToGlobal(Offset.zero)).dy +
          headerBox.size.height;
    }

    final minTop = math.max(Spacing.sm, headerBottom + Spacing.sm);
    final availableWidth = math.max(
      180.0,
      bodySize.width - Spacing.pagePadding * 2,
    );
    final cardWidth = math.min(340.0, availableWidth);
    final leftBound = Spacing.pagePadding;
    final rightBound = math.max(
      leftBound,
      bodySize.width - Spacing.pagePadding - cardWidth,
    );
    final left = (nodeTopLeft.dx + nodeSize.width / 2 - cardWidth / 2)
        .clamp(leftBound, rightBound)
        .toDouble();

    final belowTop = nodeTopLeft.dy + nodeSize.height + Spacing.sm;
    final bottomLimit = bodySize.height - Spacing.lg;
    final spaceBelow = bottomLimit - belowTop;
    final spaceAbove = nodeTopLeft.dy - Spacing.sm - minTop;
    final maxCardHeight = math.max(120.0, bottomLimit - minTop);

    final double top;
    final double maxHeight;
    if (spaceBelow >= 140 && spaceBelow >= spaceAbove) {
      top = math.max(belowTop, minTop);
      maxHeight = math
          .min(360.0, spaceBelow)
          .clamp(120.0, maxCardHeight)
          .toDouble();
    } else if (spaceAbove >= 140) {
      maxHeight = math
          .min(360.0, spaceAbove)
          .clamp(120.0, maxCardHeight)
          .toDouble();
      top = nodeTopLeft.dy - Spacing.sm - maxHeight;
    } else {
      // Very short viewport: prefer the roomier side and let the card scroll.
      maxHeight = math
          .max(spaceBelow, spaceAbove)
          .clamp(120.0, maxCardHeight)
          .toDouble();
      top = spaceBelow >= spaceAbove
          ? math.max(belowTop, minTop)
          : nodeTopLeft.dy - Spacing.sm - maxHeight;
    }
    final clampedTop = top
        .clamp(minTop, math.max(minTop, bottomLimit - maxHeight))
        .toDouble();

    final lessonNumber =
        lessons.indexWhere((candidate) => candidate.id == lesson.id) + 1;

    return Positioned(
      left: left,
      top: clampedTop,
      width: cardWidth,
      child: AnimatedSwitcher(
        duration: GlossaMotion.modal,
        switchInCurve: GlossaMotion.enter,
        switchOutCurve: GlossaMotion.exit,
        transitionBuilder: (child, animation) {
          final scale = Tween<double>(begin: 0.96, end: 1).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(scale: scale, child: child),
          );
        },
        child: !_isCardOpen
            ? const SizedBox.shrink(key: ValueKey('closed'))
            : ConstrainedBox(
                key: ValueKey(lesson.id),
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: SingleChildScrollView(
                  child: LessonInfoCard(
                    lesson: lesson,
                    lessonNumber: lessonNumber,
                    userLevel: ref.read(gameStateProvider).user.level,
                    onDismiss: _dismissCard,
                    onBegin: () => _startLesson(lesson),
                  ),
                ),
              ),
      ),
    );
  }
}

class _UnitSection extends StatelessWidget {
  const _UnitSection({
    required this.unitId,
    required this.unitTitle,
    required this.clearedInUnit,
    required this.totalInUnit,
    required this.lessons,
    required this.startIndex,
    required this.selectedLessonId,
    required this.isCardOpen,
    required this.onLessonTap,
    required this.nodeKeyFor,
  });

  final int unitId;
  final String? unitTitle;
  final int clearedInUnit;
  final int totalInUnit;
  final List<Lesson> lessons;
  final int startIndex;
  final String? selectedLessonId;
  final bool isCardOpen;
  final ValueChanged<Lesson> onLessonTap;
  final GlobalKey Function(String lessonId) nodeKeyFor;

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
        LessonPath(
          lessons: lessons,
          startIndex: startIndex,
          selectedLessonId: selectedLessonId,
          isCardOpen: isCardOpen,
          onLessonTap: onLessonTap,
          nodeKeyFor: nodeKeyFor,
        ),
        const SizedBox(height: Spacing.lg),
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
