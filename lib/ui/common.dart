import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game/art.dart';

/// Sizing rules of the whole UI. One unit is 1% of the frame's shorter side.
class Metrics {
  Metrics(this.size) : unit = size.shortestSide / 100;
  final Size size;
  final double unit;

  bool get short => size.height <= 530;
  bool get shortNarrow => short && size.width <= 570;
  bool get narrow => size.width <= 370;

  double fit(double min, double units, double max) => (unit * units).clamp(min, max);
  double fitHeight(double min, double percent, double max) =>
      (size.height * percent / 100).clamp(min, max);

  double get tool => fit(44, 11, 56);
}

// The premium night-and-gold look.
const cream = Color(0xfffff4da), muted = Color(0xffbcaee0), night = Color(0xff140b2d);
const goldRim = [Color(0xfffff6cf), Color(0xffffd36b), Color(0xffa8641f), Color(0xffffe19a)];

/// Seconds since the start. Only animated painters listen to it, so the
/// widgets around them are not rebuilt.
final uiClock = ValueNotifier<double>(0);

TextStyle type(
  double size, {
  FontWeight weight = FontWeight.w500,
  Color? color,
  double? height,
  String font = 'Baloo2',
}) => TextStyle(
  fontFamily: font,
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  leadingDistribution: TextLeadingDistribution.even,
);

class Shade {
  const Shade(this.dy, this.color, [this.blur = 0]);
  final double dy, blur;
  final Color color;
}

/// The carved-wood / parchment box used everywhere: fill, border, an inner
/// ring, a top highlight and drop shades. It never catches touches, so the
/// world stays tappable behind the HUD.
class Carved extends StatelessWidget {
  const Carved({
    super.key,
    this.fill,
    this.gradient,
    this.border = Colors.transparent,
    this.width = 0,
    this.radius = BorderRadius.zero,
    this.oval = false,
    this.ring,
    this.highlight,
    this.shades = const [],
    this.padding = EdgeInsets.zero,
    this.child,
  });
  final Color? fill;
  final (Alignment, List<Color>, List<double>)? gradient;
  final Color border;
  final double width;
  final BorderRadius radius;
  final bool oval;
  final (double, Color)? ring;
  final (double, Color)? highlight;
  final List<Shade> shades;

  /// Inside the border.
  final EdgeInsets padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _CarvedPainter(this),
    child: Padding(padding: padding + EdgeInsets.all(width), child: child),
  );
}

class _CarvedPainter extends CustomPainter {
  _CarvedPainter(this.b);
  final Carved b;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = b.oval
        ? RRect.fromRectXY(rect, size.width / 2, size.height / 2)
        : b.radius.toRRect(rect).scaleRadii();
    final inner = outer.deflate(b.width);
    if (b.shades.isNotEmpty) {
      // As in CSS, a shade is never visible through a translucent box. Solid
      // boxes simply cover it, without the cost of a clip.
      final solid = b.gradient != null || (b.fill != null && b.fill!.a == 1);
      canvas.save();
      if (!solid) {
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(rect.inflate(120))
            ..addRRect(outer.deflate(.5)),
        );
      }
      for (final s in b.shades) {
        final paint = Paint()..color = s.color;
        if (s.blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blur / 2);
        canvas.drawRRect(outer.shift(Offset(0, s.dy)), paint);
      }
      canvas.restore();
    }
    if (b.fill != null) canvas.drawRRect(outer, Paint()..color = b.fill!);
    if (b.gradient case (final at, final colors, final stops)) {
      final box = inner.outerRect, center = at.withinRect(box);
      final far = Offset(
        math.max(center.dx - box.left, box.right - center.dx),
        math.max(center.dy - box.top, box.bottom - center.dy),
      );
      canvas.drawRRect(
        outer,
        Paint()..shader = ui.Gradient.radial(center, far.distance, colors, stops),
      );
    }
    if (b.highlight case (final dy, final color)) {
      canvas.save();
      canvas.clipRRect(inner);
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect.inflate(10))
          ..addRRect(inner.shift(Offset(0, dy))),
        Paint()..color = color,
      );
      canvas.restore();
    }
    if (b.ring case (final w, final color)) {
      canvas.drawDRRect(inner, inner.deflate(w), Paint()..color = color);
    }
    if (b.width > 0) canvas.drawDRRect(outer, inner, Paint()..color = b.border);
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_CarvedPainter old) =>
      old.b.fill != b.fill ||
      old.b.border != b.border ||
      old.b.width != b.width ||
      old.b.ring != b.ring ||
      old.b.radius != b.radius;
}

