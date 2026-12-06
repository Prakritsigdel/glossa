import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

import 'package:glossa_app/features/lessons/widgets/victory_asset_registry.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/features/progression/widgets/victory_celebration.dart';

Future<LottieComposition> _load(String path) async {
  final bytes = await File(path).readAsBytes();
  return LottieComposition.fromBytes(Uint8List.fromList(bytes));
}

Future<_FrameMetrics> _metrics(LottieComposition comp, double t) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final drawable = LottieDrawable(comp);
  drawable.setProgress(t);
  drawable.draw(canvas, Offset.zero & const Size(500, 500));
  final picture = recorder.endRecording();
  final image = await picture.toImage(500, 500);
  final bd = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final bytes = bd!.buffer.asUint8List();
  var minX = 500;
  var minY = 500;
  var maxX = -1;
  var maxY = -1;
  var count = 0;
  double sumY = 0;
  for (var y = 0; y < 500; y++) {
    for (var x = 0; x < 500; x++) {
      final i = (y * 500 + x) * 4;
      if (bytes[i + 3] > 10) {
        count++;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
        sumY += y;
      }
    }
  }
  image.dispose();
  picture.dispose();
  return _FrameMetrics(
    t: t,
    nonTransparent: count,
    minX: minX,
    minY: minY,
    maxX: maxX,
    maxY: maxY,
    centerY: count == 0 ? 0 : sumY / count,
  );
}

