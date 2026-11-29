import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/features/profile/providers/word_inventory_provider.dart';
import 'package:glossa_app/shared/models/word_inventory.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  String _selectedCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final inventory = ref.watch(wordInventoryProvider);
    return Scaffold(
      backgroundColor: GlossaColors.creamBackground,
      body: SafeArea(
        child: inventory.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _InventoryError(
            message: error.toString().replaceFirst('Exception: ', ''),
            onRetry: () => ref.invalidate(wordInventoryProvider),
          ),
          data: _buildInventory,
        ),
      ),
    );
  }

  Widget _buildInventory(WordInventory inventory) {
    final visibleWords = _selectedCategory == 'All'
        ? inventory.words
        : inventory.words
              .where((word) => word.category == _selectedCategory)
              .toList();
    final progress = inventory.totalWordCount == 0
        ? 0.0
        : (inventory.learnedWordCount / inventory.totalWordCount).clamp(
            0.0,
            1.0,
          );

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.pagePadding,
            Spacing.md,
            Spacing.pagePadding,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: GlossaColors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: GlossaColors.blueNavy,
                          width: 2,
                        ),
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => context.pop(),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: GlossaColors.blueNavy,
                        ),
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'My Inventory',
                            style: GlossaTypography.headlineLarge,
                          ),
                          Text(
                            'Your discovered words',
                            style: GlossaTypography.labelSmall.copyWith(
                              color: GlossaColors.blueDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${inventory.learnedWordCount} of ${inventory.totalWordCount} words - ${(progress * 100).round()}% of the course',
                      style: GlossaTypography.labelSmall.copyWith(
                        color: GlossaColors.blueDeep,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.xs),
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _CategoryChip(
                        label:
                            'All ${inventory.learnedWordCount} / ${inventory.totalWordCount}',
                        selected: _selectedCategory == 'All',
                        onTap: () => setState(() => _selectedCategory = 'All'),
                      ),
                      for (final category in inventory.categories)
                        _CategoryChip(
                          label:
                              '$category ${inventory.words.where((word) => word.category == category).length}',
                          selected: _selectedCategory == category,
                          onTap: () =>
                              setState(() => _selectedCategory = category),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.md),
              ],
            ),
          ),
        ),
        if (visibleWords.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(Spacing.xl),
                child: Text(
                  _selectedCategory == 'All'
                      ? 'Complete a lesson to add words to your inventory.'
                      : 'No learned words in $_selectedCategory yet.',
                  textAlign: TextAlign.center,
                  style: GlossaTypography.bodyMedium,
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.pagePadding,
              0,
              Spacing.pagePadding + 6,
              Spacing.xl + 8,
            ),
            sliver: SliverGrid.builder(
              itemCount: visibleWords.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: Spacing.md,
                mainAxisSpacing: Spacing.md,
                childAspectRatio: 1.12,
              ),
              itemBuilder: (context, index) =>
                  _WordCard(word: visibleWords[index]),
            ),
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: Spacing.xs),
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? GlossaColors.yellowPrimary : GlossaColors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: GlossaColors.blueNavy, width: 3),
        ),
        child: Text(
          label,
          style: GlossaTypography.labelMedium.copyWith(
            color: GlossaColors.textDark,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    ),
  );
}

class _WordCard extends StatelessWidget {
  const _WordCard({required this.word});

  final InventoryWord word;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Spacing.sm),
    decoration: BoxDecoration(
      color: GlossaColors.white,
      borderRadius: BorderRadius.circular(Spacing.cardRadius),
      border: Border.all(color: GlossaColors.blueNavy, width: 2),
      boxShadow: const [GlossaColors.hardCardShadow],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          word.newari,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GlossaTypography.devanagariMedium.copyWith(fontSize: 20),
        ),
        Text(
          word.romanization,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GlossaTypography.bodySmall.copyWith(
            color: GlossaColors.textSubtle,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 3),
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(
              word.english,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GlossaTypography.labelMedium.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
        Row(
          children: List.generate(
            3,
            (_) => Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 3),
              decoration: BoxDecoration(
                color: GlossaColors.yellowPrimary,
                shape: BoxShape.circle,
                border: Border.all(color: GlossaColors.blueNavy, width: 1),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _InventoryError extends StatelessWidget {
  const _InventoryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: Spacing.md),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
