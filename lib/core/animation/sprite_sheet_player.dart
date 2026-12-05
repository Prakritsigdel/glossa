import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A single frame of an Aseprite-style sprite sheet.
///
/// The parser understands the custom JSON structure used by the Glossa combat
/// art exports:
///
/// ```json
/// {
///   "frames": [
///     {
///       "frame": { "x": 0, "y": 0, "w": 196, "h": 238 },
///       "rotated": false,
///       "duration": 100
///     }
///   ],
///   "meta": {
///     "size": { "w": 1568, "h": 238 },
///     "impactFrame": 4,
///     "anchor": { "x": 0.5, "y": 1.0 }
///   }
/// }
/// ```
@immutable
class SpriteSheetFrame {
  /// Creates a frame descriptor.
  const SpriteSheetFrame({
    required this.index,
    required this.sourceRect,
    required this.duration,
    required this.startTime,
    required this.spriteSourceRect,
    required this.logicalSize,
    required this.rotated,
    required this.trimmed,
  });

  /// Zero-based index of the frame inside [SpriteSheetMetadata.frames].
  final int index;

  /// Rectangle of this frame inside the packed sheet image, in pixels.
  final Rect sourceRect;

  /// How long this individual frame stays on screen.
  final Duration duration;

  /// Cumulative playback time at which this frame starts.
  final Duration startTime;

  /// Cumulative playback time at which this frame ends.
  Duration get endTime => startTime + duration;

  /// Region occupied by the sprite inside the logical (untrimmed) canvas.
  ///
  /// For untrimmed frames this is the full canvas starting at the origin.
  final Rect spriteSourceRect;

  /// Size of the logical (untrimmed) canvas this frame was authored in.
  final Size logicalSize;

  /// Whether the frame is stored rotated (90° clockwise) inside the sheet.
  final bool rotated;

  /// Whether the frame was trimmed from its logical canvas.
  final bool trimmed;

  @override
  String toString() =>
      'SpriteSheetFrame(index: $index, sourceRect: $sourceRect, '
      'duration: ${duration.inMilliseconds}ms)';
}

/// A normalized anchor point (0..1 on both axes) inside a frame.
///
/// The combat art exports use this to describe where the character "stands"
/// inside its canvas, e.g. `{ "x": 0.5, "y": 1.0 }` means feet-centered at the
/// bottom edge of the frame.
@immutable
class SpriteSheetAnchor {
  /// Creates an anchor with normalized coordinates.
  const SpriteSheetAnchor(this.x, this.y);

  /// Normalized horizontal position (0 = left edge, 1 = right edge).
  final double x;

  /// Normalized vertical position (0 = top edge, 1 = bottom edge).
  final double y;

  /// Resolves the anchor into pixel offsets for a canvas of [size].
  Offset resolve(Size size) => Offset(x * size.width, y * size.height);

  @override
  bool operator ==(Object other) =>
      other is SpriteSheetAnchor && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'SpriteSheetAnchor($x, $y)';
}

/// Parsed metadata for an Aseprite-style sprite sheet.
///
/// Use [SpriteSheetMetadata.parse] for raw JSON, or
/// [SpriteSheetMetadata.fromJson] for an already decoded map. Malformed input
/// always throws a [FormatException] with a message that points at the
/// offending part of the document.
@immutable
class SpriteSheetMetadata {
  const SpriteSheetMetadata._({
    required this.frames,
    required this.sheetSize,
    required this.logicalSize,
    required this.impactFrameIndex,
    required this.anchor,
    required this.imageName,
    required this.totalDuration,
    this.source,
  });

