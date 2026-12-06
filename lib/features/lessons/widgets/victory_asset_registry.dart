import 'package:flutter/foundation.dart';

import 'package:glossa_app/core/constants/assets.dart';

/// The four hero evolution families used by the victory celebration.
///
/// The backend calls level 7+ heroes `Master`; the supplied art names the
/// same family `Sage`. Both names resolve to the [sage] archetype.
enum HeroVictoryArchetype { traveler, speaker, guardian, sage }

/// One of the eight hero+gender victory compositions.
@immutable
class HeroVictoryAssetDefinition {
  const HeroVictoryAssetDefinition({
    required this.archetype,
    required this.displayName,
    required this.isFemale,
    required this.assetPath,
    this.usesStaticHeroFallback = false,
  });

  final HeroVictoryArchetype archetype;
  final String displayName;
  final bool isFemale;

  /// The exact Lottie composition selected for this hero identity.
  ///
  /// The path is still authoritative even when the widget needs to use the
  /// static hero fallback: the bundle keeps all eight approved assets, and
  /// the registry remains the one place that knows their mapping.
  final String assetPath;

  /// Whether this identity should show the level-correct hero artwork
  /// instead of the Lottie composition.
  ///
  /// `Fantasy_Speaker_Victory_Animation_v1.json` currently renders no
  /// visible pixels in the approved bundle. Keeping the mapping intact while
  /// marking only this composition avoids showing a blank celebration.
  final bool usesStaticHeroFallback;

  bool get hasAnimatedAsset => !usesStaticHeroFallback;

  /// Stable, test-friendly identity such as `Speaker-girl`.
  String get identity => '$displayName-${isFemale ? 'girl' : 'boy'}';
}

/// Production mapping from the backend hero identity to victory art.
abstract final class HeroVictoryAssetRegistry {
  static const List<HeroVictoryAssetDefinition> all = [
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.traveler,
      displayName: 'Traveler',
      isFemale: false,
      assetPath: AssetPaths.travelerBoyVictory,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.traveler,
      displayName: 'Traveler',
      isFemale: true,
      assetPath: AssetPaths.travelerGirlVictory,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.speaker,
      displayName: 'Speaker',
      isFemale: false,
      assetPath: AssetPaths.speakerBoyVictory,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.speaker,
      displayName: 'Speaker',
      isFemale: true,
      assetPath: AssetPaths.speakerGirlVictory,
      usesStaticHeroFallback: true,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.guardian,
      displayName: 'Guardian',
      isFemale: false,
      assetPath: AssetPaths.guardianBoyVictory,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.guardian,
      displayName: 'Guardian',
      isFemale: true,
      assetPath: AssetPaths.guardianGirlVictory,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.sage,
      displayName: 'Sage',
      isFemale: false,
      assetPath: AssetPaths.sageBoyVictory,
    ),
    HeroVictoryAssetDefinition(
      archetype: HeroVictoryArchetype.sage,
      displayName: 'Sage',
      isFemale: true,
      assetPath: AssetPaths.sageGirlVictory,
    ),
  ];

  /// Resolves an exact composition for the backend class and hero choice.
  ///
  /// An unknown or empty class falls back to the same evolution curve as the
  /// backend, so a partially loaded profile still celebrates as the correct
  /// hero family. `Master` aliases to the Sage art family.
  static HeroVictoryAssetDefinition resolve({
    String? heroClassName,
    required int heroIndex,
    int? heroLevel,
  }) {
    final archetype = _normalizeClass(heroClassName) ??
        _archetypeForLevel(heroLevel ?? 1);
    final isFemale = heroIndex == 1;
    return all.firstWhere(
      (definition) =>
          definition.archetype == archetype &&
          definition.isFemale == isFemale,
    );
  }

  static HeroVictoryArchetype? _normalizeClass(String? heroClassName) {
    final normalized = heroClassName?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return null;
    if (normalized.startsWith('traveler')) {
      return HeroVictoryArchetype.traveler;
    }
    if (normalized.startsWith('speaker')) {
      return HeroVictoryArchetype.speaker;
    }
    if (normalized.startsWith('guardian')) {
      return HeroVictoryArchetype.guardian;
    }
    if (normalized.startsWith('sage') || normalized.startsWith('master')) {
      return HeroVictoryArchetype.sage;
    }
    return null;
  }

  static HeroVictoryArchetype _archetypeForLevel(int level) {
    if (level <= 2) return HeroVictoryArchetype.traveler;
    if (level <= 4) return HeroVictoryArchetype.speaker;
    if (level <= 6) return HeroVictoryArchetype.guardian;
    return HeroVictoryArchetype.sage;
  }
}
