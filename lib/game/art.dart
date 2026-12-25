import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'actions.dart';
import 'colors.dart';
import 'levels.dart';
import 'skins.dart';

class AssetInfo {
  AssetInfo(this.key, this.src, this.label)
    : sheet = RegExp(r'^(BRISTLE_(?!BASE)|ANIM_|FX_)').hasMatch(key);
  final String key, src, label;

  /// Animation sheets have frame data next to them in assets/json/frames.
  final bool sheet;

  String get group => sheet
      ? 'Animasi'
      : RegExp(r'^(BRISTLE_BASE|SKIN_|NPC_)').hasMatch(key)
      ? 'Karakter'
      : RegExp(r'^(UI_|DECAL_)').hasMatch(key)
      ? 'Ikon'
      : 'Dunia';

  String get framesSrc => src
      .replaceFirst('assets/images/', 'assets/json/frames/')
      .replaceFirst('.webp', '.frames.json');
}

class SpriteFrame {
  SpriteFrame.fromJson(Map<String, dynamic> json)
    : this._(json, _rect(json['content'] ?? json['source']));
  SpriteFrame._(Map<String, dynamic> json, this.crop)
    : anchor = json['anchor'] == null
          ? crop.bottomCenter
          : Offset(
              (json['anchor']['x'] as num).toDouble(),
              (json['anchor']['y'] as num).toDouble(),
            );
  static Rect _rect(dynamic r) => Rect.fromLTWH(
    (r['x'] as num).toDouble(),
    (r['y'] as num).toDouble(),
    (r['w'] as num).toDouble(),
    (r['h'] as num).toDouble(),
  );
  final Rect crop;
  final Offset anchor;
}

class SpriteAnimation {
  SpriteAnimation.fromJson(Map<String, dynamic> json)
    : fps = (json['fps'] as num).toDouble(),
      loop = json['loop'] as bool? ?? false,
      frames = [for (final f in json['frames'] as List) SpriteFrame.fromJson(f)] {
    maxHeight = frames.map((f) => f.crop.height).reduce(math.max);
  }
  final double fps;
  final bool loop;
  final List<SpriteFrame> frames;
  late final double maxHeight;
}

/// The asset manifest plus every decoded image currently in memory.
class Art {
  Art(this.manifest) : inventory = _sorted(manifest.values);

  static Art parse(String json) => Art({
    for (final e in (jsonDecode(json) as Map<String, dynamic>).entries)
      e.key: AssetInfo(e.key, e.value['src'] as String, e.value['label'] as String),
  });

  final Map<String, AssetInfo> manifest;
  final List<AssetInfo> inventory;
  final Map<String, ui.Image> images = {};

  /// Full-size sheets for the gallery preview; [images] holds them at [sheetScale].
  final Map<String, ui.Image> fullSheets = {};

  /// Sheets are drawn far smaller than their files, so the stage decodes them
  /// near their size on screen. This saves most of the texture memory.
  double sheetScale = 1;
  final Map<String, SpriteAnimation> animations = {};
  final Map<String, Future<void>> _loading = {};

  static List<AssetInfo> _sorted(Iterable<AssetInfo> all) {
    const first = [
      'BRISTLE_IDLE', 'BRISTLE_RUN', 'BRISTLE_JUMP', 'BRISTLE_FALL', //
      'BRISTLE_PAINT', 'BRISTLE_ATTACK', 'BRISTLE_SKILL', 'BRISTLE_UNDO',
    ];
    int rank(String k) => first.contains(k)
        ? first.indexOf(k)
        : k.startsWith('BRISTLE_')
        ? 20
        : k.startsWith('ANIM_')
        ? 30
        : 40;
    // Underscores sort before letters, as in the original gallery.
    String word(String k) => k.replaceAll('_', ' ');
    return all.toList()..sort((a, b) {
      final r = rank(a.key) - rank(b.key);
      return r != 0 ? r : word(a.key).compareTo(word(b.key));
    });
  }

  Future<void> load(String key) => _loading[key] ??= _load(key);