  /// Parses [source] (raw JSON text) into metadata.
  ///
  /// [origin] is only used to build helpful error messages, e.g. the asset
  /// path the JSON was loaded from.
  factory SpriteSheetMetadata.parse(String source, {String? origin}) {
    Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw FormatException(
        'Invalid sprite sheet metadata'
        '${origin == null ? '' : ' ($origin)'} is not valid JSON: ${error.message}',
      );
    }
    if (decoded is! Map) {
      throw FormatException(
        'Invalid sprite sheet metadata'
        '${origin == null ? '' : ' ($origin)'} must be a JSON object, '
        'got ${decoded.runtimeType}.',
      );
    }
    return SpriteSheetMetadata.fromJson(
      Map<String, dynamic>.from(decoded),
      origin: origin,
    );
  }

  /// Builds metadata from an already decoded JSON map.
  factory SpriteSheetMetadata.fromJson(
    Map<String, dynamic> json, {
    String? origin,
  }) {
    final where = origin == null
        ? 'Invalid sprite sheet metadata'
        : 'Invalid sprite sheet metadata ($origin)';

    final rawFrames = json['frames'];
    if (rawFrames == null) {
      throw FormatException('$where: missing required "frames" array.');
    }
    if (rawFrames is! List) {
      throw FormatException(
        '$where: "frames" must be an array, got ${rawFrames.runtimeType}.',
      );
    }
    if (rawFrames.isEmpty) {
      throw FormatException(
        '$where: "frames" must contain at least one frame.',
      );
    }

    final frames = <SpriteSheetFrame>[];
    var cumulative = Duration.zero;

    for (var index = 0; index < rawFrames.length; index++) {
      final path = '$where: frames[$index]';
      final entry = rawFrames[index];
      if (entry is! Map) {
        throw FormatException('$path must be a JSON object.');
      }
      final frameJson = Map<String, dynamic>.from(entry);

      final rawRect = frameJson['frame'];
      if (rawRect == null) {
        throw FormatException(
          '$path is missing the required "frame" rectangle '
          '(expected {x, y, w, h}).',
        );
      }
      if (rawRect is! Map) {
        throw FormatException('$path: "frame" must be a JSON object.');
      }
      final rectJson = Map<String, dynamic>.from(rawRect);
      final x = _readInt(rectJson, 'x', '$path.frame.x');
      final y = _readInt(rectJson, 'y', '$path.frame.y');
      final w = _readInt(rectJson, 'w', '$path.frame.w');
      final h = _readInt(rectJson, 'h', '$path.frame.h');
      if (w <= 0 || h <= 0) {
        throw FormatException(
          '$path.frame: width and height must be positive, got ${w}x$h.',
        );
      }
      if (x < 0 || y < 0) {
        throw FormatException(
          '$path.frame: origin must not be negative, got ($x, $y).',
        );
      }

      final rawDuration = frameJson['duration'];
      if (rawDuration == null) {
        throw FormatException(
          '$path is missing the required "duration" (in milliseconds).',
        );
      }
      final milliseconds = _readNumber(rawDuration, '$path.duration');
      if (milliseconds <= 0) {
        throw FormatException(
          '$path.duration must be greater than zero, got $milliseconds.',
        );
      }
      final duration = Duration(microseconds: (milliseconds * 1000).round());

      final rotated = _readOptionalBool(frameJson['rotated'], '$path.rotated');
      final trimmed = _readOptionalBool(frameJson['trimmed'], '$path.trimmed');

      Size? sourceSize;
      final rawSourceSize = frameJson['sourceSize'];
      if (rawSourceSize != null) {
        if (rawSourceSize is! Map) {
          throw FormatException('$path.sourceSize must be a JSON object.');
        }
        final sourceJson = Map<String, dynamic>.from(rawSourceSize);
        final sourceWidth = _readInt(sourceJson, 'w', '$path.sourceSize.w');
        final sourceHeight = _readInt(sourceJson, 'h', '$path.sourceSize.h');
        if (sourceWidth <= 0 || sourceHeight <= 0) {
          throw FormatException(
            '$path.sourceSize: width and height must be positive, '
            'got ${sourceWidth}x$sourceHeight.',
          );
        }
        sourceSize = Size(sourceWidth.toDouble(), sourceHeight.toDouble());
      }

      Rect? spriteSourceRect;
      final rawSpriteSource = frameJson['spriteSourceSize'];
      if (rawSpriteSource != null) {
        if (rawSpriteSource is! Map) {
          throw FormatException(
            '$path.spriteSourceSize must be a JSON object.',
          );
        }
        final spriteJson = Map<String, dynamic>.from(rawSpriteSource);
        final spriteX = _readInt(spriteJson, 'x', '$path.spriteSourceSize.x');
        final spriteY = _readInt(spriteJson, 'y', '$path.spriteSourceSize.y');
        final spriteW = _readInt(spriteJson, 'w', '$path.spriteSourceSize.w');
        final spriteH = _readInt(spriteJson, 'h', '$path.spriteSourceSize.h');
        if (spriteW <= 0 || spriteH <= 0) {
          throw FormatException(
            '$path.spriteSourceSize: width and height must be positive, '
            'got ${spriteW}x$spriteH.',
          );
        }
        if (spriteX < 0 || spriteY < 0) {
          throw FormatException(
            '$path.spriteSourceSize: origin must not be negative, '
            'got ($spriteX, $spriteY).',
          );
        }
        spriteSourceRect = Rect.fromLTWH(
          spriteX.toDouble(),
          spriteY.toDouble(),
          spriteW.toDouble(),
          spriteH.toDouble(),
        );
      }

      final logicalSize =
          sourceSize ??
          (spriteSourceRect?.size ?? Size(w.toDouble(), h.toDouble()));
      final effectiveSpriteRect = spriteSourceRect == null
          ? Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble())
          : sourceSize == null
          ? Rect.fromLTWH(0, 0, spriteSourceRect.width, spriteSourceRect.height)
          : spriteSourceRect;

      frames.add(
        SpriteSheetFrame(
          index: index,
          sourceRect: Rect.fromLTWH(
            x.toDouble(),
            y.toDouble(),
            w.toDouble(),
            h.toDouble(),
          ),
          duration: duration,
          startTime: cumulative,
          spriteSourceRect: effectiveSpriteRect,
          logicalSize: logicalSize,
          rotated: rotated ?? false,
          trimmed: trimmed ?? false,
        ),
      );
      cumulative += duration;
    }

    Map<String, dynamic>? meta;
    final rawMeta = json['meta'];
    if (rawMeta != null) {
      if (rawMeta is! Map) {
        throw FormatException('$where: "meta" must be a JSON object.');
      }
      meta = Map<String, dynamic>.from(rawMeta);
    }

    Size? sheetSize;
    int? impactFrameIndex;
    SpriteSheetAnchor? anchor;
    String? imageName;

    if (meta != null) {
      final rawSize = meta['size'];
      if (rawSize != null) {
        if (rawSize is! Map) {
          throw FormatException('$where: "meta.size" must be a JSON object.');
        }
        final sizeJson = Map<String, dynamic>.from(rawSize);
        final sheetWidth = _readInt(sizeJson, 'w', '$where: "meta.size.w"');
        final sheetHeight = _readInt(sizeJson, 'h', '$where: "meta.size.h"');
        if (sheetWidth <= 0 || sheetHeight <= 0) {
          throw FormatException(
            '$where: "meta.size" must be positive, got ${sheetWidth}x$sheetHeight.',
          );
        }
        sheetSize = Size(sheetWidth.toDouble(), sheetHeight.toDouble());
      }

      final rawImpact = meta['impactFrame'];
      if (rawImpact != null) {
        final impact = _readInt(
          meta,
          'impactFrame',
          '$where: "meta.impactFrame"',
        );
        if (impact < 0 || impact >= frames.length) {
          throw FormatException(
            '$where: "meta.impactFrame" $impact is out of range '
            '(expected 0..${frames.length - 1}).',
          );
        }
        impactFrameIndex = impact;
      }

      final rawAnchor = meta['anchor'];
      if (rawAnchor != null) {
        if (rawAnchor is! Map) {
          throw FormatException(
            '$where: "meta.anchor" must be a JSON object with x and y.',
          );
        }
        final anchorJson = Map<String, dynamic>.from(rawAnchor);
        final anchorX = _readDouble(anchorJson, 'x', '$where: "meta.anchor.x"');
        final anchorY = _readDouble(anchorJson, 'y', '$where: "meta.anchor.y"');
        if (anchorX < 0 || anchorX > 1 || anchorY < 0 || anchorY > 1) {
          throw FormatException(
            '$where: "meta.anchor" values must be normalized between 0 and 1, '
            'got ($anchorX, $anchorY).',
          );
        }
        anchor = SpriteSheetAnchor(anchorX, anchorY);
      }

      final rawImage = meta['image'];
      if (rawImage != null) {
        if (rawImage is! String) {
          throw FormatException('$where: "meta.image" must be a string.');
        }
        imageName = rawImage;
      }
    }

    if (sheetSize != null) {
      for (final frame in frames) {
        if (frame.sourceRect.right > sheetSize.width + 0.5 ||
            frame.sourceRect.bottom > sheetSize.height + 0.5) {
          throw FormatException(
            '$where: frames[${frame.index}] rectangle ${frame.sourceRect} '
            'does not fit inside the sheet size $sheetSize.',
          );
        }
      }
    }

    return SpriteSheetMetadata._(
      frames: List<SpriteSheetFrame>.unmodifiable(frames),
      sheetSize: sheetSize,
      logicalSize: frames.first.logicalSize,
      impactFrameIndex: impactFrameIndex,
      anchor: anchor,
      imageName: imageName,
      totalDuration: cumulative,
      source: origin,
    );
  }

  /// All frames in playback order.
  final List<SpriteSheetFrame> frames;

  /// Pixel size of the packed sheet image, when `meta.size` was provided.
  final Size? sheetSize;

  /// Logical (untrimmed) canvas size shared by all frames.
  final Size logicalSize;

  /// Zero-based index of the frame that carries the visual impact, if any.
  final int? impactFrameIndex;

  /// Normalized anchor point describing where the character stands, if any.
  final SpriteSheetAnchor? anchor;

  /// File name of the sheet image as declared by `meta.image`, if any.
  final String? imageName;

  /// Sum of all frame durations.
  final Duration totalDuration;

  /// Optional description of where this metadata came from (asset path).
  final String? source;

  /// Number of frames in the sheet.
  int get frameCount => frames.length;

  /// The impact frame, or `null` when the sheet does not declare one.
  SpriteSheetFrame? get impactFrame =>
      impactFrameIndex == null ? null : frames[impactFrameIndex!];

  /// Playback time at which the impact frame starts, or `null`.
  Duration? get impactTime => impactFrame?.startTime;

  /// Returns the frame that is visible at [elapsed] of the timeline.
  ///
  /// Times before the first frame resolve to frame `0`; times at or beyond
  /// [totalDuration] resolve to the last frame.
  int frameIndexAt(Duration elapsed) {
    if (frames.isEmpty) {
      return 0;
    }
    if (elapsed <= Duration.zero) {
      return 0;
    }
    var index = 0;
    for (var i = 0; i < frames.length; i++) {
      if (elapsed < frames[i].endTime) {
        return i;
      }
      index = i;
    }
    return index;
  }

  @override
  String toString() =>
      'SpriteSheetMetadata(frames: $frameCount, '
      'totalDuration: ${totalDuration.inMilliseconds}ms, '
      'impactFrame: $impactFrameIndex, anchor: $anchor)';
}

