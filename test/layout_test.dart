import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/game.dart';
import 'package:mewarnai/game/renderer.dart';
import 'package:mewarnai/game/state.dart';
import 'package:mewarnai/main.dart';
import 'package:mewarnai/ui/hud.dart';

import 'support.dart';

Future<TestGame> open(WidgetTester t, Size size, {bool fetched = true}) async {
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = size * 2;
  addTearDown(t.view.reset);
  final game = TestGame();
  if (fetched) game.state.palette.addAll(game.state.world.level.palette);
  await t.pumpWidget(BristleApp(game));
  await t.pump(const Duration(milliseconds: 16));
  await t.pump(const Duration(milliseconds: 16));
  return game;
}

void main() {
  setUpAll(loadFonts);

  for (final size in const [Size(450, 800), Size(800, 450)]) {
    testWidgets('the HUD leaves the stage free at $size', (t) async {
      final g = await open(t, size);
      expect(g.zone.height, greaterThan(size.height * .38));
      final screen = Offset.zero & size;
      for (final label in ['Joystick berjalan', 'Sapu atau serang', 'Jeda', 'Tuang biru']) {
        final r = t.getRect(find.bySemanticsLabel(label));
        expect(screen.contains(r.topLeft) && screen.contains(r.bottomRight), isTrue, reason: label);
        expect(r.shortestSide, greaterThanOrEqualTo(36), reason: label);
      }
    });
  }

  testWidgets('the title leads into the game, its panels back to the title', (t) async {
    final g = await open(t, const Size(450, 800));
    g.openTitle();
    Future<void> tap(String text) async {
      await t.pump(const Duration(milliseconds: 16));
      await t.tap(find.bySemanticsLabel(text).last);
      await t.pump(const Duration(milliseconds: 16));
    }

    await tap('Kostum');
    expect(g.screen, GameScreen.skins);
    await tap('Tutup');
    expect(g.screen, GameScreen.title);
    await tap('MAIN');
    expect(g.screen, isNull);
  });

  testWidgets('typing the secret code opens every area', (t) async {
    final g = await open(t, const Size(450, 800));
    expect(g.unlocked(49), isFalse);
    g.showScreen(GameScreen.code);
    await t.pump(const Duration(milliseconds: 16));
    await t.pump(const Duration(milliseconds: 16));
    await t.enterText(find.byType(TextField), 'pelangi');
    await t.tap(find.bySemanticsLabel('Buka'));
    await t.pump(const Duration(milliseconds: 16));
    expect(g.unlocked(49), isTrue);
    expect(g.screen, GameScreen.map);
  });

  // An overflow anywhere fails the test by itself.
  for (final size in const [
    Size(320, 568), Size(360, 640), Size(412, 915), Size(480, 480), //
    Size(640, 360), Size(915, 412), Size(768, 1024), Size(1280, 800),
  ]) {
    testWidgets('every screen fits ${size.width}x${size.height}', (t) async {
      final g = await open(t, size);
      g.progress.stars.addAll({for (final l in g.levels) l.id: 3});
      g.state.previousBest = 0;
      for (final level in [7, 22, 34, 39, 49]) {
        g.loadLevel(level);
        g.state
          ..won = true
          ..resultStars = 3;
        for (final screen in [null, ...GameScreen.values]) {
          g.atTitle = false;
          if (screen == GameScreen.sketch) {
            g.autoPages = false;
            g.openPage(g.state.world.marks.last);
          }
          g.showScreen(screen);
          // A finished stage must not reach its result by itself here.
          g.state.resultDelay = 0;
          for (final group in screen == GameScreen.gallery ? galleryGroups : [galleryGroups[0]]) {
            g.pickGallery(0, group: group);
            await t.pump(const Duration(milliseconds: 16));
            await t.pump(const Duration(milliseconds: 16));
            expect(t.takeException(), isNull, reason: '$level $screen $group');
          }
        }
      }
      expect(find.byType(Hud, skipOffstage: false), findsOneWidget);
    });
  }

  testWidgets('tapping a bucket fetches its colour into the list', (t) async {
    final g = await open(t, const Size(450, 800), fetched: false);
    expect(find.bySemanticsLabel(RegExp('^Belum punya')), findsNWidgets(3));
    final blue = g.state.world.paints.firstWhere((p) => p.color == 4);
    final view = WorldView(g.zone);
    await t.tapAt(view.project(blue.x, blue.y) - Offset(0, 38 * view.scale));
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(find.bySemanticsLabel('Tuang biru'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Belum punya')), findsNWidgets(2));
  });

  testWidgets('tapping the hidden star walks right to it', (t) async {
    final g = await open(t, const Size(450, 800));
    g.state.crossed = true;
    g.state.world.player
      ..x = 9
      ..y = .2;
    final view = WorldView(g.zone), star = g.state.world.secret;
    await t.tapAt(view.project(star.dx, star.dy) - Offset(0, 34 * view.scale));
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(g.state.secretTaken, isTrue);
  });

  testWidgets('buttons, bucket hold and panels respond to touch', (t) async {
    final g = await open(t, const Size(450, 800));
    await t.tap(find.bySemanticsLabel('Tuang biru'));
    await t.pump(const Duration(milliseconds: 16));
    expect(g.state.bucket.charges, 1);
    final hold = await t.startGesture(t.getCenter(find.bySemanticsLabel(RegExp('^Ember'))));
    for (var i = 0; i < 50; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    await hold.up();
    expect(g.state.bucket.charges, 0);

    final stick = await t.startGesture(t.getCenter(find.bySemanticsLabel('Joystick berjalan')));
    await stick.moveBy(const Offset(-60, 0));
    await t.pump(const Duration(milliseconds: 100));
    expect(g.state.input.move.dx, closeTo(-1, .01));
    await stick.up();
    expect(g.state.input.move, Offset.zero);

    await t.tapAt(const Offset(225, 400));
    expect(g.state.input.destination != null || g.state.selected != null, isTrue);

    await t.tap(find.bySemanticsLabel('Jeda'));
    await t.pump(const Duration(milliseconds: 16));
    expect(g.screen, GameScreen.pause);
    await t.tap(find.bySemanticsLabel('Lanjut'));
    await t.pump(const Duration(milliseconds: 16));
    expect(g.screen, isNull);
  });
}