  Future<void> _load(String key) async {
    try {
      final info = manifest[key]!;
      if (info.sheet && !animations.containsKey(key)) {
        final json = jsonDecode(await rootBundle.loadString(info.framesSrc, cache: false));
        animations[key] = SpriteAnimation.fromJson(json['animations'][0]);
      }
      final buffer = await rootBundle.loadBuffer(info.src);
      final scale = info.sheet ? sheetScale : 1.0;
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (w, h) =>
            ui.TargetImageSize(width: (w * scale).round(), height: (h * scale).round()),
      );
      images[key] = (await codec.getNextFrame()).image;
      codec.dispose();
    } catch (_) {
      _loading.remove(key);
      rethrow;
    }
  }

  /// Small copies of the drops, kept for the whole session.
  final Map<String, ui.Image> drops = {};

  Future<void> loadDrops() => Future.wait([
    for (final key in dropAssets)
      if (!drops.containsKey(key))
        () async {
          final codec = await ui.instantiateImageCodecFromBuffer(
            await rootBundle.loadBuffer(manifest[key]!.src),
            targetWidth: 150,
          );
          drops[key] = (await codec.getNextFrame()).image;
          codec.dispose();
        }(),
  ]);

  Future<void> loadMany(Iterable<String> keys) => Future.wait(keys.toSet().map(load));

  Future<void> loadFullSheet(String key) async {
    if (fullSheets.containsKey(key)) return;
    final codec = await ui.instantiateImageCodecFromBuffer(
      await rootBundle.loadBuffer(manifest[key]!.src),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    fullSheets.remove(key)?.dispose();
    fullSheets[key] = image;
  }

  void evictFullSheets({String? keep}) {
    for (final key in fullSheets.keys.toList()) {
      if (key != keep) fullSheets.remove(key)!.dispose();
    }
  }

  /// Frees decoded images outside [keep]; 200 full-size images do not fit on
  /// small phones.
  void evictExcept(Set<String> keep) {
    for (final key in images.keys.toList()) {
      if (keep.contains(key)) continue;
      images.remove(key)!.dispose();
      _loading.remove(key);
    }
  }
}

/// Images every stage needs, whatever it looks like.
const sharedAssets = [
  'PROP_BUCKET', 'PROP_CHEST', 'PROP_CHEST_OPEN', 'DECAL_FLOWER', 'DECAL_STAR_PARTICLE', //
  'DECAL_STROKE', 'UI_STAR', 'FX_PAINT', 'FX_UNDO', 'FX_COLLECT', 'FX_LAND', 'FX_HIT',
  'FX_CONFETTI', 'FX_CHEST', 'FX_BUCKET_MIX',
];

/// Classic Bristle moves with sheets; the costumes are single pictures.
const _poses = [
  'IDLE', 'RUN', 'PAINT', 'JUMP', 'FALL', 'LAND', 'UNDO', 'POUR', 'SPILL', 'HIT', 'WIN', //
  'ATTACK', 'DEFEAT', 'INSPECT', 'CARRY', 'SKILL',
];

/// Everything [level] draws while Bristle wears [skin].
Set<String> stageAssets(Level level, Skin skin) {
  final colors = {
    for (final g in level.groups) ...[
      g.color,
      for (final m in g.marks)
        if (m.length > 2) m[2].toInt(),
    ],
  };
  bool has(Set<String> kinds) => level.groups.any((g) => kinds.contains(g.kind));
  bool foe(String type) => level.foes.any((f) => f.type == type);
  return {
    ...sharedAssets,
    ...level.assets,
    if (skin.id.isEmpty) ...[
      for (final pose in _poses) 'BRISTLE_$pose',
      if (has({'vine', 'tree'})) 'BRISTLE_CLIMB',
      if (has({'canal', 'ice'})) 'BRISTLE_SWIM',
      if (level.groups.any((g) => g.painting != null)) ...['BRISTLE_ENTER', 'BRISTLE_EXIT'],
    ] else ...[
      skin.asset,
      skin.decal,
    ],
    for (final c in colors) effectOf(c),
    if (level.groups.any((g) => g.seal)) 'FX_SEAL',
    if (level.groups.any((g) => g.painting != null)) 'FX_PORTAL',
    if (foe('SMUDGE')) 'FX_ERASE',
    if (foe('RINSE')) 'FX_RINSE',
  };
}