/// A decoded sprite sheet: its metadata plus the decoded `dart:ui` image.
@immutable
class SpriteSheetAsset {
  /// Creates a decoded sheet bundle.
  const SpriteSheetAsset({
    required this.metadata,
    required this.image,
    this.imageAssetPath,
  });

  /// Parsed metadata describing the frames.
  final SpriteSheetMetadata metadata;

  /// The decoded sheet image. Transparency is preserved.
  final ui.Image image;

  /// Asset path the image was loaded from, when known.
  final String? imageAssetPath;
}

/// Static cache for sprite-sheet metadata and decoded sheet images.
///
/// Both the parsed metadata and the decoded `dart:ui` image are cached so
/// repeated battle rounds never decode the same PNG twice. Images are decoded
/// without resampling, so the cached pixels are byte-for-byte the source
/// pixels (including alpha, which keeps transparent sheets transparent).
///
/// ```dart
/// final sheet = await SpriteSheetCache.load(
///   AssetPaths.travelerAttackMetadata,
///   imagePath: AssetPaths.travelerAttackSheet,
/// );
/// ```
abstract final class SpriteSheetCache {
  static final Map<String, SpriteSheetMetadata> _metadataCache =
      <String, SpriteSheetMetadata>{};
  static final Map<String, ui.Image> _imageCache = <String, ui.Image>{};
  static final Map<String, Future<SpriteSheetMetadata>> _metadataPending =
      <String, Future<SpriteSheetMetadata>>{};
  static final Map<String, Future<ui.Image>> _imagePending =
      <String, Future<ui.Image>>{};

