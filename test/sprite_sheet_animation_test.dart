import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glossa_app/core/animation/sprite_sheet_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sprite sheet metadata', () {
    const expected = <String, _SheetExpectation>{
      'traveler_attack': _SheetExpectation(
        frameCount: 8,
        durations: [100, 90, 100, 70, 80, 100, 110, 120],
        impactFrame: 4,
        impactMilliseconds: 360,
        totalMilliseconds: 770,
        anchorX: 0.5,
        anchorY: 1,
        sheetSize: Size(1568, 238),
        logicalSize: Size(196, 238),
      ),
      'traveler_hurt': _SheetExpectation(
        frameCount: 5,
        durations: [100, 90, 120, 120, 120],
        impactFrame: 1,
        impactMilliseconds: 100,
        totalMilliseconds: 550,
        anchorX: 0.5,
        anchorY: 1,
        sheetSize: Size(980, 238),
        logicalSize: Size(196, 238),
      ),
      'slime_attack': _SheetExpectation(
        frameCount: 8,
        durations: [100, 110, 80, 100, 70, 100, 90, 120],
        impactFrame: 5,
        impactMilliseconds: 460,
        totalMilliseconds: 770,
        anchorX: 0.5,
        anchorY: 165 / 180,
        sheetSize: Size(1440, 180),
        logicalSize: Size(180, 180),
      ),
      'slime_hurt': _SheetExpectation(
        frameCount: 5,
        durations: [80, 90, 110, 100, 120],
        impactFrame: 1,
        impactMilliseconds: 80,
        totalMilliseconds: 500,
        anchorX: 0.5,
        anchorY: 165 / 180,
        sheetSize: Size(900, 180),
        logicalSize: Size(180, 180),
      ),
    };

    for (final entry in expected.entries) {
      test('${entry.key} metadata matches the approved export', () {
        final file = File('assets/combat_animations/${entry.key}.json');
        final metadata = SpriteSheetMetadata.parse(
          file.readAsStringSync(),
          origin: file.path,
        );
        final wanted = entry.value;

        expect(metadata.frameCount, wanted.frameCount);
        expect(
          metadata.frames.map((frame) => frame.duration.inMilliseconds),
          wanted.durations,
        );
        expect(metadata.totalDuration.inMilliseconds, wanted.totalMilliseconds);
        expect(metadata.impactFrameIndex, wanted.impactFrame);
        expect(metadata.impactTime?.inMilliseconds, wanted.impactMilliseconds);
        expect(metadata.anchor?.x, wanted.anchorX);
        expect(metadata.anchor?.y, closeTo(wanted.anchorY, 0.000001));
        expect(metadata.sheetSize, wanted.sheetSize);
        expect(metadata.logicalSize, wanted.logicalSize);

        for (var index = 0; index < metadata.frames.length; index++) {
          final frame = metadata.frames[index];
          expect(frame.index, index);
          expect(frame.sourceRect.width, wanted.logicalSize.width);
          expect(frame.sourceRect.height, wanted.logicalSize.height);
          expect(frame.sourceRect.left, index * wanted.logicalSize.width);
          if (index > 0) {
            expect(
              frame.startTime.inMilliseconds,
              metadata.frames[index - 1].endTime.inMilliseconds,
            );
          }
        }
      });
    }

    test('impact time is the start of the declared impact frame', () {
      final metadata = SpriteSheetMetadata.parse(
        File('assets/combat_animations/slime_attack.json').readAsStringSync(),
      );
      expect(metadata.impactTime, const Duration(milliseconds: 460));
      expect(metadata.frameIndexAt(const Duration(milliseconds: 459)), 4);
      expect(metadata.frameIndexAt(const Duration(milliseconds: 460)), 5);
    });

    test('malformed metadata fails with a useful path', () {
      expect(
        () => SpriteSheetMetadata.parse('{not json'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => SpriteSheetMetadata.parse(
          '{"frames":[{"frame":{"x":0,"y":0,"w":10,"h":10},'
          '"duration":0}]}',
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('frames[0].duration'),
          ),
        ),
      );
      expect(
        () => SpriteSheetMetadata.parse(
          '{"frames":[{"frame":{"x":0,"y":0,"w":10,"h":10},'
          '"duration":10}],"meta":{"impactFrame":2}}',
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('out of range'),
          ),
        ),
      );
    });
  });

  group('sprite sheet cache and playback', () {
    test('loads and caches the runtime sheet without resampling', () async {
      SpriteSheetCache.clearForTesting();
      final first = await SpriteSheetCache.load(
        'assets/combat_animations/traveler_attack.json',
        imagePath: 'assets/combat_animations/traveler_attack.png',
      );
      final second = await SpriteSheetCache.load(
        'assets/combat_animations/traveler_attack.json',
        imagePath: 'assets/combat_animations/traveler_attack.png',
      );

      expect(identical(first.metadata, second.metadata), isTrue);
      expect(identical(first.image, second.image), isTrue);
      expect(first.image.width, 1568);
      expect(first.image.height, 238);
      expect(
        SpriteSheetCache.isMetadataCached(
          'assets/combat_animations/traveler_attack.json',
        ),
        isTrue,
      );
      expect(
        SpriteSheetCache.isImageCached(
          'assets/combat_animations/traveler_attack.png',
        ),
        isTrue,
      );

      final corner = await first.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      expect(corner, isNotNull);
      expect(
        corner!.getUint8(3),
        0,
        reason: 'source corner alpha must be kept',
      );
    });

    testWidgets('plays the sheet once and reports impact and completion', (
      tester,
    ) async {
      final sheet = await SpriteSheetCache.load(
        'assets/combat_animations/traveler_attack.json',
        imagePath: 'assets/combat_animations/traveler_attack.png',
      );
      final controller = SpriteSheetPlayerController();
      addTearDown(controller.dispose);
      final impacts = <int>[];
      final completions = <int>[];
      final frames = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpriteSheetPlayer(
              metadata: sheet.metadata,
              image: sheet.image,
              controller: controller,
              onImpactFrame: impacts.add,
              onComplete: () => completions.add(1),
              onFrameChanged: (state) => frames.add(state.frameIndex),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 359));
      expect(impacts, isEmpty);
      expect(controller.frameIndex, 3);

      await tester.pump(const Duration(milliseconds: 1));
      expect(impacts, [4]);
      expect(controller.frameIndex, 4);

      await tester.pump(const Duration(milliseconds: 500));
      expect(completions, [1]);
      expect(controller.isComplete, isTrue);
      expect(controller.elapsed, sheet.metadata.totalDuration);

      final completionCount = completions.length;
      final impactCount = impacts.length;
      await tester.pump(const Duration(milliseconds: 500));
      expect(completions.length, completionCount);
      expect(impacts.length, impactCount);

      final sorted = List<int>.of(frames)..sort();
      expect(
        frames,
        orderedEquals(sorted),
        reason: 'the one-shot player only advances forward',
      );
      expect(frames, contains(4));
    });
  });
}

class _SheetExpectation {
  const _SheetExpectation({
    required this.frameCount,
    required this.durations,
    required this.impactFrame,
    required this.impactMilliseconds,
    required this.totalMilliseconds,
    required this.anchorX,
    required this.anchorY,
    required this.sheetSize,
    required this.logicalSize,
  });

  final int frameCount;
  final List<int> durations;
  final int impactFrame;
  final int impactMilliseconds;
  final int totalMilliseconds;
  final double anchorX;
  final double anchorY;
  final Size sheetSize;
  final Size logicalSize;
}
