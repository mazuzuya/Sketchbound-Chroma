import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'art.dart';
import 'actions.dart' show winShow;
import 'colors.dart';
import 'fx.dart';
import 'levels.dart';
import 'skins.dart';
import 'state.dart';

/// How the 1120-wide stage fits into the free zone between HUD and controls.
class WorldView {
  WorldView(Rect zone) : scale = math.min(math.min(zone.width / 730, zone.height / 460), 1.5) {
    origin = Offset(zone.center.dx - 560 * scale, zone.center.dy - 315 * scale);
  }
  final double scale;
  late final Offset origin;

  Offset project(double x, double y) => origin + worldPoint(x, y) * scale;

  /// Where a mark is on screen, or null while it is on the other side of a
  /// painting's canvas.
  Offset? markSpot(Attempt s, Mark m) {
    final at = markPoint(s, m);
    return at == null ? null : origin + at * scale;
  }

  Offset unproject(Offset at) {
    final p = (at - origin) / scale - const Offset(150, 450);
    return Offset((24 * p.dx - 32 * p.dy) / 2384, (25 * p.dx + 66 * p.dy) / 2384);
  }
}

/// The same in stage units.
Offset? markPoint(Attempt s, Mark m) {
  if (s.inside != null || m.group.painting != null) {
    if (!identical(s.inside, m.group)) return null;
    final own = s.world.marksOf(m.group).toList();
    return paintingSpot(own.indexOf(m), own.length);
  }
  return worldPoint(m.x, m.y);
}

class WorldRenderer {
  WorldRenderer(this.art, this.settings);
  final Art art;
  final Settings settings;

  static final _plus = _sign('+'), _equals = _sign('=');
  static TextPainter _sign(String text) => TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        fontFamily: 'Baloo2',
        fontSize: 25,
        fontWeight: FontWeight.w700,
        color: Color(0xff684727),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _drawSign(Canvas c, TextPainter t, double x, double baseline) => t.paint(
    c,
    Offset(x - t.width / 2, baseline - t.computeDistanceToActualBaseline(TextBaseline.alphabetic)),
  );

  void _shadow(Canvas c, Offset at, double w, double alpha) => c.drawOval(
    Rect.fromCenter(center: at, width: w * 2, height: 16),
    Paint()..color = Color.fromRGBO(65, 35, 26, alpha),
  );