class _FrameMetrics {
  const _FrameMetrics({
    required this.t,
    required this.nonTransparent,
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
    required this.centerY,
  });
  final double t;
  final int nonTransparent;
  final int minX;
  final int minY;
  final int maxX;
  final int maxY;
  final double centerY;
  int get width => maxX - minX + 1;
  int get height => maxY - minY + 1;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('male traveler victory animation', () {
    test('resolves the correct male traveler asset and mappings are unchanged', () {
      final asset = HeroVictoryAssetRegistry.resolve(
        heroClassName: 'Traveler',
        heroIndex: 0,
      );
      expect(asset.identity, 'Traveler-boy');
      expect(
        asset.assetPath,
        'assets/hero_animations/Pixel_Art_RPG_Character_Animations_v2.json',
      );
      expect(asset.hasAnimatedAsset, isTrue);
      expect(asset.usesStaticHeroFallback, isFalse);

      // Female traveler must remain mapped to her own file.
      final female = HeroVictoryAssetRegistry.resolve(
        heroClassName: 'Traveler',
        heroIndex: 1,
      );
      expect(female.identity, 'Traveler-girl');
      expect(
        female.assetPath,
        'assets/hero_animations/Fantasy_Traveler_Victory_Pose_v2.json',
      );

      // Full registry still has 8 unique identities/assets.
      expect(HeroVictoryAssetRegistry.all, hasLength(8));
      expect(
        HeroVictoryAssetRegistry.all.map((e) => e.identity).toSet(),
        hasLength(8),
      );
      expect(
        HeroVictoryAssetRegistry.all.map((e) => e.assetPath).toSet(),
        hasLength(8),
      );
    });

    test('loads with actual Lottie parser and has valid composition', () async {
      final comp = await _load(
        'assets/hero_animations/Pixel_Art_RPG_Character_Animations_v2.json',
      );
      expect(comp.bounds.width, 500);
      expect(comp.bounds.height, 500);
      expect(comp.duration.inMilliseconds, 3000);
      expect(comp.durationFrames, closeTo(90, 0.1));
      expect(comp.layers, isNotEmpty);
    });

    test('renders visibly, jumps twice, and returns to standing', () async {
      final comp = await _load(
        'assets/hero_animations/Pixel_Art_RPG_Character_Animations_v2.json',
      );

      final standing = await _metrics(comp, 0.0);
      final anticipation = await _metrics(comp, 0.1);
      final jump1Apex = await _metrics(comp, 0.20);
      final landing1 = await _metrics(comp, 0.45);
      final jump2Apex = await _metrics(comp, 0.60);
      final landing2 = await _metrics(comp, 0.75);
      final finalPose = await _metrics(comp, 1.0);

      // Visible in every sampled frame.
      for (final m in [standing, anticipation, jump1Apex, landing1, jump2Apex, landing2, finalPose]) {
        expect(m.nonTransparent, greaterThan(5000), reason: 'frame t=${m.t} should be visible');
        expect(m.minX, greaterThanOrEqualTo(0));
        expect(m.minY, greaterThanOrEqualTo(0));
        expect(m.maxX, lessThan(500));
        expect(m.maxY, lessThan(500));
      }

      // Size refinement: character should fill the canvas proportionally (not tiny).
      // Previous broken-small render was ~146x312 at standing; refined target is ~35% larger.
      expect(standing.width, greaterThanOrEqualTo(185), reason: 'standing width should be proportionally large');
      expect(standing.height, greaterThanOrEqualTo(400), reason: 'standing height should be proportionally large');
      expect(standing.maxY, greaterThanOrEqualTo(470), reason: 'feet should sit near canvas baseline');
      // Apex must remain fully visible (no top clipping).
      expect(jump1Apex.minY, greaterThanOrEqualTo(5), reason: 'jump 1 apex must not clip top');
      expect(jump2Apex.minY, greaterThanOrEqualTo(5), reason: 'jump 2 apex must not clip top');

      // Two jumps: apex frames are higher (smaller Y / smaller centerY) than standing/landings.
      expect(jump1Apex.centerY, lessThan(standing.centerY - 30),
          reason: 'first jump apex should rise above standing');
      expect(jump1Apex.centerY, lessThan(landing1.centerY - 30),
          reason: 'first jump apex should be above first landing');
      expect(jump2Apex.centerY, lessThan(landing1.centerY - 20),
          reason: 'second jump apex should rise above landing');
      expect(jump2Apex.centerY, lessThan(landing2.centerY - 20),
          reason: 'second jump apex should be above second landing');

      // Lands between jumps (comes back down).
      expect(landing1.centerY, greaterThan(jump1Apex.centerY + 30));
      expect(landing2.centerY, greaterThan(jump2Apex.centerY + 20));

      // Returns to original standing position.
      expect((finalPose.centerY - standing.centerY).abs(), lessThan(8),
          reason: 'final pose should return to standing Y');
      expect((finalPose.minX - standing.minX).abs(), lessThan(8),
          reason: 'final pose should return to standing X');
      expect((finalPose.width - standing.width).abs(), lessThan(10),
          reason: 'final pose width should match standing');
      expect((finalPose.height - standing.height).abs(), lessThan(10),
          reason: 'final pose height should match standing');
    });

    test('does not disappear mid-animation', () async {
      final comp = await _load(
        'assets/hero_animations/Pixel_Art_RPG_Character_Animations_v2.json',
      );
      final samples = <double>[0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0];
      _FrameMetrics? previous;
      for (final t in samples) {
        final m = await _metrics(comp, t);
        expect(m.nonTransparent, greaterThan(5000), reason: 'visible at t=$t');
        if (previous != null) {
          // No sudden disappearance or teleport.
          expect((m.centerY - previous.centerY).abs(), lessThan(120),
              reason: 'no sudden vertical teleport at t=$t');
        }
        previous = m;
      }
    });

    testWidgets('normal playback uses Lottie (not static fallback) for male traveler', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: VictoryCelebrationOverlay(
            heroIndex: 0,
            heroLevel: 1,
            heroClassName: 'Traveler',
            creditedXp: 10,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Lottie widget should be present in normal mode.
      expect(find.byType(Lottie), findsOneWidget);
      // No static fallback avatar should be used as the primary path.
      // (The overlay only renders HeroAvatar in fallback/reduced-motion paths.)
      expect(find.byType(HeroAvatar), findsNothing);
    });
  });
}