  /// Returns the parsed metadata for [assetPath], loading it via
  /// [rootBundle] on first use.
  static Future<SpriteSheetMetadata> metadataFor(String assetPath) {
    final cached = _metadataCache[assetPath];
    if (cached != null) {
      return Future<SpriteSheetMetadata>.value(cached);
    }
    final pending = _metadataPending[assetPath];
    if (pending != null) {
      return pending;
    }
    final future = _loadMetadata(assetPath);
    _metadataPending[assetPath] = future;
    return future.whenComplete(() {
      _metadataPending.remove(assetPath);
    });
  }

  /// Returns the decoded sheet image for [assetPath], loading it via
  /// [rootBundle] on first use.
  static Future<ui.Image> imageFor(String assetPath) {
    final cached = _imageCache[assetPath];
    if (cached != null) {
      return Future<ui.Image>.value(cached);
    }
    final pending = _imagePending[assetPath];
    if (pending != null) {
      return pending;
    }
    final future = _loadImage(assetPath);
    _imagePending[assetPath] = future;
    return future.whenComplete(() {
      _imagePending.remove(assetPath);
    });
  }

  /// Loads metadata and image for a sheet.
  ///
  /// When [imagePath] is omitted the image path is derived from
  /// `meta.image` relative to the directory of [metadataPath].
  static Future<SpriteSheetAsset> load(
    String metadataPath, {
    String? imagePath,
  }) async {
    final metadata = await metadataFor(metadataPath);
    final resolvedImagePath =
        imagePath ??
        _deriveImagePath(metadataPath, metadata.imageName, metadata.source);
    final image = await imageFor(resolvedImagePath);
    return SpriteSheetAsset(
      metadata: metadata,
      image: image,
      imageAssetPath: resolvedImagePath,
    );
  }