/// An asset from the manifest, decoded at the size it is shown.
class ArtImage extends StatelessWidget {
  const ArtImage(this.art, this.name, {super.key, this.width, this.height});
  final Art art;
  final String name;
  final double? width, height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: LayoutBuilder(
      builder: (context, box) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        return Image(
          image: ResizeImage(
            AssetImage(art.manifest[name]!.src),
            width: math.max(1, (box.maxWidth * dpr).round()),
            height: math.max(1, (box.maxHeight * dpr).round()),
            policy: ResizeImagePolicy.fit,
          ),
          fit: BoxFit.contain,
          width: box.maxWidth,
          height: box.maxHeight,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
        );
      },
    ),
  );
}

/// Runs a button's action; the game page adds the click sound here.
void Function(VoidCallback action) onPress = (action) => action();

/// A pressable area that gives way a little while held. In the HUD ([quick]) a
/// press counts even if the thumb rolls a little; panels keep scroll-friendly
/// taps.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.quick = false,
  });
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool quick;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) => _down == v ? null : setState(() => _down = v);
  void _tap() => onPress(widget.onTap);

  @override
  Widget build(BuildContext context) {
    final child = AnimatedScale(
      scale: _down ? .93 : 1,
      duration: Duration(milliseconds: _down ? 50 : 180),
      curve: _down ? Curves.easeOut : Curves.easeOutBack,
      child: widget.child,
    );
    return Semantics(
      button: true,
      label: widget.label,
      onTap: _tap,
      excludeSemantics: true,
      child: widget.quick
          ? Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _set(true),
              onPointerCancel: (_) => _set(false),
              onPointerUp: (e) {
                _set(false);
                if ((context.size! + const Offset(12, 12)).contains(e.localPosition) &&
                    e.localPosition.dx > -12 &&
                    e.localPosition.dy > -12) {
                  _tap();
                }
              },
              child: child,
            )
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => _set(true),
              onTapCancel: () => _set(false),
              onTapUp: (_) => _set(false),
              onTap: _tap,
              child: child,
            ),
    );
  }
}

enum Glyph { pause, close, undo, jump, left, right, play }

/// Line icons on a 24 × 24 grid.
class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, required this.color});
  final Glyph glyph;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.infinite, painter: _GlyphPainter(glyph, color));
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  Path get _path {
    final p = Path();
    void line(List<double> v) {
      p.moveTo(v[0], v[1]);
      for (var i = 2; i < v.length; i += 2) {
        p.lineTo(v[i], v[i + 1]);
      }
    }

    switch (glyph) {
      case Glyph.pause:
        line([8, 5, 8, 19]);
        line([16, 5, 16, 19]);
      case Glyph.close:
        line([6, 6, 18, 18]);
        line([18, 6, 6, 18]);
      case Glyph.undo:
        line([9, 5, 4, 10, 9, 15]);
        line([4, 10, 13, 10]);
        p.arcToPoint(const Offset(13, 22), radius: const Radius.circular(6));
      case Glyph.jump:
        line([12, 20, 12, 4]);
        line([5, 11, 12, 4, 19, 11]);
      case Glyph.left:
        line([15, 5, 8, 12, 15, 19]);
      case Glyph.play:
        line([8, 5, 19, 12, 8, 19, 8, 5]);
      case Glyph.right:
        line([9, 5, 16, 12, 9, 19]);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      _path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
}

/// Dark glass with a gold rim: the material of the whole interface. It never
/// catches touches, so the world stays tappable behind the HUD.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    this.radius = 16,
    this.cut = false,
    this.oval = false,
    this.rim = 1.5,
    this.rimColors = goldRim,
    this.fill = const [Color(0xf23a2470), Color(0xf21a0f3a)],
    this.glow,
    this.padding = EdgeInsets.zero,
    this.child,
  });

  /// Corner size; [cut] corners are straight like a gem's.
  final double radius, rim;
  final bool cut, oval;
  final List<Color> rimColors, fill;
  final Color? glow;
  final EdgeInsets padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _GlassPainter(this),
    child: Padding(padding: padding, child: child),
  );
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.g);
  final Glass g;

  Path _shape(Rect r, double corner) {
    if (g.oval) return Path()..addOval(r);
    final k = math.max(0.0, math.min(corner, r.shortestSide / 2));
    if (!g.cut) return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(k)));
    return Path()..addPolygon([
      Offset(r.left + k, r.top), Offset(r.right - k, r.top), Offset(r.right, r.top + k), //
      Offset(r.right, r.bottom - k), Offset(r.right - k, r.bottom), Offset(r.left + k, r.bottom),
      Offset(r.left, r.bottom - k), Offset(r.left, r.top + k),
    ], true);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size, shape = _shape(rect, g.radius);
    final glow = g.glow;
    if (glow != null) {
      for (final (grow, alpha) in const [(9.0, .10), (6.0, .16), (3.0, .26)]) {
        canvas.drawPath(
          _shape(rect.inflate(grow), g.radius + grow),
          Paint()..color = glow.withValues(alpha: alpha),
        );
      }
    }
    canvas.drawPath(shape.shift(const Offset(0, 3)), Paint()..color = const Color(0x80080414));
    canvas.drawPath(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, g.fill, [
          for (var i = 0; i < g.fill.length; i++) i / math.max(1, g.fill.length - 1),
        ]),
    );
    // A soft sheen over the upper half.
    canvas.save();
    canvas.clipPath(shape);
    final sheen = Rect.fromLTWH(0, 0, size.width, size.height * .5);
    canvas.drawRect(
      sheen,
      Paint()
        ..shader = ui.Gradient.linear(sheen.topCenter, sheen.bottomCenter, const [
          Color(0x3dffffff),
          Color(0x05ffffff),
        ]),
    );
    canvas.restore();
    if (g.rim <= 0) return;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = g.rim
      ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, g.rimColors, [
        for (var i = 0; i < g.rimColors.length; i++) i / math.max(1, g.rimColors.length - 1),
      ]);
    canvas.drawPath(_shape(rect.deflate(g.rim / 2), g.radius), line);
    if (size.shortestSide > 60) {
      canvas.drawPath(
        _shape(rect.deflate(g.rim + 3), g.radius - 3),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0x33ffe7ad),
      );
    }
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.g.glow != g.glow ||
      old.g.rim != g.rim ||
      !identical(old.g.fill, g.fill) ||
      !identical(old.g.rimColors, g.rimColors);
}

