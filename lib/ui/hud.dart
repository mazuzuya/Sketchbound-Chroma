import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game/colors.dart';
import '../game/game.dart';
import '../game/levels.dart';
import '../game/state.dart';
import 'common.dart';

/// Changes whenever something the HUD shows changes, so it only rebuilds then.
Object hudSignature(Game g) {
  final s = g.state;
  return Object.hashAll([
    s, s.hearts, g.progress.coins, g.progress.total, mission(s), hint(s), s.bucket.mask, //
    s.bucket.charges, s.bucketPulse, s.input.bucketHeld, s.input.move,
    ...s.palette.keys, ...s.palette.values, s.toastTime > 0 ? s.toast : null,
  ]);
}

class Hud extends StatelessWidget {
  const Hud(this.game, this.m, {super.key, required this.zoneKey});
  final Game game;
  final Metrics m;
  final GlobalKey zoneKey;

  Attempt get s => game.state;
  Widget _img(String key, [double? w, double? h]) =>
      ArtImage(game.art, key, width: w, height: h ?? w);

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _topBar(),
              IgnorePointer(child: Center(child: _stageBand())),
              IgnorePointer(
                child: Align(alignment: Alignment.centerLeft, child: _mission()),
              ),
              Expanded(child: SizedBox(key: zoneKey)),
              m.short ? _shortControls() : _controls(),
            ],
          ),
        ),
        if (m.short) Positioned(right: 10, bottom: 17, child: _actionCluster()),
        if (m.shortNarrow) Positioned(right: 72, bottom: 103, child: _bucket(floating: true)),
      ],
    );
  }

  Widget _topBar() {
    final portrait = m.short ? 44.0 : m.fit(44, 13, 63);
    final heart = m.fit(16, 5.5, 27), icon = m.fit(13, 4, 19);
    final money = type(m.fit(12, 3.5, 18), height: 1.2, weight: FontWeight.w700, color: cream);
    return Padding(
      padding: m.short
          ? const EdgeInsets.symmetric(vertical: 5, horizontal: 9)
          : const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Glass(
            radius: 30,
            rim: 2,
            glow: s.hearts == 1 ? const Color(0xffff3b4e) : null,
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Press(
                  label: 'Buka galeri aset',
                  quick: true,
                  onTap: () => game.showScreen(GameScreen.gallery),
                  child: SizedBox.square(
                    dimension: portrait,
                    child: Glass(
                      oval: true,
                      rim: 2,
                      fill: [game.skin.aura, const Color(0xff2a1660)],
                      padding: const EdgeInsets.all(3),
                      child: _img('UI_PORTRAIT'),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IgnorePointer(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          for (var i = 0; i < 3; i++)
                            AnimatedScale(
                              key: ValueKey('heart$i'),
                              scale: i < s.hearts ? 1 : .8,
                              duration: const Duration(milliseconds: 350),
                              curve: Curves.elasticOut,
                              child: Opacity(
                                opacity: i < s.hearts ? 1 : .45,
                                child: _img(i < s.hearts ? 'UI_HEART' : 'UI_HEART_EMPTY', heart),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          _img('UI_COIN', icon),
                          Text('${game.progress.coins}', style: money),
                          Padding(
                            padding: const EdgeInsets.only(left: 5),
                            child: _img('UI_STAR', icon),
                          ),
                          Text('${game.progress.total}/${game.levels.length * 3}', style: money),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          for (final (i, (label, screen, key)) in const [
            ('Peta stage', GameScreen.map, 'UI_MAP'),
            ('Buku resep', GameScreen.recipes, 'UI_RECIPE'),
            ('Jeda', GameScreen.pause, null),
          ].indexed)
            Padding(
              padding: EdgeInsets.only(
                left: m.narrow
                    ? 4
                    : i == 0
                    ? 8
                    : 10,
              ),
              child: ToolButton(
                label: label,
                quick: true,
                size: m.tool,
                onTap: () => game.showScreen(screen),
                glyph: Glyph.pause,
                child: key == null ? null : _img(key),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stageBand() {
    final level = s.world.level;
    final number = Text(
      'STAGE ${level.stage}',
      style: type(
        m.short ? m.fit(10, 3, 12) : m.fit(10, 2.9, 14),
        weight: FontWeight.w700,
        color: muted,
        height: 1.2,
      ).copyWith(letterSpacing: 1.6),
    );
    final name = GoldText(level.name, m.short ? m.fit(14, 4, 20) : m.fit(17, 5.2, 27), lines: 1);
    return Padding(
      padding: EdgeInsets.fromLTRB(15, m.shortNarrow ? 0 : 1, 15, m.short ? 5 : 7),
      child: Glass(
        cut: true,
        radius: 14,
        rim: 1.6,
        padding: m.short
            ? const EdgeInsets.symmetric(vertical: 4, horizontal: 20)
            : const EdgeInsets.fromLTRB(30, 6, 30, 5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: m.short
              ? Row(mainAxisSize: MainAxisSize.min, spacing: 10, children: [number, name])
              : Column(mainAxisSize: MainAxisSize.min, children: [number, name]),
        ),
      ),
    );
  }

  /// What to do, with the recipe of the colour it takes.
  Widget _mission() {
    final color = missionColor(s), icon = m.short ? 20.0 : 29.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Glass(
        radius: 24,
        rim: 1.2,
        glow: color == 0 ? null : colorOf(color).color,
        fill: const [Color(0xe63a2470), Color(0xe61a0f3a)],
        padding: m.short
            ? const EdgeInsets.symmetric(vertical: 4, horizontal: 11)
            : const EdgeInsets.fromLTRB(9, 6, 15, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            color == 0
                ? _img('UI_BRUSH', icon)
                : DropIcon(game.art, color, width: icon * .85, height: icon),
            Flexible(
              child: Text(
                mission(s),
                style: type(
                  m.short ? m.fit(12, 3.4, 15) : m.fit(13, 3.8, 19),
                  weight: FontWeight.w800,
                  height: 1.2,
                  color: cream,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tapping the hint works out the next step.
  Widget _hint() => Press(
    label: 'Minta bantuan',
    quick: true,
    onTap: game.askHelp,
    child: Glass(
      radius: 20,
      rim: 1,
      fill: const [Color(0xcc2c1a5a), Color(0xcc170d33)],
      rimColors: const [Color(0x80ffe19a), Color(0x33ffe19a)],
      padding: const EdgeInsets.fromLTRB(14, 4, 5, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Flexible(
            child: Text(
              hint(s),
              textAlign: TextAlign.center,
              style: type(
                m.short ? m.fit(10, 2.9, 13) : m.fit(11, 3.2, 16),
                weight: FontWeight.w700,
                color: const Color(0xffeee3ff),
                height: 1.3,
              ),
            ),
          ),
          SizedBox.square(
            dimension: 20,
            child: Glass(
              oval: true,
              rim: 1,
              fill: const [Color(0xffffe9a3), Color(0xffe58a1f)],
              child: Center(
                child: Text(
                  '?',
                  style: type(
                    13,
                    weight: FontWeight.w800,
                    height: 1.1,
                    color: const Color(0xff4a2405),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _controls() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
    child: Column(
      spacing: 7,
      children: [
        _hint(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [_Joystick(game, m.fit(88, 27, 132)), _actionCluster()],
        ),
        _tray(),
      ],
    ),
  );

  /// Landscape phones: everything in one band, actions pinned to the corner.
  Widget _shortControls() => Padding(
    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
    child: Column(
      spacing: 5,
      children: [
        _hint(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: m.shortNarrow ? 90 : 100,
              child: Align(
                alignment: Alignment.bottomLeft,
                heightFactor: 1,
                child: _Joystick(game, m.shortNarrow ? 84 : 88),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: m.shortNarrow ? 116 : 120),
                child: Align(
                  alignment: m.shortNarrow ? Alignment.bottomRight : Alignment.bottomLeft,
                  heightFactor: 1,
                  child: _tray(),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _actionCluster() {
    final tool = m.short ? 44.0 : m.tool;
    Widget button(String label, Glyph glyph, VoidCallback onTap) => ToolButton(
      label: label,
      glyph: glyph,
      size: tool,
      inset: m.short ? 10 : 9,
      quick: true,
      fill: const [Color(0xff3f8fd6), Color(0xff1b2f78)],
      onTap: onTap,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: m.short ? 44 : m.fit(44, 12, 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              button('Lompat', Glyph.jump, game.jump),
              button('Tarik Balik', Glyph.undo, game.undo),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _paintButton(),
      ],
    );
  }

  /// The big brush: it burns in the colours that are ready to be painted.
  Widget _paintButton() {
    final w = m.short ? 58.0 : m.fit(66, 20, 96), h = m.short ? 66.0 : w;
    final size = m.fit(12, 3.6, 18);
    final innerW = w - 26, innerH = h - 26;
    return Press(
      label: 'Sapu atau serang',
      quick: true,
      onTap: game.paint,
      child: SizedBox(
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _BrushAura(s.bucket.mask, s.bucket.charges)),
              ),
            ),
            Positioned.fill(
              child: Glass(
                oval: true,
                rim: 3,
                fill: const [Color(0xffff6a8a), Color(0xffb01f52), Color(0xff5a0f38)],
                padding: const EdgeInsets.all(11),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _img('UI_BRUSH', innerW * .7, math.min(innerH * .64, innerH - size)),
                    SizedBox(
                      height: size,
                      child: OverflowBox(
                        maxWidth: 200,
                        child: Text(
                          'Sapu',
                          maxLines: 1,
                          style: type(size, height: 1, weight: FontWeight.w800, color: cream),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// White, black and clear only take room where a stage uses them.
  Iterable<int> get _extras => const [white, black, clear].where(s.world.level.palette.containsKey);

  Widget _tray() {
    final gap = m.shortNarrow
        ? 3.0
        : m.short
        ? 6.0
        : 9.0;
    return Glass(
      radius: 30,
      rim: 2,
      padding: m.shortNarrow
          ? const EdgeInsets.symmetric(vertical: 4, horizontal: 6)
          : m.short
          ? const EdgeInsets.symmetric(vertical: 6, horizontal: 10)
          : const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: gap,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 9,
              children: [_drop(blue), _drop(yellow), _drop(red), for (final c in _extras) _drop(c)],
            ),
            if (!m.shortNarrow) ...[
              const SizedBox.square(
                dimension: 16,
                child: GlyphIcon(Glyph.right, color: Color(0xffffd36b)),
              ),
              _bucket(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _drop(int mask) {
    // A colour Bristle has not fetched yet is only an empty slot.
    final count = s.palette[mask], owned = count != null, usable = owned && count != 0;
    final pigment = colorOf(mask), name = pigment.name.toLowerCase();
    // The ingredients still missing in the bucket light up.
    final wanted = usable && s.bucket.mask & mask == 0 && partsOf(missionColor(s)).contains(mask);
    final height = m.shortNarrow
        ? 44.0
        : m.short
        ? 46.0
        : 50.0;
    return Press(
      label: owned ? 'Tuang $name' : 'Belum punya $name',
      quick: true,
      onTap: () => game.pour(mask),
      child: SizedBox(
        width: 44,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Glass(
                radius: 14,
                rim: owned ? 1.6 : 1,
                glow: wanted ? pigment.color : null,
                fill: owned
                    ? [pigment.color.withValues(alpha: .55), const Color(0xff1a0f3a)]
                    : const [Color(0x40000000), Color(0x66000000)],
                rimColors: owned ? goldRim : const [Color(0x4dffe19a), Color(0x26ffe19a)],
                padding: EdgeInsets.symmetric(vertical: 6, horizontal: m.short ? 10 : 8),
                child: owned
                    ? Opacity(opacity: usable ? 1 : .35, child: DropIcon(game.art, mask))
                    : s.world.level.palette.containsKey(mask)
                    ? Opacity(opacity: .28, child: DropIcon(game.art, mask))
                    : Padding(
                        padding: const EdgeInsets.all(5),
                        child: Opacity(opacity: .35, child: _img('UI_LOCK')),
                      ),
              ),
            ),
            if (owned && count >= 0)
              Positioned(
                right: -3,
                bottom: -3,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xff1a0f3a),
                    border: Border.all(color: const Color(0xffffd36b), width: 1.2),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: type(12, height: 1.2, weight: FontWeight.w800, color: cream),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bucket({bool floating = false}) {
    final color = colorOf(s.bucket.mask), held = s.input.bucketHeld, full = s.bucket.charges > 0;
    void release([_]) {
      s.input
        ..bucketHeld = false
        ..bucketTime = 0;
    }

    return Semantics(
      button: true,
      label: 'Ember ${color.name}, ${s.bucket.charges} sapuan; tahan untuk mengosongkan',
      onLongPress: game.spill,
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          if (game.screen != null) return;
          s.input
            ..bucketHeld = true
            ..bucketTime = 0;
        },
        onPointerUp: release,
        onPointerCancel: release,
        child: Transform.scale(
          scale: 1 + math.sin(s.bucketPulse * 14) * s.bucketPulse * .14,
          child: SizedBox(
            width: 78,
            height: 52,
            child: Glass(
              radius: 15,
              rim: held ? 2.5 : 1.6,
              glow: full ? color.color : null,
              fill: full
                  ? [color.color.withValues(alpha: .6), const Color(0xff1a0f3a)]
                  : const [Color(0xff4a3388), Color(0xff1a0f3a)],
              padding: const EdgeInsets.fromLTRB(5, 4, 5, 3),
              child: Column(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 4,
                      children: [
                        // The mix itself, one slice for every colour in it.
                        full
                            ? DropIcon(game.art, s.bucket.mask, width: 23, height: 30)
                            : _img('UI_BUCKET', 25, 28),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 2.5,
                          children: [
                            for (var i = 2; i >= 0; i--)
                              Container(
                                width: 14,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i < s.bucket.charges
                                      ? color.color
                                      : const Color(0x40000000),
                                  borderRadius: BorderRadius.circular(3),
                                  border: Border.all(color: const Color(0xb3ffe19a), width: .8),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 13,
                    child: FittedBox(
                      child: Text(
                        color.name,
                        maxLines: 1,
                        style: type(12, height: 1.1, weight: FontWeight.w700, color: cream),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Arcs in the bucket's colours that circle the brush button.
class _BrushAura extends CustomPainter {
  _BrushAura(this.mask, this.charges) : super(repaint: uiClock);
  final int mask, charges;

  @override
  void paint(Canvas canvas, Size size) {
    final time = uiClock.value, parts = partsOf(mask);
    final colors = parts.isEmpty
        ? const [Color(0xffffd36b)]
        : [for (final p in parts) colorOf(p).color];
    final center = size.center(Offset.zero), r = size.shortestSide / 2;
    final power = charges == 0 ? .25 : .55 + math.sin(time * 5) * .15;
    canvas.drawCircle(
      center,
      r * 1.45,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          r * 1.45,
          [colors.first.withValues(alpha: power), colors.last.withValues(alpha: 0)],
          const [.55, 1],
        ),
    );
    if (charges == 0) return;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    final n = colors.length * charges, step = math.pi * 2 / n;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r + 6),
        time * 1.8 + i * step,
        step * .62,
        false,
        line..color = colors[i % colors.length],
      );
    }
  }

  @override
  bool? hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_BrushAura old) => old.mask != mask || old.charges != charges;
}

class _Joystick extends StatelessWidget {
  const _Joystick(this.game, this.size);
  final Game game;
  final double size;

  @override
  Widget build(BuildContext context) {
    final input = game.state.input;
    final inner = size - 6, pad = inner * .82, arrow = pad * .18, knob = inner * .46;
    void move(PointerEvent e) {
      if (game.screen != null) return;
      final v = (e.localPosition - Offset(size / 2, size / 2)) / (size * .32);
      input.move = v / math.max(1, v.distance);
    }

    void stop(_) => input.move = Offset.zero;
    Widget glyph(double left, double top, int turns) => Positioned(
      left: left,
      top: top,
      width: arrow,
      height: arrow,
      child: RotatedBox(
        quarterTurns: turns,
        child: const GlyphIcon(Glyph.jump, color: Color(0xffffe0a0)),
      ),
    );
    return Semantics(
      label: 'Joystick berjalan',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: move,
        onPointerMove: move,
        onPointerUp: stop,
        onPointerCancel: stop,
        child: SizedBox.square(
          dimension: size,
          child: Glass(
            oval: true,
            rim: 2.5,
            fill: const [Color(0xb35b3aae), Color(0xcc170d33)],
            padding: const EdgeInsets.all(3),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.all(inner * .09),
                    child: Stack(
                      children: [
                        glyph(pad * .41, 0, 0),
                        glyph(pad * .41, pad - arrow, 2),
                        glyph(0, pad * .41, 3),
                        glyph(pad - arrow, pad * .41, 1),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: inner * .27 + input.move.dx * knob * .22,
                  top: inner * .27 + input.move.dy * knob * .22,
                  width: knob,
                  height: knob,
                  child: Glass(
                    oval: true,
                    rim: 2,
                    glow: input.move == Offset.zero ? null : const Color(0xffffd36b),
                    fill: const [Color(0xfffff3c9), Color(0xffffc65a), Color(0xffc77722)],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Short messages, shown above everything including panels.
class Toast extends StatelessWidget {
  const Toast(this.text, this.m, {super.key});
  final String text;
  final Metrics m;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) => Container(
        alignment: Alignment.topCenter,
        padding: EdgeInsets.only(top: box.maxHeight * .26),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * .92),
          child: Semantics(
            liveRegion: true,
            child: Glass(
              radius: 18,
              rim: 1.6,
              glow: const Color(0xffffb52e),
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 18),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: type(m.fit(13, 3.7, 19), weight: FontWeight.w700, color: cream),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
