import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../game/colors.dart';
import '../game/fx.dart' show gold;
import '../game/game.dart';
import '../game/state.dart';
import 'common.dart';

/// The first thing players see: the hero in a storm of colour.
class TitleScreen extends StatelessWidget {
  const TitleScreen(this.game, this.m, {super.key});
  final Game game;
  final Metrics m;

  @override
  Widget build(BuildContext context) {
    final level = game.state.world.level, wide = m.size.width > m.size.height;
    final logo = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(child: GoldText('BRISTLE', m.fit(54, 18, 120), lines: 1)),
        FittedBox(
          child: Text(
            'THE PAINTER BRUSH',
            style: type(
              m.fit(12, 3.7, 24),
              weight: FontWeight.w700,
              height: 1.1,
              color: cream,
            ).copyWith(letterSpacing: m.fit(3, 1.3, 9)),
          ),
        ),
      ],
    );
    final hero = ListenableBuilder(
      listenable: uiClock,
      builder: (context, child) =>
          Transform.translate(offset: Offset(0, math.sin(uiClock.value * 1.6) * 6), child: child),
      child: ArtImage(game.art, game.skin.asset, width: double.infinity, height: double.infinity),
    );
    Widget chip(String key, String text) => Glass(
      radius: 20,
      rim: 1.2,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 13),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          ArtImage(game.art, key, width: 20, height: 20),
          Text(
            text,
            style: type(m.fit(13, 3.8, 19), weight: FontWeight.w800, height: 1.2, color: cream),
          ),
        ],
      ),
    );
    final small = m.fit(13, 3.9, 20);
    final menu = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 10,
            children: [
              chip('UI_STAR', '${game.progress.total}/${game.levels.length * 3}'),
              chip('UI_COIN', '${game.progress.coins}'),
            ],
          ),
          PanelButton(
            game.progress.total == 0 ? 'MAIN' : 'LANJUT · ${level.stage}',
            primary: true,
            expand: true,
            fontSize: m.fit(20, 6.4, 32),
            onTap: game.leaveTitle,
          ),
          Row(
            spacing: 10,
            children: [
              for (final (text, screen) in const [
                ('Peta', GameScreen.map),
                ('Kostum', GameScreen.skins),
                ('Kode', GameScreen.code),
              ])
                Expanded(
                  child: PanelButton(
                    text,
                    expand: true,
                    fontSize: small,
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                    onTap: () => game.showScreen(screen),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: _SkyPainter(game, wide))),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: m.short ? 10 : 26, horizontal: 24),
            child: wide
                ? Row(
                    children: [
                      Expanded(child: hero),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: 340,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                spacing: m.short ? 16 : 34,
                                children: [logo, menu],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      logo,
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: hero,
                        ),
                      ),
                      menu,
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.game, this.wide) : super(repaint: uiClock);
  final Game game;
  final bool wide;

  @override
  void paint(Canvas canvas, Size size) {
    final time = uiClock.value, rect = Offset.zero & size;
    canvas.clipRect(rect);
    canvas.drawRect(rect, Paint()..color = night);
    final img = game.art.images['BG_${game.state.world.level.biome}'];
    if (img != null) {
      final scale =
          math.max(size.width / img.width, size.height / img.height) *
          (1.12 + math.sin(time * .15) * .06);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: rect.center, width: img.width * scale, height: img.height * scale),
        Paint()..filterQuality = FilterQuality.low,
      );
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          const [Color(0xe62a0f66), Color(0x738a2fd6), Color(0xf21a0b45)],
          const [0, .48, 1],
        ),
    );
    final heart = Offset(size.width * (wide ? .27 : .5), size.height * (wide ? .52 : .5));
    canvas.save();
    canvas.translate(heart.dx, heart.dy);
    paintAura(canvas, size.shortestSide * .52, game.skin.aura, time, 1);
    // Ribbons of the three first colours circle the hero.
    for (final (i, mask) in const [red, yellow, blue].indexed) {
      final r = size.shortestSide * (.36 + i * .045);
      for (var k = 0; k < 14; k++) {
        final a = time * (1.1 - i * .2) + i * 2.1 - k * .085;
        canvas.drawCircle(
          Offset(math.cos(a) * r, math.sin(a) * r * .42 + math.sin(a * 2 + i) * 14),
          (14 - k) * size.shortestSide * .0011 + 1,
          Paint()..color = colorOf(mask).color.withValues(alpha: (1 - k / 14) * .85),
        );
      }
    }
    canvas.restore();
    for (var i = 0; i < 26; i++) {
      final t = (time * (.05 + i % 5 * .012) + i * .137) % 1;
      canvas.drawCircle(
        Offset(
          size.width * ((i * .381 + math.sin(time * .3 + i) * .03) % 1),
          size.height * (1.05 - t * 1.1),
        ),
        1.5 + i % 4,
        Paint()
          ..color = (i % 3 == 0 ? gold : Colors.white).withValues(
            alpha: math.sin(t * math.pi) * .55,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.wide != wide || old.game != game;
}