/// Heading in poured gold.
class GoldText extends StatelessWidget {
  const GoldText(this.text, this.size, {super.key, this.lines = 2});
  final String text;
  final double size;
  final int lines;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (r) => ui.Gradient.linear(
      r.topCenter,
      r.bottomCenter,
      const [Color(0xfffffbe8), Color(0xffffdf85), Color(0xffe79a35)],
      const [0, .5, 1],
    ),
    child: Text(
      text,
      maxLines: lines,
      textAlign: TextAlign.center,
      style: type(size, weight: FontWeight.w800, height: 1.15, color: Colors.white),
    ),
  );
}

/// Slowly turning rays, a glow and drifting sparks behind something precious.
class Aura extends StatelessWidget {
  const Aura(this.color, {super.key, this.child, this.strength = 1});
  final Color color;
  final double strength;
  final Widget? child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: RepaintBoundary(child: CustomPaint(painter: _AuraPainter(color, strength))),
        ),
      ),
      ?child,
    ],
  );
}

class _AuraPainter extends CustomPainter {
  _AuraPainter(this.color, this.strength) : super(repaint: uiClock);
  final Color color;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * .62;
    if (r <= 0) return;
    canvas.translate(size.width / 2, size.height / 2);
    paintAura(canvas, r, color, uiClock.value, strength);
  }

  @override
  bool? hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_AuraPainter old) => old.color != color || old.strength != strength;
}

/// The same around the canvas origin.
void paintAura(Canvas canvas, double r, Color color, double time, double strength) {
  Paint fade(double alpha, double radius) => Paint()
    ..shader = ui.Gradient.radial(Offset.zero, radius, [
      color.withValues(alpha: alpha * strength),
      color.withValues(alpha: 0),
    ]);
  canvas.drawCircle(Offset.zero, r, fade(.55 + math.sin(time * 2) * .08, r));
  final rays = Path();
  for (var i = 0; i < 14; i++) {
    final a = time * .25 + i * math.pi / 7, w = i.isEven ? .1 : .05, l = r * 1.6;
    rays
      ..moveTo(0, 0)
      ..lineTo(math.cos(a - w) * l, math.sin(a - w) * l)
      ..lineTo(math.cos(a + w) * l, math.sin(a + w) * l)
      ..close();
  }
  canvas.drawPath(rays, fade(.5, r * 1.35));
  for (var i = 0; i < 9; i++) {
    final t = (time * .28 + i * .37) % 1, a = i * 2.4 + time * .3;
    final at = Offset(
      math.cos(a) * r * (.35 + t * .7),
      math.sin(a) * r * (.35 + t * .7) - t * r * .2,
    );
    canvas.drawCircle(
      at,
      r * .022 * (1.2 - t) + .8,
      Paint()
        ..color = Color.lerp(
          color,
          Colors.white,
          .6,
        )!.withValues(alpha: math.sin(t * math.pi) * strength),
    );
  }
}

/// A light that sweeps over a surface now and then.
class _SheenPainter extends CustomPainter {
  _SheenPainter(this.radius) : super(repaint: uiClock);
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final t = (uiClock.value % 3.2) / .9;
    if (t > 1) return;
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final x = -size.height + t * (size.width + size.height * 2), h = size.height;
    canvas.drawPath(
      Path()..addPolygon([
        Offset(x, h),
        Offset(x + h * .7, h),
        Offset(x + h * 1.2, 0),
        Offset(x + h * .5, 0),
      ], true),
      Paint()..color = const Color(0x66ffffff),
    );
  }

  @override
  bool? hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_SheenPainter old) => old.radius != radius;
}