  /// Preloads several sheets so playback never stalls on a decode.
  ///
  /// Returns the loaded assets keyed by their metadata asset path.
  static Future<Map<String, SpriteSheetAsset>> preload(
    Iterable<String> metadataPaths, {
    String? imagePath,
  }) async {
    final loaded = <String, SpriteSheetAsset>{};
    for (final path in metadataPaths) {
      loaded[path] = await load(path, imagePath: imagePath);
    }
    return loaded;
  }

  /// Whether metadata for [assetPath] is already cached.
  static bool isMetadataCached(String assetPath) =>
      _metadataCache.containsKey(assetPath);

  /// Whether the decoded image for [assetPath] is already cached.
  static bool isImageCached(String assetPath) =>
      _imageCache.containsKey(assetPath);

  /// Drops every cached metadata entry and decoded image.
  ///
  /// Intended for tests only; production code should rely on the cache.
  static void clearForTesting() {
    _metadataCache.clear();
    _imageCache.clear();
    _metadataPending.clear();
    _imagePending.clear();
  }

  static Future<SpriteSheetMetadata> _loadMetadata(String assetPath) async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      final metadata = SpriteSheetMetadata.parse(raw, origin: assetPath);
      _metadataCache[assetPath] = metadata;
      return metadata;
    } catch (_) {
      _metadataCache.remove(assetPath);
      rethrow;
    }
  }

  static Future<ui.Image> _loadImage(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      // Decode without target dimensions so the source pixels (and alpha)
      // are preserved exactly.
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        _imageCache[assetPath] = frame.image;
        return frame.image;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      _imageCache.remove(assetPath);
      rethrow;
    }
  }

  static String _deriveImagePath(
    String metadataPath,
    String? imageName,
    String? origin,
  ) {
    if (imageName == null || imageName.isEmpty) {
      throw FormatException(
        'Invalid sprite sheet metadata'
        '${origin == null ? '' : ' ($origin)'} does not declare "meta.image" '
        'and no image path was provided.',
      );
    }
    if (imageName.contains('/')) {
      return imageName;
    }
    final separator = metadataPath.lastIndexOf('/');
    if (separator < 0) {
      return imageName;
    }
    return '${metadataPath.substring(0, separator + 1)}$imageName';
  }
}

