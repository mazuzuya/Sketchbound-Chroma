import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/levels.dart';
import 'package:mewarnai/game/services.dart';
import 'package:mewarnai/game/skins.dart';
import 'package:mewarnai/game/colors.dart';
import 'package:mewarnai/game/state.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestGame g;
  setUp(() => g = TestGame());

  void expectWin(int stars) {
    g.jump();
    g.run(3);
    expect(g.state.won, isTrue);
    expect(g.screen, GameScreen.result);
    expect(g.state.resultStars, stars);
  }

  test('2–3: bridge, two vines, secret, three stars', () {
    expect(mission(g.state), 'Ambil biru dari ember');
    g.fetchPaint();
    expect(g.state.palette, {4: -1, 2: -1, 1: -1});
    expect(mission(g.state), 'Warnai jembatan hijau');
    // Anywhere near the edge must do; the third flower is far out.
    g.walk(3.4, 0);
    g.pourAll([4, 2, 4]);
    for (final id in ['bridge_0', 'bridge_1', 'bridge_2']) {
      g.paintMark(id);
    }
    expect(mission(g.state), 'Warnai sulur hijau');
    g.walk(8.7, .1);
    expect(g.state.crossed, isTrue);
    expect(g.state.hearts, 3);
    g.undoTimes(2);
    g.paintMark('vine_0');
    g.paintMark('vine_1');
    expect(mission(g.state), 'Dekati peti · lalu lompat');
    g.walk(9.8, 1.3);
    expect(g.state.secretTaken, isTrue);
    expectWin(3);
    expect(g.progress.coins, 150 + 50, reason: 'stars and page');
    expect(decodeSave(g.fake.saved!)!.progress.stars, {'lv_1': 3});
    g.nextLevel();
    expect(g.state.world.level.name, 'Two Erasers');
  });

  test('3–3: borrow the canal blues for the balloon', () {
    g.loadLevel(12);
    g.fetchPaint();
    expect(g.state.palette, {4: 2});
    g.pour(1);
    expect(g.state.toast, 'Kamu belum punya warna merah');
    g.run(.3);
    g.pourAll([4, 4]);
    g.paintMark('canal_0');
    g.walk(3.4, 0);
    g.paintMark('canal_1');
    g.walk(8.1, .2);
    expect(g.state.pickupTaken, isTrue);
    g.pourAll([1]);
    g.undoTimes(2);
    expect(g.state.bucket.mask, 5);
    g.walk(5.9, .6);
    expect(g.state.secretTaken, isTrue, reason: 'star surfaces once the canal is drained');
    g.walk(8.9, .2);
    for (final id in ['balloon_0', 'balloon_1', 'balloon_2']) {
      g.paintMark(id);
    }
    expectWin(3);
  });

  test('4–3: take back the red only, keep the lantern', () {
    g.loadLevel(17);
    g.fetchPaint();
    expect(g.state.palette, {2: 2, 1: 1});
    g.pourAll([2]);
    g.paintMark('lamp_0');
    g.pourAll([1]);
    g.paintMark('oven_0');
    g.walk(8.7, .1);
    g.undoTimes(1);
    g.pourAll([2]);
    g.paintMark('spring_0');
    g.paintMark('spring_1');
    expect(g.state.world.complete('lamp'), isTrue);
    expectWin(2);
  });

  test('a colour can only be poured after fetching it from its bucket', () {
    g.pour(4);
    expect(g.state.toast, 'Ambil biru dari ember dulu');
    expect(g.state.bucket.charges, 0);
    final blue = g.state.world.paints.firstWhere((p) => p.color == 4);
    g.walk(blue.x, blue.y);
    expect(g.state.palette.keys, [4]);
    expect(mission(g.state), 'Ambil kuning dari ember');
    g.pour(4);
    expect(g.state.bucket.mask, 4);
    g.restart();
    expect(g.state.palette, isEmpty);
  });

  test('stepping on an unpainted bridge three times loses', () {
    for (var i = 0; i < 3; i++) {
      g.state.input.move = const Offset(1, 0);
      g.run(1.2);
      g.run(3);
    }
    expect(g.state.hearts, 0);
    expect(g.screen, GameScreen.retry);
    g.restart();
    expect(g.state.hearts, 3);
    expect(g.screen, isNull);
  });

  test('holding the bucket empties it, a full bucket refuses drops', () {
    g.fetchPaint();
    g.pourAll([4, 4, 4]);
    g.pour(4);
    expect(g.state.toast, 'Ember penuh · maksimal 3 sapuan');
    g.state.input.bucketHeld = true;
    g.run(.8);
    expect(g.state.bucket.charges, 0);
    expect(g.state.wasted, 3);
  });

  test('brushing again never wastes paint on a mark that is right already', () {
    g.fetchPaint();
    g.pourAll([4, 2]);
    g.walk(1.2, 0);
    g.paint();
    g.run(.7);
    g.paint();
    expect(g.state.toast, 'Dekati tanda bunga');
    expect((g.state.strokes, g.state.bucket.charges), (1, 1));
    // Bristle walks to the next mark, so the third press works.
    g.run(2);
    g.paint();
    expect(g.state.strokes, 2);
  });

  test('a tapped walk stops at the edge of the page', () {
    g.walk(6, 0);
    expect(g.state.world.player.x, inInclusiveRange(3.8, 4));
    expect(g.state.hearts, 3);
  });

  test('nothing moves while a panel is open', () {
    g.showScreen(GameScreen.pause);
    g.pour(4);
    expect(g.state.bucket.charges, 0);
    g.state.input.move = const Offset(-1, 0);
    final x = g.state.world.player.x;
    g.run(1);
    expect(g.state.world.player.x, x);
  });

  test('mute silences and is saved', () {
    g.toggleSound();
    g.fetchPaint();
    g.pour(4);
    expect(g.fake.sounds, isEmpty);
    expect(decodeSave(g.fake.saved!)!.muted, isTrue);
  });

  group('residents', () {
    void hold(double seconds) => g.run(seconds);

    test('the smudge rubs out the newest stroke unless it is hit', () {
      g.fetchPaint();
      g.walk(3.4, 0);
      g.pourAll([4, 2]);
      g.paintMark('bridge_0');
      final smudge = g.state.world.foes.single;
      g.state.activeTime = 36;
      smudge
        ..x = 4.4
        ..y = 0;
      hold(3);
      expect(g.state.history, isEmpty);
      expect(g.state.toast, 'Smudge menghapus sapuan terbaru');
      expect(g.state.world.marks.first.mask, 0);
    });

    test('hitting a resident stuns it instead of spending paint', () {
      g.fetchPaint();
      g.pourAll([4]);
      final smudge = g.state.world.foes.single, p = g.state.world.player;
      smudge
        ..x = p.x + .4
        ..y = p.y;
      g.paint();
      expect(smudge.stunned, greaterThan(3));
      expect(g.state.bucket.charges, 1);
    });

    test('a penguin hurts, but not someone who jumps', () {
      g.loadLevel(21);
      final p = g.state.world.player, bird = g.state.world.foes.single;
      g.state.crossed = true;
      p
        ..x = 9
        ..y = 1.1;
      bird.x = 8.9;
      p
        ..z = .9
        ..vz = 1;
      hold(.1);
      expect(g.state.hearts, 3);
      hold(4);
      expect(g.state.hearts, lessThan(3));
    });

    test('the guard only walks while nobody looks', () {
      g.loadLevel(40);
      g.showScreen(null);
      final w = g.state.world, guard = w.foes.single;
      for (final m in w.marks) {
        m.mask = m.required;
      }
      g.state.crossed = true;
      w.player
        ..x = 7.8
        ..facing = 1;
      final x = guard.x;
      hold(1);
      expect(guard.x, x);
      w.player.facing = -1;
      hold(1);
      expect(guard.x, lessThan(x - .3));
    });

    test('ink holes left open let the octopus out', () {
      g.loadLevel(33);
      final w = g.state.world;
      w.marks.firstWhere((m) => m.group.kind == 'hole').mask = 16;
      g.state.portalRest = 1;
      hold(13);
      expect(w.foes.single.active, isTrue);
      w.marks.firstWhere((m) => m.group.kind == 'hole').mask = 0;
      hold(.1);
      expect(w.foes.single.active, isFalse);
    });

    test('the current rinses what no wall protects', () {
      g.loadLevel(35);
      g.showScreen(null);
      final w = g.state.world, well = w.marks.last, wave = w.foes.single;
      g.state.engaged = true;
      well.mask = 4;
      wave.clock = 27;
      hold(5);
      expect(well.mask, 4, reason: 'behind the wall');
      w.marks.first.mask = 0;
      wave.clock = 27;
      hold(5);
      expect(well.mask, 0);
    });
  });

  test('costumes are earned, bought and saved', () {
    g.progress.coins = 900;
    g.pickSkin(skinOf('GALAXY'));
    expect(g.state.toast, 'Kurang 2100 koin');
    g.pickSkin(skinOf('SAKURA'));
    expect(g.skin.id, '');
    g.pickSkin(skinOf('LIDI'));
    expect((g.skin.id, g.progress.coins), ('LIDI', 100));
    final back = decodeSave(g.fake.saved!)!.progress;
    expect(back.skin, 'LIDI');
    expect(back.bought, {'LIDI'});
    for (final l in g.levels.take(5)) {
      g.progress.stars[l.id] = 1;
    }
    g.pickSkin(skinOf('SAKURA'));
    expect(g.skin.id, 'SAKURA');
  });

  test('a saved game goes on at the next stage and unlocks step by step', () {
    final old = decodeSave(
      '{"version":1,"progress":{"stars":{"lv_1":3},"coins":150},"muted":false}',
    );
    final later = TestGame(start: 0, saved: old);
    expect(later.progress.coins, 150);
    expect(later.screen, GameScreen.intro);
    expect(
      [
        for (var i = 0; i < 9; i++)
          if (later.unlocked(i)) i,
      ],
      [0, 1, 2, 7],
    );
  });

  test('help names a next step that works, or says the paint ran out', () async {
    g.fetchPaint();
    await g.askHelp();
    expect(g.help, startsWith('Tuang'));
    g.loadLevel(12);
    g.fetchPaint();
    g.pourAll([4, 4]);
    g.spill();
    await g.askHelp();
    expect(g.help, contains('ulang stage'));
  });

  test('damaged saves are cleaned', () {
    expect(decodeSave('{"version":2}'), isNull);
    final s = decodeSave(
      '{"version":1,"progress":{"stars":{"lv_1":9,"lv_2":2},"coins":-5},"muted":false}',
    )!;
    expect(s.progress.stars, {'lv_2': 2});
    expect(s.progress.coins, 0);
  });

  test('the secret code opens everything, survives a restart and closes again', () {
    final g = TestGame();
    expect(g.enterCode('salah'), isFalse);
    expect(g.unlocked(49), isFalse);
    expect(g.enterCode(' Pelangi '), isTrue);
    expect([for (var i = 0; i < 50; i++) g.unlocked(i)], everyElement(isTrue));
    final later = TestGame(saved: decodeSave(g.fake.saved!));
    expect(later.unlocked(49), isTrue);
    later.enterCode('PELANGI');
    expect(later.unlocked(49), isFalse);
  });

  test('the drawing book opens on the last stroke and brings the thing to life', () {
    final g = TestGame(start: 0)..autoPages = false;
    g.showScreen(null);
    g.fetchPaint();
    g.pourAll([4, 4]);
    g.paintMark('canal_0');
    g.walk(3.4, 0);
    g.paintMark('canal_1');
    g.walk(8.6, .4);
    g.pour(2);
    g.run(.4);
    g.paintMark('lamp_0');
    expect(g.screen, GameScreen.sketch);
    expect(g.state.bucket.charges, 1, reason: 'nothing is spent before the page is done');

    // Closing the book changes nothing; the next stroke opens it again.
    g.showScreen(null);
    expect(g.state.world.complete('lamp'), isFalse);
    g.paintMark('lamp_0');
    expect(g.screen, GameScreen.sketch);

    // A poor likeness does not count.
    final page = g.state.page!;
    for (var i = 0; i < page.length; i++) {
      page.fill(i, colorOf(blue).color);
    }
    g.finishPage();
    expect(g.screen, GameScreen.sketch);
    for (var i = 0; i < page.length; i++) {
      page.fill(i, page.targets[i]);
    }
    g.finishPage();
    expect((g.screen, g.state.likeness, g.progress.coins), (null, 100, 50));
    expect(g.state.world.complete('lamp'), isTrue);
    expect(g.state.bucket.charges, 0);

    // The result is kept, may be skipped next time and pays only once.
    final later = TestGame(start: 0, saved: decodeSave(g.fake.saved!))..autoPages = false;
    expect(later.progress.pages, {'a1s1': 100});
    later.openPage(later.state.world.marks.last);
    expect(later.pageReward, 0);
    later.finishPage(skip: true);
    expect((later.state.likeness, later.progress.coins), (100, 50));
  });
}