/// A drop; mixes show their parts side by side.
class DropIcon extends StatelessWidget {
  const DropIcon(this.art, this.mask, {super.key, this.width, this.height, this.solid = false});
  final Art art;
  final int mask;
  final double? width, height;
  final bool solid;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: CustomPaint(
      size: Size.infinite,
      painter: _DropPainter(art, mask, solid, art.drops.length),
    ),
  );
}

class _DropPainter extends CustomPainter {
  _DropPainter(this.art, this.mask, this.solid, this.ready);
  final Art art;
  final int mask, ready;
  final bool solid;
  @override
  void paint(Canvas canvas, Size size) =>
      drawDrop(canvas, art, mask, Offset.zero & size, solid: solid);
  @override
  bool? hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_DropPainter old) =>
      old.mask != mask || old.solid != solid || old.ready != ready;
}

/// Round gem button.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.size,
    this.glyph,
    this.child,
    this.fill = const [Color(0xff6a45c4), Color(0xff2a1660)],
    this.inset = 9,
    this.quick = false,
  });
  final String label;
  final VoidCallback onTap;
  final double size, inset;
  final Glyph? glyph;
  final Widget? child;
  final List<Color> fill;
  final bool quick;

  @override
  Widget build(BuildContext context) => Press(
    label: label,
    onTap: onTap,
    quick: quick,
    child: SizedBox.square(
      dimension: size,
      child: Glass(
        oval: true,
        rim: 2,
        fill: fill,
        padding: EdgeInsets.all(inset),
        child: child ?? GlyphIcon(glyph!, color: const Color(0xfffff6d8)),
      ),
    ),
  );
}

/// Text button of the panels; the primary one is solid gold.
class PanelButton extends StatelessWidget {
  const PanelButton(
    this.text, {
    super.key,
    required this.onTap,
    required this.fontSize,
    this.primary = false,
    this.selected = false,
    this.padding,
    this.expand = false,
  });
  final String text;
  final VoidCallback onTap;
  final double fontSize;
  final bool primary, selected, expand;
  final EdgeInsets? padding;

  static const _gold = [Color(0xffffe9a3), Color(0xffffc24b), Color(0xffe58a1f)];
  static const _violet = [Color(0xff5b3aae), Color(0xff2c1866)];
  static const _dim = [Color(0xff3a2673), Color(0xff201246)];

  @override
  Widget build(BuildContext context) {
    final label = Padding(
      padding: EdgeInsets.symmetric(horizontal: fontSize * .2),
      child: Text(
        text,
        maxLines: 1,
        textAlign: TextAlign.center,
        style: type(
          fontSize,
          weight: FontWeight.w800,
          height: 1.2,
          color: primary ? const Color(0xff4a2405) : cream,
        ),
      ),
    );
    final face = Glass(
      radius: 13,
      rim: primary || selected ? 2 : 1.2,
      glow: primary ? const Color(0xffffb52e) : null,
      fill: primary
          ? _gold
          : selected
          ? _violet
          : _dim,
      rimColors: selected || primary ? goldRim : const [Color(0x99ffe19a), Color(0x4dc79a4a)],
      padding:
          (padding ?? EdgeInsets.symmetric(vertical: fontSize * .4, horizontal: fontSize * .7)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: expand ? double.infinity : 0,
          minHeight: 44 - (padding?.vertical ?? fontSize * .8),
        ),
        child: Center(
          widthFactor: expand ? null : 1,
          heightFactor: 1,
          child: FittedBox(fit: BoxFit.scaleDown, child: label),
        ),
      ),
    );
    return Press(
      label: text,
      onTap: onTap,
      child: primary ? CustomPaint(foregroundPainter: _SheenPainter(13), child: face) : face,
    );
  }
}

/// The big frame of every panel, with light behind its upper edge. It opens
/// with a small bounce.
class Board extends StatelessWidget {
  const Board({super.key, required this.child, this.aura = const Color(0xff9d6bff)});
  final Widget child;
  final Color aura;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutBack,
    builder: (context, t, child) => Transform.scale(scale: .86 + .14 * t, child: child),
    child: Listener(
      behavior: HitTestBehavior.opaque,
      child: Glass(
        radius: 24,
        rim: 2.5,
        glow: aura,
        fill: const [Color(0xfa3b2478), Color(0xfa1d1142), Color(0xfa120a2a)],
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: -90,
                height: 260,
                child: Aura(aura, strength: .55),
              ),
              DefaultTextStyle.merge(
                style: const TextStyle(color: cream),
                child: child,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
