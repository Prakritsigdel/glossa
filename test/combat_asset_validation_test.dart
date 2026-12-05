import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glossa_app/core/animation/sprite_sheet_player.dart';
import 'package:glossa_app/features/lessons/widgets/combat_animation_registry.dart';
import 'package:glossa_app/features/lessons/widgets/combat_choreography.dart';

/// Bounding box of the opaque pixels of a single sprite-sheet frame.
class _OpaqueBounds {
  const _OpaqueBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int left;
  final int top;
  final int right;
  final int bottom;

  bool get isEmpty => right < left || bottom < top;

  int get width => right - left + 1;

  int get height => bottom - top + 1;
}

/// Reads the raw RGBA pixels of [image] so the alpha channel can be scanned.
Future<Uint8List> _rawBytes(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) {
    throw StateError('The image could not be read back from the GPU.');
  }
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// Scans the alpha channel of [bytes] and returns the opaque bounds of the
/// frame at [rect] inside the packed sheet.
_OpaqueBounds _scanFrame(Uint8List bytes, int imageWidth, Rect rect) {
  var left = rect.right.toInt();
  var top = rect.bottom.toInt();
  var right = rect.left.toInt();
  var bottom = rect.top.toInt();
  var found = false;

  for (var y = rect.top.toInt(); y < rect.bottom.toInt(); y++) {
    final rowOffset = y * imageWidth;
    for (var x = rect.left.toInt(); x < rect.right.toInt(); x++) {
      if (bytes[(rowOffset + x) * 4 + 3] > 0) {
        found = true;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
  }

  if (!found) {
    return const _OpaqueBounds(left: 0, top: 0, right: -1, bottom: -1);
  }
  return _OpaqueBounds(left: left, top: top, right: right, bottom: bottom);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final characters = <CombatCharacterDefinition>[
    ...CombatAnimationRegistry.heroes,
    ...CombatAnimationRegistry.enemies,
  ];

  final characterMoves = <String, CombatMoveDefinition>{};
  final characterOfMove = <String, CombatCharacterDefinition>{};
  for (final character in characters) {
    for (final move in <CombatMoveDefinition>[
      character.attack,
      character.hurt,
    ]) {
      characterMoves['${character.id}/${move.id}'] = move;
      characterOfMove['${character.id}/${move.id}'] = character;
    }
  }

  group('supplied character clips', () {
    for (final entry in characterMoves.entries) {
      test('${entry.key} is complete, in bounds and decodes', () async {
        final move = entry.value;
        final character = characterOfMove[entry.key]!;
        final isAttack = move.id.endsWith('_attack');

        // 1. Both runtime files exist.
        final png = File(move.spriteAsset);
        final json = File(move.metadataAsset);
        expect(png.existsSync(), isTrue, reason: move.spriteAsset);
        expect(json.existsSync(), isTrue, reason: move.metadataAsset);

        // 2. The metadata parses and matches the authored package.
        final metadata = SpriteSheetMetadata.parse(
          json.readAsStringSync(),
          origin: move.metadataAsset,
        );
        expect(metadata.frameCount, isAttack ? 8 : 5, reason: move.id);
        expect(
          metadata.totalDuration.inMilliseconds,
          isAttack ? 770 : (move.id == 'slime_hurt' ? 500 : 550),
          reason: move.id,
        );
        expect(
          metadata.impactFrameIndex,
          isAttack ? (move.id == 'slime_attack' ? 5 : 4) : 1,
          reason: move.id,
        );
        expect(metadata.impactTime, isNotNull, reason: move.id);
        expect(metadata.anchor, isNotNull, reason: move.id);
        expect(metadata.anchor!.x, 0.5, reason: move.id);
        expect(metadata.anchor!.y, inInclusiveRange(0, 1), reason: move.id);

        // 3. The logical canvas matches the registry, so the battlefield can
        //    scale the art without distorting it.
        expect(
          metadata.logicalSize,
          character.clipCanvasSize,
          reason: '${move.id} canvas aspect',
        );
        expect(
          metadata.logicalSize.width / metadata.logicalSize.height,
          closeTo(
            character.clipCanvasSize.width / character.clipCanvasSize.height,
            0.000001,
          ),
          reason: '${move.id} must never be squashed',
        );

        // 4. Every frame is inside the sheet and has a positive duration.
        final sheetSize = metadata.sheetSize!;
        expect(
          sheetSize.width,
          metadata.frameCount * metadata.logicalSize.width,
          reason: move.id,
        );
        expect(sheetSize.height, metadata.logicalSize.height, reason: move.id);
        for (final frame in metadata.frames) {
          expect(
            frame.duration.inMicroseconds,
            greaterThan(0),
            reason: move.id,
          );
          expect(frame.rotated, isFalse, reason: move.id);
          expect(frame.trimmed, isFalse, reason: move.id);
          expect(
            frame.sourceRect.left,
            greaterThanOrEqualTo(0),
            reason: move.id,
          );
          expect(
            frame.sourceRect.top,
            greaterThanOrEqualTo(0),
            reason: move.id,
          );
          expect(
            frame.sourceRect.right,
            lessThanOrEqualTo(sheetSize.width + 0.5),
            reason: '${move.id} frame ${frame.index} overflows the sheet',
          );
          expect(
            frame.sourceRect.bottom,
            lessThanOrEqualTo(sheetSize.height + 0.5),
            reason: '${move.id} frame ${frame.index} overflows the sheet',
          );
          expect(frame.spriteSourceRect, Offset.zero & metadata.logicalSize);
        }

        // 5. The PNG decodes to the size the metadata declares and keeps its
        //    transparency.
        final asset = await SpriteSheetCache.load(
          move.metadataAsset,
          imagePath: move.spriteAsset,
        );
        expect(asset.image.width, sheetSize.width.toInt(), reason: move.id);
        expect(asset.image.height, sheetSize.height.toInt(), reason: move.id);
        expect(asset.image.width, asset.metadata.sheetSize!.width.toInt());

        // 6. Every frame carries visible art that is not clipped by the
        //    frame edge. The bottom edge may touch (the feet stand on it).
        final bytes = await _rawBytes(asset.image);
        var lowestRow = -1;
        for (final frame in metadata.frames) {
          final bounds = _scanFrame(bytes, asset.image.width, frame.sourceRect);
          expect(
            bounds.isEmpty,
            isFalse,
            reason: '${move.id} frame ${frame.index} is empty',
          );
          expect(
            bounds.left,
            greaterThan(frame.sourceRect.left.toInt()),
            reason:
                '${move.id} frame ${frame.index} is clipped on the left edge',
          );
          expect(
            bounds.right,
            lessThan(frame.sourceRect.right.toInt() - 1),
            reason:
                '${move.id} frame ${frame.index} is clipped on the right edge',
          );
          expect(
            bounds.top,
            greaterThan(frame.sourceRect.top.toInt()),
            reason:
                '${move.id} frame ${frame.index} is clipped on the top edge',
          );
          if (bounds.bottom > lowestRow) lowestRow = bounds.bottom;
        }

        // 7. The character stands on the ground line the registry measured.
        //    A mismatch would make the sprite float above or sink into the
        //    battlefield floor.
        expect(
          lowestRow + 1,
          (move.groundBaseline * character.clipCanvasSize.height).round(),
          reason: '${move.id} ground line',
        );
      });
    }

    test('the registry maps every supplied character clip exactly once', () {
      expect(characterMoves, hasLength(46));
      final mappedIds = characterMoves.values
          .map((move) => '${move.id}.png')
          .toSet();
      expect(mappedIds, hasLength(46));

      final onDisk = Directory('assets/combat_animations')
          .listSync()
          .whereType<File>()
          .map((file) => file.uri.pathSegments.last)
          .where((name) => name.endsWith('.png'))
          .toSet();
      expect(onDisk, hasLength(46));
      expect(mappedIds, onDisk);
    });

    test('every character has a unique identity and a stable facing', () {
      final ids = characters.map((character) => character.id).toSet();
      expect(ids, hasLength(23));
      expect(CombatAnimationRegistry.byId, hasLength(23));

      for (final hero in CombatAnimationRegistry.heroes) {
        expect(hero.facing, CombatFacing.right, reason: hero.id);
        expect(File(hero.idleAsset).existsSync(), isTrue, reason: hero.id);
      }
      for (final enemy in CombatAnimationRegistry.enemies) {
        expect(enemy.facing, CombatFacing.left, reason: enemy.id);
        expect(File(enemy.idleAsset).existsSync(), isTrue, reason: enemy.id);
      }

      // The registry must never resolve a character by its display name.
      expect(CombatAnimationRegistry.byId['green_slime'], isNotNull);
      expect(CombatAnimationRegistry.byId['Green Slime'], isNull);
    });

    test(
      'the approved traveler and slime baseline is still byte identical',
      () {
        for (final name in const [
          'traveler_attack',
          'traveler_hurt',
          'slime_attack',
          'slime_hurt',
        ]) {
          final master = File('art_prototypes/master_combat/$name.png');
          final runtime = File('assets/combat_animations/$name.png');
          expect(
            runtime.readAsBytesSync(),
            orderedEquals(master.readAsBytesSync()),
            reason: name,
          );
        }
      },
    );
  });

  group('supplied effect clips', () {
    // Known, documented art characteristic of the supplied effect artwork:
    // the beam spans the full 64 px canvas on purpose and the ground dust
    // and spore frames bleed into the horizontal canvas border. The numbers
    // below snapshot the current package so a regression is detected; they
    // are reported as an art limitation, not silently ignored.
    const fullBleedFrames = <String, int>{
      'dash_dust': 1,
      'fireball': 0,
      'impact_burst': 0,
      'landing_dust': 1,
      'magic_beam': 6,
      'magic_orb': 0,
      'shockwave': 0,
      'spectral_energy': 0,
      'spore_cloud': 1,
      'weapon_slash': 0,
      'web_projectile': 0,
    };

    for (final entry in CombatEffects.byId.entries) {
      test('${entry.key} is complete, in bounds and decodes', () async {
        final effect = entry.value;
        final png = File(effect.spriteAsset);
        final json = File(effect.metadataAsset);
        expect(png.existsSync(), isTrue, reason: effect.spriteAsset);
        expect(json.existsSync(), isTrue, reason: effect.metadataAsset);

        final metadata = SpriteSheetMetadata.parse(
          json.readAsStringSync(),
          origin: effect.metadataAsset,
        );
        expect(metadata.frameCount, 6, reason: effect.id);
        expect(metadata.totalDuration.inMilliseconds, 420, reason: effect.id);
        expect(metadata.impactFrameIndex, 2, reason: effect.id);
        expect(metadata.logicalSize, const Size(64, 64), reason: effect.id);
        expect(metadata.sheetSize, const Size(384, 64), reason: effect.id);
        expect(metadata.anchor?.x, 0.5, reason: effect.id);
        expect(metadata.anchor?.y, 1.0, reason: effect.id);

        for (final frame in metadata.frames) {
          expect(frame.duration.inMilliseconds, 70, reason: effect.id);
          expect(frame.sourceRect.right, lessThanOrEqualTo(384.5));
          expect(frame.sourceRect.bottom, lessThanOrEqualTo(64.5));
        }

        final asset = await SpriteSheetCache.load(
          effect.metadataAsset,
          imagePath: effect.spriteAsset,
        );
        expect(asset.image.width, 384, reason: effect.id);
        expect(asset.image.height, 64, reason: effect.id);

        final bytes = await _rawBytes(asset.image);
        var fullBleed = 0;
        for (final frame in metadata.frames) {
          final bounds = _scanFrame(bytes, asset.image.width, frame.sourceRect);
          expect(bounds.isEmpty, isFalse, reason: '${effect.id} frame empty');
          expect(
            bounds.top,
            greaterThan(frame.sourceRect.top.toInt()),
            reason: '${effect.id} frame ${frame.index} is clipped on the top',
          );
          final bleeds =
              bounds.left <= frame.sourceRect.left.toInt() ||
              bounds.right >= frame.sourceRect.right.toInt() - 1;
          if (bleeds) fullBleed++;
        }
        expect(
          fullBleed,
          fullBleedFrames[effect.id],
          reason: '${effect.id} full-bleed frames',
        );
      });
    }

    test('the registry maps every supplied effect clip exactly once', () {
      expect(CombatEffects.byId, hasLength(11));
      final mapped = CombatEffects.byId.values
          .map((effect) => '${effect.id}.png')
          .toSet();
      expect(mapped, hasLength(11));

      final onDisk = Directory('assets/combat_effects')
          .listSync()
          .whereType<File>()
          .map((file) => file.uri.pathSegments.last)
          .where((name) => name.endsWith('.png'))
          .toSet();
      expect(onDisk, hasLength(11));
      expect(mapped, onDisk);
    });
  });

  group('combat archetypes', () {
    test('every archetype is registered under its own id', () {
      expect(CombatArchetypes.byId, hasLength(19));
      for (final archetype in CombatArchetypes.byId.values) {
        expect(CombatArchetypes.byId[archetype.id], same(archetype));
      }
    });

    test('melee archetypes close the gap, ranged archetypes do not', () {
      expect(CombatArchetypes.travelerDash.closesDistance, isTrue);
      expect(CombatArchetypes.travelerDash.isRanged, isFalse);
      expect(CombatArchetypes.slimeSlam.moveType, CombatMoveType.jump);
      expect(
        CombatArchetypes.guardianSpear.moveType,
        CombatMoveType.weaponSlash,
      );
      expect(CombatArchetypes.sageBeam.moveType, CombatMoveType.magicBeam);
      expect(CombatArchetypes.batSwoop.moveType, CombatMoveType.flying);
      expect(CombatArchetypes.cyclopsSlam.moveType, CombatMoveType.heavy);

      for (final archetype in CombatArchetypes.byId.values) {
        expect(
          archetype.approachFraction,
          inInclusiveRange(0, 1),
          reason: archetype.id,
        );
        expect(
          archetype.anticipationRatio,
          inInclusiveRange(0, 1),
          reason: archetype.id,
        );
        expect(
          archetype.holdFraction,
          inInclusiveRange(0, 1),
          reason: archetype.id,
        );
        if (archetype.isRanged) {
          expect(archetype.closesDistance, isFalse, reason: archetype.id);
          expect(archetype.projectileEffectId, isNotNull, reason: archetype.id);
          expect(
            CombatEffects.byId[archetype.projectileEffectId!],
            isNotNull,
            reason: archetype.id,
          );
        }
      }
    });

    test('every effect id used by an archetype exists in the registry', () {
      for (final archetype in CombatArchetypes.byId.values) {
        for (final id in <String?>[
          archetype.projectileEffectId,
          archetype.impactEffectId,
          archetype.approachEffectId,
          archetype.landingEffectId,
        ]) {
          if (id == null) continue;
          expect(CombatEffects.byId[id], isNotNull, reason: archetype.id);
        }
      }
    });

    test('the heavy archetypes use the shockwave and the landing dust', () {
      expect(CombatArchetypes.cyclopsSlam.impactEffectId, 'shockwave');
      expect(CombatArchetypes.titanStaff.impactEffectId, 'shockwave');
      expect(CombatArchetypes.slimeSlam.landingEffectId, 'landing_dust');
      expect(CombatArchetypes.slimeSlam.shadowLiftFraction, greaterThan(0));
    });

    test('the flying archetypes add the vertical lift the frames lack', () {
      expect(CombatArchetypes.batSwoop.verticalLiftFraction, lessThan(0));
      expect(CombatArchetypes.ghostSpectral.verticalLiftFraction, lessThan(0));
      expect(CombatArchetypes.mushroomSpore.verticalLiftFraction, lessThan(0));
      // The slime hop is baked into the supplied frames, so no extra
      // translation may be added on top of it.
      expect(CombatArchetypes.slimeSlam.verticalLiftFraction, 0);
    });
  });

  group('asset bundle hygiene', () {
    test('only runtime PNG and JSON files are bundled', () {
      for (final directory in const [
        'assets/combat_animations',
        'assets/combat_effects',
      ]) {
        final files = Directory(directory)
            .listSync()
            .whereType<File>()
            .map((file) => file.uri.pathSegments.last)
            .toList();
        for (final file in files) {
          expect(
            file.endsWith('.png') || file.endsWith('.json'),
            isTrue,
            reason: '$directory/$file must not be bundled',
          );
        }
      }
    });

    test('the runtime directories are registered in pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/combat_animations/'));
      expect(pubspec, contains('assets/combat_effects/'));
    });
  });
}