int _readInt(Map<String, dynamic> json, String key, String path) {
  final value = json[key];
  if (value is int) {
    return value;
  }
  if (value is double && value.isFinite && value == value.roundToDouble()) {
    return value.toInt();
  }
  throw FormatException(
    '$path must be an integer, got '
    '${value == null ? 'null' : value.runtimeType}.',
  );
}

double _readDouble(Map<String, dynamic> json, String key, String path) =>
    _readNumber(json[key], path);

double _readNumber(Object? value, String path) {
  if (value is num && !value.isNaN && value.isFinite) {
    return value.toDouble();
  }
  throw FormatException(
    '$path must be a number, got '
    '${value == null ? 'null' : value.runtimeType}.',
  );
}

bool? _readOptionalBool(Object? value, String path) {
  if (value == null) {
    return null;
  }
  if (value is bool) {
    return value;
  }
  throw FormatException('$path must be a boolean, got ${value.runtimeType}.');
}

/// Snapshot of the playback state of a [SpriteSheetPlayer].
@immutable
class SpriteSheetPlaybackState {
  /// Creates a playback snapshot.
  const SpriteSheetPlaybackState({
    required this.frameIndex,
    required this.elapsed,
    required this.progress,
    required this.isComplete,
  });

  /// Index of the frame currently shown.
  final int frameIndex;

  /// Elapsed animation time on the sheet timeline.
  final Duration elapsed;

  /// Playback progress in the range 0..1.
  final double progress;

  /// Whether the one-shot animation has finished.
  final bool isComplete;

  @override
  String toString() =>
      'SpriteSheetPlaybackState(frameIndex: $frameIndex, '
      'elapsed: ${elapsed.inMilliseconds}ms, progress: $progress, '
      'isComplete: $isComplete)';
}

/// Optional controller that observes and drives a [SpriteSheetPlayer].
///
/// The player attaches itself to the controller while mounted. The owner of
/// the controller is responsible for disposing it.
class SpriteSheetPlayerController extends ChangeNotifier {
  SpriteSheetPlaybackState _state = const SpriteSheetPlaybackState(
    frameIndex: 0,
    elapsed: Duration.zero,
    progress: 0,
    isComplete: false,
  );
  _SpriteSheetPlayerState? _player;

  /// Latest known playback state.
  SpriteSheetPlaybackState get state => _state;

  /// Index of the frame currently shown.
  int get frameIndex => _state.frameIndex;

  /// Elapsed animation time on the sheet timeline.
  Duration get elapsed => _state.elapsed;

  /// Playback progress in the range 0..1.
  double get progress => _state.progress;

  /// Whether the one-shot animation has finished.
  bool get isComplete => _state.isComplete;

  /// Restarts the attached player from the first frame.
  void restart() => _player?._restart();

  /// Stops the attached player on its current frame.
  void stop() => _player?._stop();

  void _attach(_SpriteSheetPlayerState player) {
    _player = player;
    _state = player.playbackState;
  }

  void _detach(_SpriteSheetPlayerState player) {
    if (identical(_player, player)) {
      _player = null;
    }
  }