  void _backdrop(Canvas c, Size size, String key, double time) {
    final img = art.images[key];
    if (img == null) return;
    final scale = math.max(size.width / img.width, size.height / img.height);
    final w = img.width * scale, h = img.height * scale;
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h),
      Paint()..filterQuality = FilterQuality.medium,
    );
    if (settings.reducedMotion) return;
    for (var i = 0; i < 7; i++) {
      final x = size.width * ((i * .173 + time * .003) % 1);
      final y = size.height * (.25 + (i * .137) % .5);
      drawArt(c, art, 'DECAL_STAR_PARTICLE', x, y, 7, 7, alpha: .25);
    }
  }

  /// Things that stand on every one of their marks instead of in one place.
  static const _perMark = {'spring', 'cushion'};

  /// Solid until their colour melts or rinses them away.
  static const _obstacles = {'wax', 'snow', 'cage'};
  static const _floating = {'balloon', 'moon', 'sun', 'lift'};

  void render(Canvas c, Size size, Rect zone, Attempt s, Skin skin, {required bool loaded}) {
    final w = s.world, biome = w.level.biome, settled = settings.reducedMotion;
    c.save();
    c.clipRect(Offset.zero & size);
    _backdrop(c, size, 'BG_$biome', s.time);
    if (!loaded || zone.isEmpty) {
      c.restore();
      return;
    }

    void image(
      String key,
      double x,
      double y,
      double w,
      double h, {
      double alpha = 1,
      bool grey = false,
      Color? tint,
    }) => drawArt(c, art, key, x, y, w, h, alpha: alpha, grey: grey, tint: tint);
    void prop(
      String key,
      double x,
      double y,
      double w,
      double h, {
      double alpha = 1,
      bool grey = false,
    }) {
      final p = worldPoint(x, y);
      image(key, p.dx - w / 2, p.dy - h, w, h, alpha: alpha, grey: grey);
    }

    final view = WorldView(zone);
    c.translate(view.origin.dx, view.origin.dy);
    c.scale(view.scale);
    if (!settled) _camera(c, s);
    if (s.shake > 0 && !settled) {
      c.translate(math.sin(s.time * 65) * s.shake * 9, math.cos(s.time * 55) * s.shake * 6);
    }

    // The sketched side fills with colour once the page is saved.
    final revived = s.won ? (1 - s.resultDelay / (winShow * .75)).clamp(0.0, 1.0) : 0.0;
    final heart = worldPoint(w.chest.dx, w.chest.dy);
    final sweep = Path()..addOval(Rect.fromCircle(center: heart, radius: 40 + revived * 1000));
    double sway(num phase, [double by = 3]) => settled ? 0 : math.sin(s.time * .8 + phase) * by;

    if (biome == 'GARDEN') image('PROP_WATERFALL', 950, 190, 90, 290);
    if (biome == 'GARDEN' || biome == 'RINSE') {
      const pads = [
        (520.0, 515.0, 70.0),
        (680.0, 458.0, 80.0),
        (845.0, 390.0, 60.0),
        (730.0, 550.0, 60.0),
      ];
      for (final (i, (x, y, w)) in pads.indexed) {
        image('PROP_LILYPAD', x, y + sway(i), w, w * .66);
      }
    }
    image('ISLAND_${biome}_COLOR', 570, 100, 560, 390);
    if (revived < 1) image('ISLAND_${biome}_SKETCH', -10, 230, 530, 390);
    if (revived > 0) {
      // Colour runs over the page as a wave that starts at the chest.
      c.save();
      c.clipPath(sweep);
      image('ISLAND_${biome}_COLOR', -10, 230, 530, 390);
      c.restore();
    }

    _crossing(c, s, image, prop);

    // The first three areas keep the look of the original pages.
    final sketched = !const {'GARDEN', 'HARBOR', 'CANYON'}.contains(biome);
    for (final (key, x, y, dw, dh) in w.level.area.decor) {
      final grey = sketched && x < 4 && revived < 1;
      if (key == 'PROP_GEAR') {
        _turning(c, key, worldPoint(x, y), dw, settled || grey ? 0 : s.time * .5, grey: grey);
      } else {
        prop(key, x, y, dw, dh, grey: grey);
        if (grey && revived > 0) {
          c.save();
          c.clipPath(sweep);
          prop(key, x, y, dw, dh);
          c.restore();
        }
      }
    }
    if (biome == 'GARDEN' && w.level.gates.isEmpty) {
      prop('PROP_LANTERN', 5.25, -1.75, 62, 90);
      _recipeBoard(c);
    }

    final groups = w.level.groups.toList()
      ..sort((a, b) => worldPoint(a.x, a.y).dy.compareTo(worldPoint(b.x, b.y).dy));
    for (final g in groups) {
      _group(c, s, g, image, prop);
    }
    if (s.won || w.exitOpen) {
      final at = heart - const Offset(0, 40);
      _rays(c, at, s.won ? 330 : 135, gold, s.time * .35, s.won ? .55 : .4);
      _glow(c, at, s.won ? 150 : 85, gold.withValues(alpha: .55));
    }
    prop(s.won ? 'PROP_CHEST_OPEN' : 'PROP_CHEST', w.chest.dx, w.chest.dy, 100, 88);

    for (final source in w.paints) {
      _paintSource(c, s, source);
    }
    if (!s.secretTaken && secretVisible(s)) {
      final p = worldPoint(w.secret.dx, w.secret.dy);
      _shadow(c, p, 15, .12);
      _rays(c, p - const Offset(0, 34), 52, gold, -s.time * .5, .45);
      _glow(c, p - const Offset(0, 34), 40, gold.withValues(alpha: .6));
      image('UI_STAR', p.dx - 21, p.dy - 55 + (settled ? 0 : math.sin(s.time * 2) * 4), 42, 42);
    }
    if (!s.secretTaken && !secretVisible(s) && w.level.frozenSecret) {
      prop('PROP_FROZEN_STAR', w.secret.dx, w.secret.dy, 50, 54);
    }
    final pickup = w.pickup;
    if (pickup != null && !s.pickupTaken) {
      final p = worldPoint(pickup.x, pickup.y);
      _shadow(c, p, 13, .12);
      _glow(c, p - const Offset(0, 42), 42, colorOf(pickup.color).color.withValues(alpha: .5));
      drawDrop(c, art, pickup.color, Rect.fromLTWH(p.dx - 18, p.dy - 65 + sway(0), 36, 48));
    }

    if (s.inside == null) {
      for (final m in w.marks) {
        _mark(c, s, m, skin, image);
      }
    }

    final p = w.player, base = worldPoint(p.x, p.y).dy;
    if (s.inside == null) _aura(c, s, skin, worldPoint(p.x, p.y));
    final shade = s.shadow;
    if (shade != null) {
      final at = worldPoint(shade.dx, shade.dy);
      _shadow(c, at, 22, .12);
      image('SKIN_SKETCH', at.dx - 46, at.dy - 132, 92, 140, alpha: .5);
    }
    final foes = w.foes.toList()
      ..sort((a, b) => worldPoint(a.x, a.y).dy.compareTo(worldPoint(b.x, b.y).dy));
    for (final f in foes.where((f) => worldPoint(f.x, f.y).dy < base)) {
      _foe(c, s, f, image);
    }
    if (s.inside == null) _player(c, s, skin);
    for (final f in foes.where((f) => worldPoint(f.x, f.y).dy >= base)) {
      _foe(c, s, f, image);
    }

    if (s.inside != null) _insidePainting(c, s, skin, image);

    for (final e in s.effects) {
      var at = worldPoint(e.x, e.y);
      if (s.inside != null) {
        // Marks in a painting live elsewhere on screen than on the page.
        final m = w.marksOf(s.inside!).where((m) => m.x == e.x && m.y == e.y).firstOrNull;
        at = m == null ? const Offset(425, 440) : markPoint(s, m)!;
      }
      drawAnimation(
        c,
        art,
        e.key,
        e.age,
        at.dx,
        at.dy,
        95 * e.size * settings.effectStrength,
        alpha: math.min(1, (.95 - e.age) * 3),
      );
    }
    for (final e in s.returns) {
      final a = worldPoint(e.x, e.y),
          b = s.inside == null ? worldPoint(p.x, p.y) : const Offset(425, 440);
      final t = 1 - math.pow(1 - e.age / .6, 3).toDouble();
      final at = Offset.lerp(a, b, t)!;
      drawDrop(
        c,
        art,
        e.mask,
        Rect.fromLTWH(at.dx - 12, at.dy - 22 - math.sin(t * math.pi) * 60, 24, 30),
      );
    }
    _lightShow(c, s.fx);
    if (biome == 'GARDEN' || biome == 'MEADOW') {
      final grey = biome == 'MEADOW' && !s.won;
      image('PROP_FLOWERS', 190, 493, 155, 135, grey: grey);
      image('PROP_FLOWERS', 845, 450, 205, 170);
    }
    c.restore();
    _lens(c, size, zone, s);
  }

  // --- Light and camera ---

  /// Glow, spark, petal and dot, 64 px each, white so that any colour fits.
  static final ui.Image _sprites = () {
    final recorder = ui.PictureRecorder(), c = Canvas(recorder);
    const o = Offset(32, 32);
    c.drawCircle(
      o,
      32,
      Paint()
        ..shader = ui.Gradient.radial(
          o,
          32,
          const [Color(0xffffffff), Color(0xaaffffff), Color(0x33ffffff), Color(0x00ffffff)],
          const [0, .22, .55, 1],
        ),
    );
    final star = Path();
    for (var i = 0; i < 8; i++) {
      final r = i.isEven ? 31.0 : 6.0, a = i * math.pi / 4;
      final p = Offset(96 + math.sin(a) * r, 32 - math.cos(a) * r);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    c.drawPath(star..close(), Paint()..color = const Color(0xffffffff));
    c.drawPath(
      Path()
        ..moveTo(160, 6)
        ..quadraticBezierTo(188, 28, 160, 58)
        ..quadraticBezierTo(136, 30, 160, 6),
      Paint()..color = const Color(0xffffffff),
    );
    c.drawCircle(const Offset(224, 32), 26, Paint()..color = const Color(0xffffffff));
    return recorder.endRecording().toImageSync(256, 64);
  }();

  static final _soft = Paint()..filterQuality = FilterQuality.low;

  void _glow(Canvas c, Offset at, double radius, Color color) => c.drawAtlas(
    _sprites,
    [
      ui.RSTransform.fromComponents(
        rotation: 0,
        scale: radius / 32,
        anchorX: 32,
        anchorY: 32,
        translateX: at.dx,
        translateY: at.dy,
      ),
    ],
    const [Rect.fromLTWH(0, 0, 64, 64)],
    [color],
    BlendMode.modulate,
    null,
    _soft,
  );

  static final _fan = () {
    final p = Path();
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6, half = i.isEven ? .11 : .06, r = i.isEven ? 1.0 : .78;
      p
        ..moveTo(0, 0)
        ..lineTo(math.cos(a - half) * r, math.sin(a - half) * r)
        ..lineTo(math.cos(a + half) * r, math.sin(a + half) * r)
        ..close();
    }
    return p;
  }();
  static final Map<Color, Paint> _rayPaints = {};

  /// Turning rays of light.
  void _rays(Canvas c, Offset at, double radius, Color color, double angle, double alpha) {
    final paint = _rayPaints[color.withValues(alpha: alpha)] ??= Paint()
      ..shader = ui.Gradient.radial(Offset.zero, 1, [
        color.withValues(alpha: alpha),
        color.withValues(alpha: 0),
      ]);
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(settings.reducedMotion ? 0 : angle);
    c.scale(radius);
    c.drawPath(_fan, paint);
    c.restore();
  }

  /// A rune ring in the colours of the bucket, or of the costume.
  void _aura(Canvas c, Attempt s, Skin skin, Offset foot) {
    final parts = partsOf(s.bucket.mask), charged = parts.isNotEmpty;
    final colors = charged ? [for (final p in parts) colorOf(p).color] : [skin.aura];
    final beat = settings.reducedMotion ? 0.0 : math.sin(s.time * 3) * .06;
    final power = charged ? .32 + s.bucket.charges * .12 : .28;
    c.save();
    c.translate(foot.dx, foot.dy);
    c.scale(1, .5);
    _glow(c, Offset.zero, (charged ? 72 : 58) * (1 + beat), colors.first.withValues(alpha: power));
    final turn = settings.reducedMotion ? 0.0 : s.time * (charged ? 1.6 : .7);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      line
        ..strokeWidth = charged ? 5 : 3
        ..color = colors[i % colors.length].withValues(alpha: charged ? .95 : .6);
      c.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 40 * (1 + beat)),
        turn + i * math.pi / 3,
        .7,
        false,
        line,
      );
    }
    if (charged) {
      for (var i = 0; i < 9; i++) {
        line
          ..strokeWidth = 2.5
          ..color = colors[i % colors.length].withValues(alpha: .6);
        c.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: 51),
          -turn * .7 + i * math.pi / 4.5,
          .3,
          false,
          line,
        );
      }
    }
    c.restore();
  }

  /// A push towards whatever just happened.
  void _camera(Canvas c, Attempt s) {
    final fx = s.fx, p = s.world.player;
    double ease(double t) => 1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();
    var zoom = 1 + math.sin(fx.punch * math.pi) * .03, focus = const Offset(560, 330);
    if (s.won) {
      zoom += ease(1 - s.resultDelay / winShow) * .16;
      focus = worldPoint(s.world.chest.dx, s.world.chest.dy);
    } else if (fx.introAge < 1.2) {
      zoom += (1 - ease(fx.introAge / 1.2)) * .35;
      focus = worldPoint(p.x, p.y) - const Offset(0, 60);
    }
    if (zoom == 1) return;
    c.translate(focus.dx, focus.dy);
    c.scale(zoom);
    c.translate(-focus.dx, -focus.dy);
  }

  void _lightShow(Canvas c, Fx fx) {
    for (final b in fx.beams) {
      final t = b.age / b.life,
          fade = math.sin(math.min(1, t * 1.05) * math.pi),
          wide = 26 + 26 * fade;
      final box = Rect.fromLTWH(b.at.dx - wide, b.at.dy - 330, wide * 2, 330);
      c.drawRect(
        box,
        Paint()
          ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [
            b.color.withValues(alpha: 0),
            b.color.withValues(alpha: .55 * fade),
          ]),
      );
      c.drawRect(
        Rect.fromLTRB(b.at.dx - wide * .3, box.top + 40, b.at.dx + wide * .3, box.bottom),
        Paint()
          ..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, [
            const Color(0x00ffffff),
            Color.fromRGBO(255, 255, 255, .7 * fade),
          ]),
      );
      _glow(c, b.at, 70, b.color.withValues(alpha: .6 * fade));
    }
    for (final w in fx.waves) {
      final t = w.age / w.life, r = w.radius * (1 - math.pow(1 - t, 3));
      final box = Rect.fromCenter(center: w.at, width: r * 2, height: r * 1.15);
      final paint = Paint()..style = PaintingStyle.stroke;
      c.drawOval(
        box,
        paint
          ..strokeWidth = 14 * (1 - t) + 2
          ..color = w.color.withValues(alpha: .3 * (1 - t)),
      );
      c.drawOval(
        box,
        paint
          ..strokeWidth = 5 * (1 - t) + 1
          ..color = w.color.withValues(alpha: .9 * (1 - t)),
      );
    }
    if (fx.particles.isEmpty) return;
    final at = <ui.RSTransform>[], from = <Rect>[], colors = <Color>[];
    for (final p in fx.particles) {
      final t = p.age / p.life, long = p.life > 2.5;
      final fade = long ? math.min(1.0, math.min(t * 6, (1 - t) * 3)) : 1 - t * t;
      at.add(
        ui.RSTransform.fromComponents(
          rotation: p.angle,
          scale: p.size / 32 * (long ? 1 : 1 - t * .5),
          anchorX: 32,
          anchorY: 32,
          translateX: p.x,
          translateY: p.y,
        ),
      );
      from.add(Rect.fromLTWH(p.shape.index * 64, 0, 64, 64));
      colors.add(p.color.withValues(alpha: p.color.a * fade));
    }
    c.drawAtlas(_sprites, at, from, colors, BlendMode.modulate, null, _soft);
  }

  Size _lensSize = Size.zero;
  Paint? _vignette;
  Banner? _bannerShown;
  TextPainter? _bannerTitle, _bannerSub;

  /// What lies on the camera instead of in the scene.
  void _lens(Canvas c, Size size, Rect zone, Attempt s) {
    final fx = s.fx, full = Offset.zero & size, middle = size.center(Offset.zero);
    if (_lensSize != size) {
      _lensSize = size;
      _vignette = Paint()
        ..shader = ui.Gradient.radial(
          middle,
          size.longestSide * .62,
          const [Color(0x00140a2e), Color(0x00140a2e), Color(0x8c140a2e)],
          const [0, .55, 1],
        );
    }
    c.drawRect(full, _vignette!);
    if (fx.danger > 0 || s.hearts == 1 && !s.won) {
      final pulse = s.hearts == 1 ? .22 + math.sin(s.time * 4) * .1 : 0.0;
      final a = math.max(fx.danger * .6, pulse).clamp(0.0, 1.0);
      c.drawRect(
        full,
        Paint()
          ..shader = ui.Gradient.radial(
            middle,
            size.longestSide * .6,
            [const Color(0x00ff2740), Color.fromRGBO(255, 39, 64, a)],
            const [.5, 1],
          ),
      );
    }
    if (fx.flash > 0) {
      c.drawRect(
        full,
        Paint()..color = fx.flashColor.withValues(alpha: math.min(.6, fx.flash * .6)),
      );
    }
    if (s.won || s.goalTravel != null) {
      final t = s.won ? 1.0 : (s.goalTravel!.age / .5).clamp(0.0, 1.0), h = size.height * .07 * t;
      final bar = Paint()..color = const Color(0xff0d0820);
      c.drawRect(Rect.fromLTWH(0, 0, size.width, h), bar);
      c.drawRect(Rect.fromLTWH(0, size.height - h, size.width, h), bar);
    }
    if (fx.introAge > 0 && fx.introAge < .8 && !settings.reducedMotion) {
      final r = size.longestSide * .75 * math.pow(fx.introAge / .8, 2);
      final eye = WorldView(zone).project(s.world.player.x, s.world.player.y);
      c.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(full)
          ..addOval(Rect.fromCircle(center: eye, radius: r)),
        Paint()..color = const Color(0xff140c2c),
      );
      c.drawCircle(
        eye,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = gold.withValues(alpha: 1 - fx.introAge / .8),
      );
    }
    final line = fx.banner;
    if (line != null) _banner(c, size, zone, line);
  }

  void _banner(Canvas c, Size size, Rect zone, Banner line) {
    if (!identical(line, _bannerShown)) {
      _bannerShown = line;
      final big = (size.shortestSide * .085).clamp(24.0, 50.0);
      TextPainter text(String value, TextStyle style) => TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: size.width * .92);
      _bannerTitle = text(
        line.title,
        TextStyle(
          fontFamily: 'Baloo2',
          fontWeight: FontWeight.w800,
          fontSize: big,
          height: 1.1,
          color: Color.lerp(line.color, const Color(0xffffffff), .55),
          shadows: [
            Shadow(color: line.color, blurRadius: 18),
            const Shadow(color: Color(0xff1a0f38), offset: Offset(0, 3)),
          ],
        ),
      );
      _bannerSub = text(
        line.subtitle,
        TextStyle(
          fontFamily: 'Nunito',
          fontWeight: FontWeight.w800,
          fontSize: big * .42,
          color: const Color(0xffefe6ff),
        ),
      );
    }
    final t = line.age, away = Banner.life - t;
    final show = math.min(1.0, math.min(t / .22, away / .35)).clamp(0.0, 1.0);
    final title = _bannerTitle!, sub = _bannerSub!;
    final h = title.height + sub.height + 18, y = zone.top + zone.height * .84 - h / 2;
    final slide =
        (1 - math.min(1, t / .22)) * -size.width * .25 +
        (away < .35 ? (1 - away / .35) * size.width * .2 : 0);
    final strip = Rect.fromLTWH(0, y, size.width, h);
    Paint fade(Color color, double alpha) => Paint()
      ..shader = ui.Gradient.linear(
        strip.centerLeft,
        strip.centerRight,
        [
          color.withValues(alpha: 0),
          color.withValues(alpha: alpha * show),
          color.withValues(alpha: alpha * show),
          color.withValues(alpha: 0),
        ],
        const [0, .25, .75, 1],
      );
    c.drawRect(strip, fade(const Color(0xff170d33), .94));
    final edge = fade(line.color, 1);
    c.drawRect(Rect.fromLTWH(0, y, size.width, 2), edge);
    c.drawRect(Rect.fromLTWH(0, y + h - 2, size.width, 2), edge);
    c.saveLayer(strip.inflate(30), Paint()..color = Color.fromRGBO(0, 0, 0, show));
    title.paint(c, Offset((size.width - title.width) / 2 + slide, y + 7));
    sub.paint(c, Offset((size.width - sub.width) / 2 - slide * .5, y + 9 + title.height));
    c.restore();
  }

  /// Whatever leads over the gap.
  void _crossing(Canvas c, Attempt s, _Image image, _Prop prop) {
    final w = s.world, g = w.level.crossing;
    if (w.level.solid) return _bridge(c, s, null);
    if (g == null) return;
    final marks = w.marksOf(g).toList();
    switch (g.kind) {
      case 'bridge':
        _bridge(c, s, g);
      case 'crates':
        for (final m in marks) {
          final p = worldPoint(m.x, m.y);
          image(
            'PROP_CRATE',
            p.dx - 46,
            p.dy - 22,
            92,
            98,
            grey: !m.right,
            alpha: m.right ? 1 : .5,
          );
        }
      case 'canal' || 'ice':
        if (g.kind == 'canal') image('PROP_DOCK', 365, 297, 100, 90);
        for (final (i, m) in marks.indexed) {
          // Marks inside a painting still change the gap itself.
          final p = g.painting == null
              ? worldPoint(m.x, m.y)
              : worldPoint(5.7 + (i - (marks.length - 1) / 2) * 1.6);
          if (g.kind == 'ice' && m.right) {
            image('PROP_ICE', p.dx - 74, p.dy - 34, 148, 118);
          } else {
            image(
              'DECAL_STROKE',
              p.dx - 75,
              p.dy - 35,
              150,
              70,
              tint: m.mask == 0 ? const Color(0xffddd6c7) : colorOf(m.mask).color,
              alpha: .85,
            );
          }
        }
        if (g.kind == 'ice') return;
        if (w.done(g)) {
          prop('PROP_BOAT', w.player.x.clamp(4.3, 7.1).toDouble(), 0, 125, 82);
        } else {
          prop('PROP_BOAT', 4.1, 0, 105, 70, grey: true);
        }
    }
  }

  void _turning(
    Canvas c,
    String key,
    Offset foot,
    double size,
    double angle, {
    required bool grey,
  }) {
    c.save();
    c.translate(foot.dx, foot.dy - size / 2);
    c.rotate(angle);
    drawArt(c, art, key, -size / 2, -size / 2, size, size, grey: grey);
    c.restore();
  }

  void _group(Canvas c, Attempt s, Group g, _Image image, _Prop prop) {
    final w = s.world, done = w.done(g), look = g.look;
    final closed = g.role == Role.gate && !done;
    if (closed) _barrier(c, g.gateX);
    if (g.kind == 'hole') return _holes(c, s, g, image);
    if (g.painting case final at?) {
      prop('PROP_PAINTING', at.dx, at.dy, 104, 118);
      final p = worldPoint(at.dx, at.dy), marks = w.marksOf(g).toList();
      for (final (i, m) in marks.indexed) {
        final dot = p + Offset((i - (marks.length - 1) / 2) * 17, 9);
        c.drawCircle(dot, 6.5, Paint()..color = const Color(0xff6d4d38));
        c.drawCircle(
          dot,
          4.5,
          Paint()..color = m.mask == 0 ? const Color(0xffede1ca) : colorOf(m.mask).color,
        );
      }
    }
    if (g.button case final at?) {
      final p = worldPoint(at.dx, at.dy);
      final held = s.shadow != null && (s.shadow! - at).distance < .85;
      c.drawOval(
        Rect.fromCenter(center: p + const Offset(0, 5), width: 64, height: 34),
        Paint()..color = const Color(0xff7c5a2e),
      );
      c.drawOval(
        Rect.fromCenter(center: p + Offset(0, held ? 4 : 0), width: 58, height: 29),
        Paint()..color = held ? const Color(0xff9bd77c) : const Color(0xfff2c55c),
      );
    }
    if (g.nest) {
      final m = w.marksOf(g).first;
      prop('PROP_NEST', m.x + .1, m.y + .3, 74, 52);
    }
    if (look.asset.isEmpty) return;
    if (g.heated) {
      final m = w.marksOf(g).first, onBridge = m.x > 4;
      prop('PROP_GATE', g.x, g.y, 96, 136, grey: !done, alpha: done ? .5 : 1);
      prop(
        look.asset,
        m.x,
        m.y - (onBridge ? .5 : 0),
        onBridge ? 66 : look.w,
        onBridge ? 84 : look.h,
        grey: !done,
      );
      return;
    }
    // Walls start solid and fade into a sketch when rinsed.
    final obstacle = g.start != 0 || _obstacles.contains(g.kind);
    final sketch = obstacle ? done : !done;
    final open = g.role == Role.gate && done;
    final alpha = obstacle
        ? done
              ? .35
              : 1.0
        : open
        ? .5
        : 1.0;
    if (_perMark.contains(g.kind)) {
      for (final m in w.marksOf(g)) {
        prop(look.asset, m.x, m.y, look.w, look.h, grey: !m.right);
      }
      return;
    }
    if (g.kind == 'gear') {
      final spin = done && !settings.reducedMotion ? s.time : 0.0;
      return _turning(c, look.asset, worldPoint(g.x, g.y), look.w, spin, grey: !done);
    }
    final p = worldPoint(g.x, g.y);
    final lift = done && _floating.contains(g.kind)
        ? 14 + (settings.reducedMotion ? 0 : math.sin(s.time * 1.5) * 6)
        : 0.0;
    image(
      sketch && look.off != null ? look.off! : look.asset,
      p.dx - look.w / 2,
      p.dy - look.h - lift,
      look.w,
      look.h,
      alpha: alpha,
      grey: sketch && look.off == null,
    );
  }

  /// A closed gate blocks the page from edge to edge.
  void _barrier(Canvas c, double x) {
    final wide = x > 4 && x < 7.4 ? .65 : 1.55;
    final paint = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xb0704a35);
    for (var y = -wide; y < wide; y += .3) {
      c.drawLine(worldPoint(x, y), worldPoint(x, y + .14), paint);
    }
  }

  void _holes(Canvas c, Attempt s, Group g, _Image image) {
    final linked = s.world.openHoles.length == 2;
    for (final (i, m) in s.world.marksOf(g).indexed) {
      if (m.mask != black) continue;
      final p = worldPoint(m.x, m.y);
      if (i > 1) {
        image('PROP_WALLHOLE', p.dx - 42, p.dy - 40, 84, 80);
      } else {
        image('PROP_FLOORHOLE', p.dx - 60, p.dy - 26, 120, 52);
      }
      if (linked) {
        final sway = settings.reducedMotion ? 0.0 : math.sin(s.time * 2 + i) * 3;
        image('PROP_PORTAL', p.dx - 24, p.dy - 78 + sway, 48, 66, alpha: .85);
      }
    }
  }

  void _mark(Canvas c, Attempt s, Mark m, Skin skin, _Image image, {double size = 1}) {
    final p = markPoint(s, m);
    if (p == null) return;
    final k = size * (m.pulse > 0 ? 1 + math.sin(m.pulse * 12) * .15 : 1.0);
    final tint = m.mask == 0 ? null : colorOf(m.mask).color;
    if (tint != null) {
      image(
        skin.decal,
        p.dx - 36 * size,
        p.dy - 15 * size,
        72 * size,
        33 * size,
        tint: tint,
        alpha: .8,
      );
    }
    final picked = s.selected == m.id;
    if (picked || !m.right) {
      final beat = settings.reducedMotion ? 0.0 : math.sin(s.time * 3 + m.x * 2);
      final wait = m.required > 0 ? colorOf(m.required).color : const Color(0xffe3faff);
      _glow(c, p, (44 + beat * 5) * size, wait.withValues(alpha: picked ? .75 : .4));
      _recipeRing(c, s, m, p, size, picked);
      if (m.required != 0) {
        // Its recipe floats above, one slice per colour.
        final y = p.dy - (47 - beat * 2) * size;
        drawDrop(
          c,
          art,
          m.required == anyColor ? 7 : m.required,
          Rect.fromCenter(center: Offset(p.dx, y), width: 24 * size, height: 31 * size),
        );
      }
    }
    image('DECAL_FLOWER', p.dx - 24 * k, p.dy - 21 * k, 48 * k, 39 * k, tint: tint);
    if (m.cracked) {
      final crack = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xff5b3a22);
      c.drawPath(
        Path()
          ..moveTo(p.dx - 15, p.dy - 12)
          ..lineTo(p.dx - 3, p.dy - 2)
          ..lineTo(p.dx + 2, p.dy - 9)
          ..lineTo(p.dx + 14, p.dy + 10),
        crack,
      );
    }
  }

  /// The ring around a mark is cut into the colours it still needs. Parts that
  /// are on the mark already glow fully; missing ones pulse.
  void _recipeRing(Canvas c, Attempt s, Mark m, Offset p, double size, bool picked) {
    final parts = m.required == anyColor ? const [red, yellow, blue, white] : partsOf(m.required);
    final box = Rect.fromCenter(center: p, width: 62 * size, height: 43 * size);
    final paint = Paint()..style = PaintingStyle.stroke;
    c.drawOval(
      box,
      paint
        ..strokeWidth = 10 * size
        ..color = picked ? const Color(0xfffff3c4) : const Color(0x9e2a1a44),
    );
    if (parts.isEmpty) {
      c.drawOval(
        box,
        paint
          ..strokeWidth = 6 * size
          ..color = const Color(0xffe3faff),
      );
      return;
    }
    final n = parts.length, step = math.pi * 2 / n;
    final pulse = settings.reducedMotion ? .9 : .78 + math.sin(s.time * 5) * .22;
    for (final (i, part) in parts.indexed) {
      final has = m.required > 0 && m.mask < black && m.mask & part != 0;
      c.drawArc(
        box,
        math.pi / 2 + i * step + (n > 1 ? .07 : 0),
        step - (n > 1 ? .14 : 0),
        false,
        paint
          ..strokeWidth = (has ? 8 : 6) * size
          ..color = colorOf(part).color.withValues(alpha: has || n == 1 ? 1 : pulse),
      );
    }
  }

  /// A closer look at the painting Bristle jumped into.
  void _insidePainting(Canvas c, Attempt s, Skin skin, _Image image) {
    c.drawRect(
      const Rect.fromLTWH(-2000, -2000, 5000, 5000),
      Paint()..color = const Color(0x70241a2c),
    );
    const frame = Rect.fromLTWH(350, 160, 420, 330);
    c.drawRRect(
      RRect.fromRectAndRadius(frame, const Radius.circular(14)),
      Paint()..color = const Color(0xffb27a2c),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(frame.deflate(7), const Radius.circular(9)),
      Paint()..color = const Color(0xffefc566),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(frame.deflate(17), const Radius.circular(5)),
      Paint()..color = const Color(0xfffdf1d8),
    );
    final g = s.inside!, look = g.look, done = s.world.done(g);
    if (look.asset.isNotEmpty) {
      drawArt(c, art, look.asset, 520, 182, 160, 135, grey: !done, alpha: done ? 1 : .45);
    } else {
      drawArt(c, art, 'PROP_PAINTING', 520, 182, 160, 135, grey: !done, alpha: .45);
    }
    for (final m in s.world.marksOf(g)) {
      _mark(c, s, m, skin, image, size: 1.35);
    }
    _player(c, s, skin, at: const Offset(425, 474));
  }

  /// Full of paint with its drop hovering above, or empty once taken.
  void _paintSource(Canvas c, Attempt s, PaintSource source) {
    const w = 56.0, h = 65.0;
    final p = worldPoint(source.x, source.y),
        box = Offset(p.dx - w / 2, p.dy - h) & const Size(w, h);
    _shadow(c, p, 26, .13);
    drawArt(c, art, 'PROP_BUCKET', box.left, box.top, w, h);
    if (s.palette.containsKey(source.color)) return;
    final paint = colorOf(source.color);
    final surface = Rect.fromCenter(
      center: box.topLeft + const Offset(w * .472, h * .275),
      width: w * .78,
      height: h * .31,
    );
    c.drawOval(surface, Paint()..color = paint.color);
    c.drawOval(
      Rect.fromLTWH(surface.left + 8, surface.top + 4, 13, 5),
      Paint()..color = const Color(0x73ffffff),
    );
    final bob = settings.reducedMotion ? 0 : math.sin(s.time * 2.4 + source.x) * 4;
    _glow(c, Offset(p.dx, box.top - 22), 34, paint.color.withValues(alpha: .55));
    drawDrop(c, art, source.color, Rect.fromLTWH(p.dx - 14, box.top - 42 + bob, 28, 38));
  }

  /// [g] is null for a bridge that was finished before the stage began.
  void _bridge(Canvas c, Attempt s, Group? g) {
    const x = 373.0, y = 220.0, w = 350.0, h = 202.0;
    drawArt(c, art, g == null ? 'PROP_BRIDGE_COLOR' : 'PROP_BRIDGE_SKETCH', x, y, w, h);
    if (g == null) return;
    final marks = s.world.marksOf(g).toList();
    for (final (i, m) in marks.indexed) {
      if (!m.right) continue;
      c.save();
      c.clipRect(Rect.fromLTWH(x + i * w / marks.length, y, w / marks.length + 1, h));
      drawArt(c, art, 'PROP_BRIDGE_COLOR', x, y, w, h);
      c.restore();
    }
  }

  void _recipeBoard(Canvas c) {
    c.drawRect(const Rect.fromLTWH(559, 239, 11, 53), Paint()..color = const Color(0xff81532c));
    final board = RRect.fromRectAndRadius(
      const Rect.fromLTWH(478, 183, 176, 81),
      const Radius.circular(8),
    );
    c.drawRRect(board, Paint()..color = const Color(0xff9c642c));
    c.drawRRect(
      board,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xff593922),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(486, 191, 160, 65), const Radius.circular(4)),
      Paint()..color = const Color(0xfffff0cc),
    );
    drawDrop(c, art, blue, const Rect.fromLTWH(496, 201, 28, 41));
    drawDrop(c, art, yellow, const Rect.fromLTWH(547, 201, 28, 41));
    drawDrop(c, art, 6, const Rect.fromLTWH(602, 201, 28, 41), solid: true);
    _drawSign(c, _plus, 537, 232);
    _drawSign(c, _equals, 589, 232);
    drawArt(c, art, 'PROP_FLOWERS', 625, 241, 41, 34);
  }

  void _player(Canvas c, Attempt s, Skin skin, {Offset? at}) {
    final a = s.world.player;
    final p = at ?? worldPoint(a.x, a.y, a.z);
    _shadow(c, at ?? worldPoint(a.x, a.y), 25, .18);
    final blink = a.invulnerable > 0 && (s.time * 9).floor().isEven, alpha = blink ? .45 : 1.0;
    if (skin.id.isNotEmpty) {
      _costume(c, s, skin, p, alpha);
    } else {
      final wanted = 'BRISTLE_${a.anim.toUpperCase()}';
      final key = art.animations.containsKey(wanted) ? wanted : 'BRISTLE_IDLE';
      final clip = art.animations[key];
      // Each one-shot visits all ten poses inside its actual gameplay beat.
      final time = clip != null && !clip.loop && a.animDuration > 0
          ? a.animTime / a.animDuration * clip.frames.length / clip.fps
          : a.animTime;
      drawAnimation(c, art, key, time, p.dx, p.dy, 140, facing: a.facing, alpha: alpha);
    }
    // The hand brush's charged state travels beside the hand, not in the hair.
    if (s.bucket.charges > 0) {
      final at = Offset(p.dx + (a.facing > 0 ? 38 : -38), p.dy - 88);
      _glow(c, at, 24, colorOf(s.bucket.mask).color.withValues(alpha: .7));
      drawDrop(c, art, s.bucket.mask, Rect.fromCenter(center: at, width: 20, height: 27));
    }
  }

  /// Costumes are one picture each, so the poses come from moving it.
  void _costume(Canvas c, Attempt s, Skin skin, Offset foot, double alpha) {
    final a = s.world.player;
    final t = a.animTime, beat = a.animDuration > 0 ? (t / a.animDuration).clamp(0.0, 1.0) : 1.0;
    final arc = math.sin(beat * math.pi);
    var hop = 0.0, tilt = 0.0, wide = 1.0, tall = 1.0;
    switch (a.anim) {
      case 'run':
        hop = math.sin(t * 13).abs() * 7;
        tilt = math.sin(t * 13) * .07;
      case 'paint' || 'attack' || 'skill':
        tilt = arc * .3;
        hop = arc * 5;
      case 'pour' || 'spill' || 'carry':
        tilt = arc * .16;
      case 'undo':
        tilt = -arc * .22;
      case 'jump' || 'climb' || 'exit':
        tall = 1 + arc * .1;
        wide = 1 - arc * .06;
      case 'land' || 'enter':
        tall = 1 - arc * .14;
        wide = 1 + arc * .1;
      case 'fall' || 'swim':
        tilt = math.sin(t * 9) * .15;
      case 'hit':
        tilt = -arc * .3;
      case 'defeat':
        tilt = -beat * 1.3;
      case 'win':
        hop = math.sin(t * 7).abs() * 16;
      case 'inspect':
        tilt = math.sin(t * 1.6) * .06;
      default:
        tall = 1 + math.sin(t * 3) * .015;
    }
    c.save();
    c.translate(foot.dx, foot.dy - hop);
    c.scale(a.facing.toDouble() * wide, tall);
    c.rotate(tilt);
    drawArt(c, art, skin.asset, -46, -137, 92, 140, alpha: alpha);
    c.restore();
  }

  static const _foeHeight = {
    'GULL': 75.0, 'GUARD': 92.0, 'MURK': 100.0, 'OCTOPUS': 86.0, 'RINSE': 125.0, //
    'FIREFLY': 46.0, 'PENGUIN': 66.0, 'ROLLER': 72.0,
  };

  void _foe(Canvas c, Attempt s, Foe f, _Image image) {
    if ((f.type == 'OCTOPUS' || f.type == 'RINSE') && !f.active) return;
    final p = worldPoint(f.x, f.y), height = _foeHeight[f.type] ?? 58;
    final air = !f.flies
        ? 0.0
        : f.type == 'FIREFLY'
        ? 45 + math.sin(s.time * 2.2 + f.homeX) * 8
        : 65.0;
    if (f.type == 'FIREFLY') {
      _glow(c, p - Offset(0, air + 18), 48, const Color(0xb3ffe27a));
    } else {
      _shadow(c, p, 23, .1);
    }
    // Guards stand still while watched; the others never stop.
    final still = f.type == 'GUARD' && !f.active;
    drawAnimation(
      c,
      art,
      f.asset,
      still ? 0 : s.time * settings.animationSpeed,
      p.dx,
      p.dy - air,
      height,
      facing: f.facing,
      forceLoop: true,
    );
    if (f.carrying != 0 && f.type == 'GULL') {
      drawDrop(c, art, f.carrying, Rect.fromLTWH(p.dx - 9, p.dy - air, 18, 25));
    }
    if (f.stunned > 0) image('DECAL_STAR_PARTICLE', p.dx - 15, p.dy - air - height - 15, 28, 28);
  }
}

typedef _Image =
    void Function(
      String key,
      double x,
      double y,
      double w,
      double h, {
      double alpha,
      bool grey,
      Color? tint,
    });
typedef _Prop =
    void Function(String key, double x, double y, double w, double h, {double alpha, bool grey});
