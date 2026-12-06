import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Final onboarding step: confirm the language course the learner will study.
class LanguageSelectionScreen extends ConsumerStatefulWidget {
  const LanguageSelectionScreen({super.key});

  @override
  ConsumerState<LanguageSelectionScreen> createState() =>
      _LanguageSelectionScreenState();
}

class _LanguageSelectionScreenState
    extends ConsumerState<LanguageSelectionScreen> {
  List<Course> _courses = const [];
  String? _selectedCourseId = SupportedCourses.englishToNewari;
  String? _loadError;
  String? _submitError;
  bool _isLoading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  Future<void> _loadCourses() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final allCourses = await ref.read(backendApiProvider).courses();
      final available = allCourses
          .where(
            (course) =>
                course.isPublished && SupportedCourses.ids.contains(course.id),
          )
          .toList();
      if (!mounted) return;

      final selectedStillAvailable = available.any(
        (course) => course.id == _selectedCourseId,
      );
      setState(() {
        _courses = available;
        if (!selectedStillAvailable) {
          _selectedCourseId = available.isEmpty ? null : available.first.id;
        }
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _courses = const [];
        _selectedCourseId = null;
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.characterSelect);
    }
  }

  Future<void> _handleBeginQuest() async {
    final courseId = _selectedCourseId;
    if (courseId == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final gameState = ref.read(gameStateProvider);
      if (gameState.user.activeCourseId != courseId) {
        await ref.read(gameStateProvider.notifier).enrollInCourse(courseId);
      }
      if (!mounted) return;
      context.go(AppRoutes.townLoading);
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitError = error.toString());
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(gameStateProvider).user;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.pagePadding,
                  Spacing.sm,
                  Spacing.pagePadding,
                  Spacing.xl,
                ),
                sliver: SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 44,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: GlossaColors.blueNavy,
                              size: 28,
                            ),
                            onPressed: _isSubmitting ? null : _handleBack,
                          ),
                        ),
                      ),
                      const SizedBox(height: Spacing.md),
                      Text(
                        'Choose your language',
                        style: GlossaTypography.displayMedium.copyWith(
                          fontSize: 30,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: Spacing.sm),
                      Text(
                        'English-to-Newari is the currently available course. More languages are planned for future updates.',
                        style: GlossaTypography.bodyMedium.copyWith(
                          color: GlossaColors.textSubtle,
                        ),
                      ),
                      const SizedBox(height: Spacing.xl),
                      _buildCourseArea(),
                      const SizedBox(height: Spacing.md),
                      Center(
                        child: Text(
                          'More languages coming in the future',
                          style: GlossaTypography.bodySmall.copyWith(
                            fontSize: 11,
                            color: GlossaColors.textSubtle.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: Spacing.xl),
                      _HeroJourneyMessage(
                        heroIndex: user.heroIndex,
                        level: user.level,
                      ),
                      const SizedBox(height: Spacing.lg),
                      if (_submitError != null) ...[
                        Text(
                          _submitError!,
                          style: GlossaTypography.bodySmall.copyWith(
                            color: GlossaColors.errorRed,
                          ),
                        ),
                        const SizedBox(height: Spacing.sm),
                      ],
                      GlossaButton(
                        label: 'Begin quest',
                        loadingLabel: 'Beginning quest...',
                        isLoading: _isSubmitting,
                        onPressed: _isLoading || _selectedCourseId == null
                            ? null
                            : _handleBeginQuest,
                      ),
                      const SizedBox(height: Spacing.md),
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

  Widget _buildCourseArea() {
    if (_isLoading) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.xxl,
        ),
        decoration: BoxDecoration(
          color: GlossaColors.creamPale,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: GlossaColors.blueDeep,
              ),
            ),
            SizedBox(width: Spacing.md),
            Flexible(
              child: Text(
                'Finding available languages...',
                style: GlossaTypography.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }

    if (_loadError != null || _courses.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.lg),
        decoration: BoxDecoration(
          color: GlossaColors.creamPale,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
          boxShadow: const [GlossaColors.hardCardShadow],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _loadError == null
                  ? 'No language courses are available yet.'
                  : 'Unable to load languages.',
              style: GlossaTypography.headlineSmall,
            ),
            if (_loadError != null) ...[
              const SizedBox(height: Spacing.xs),
              Text(_loadError!, style: GlossaTypography.bodySmall),
            ],
            const SizedBox(height: Spacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _loadCourses,
                child: Text(
                  'Try again',
                  style: GlossaTypography.labelMedium.copyWith(
                    color: GlossaColors.blueDeep,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (final course in _courses)
          Padding(
            padding: EdgeInsets.only(
              bottom: course == _courses.last ? 0 : Spacing.md,
            ),
            child: _LanguageCourseCard(
              course: course,
              isSelected: course.id == _selectedCourseId,
              onTap: _isSubmitting
                  ? null
                  : () => setState(() => _selectedCourseId = course.id),
            ),
          ),
      ],
    );
  }
}

class _LanguageCourseCard extends StatelessWidget {
  final Course course;
  final bool isSelected;
  final VoidCallback? onTap;

  const _LanguageCourseCard({
    required this.course,
    required this.isSelected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlossaCard(
      isSelected: isSelected,
      onTap: onTap,
      padding: const EdgeInsets.all(Spacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LanguageGlyph(course: course),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  course.targetLanguage.nameNative,
                  style: GlossaTypography.devanagariMedium.copyWith(
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  course.targetLanguage.nameEnglish,
                  style: GlossaTypography.headlineMedium,
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  course.directionLabel,
                  style: GlossaTypography.bodySmall.copyWith(
                    color: GlossaColors.textSubtle,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: GlossaColors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    course.id == SupportedCourses.englishToNewari
                        ? 'Starter language'
                        : 'Available language',
                    style: GlossaTypography.labelSmall.copyWith(
                      color: GlossaColors.blueDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isSelected)
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: GlossaColors.white,
                shape: BoxShape.circle,
                border: Border.all(color: GlossaColors.blueNavy, width: 2),
              ),
              child: const Icon(
                Icons.check_rounded,
                color: GlossaColors.redAction,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}

class _LanguageGlyph extends StatelessWidget {
  final Course course;

  const _LanguageGlyph({required this.course});

  String get _glyph {
    if (course.id == SupportedCourses.englishToNewari) return 'न';
    final native = course.targetLanguage.nameNative.trim();
    return native.isEmpty ? 'अ' : String.fromCharCodes(native.runes.take(1));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: GlossaColors.creamPale,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GlossaColors.blueNavy, width: 2),
      ),
      child: Text(
        _glyph,
        style: GlossaTypography.devanagariMedium.copyWith(
          fontSize: 26,
          color: GlossaColors.blueNavy,
        ),
      ),
    );
  }
}

class _HeroJourneyMessage extends StatelessWidget {
  final int heroIndex;
  final int level;

  const _HeroJourneyMessage({required this.heroIndex, required this.level});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        HeroAvatar(
          heroIndex: heroIndex,
          level: level,
          size: 60,
          animateIdle: true,
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: Text(
            'Your hero begins the journey in the language of home.',
            style: GlossaTypography.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