  void _update(SpriteSheetPlaybackState state) {
    if (_state.frameIndex == state.frameIndex &&
        _state.elapsed == state.elapsed &&
        _state.progress == state.progress &&
        _state.isComplete == state.isComplete) {
      return;
    }
    _state = state;
    notifyListeners();
  }
}

/// A reusable, one-shot sprite-sheet player.
///
/// The widget renders **only** the current frame of a sprite sheet using
/// `Canvas.drawImageRect` with [FilterQuality.none], so pixel art stays crisp
/// and fully transparent sheets keep their alpha.
///
/// ```dart
/// SpriteSheetPlayer(
///   metadata: sheet.metadata,
///   image: sheet.image,
///   speed: MediaQuery.disableAnimationsOf(context) ? 2 : 1,
///   onImpactFrame: (_) => spawnHitSpark(),
///   onComplete: () => resolveAttack(),
/// )
/// ```
class SpriteSheetPlayer extends StatefulWidget {
  /// Creates a sprite-sheet player for an already decoded sheet.
  const SpriteSheetPlayer({
    super.key,
    required this.metadata,
    required this.image,
    this.speed = 1.0,
    this.size,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
    this.controller,
    this.onComplete,
    this.onImpactFrame,
    this.onFrameChanged,
    this.autoStart = true,
  }) : assert(speed > 0, 'speed must be greater than zero');

  /// Parsed metadata of the sheet to play.
  final SpriteSheetMetadata metadata;

  /// The decoded sheet image. Not disposed by this widget.
  final ui.Image image;

  /// Playback speed multiplier.
  ///
  /// `1.0` plays at the authored speed, `2.0` plays twice as fast. Use a
  /// larger value (or [autoStart] `false`) when the user asked for reduced
  /// motion.
  final double speed;

  /// Size of the render box. Defaults to the logical canvas size.
  final Size? size;

  /// How the frame is fitted into the render box.
  final BoxFit fit;

  /// Where the frame sits inside the render box.
  final Alignment alignment;

  /// Optional controller to observe or restart playback.
  final SpriteSheetPlayerController? controller;

  /// Called once when the one-shot animation reaches its end.
  final VoidCallback? onComplete;

  /// Called with the impact frame index when that frame becomes visible.
  final ValueChanged<int>? onImpactFrame;

  /// Called whenever the current frame, elapsed time or progress changes.
  final ValueChanged<SpriteSheetPlaybackState>? onFrameChanged;

  /// Whether playback starts automatically when the widget is mounted.
  final bool autoStart;

  @override
  State<SpriteSheetPlayer> createState() => _SpriteSheetPlayerState();
}