/// Desaturated, slightly warm "unpainted" look.
const _grey = ui.ColorFilter.matrix([
  .3 * .84, .59 * .84, .11 * .84, 0, 38, //
  .3 * .84, .59 * .84, .11 * .84, 0, 36,
  .3 * .84, .59 * .84, .11 * .84, 0, 30,
  0, 0, 0, 1, 0,
]);

Paint _paint(double alpha) => Paint()
  ..filterQuality = FilterQuality.medium
  ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1));

/// Draws a still image contained and centred in the given box.
void drawArt(
  Canvas canvas,
  Art art,
  String key,
  double x,
  double y,
  double w,
  double h, {
  double alpha = 1,
  bool grey = false,
  Color? tint,
}) {
  final img = art.images[key];
  if (img == null) return;
  final scale = math.min(w / img.width, h / img.height);
  final dw = img.width * scale, dh = img.height * scale;
  final paint = _paint(alpha);
  if (grey) {
    paint.colorFilter = _grey;
  } else if (tint != null) {
    paint.colorFilter = ui.ColorFilter.mode(tint.withValues(alpha: .65), BlendMode.srcATop);
  }
  canvas.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    Rect.fromLTWH(x + (w - dw) / 2, y + (h - dh) / 2, dw, dh),
    paint,
  );
}

/// Draws a drop. A mix shows its parts side by side, so it is its own recipe;
/// [solid] shows the finished colour instead.
void drawDrop(Canvas canvas, Art art, int mask, Rect box, {double alpha = 1, bool solid = false}) {
  final parts = solid ? [mask] : partsOf(mask);
  if (parts.isEmpty) return;
  for (final (i, part) in parts.indexed) {
    final pigment = colorOf(part), img = art.drops[pigment.key];
    if (img == null) continue;
    final paint = _paint(alpha);
    if (part != white && pigment.key == 'UI_WHITE') {
      paint.colorFilter = ui.ColorFilter.mode(pigment.color, BlendMode.modulate);
    }
    final h = box.height, w = math.min(box.width, h * img.width / img.height);
    final to = Rect.fromCenter(center: box.center, width: w, height: h);
    final n = parts.length;
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(img.width * i / n, 0, img.width / n, img.height.toDouble()),
      Rect.fromLTWH(to.left + w * i / n, to.top, w / n, h),
      paint,
    );
    if (i > 0) {
      final x = to.left + w * i / n;
      canvas.drawLine(
        Offset(x, to.top + h * (n == 2 ? .1 : .42)),
        Offset(x, to.bottom - h * .06),
        Paint()
          ..strokeWidth = math.max(1, w * .05)
          ..color = Color.fromRGBO(255, 250, 235, .9 * alpha),
      );
    }
  }
}

/// Width of every sheet file: ten 340 px cells plus gaps.
const _sheetWidth = 4088;

/// Draws one sheet frame with its anchor (the feet) at x, y.
void drawAnimation(
  Canvas canvas,
  Art art,
  String key,
  double time,
  double x,
  double y,
  double height, {
  int facing = 1,
  bool forceLoop = false,
  double alpha = 1,
}) {
  final img = art.fullSheets[key] ?? art.images[key], anim = art.animations[key];
  if (img == null || anim == null) return;
  // Frame data is measured on the full-size file.
  final shrink = img.width / _sheetWidth;
  final n = anim.frames.length;
  final raw = math.max(0, (time * anim.fps).floor());
  final frame = anim.frames[anim.loop || forceLoop ? raw % n : math.min(raw, n - 1)];
  final crop = frame.crop, scale = height / anim.maxHeight;
  canvas.save();
  canvas.translate(x, y);
  if (facing < 0) canvas.scale(-1, 1);
  canvas.drawImageRect(
    img,
    Rect.fromLTWH(crop.left * shrink, crop.top * shrink, crop.width * shrink, crop.height * shrink),
    Rect.fromLTWH(
      -(frame.anchor.dx - crop.left) * scale,
      -(frame.anchor.dy - crop.top) * scale,
      crop.width * scale,
      crop.height * scale,
    ),
    _paint(alpha),
  );
  canvas.restore();
}