class _SpriteSheetPlayerState extends State<SpriteSheetPlayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;
  int _frameIndex = 0;
  bool _completed = false;
  bool _completeFired = false;
  bool _impactFired = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.controller?._attach(this);
    if (widget.autoStart) {
      _ticker.start();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) {
        return;
      }
      _emit();
    });
  }

  @override
  void didUpdateWidget(covariant SpriteSheetPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metadata != widget.metadata) {
      _resetState();
      if (widget.autoStart) {
        _ticker
          ..stop()
          ..start();
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_disposed) {
          return;
        }
        _emit();
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.dispose();
    widget.controller?._detach(this);
    super.dispose();
  }

  /// Current playback snapshot.
  SpriteSheetPlaybackState get playbackState => SpriteSheetPlaybackState(
    frameIndex: _frameIndex,
    elapsed: _elapsed,
    progress: _progress,
    isComplete: _completed,
  );

  double get _progress {
    final total = widget.metadata.totalDuration;
    if (total <= Duration.zero) {
      return 1;
    }
    return (_elapsed.inMicroseconds / total.inMicroseconds).clamp(0.0, 1.0);
  }

  void _onTick(Duration tickerElapsed) {
    if (_disposed || !mounted) {
      return;
    }
    final total = widget.metadata.totalDuration;
    var elapsed = tickerElapsed * widget.speed;
    if (elapsed >= total) {
      elapsed = total;
      if (!_completed) {
        _completed = true;
        _ticker.stop();
      }
    }

    final frameIndex = widget.metadata.frameIndexAt(elapsed);
    final changed = frameIndex != _frameIndex || elapsed != _elapsed;
    _elapsed = elapsed;
    _frameIndex = frameIndex;

    if (changed) {
      setState(() {});
      _emit();
    }

    final impactIndex = widget.metadata.impactFrameIndex;
    if (!_impactFired && impactIndex != null && frameIndex >= impactIndex) {
      _impactFired = true;
      widget.onImpactFrame?.call(impactIndex);
    }

    if (_completed && !_completeFired) {
      _completeFired = true;
      widget.onComplete?.call();
    }
  }

  void _emit() {
    if (_disposed) {
      return;
    }
    final state = playbackState;
    widget.onFrameChanged?.call(state);
    widget.controller?._update(state);
  }

  void _resetState() {
    _elapsed = Duration.zero;
    _frameIndex = 0;
    _completed = false;
    _completeFired = false;
    _impactFired = false;
  }

  void _restart() {
    if (_disposed) {
      return;
    }
    _resetState();
    setState(() {});
    _ticker
      ..stop()
      ..start();
    _emit();
  }

  void _stop() {
    if (_disposed) {
      return;
    }
    _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final metadata = widget.metadata;
    final frame =
        metadata.frames[_frameIndex.clamp(0, metadata.frames.length - 1)];
    final box = widget.size ?? metadata.logicalSize;
    return SizedBox(
      width: box.width,
      height: box.height,
      child: CustomPaint(
        painter: SpriteSheetPainter(
          image: widget.image,
          frame: frame,
          logicalSize: metadata.logicalSize,
          fit: widget.fit,
          alignment: widget.alignment,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// Paints a single frame of a sprite sheet without any filtering.
///
/// The frame is blitted with `Canvas.drawImageRect` using [FilterQuality.none]
/// and anti-aliasing disabled, so sprite pixels are never blended or
/// resampled. Fully transparent pixels of the source image stay transparent.
class SpriteSheetPainter extends CustomPainter {
  /// Creates a painter for a single [frame] of [image].
  const SpriteSheetPainter({
    required this.image,
    required this.frame,
    required this.logicalSize,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
  });

  /// The decoded sheet image.
  final ui.Image image;

  /// The frame to draw.
  final SpriteSheetFrame frame;

  /// Logical canvas size of the sheet.
  final Size logicalSize;

  /// How the frame is fitted into the canvas.
  final BoxFit fit;

  /// Where the frame sits inside the canvas.
  final Alignment alignment;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || logicalSize.isEmpty) {
      return;
    }
    final fitted = applyBoxFit(fit, logicalSize, size);
    if (fitted.destination.isEmpty) {
      return;
    }
    final canvasRect = alignment.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    final scale = fitted.destination.width / logicalSize.width;

    final sprite = frame.spriteSourceRect;
    final destination = Rect.fromLTWH(
      canvasRect.left + sprite.left * scale,
      canvasRect.top + sprite.top * scale,
      sprite.width * scale,
      sprite.height * scale,
    );

    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false
      ..blendMode = BlendMode.srcOver;

    if (!frame.rotated) {
      canvas.drawImageRect(image, frame.sourceRect, destination, paint);
      return;
    }

    // Rotated frames are stored rotated 90° clockwise inside the sheet;
    // undo that rotation while blitting.
    final local = Rect.fromLTWH(
      0,
      0,
      frame.sourceRect.width * scale,
      frame.sourceRect.height * scale,
    );
    canvas.save();
    canvas.translate(destination.left, destination.bottom);
    canvas.rotate(-math.pi / 2);
    canvas.drawImageRect(image, frame.sourceRect, local, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SpriteSheetPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.frame.index != frame.index ||
        oldDelegate.frame.sourceRect != frame.sourceRect ||
        oldDelegate.frame.spriteSourceRect != frame.spriteSourceRect ||
        oldDelegate.logicalSize != logicalSize ||
        oldDelegate.fit != fit ||
        oldDelegate.alignment != alignment;
  }
}
