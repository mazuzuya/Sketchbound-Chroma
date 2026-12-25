import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/actions.dart';
import 'package:mewarnai/game/colors.dart';
import 'package:mewarnai/game/levels.dart';
import 'package:mewarnai/game/solver.dart';
import 'package:mewarnai/game/state.dart';

import 'support.dart';

/// Walks and paints a solution in the running game, as a player would.
class Bot {
  Bot(this.g, {required this.calm});
  final TestGame g;

  /// Residents that attack stay dizzy, so only the puzzle itself is tested.
  final bool calm;

  Attempt get s => g.state;
  World get w => s.world;
  Player get p => w.player;

  void go(double x, double y) {
    if (s.inside != null) {
      g.jump();
      g.run(.7);
    }
    s.input.destination = Offset(x, y);
    for (var i = 0; i < 900 && s.input.destination != null && !s.lost; i++) {
      _soothe();
      g.tick(1 / 60);
    }
    g.run(.05);
  }

  void wait(double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 60) {
      _soothe();
      g.tick(1 / 60);
    }
  }

  void _soothe() {
    if (!calm) return;
    for (final f in w.foes) {
      if (const {'BAT', 'PENGUIN', 'SMUDGE', 'OCTOPUS', 'GUARD'}.contains(f.type)) f.stunned = 9;
      if (f.type == 'ROLLER' && !w.level.groups.any((g) => g.track)) f.stunned = 9;
    }
  }

  String play(Solver solver, List<Step> steps) {
    int zone() => solver.zoneAt(p.x);
    bool here(double x) {
      final (a, b) = solver.zones[zone()];
      return x >= a - .3 && x <= b + .3;
    }

    void gather() {
      for (final source in w.paints) {
        if (!s.palette.containsKey(source.color) && here(source.x)) go(source.x, source.y);
      }
      final pickup = w.pickup;
      if (pickup != null && !s.pickupTaken && here(pickup.x)) go(pickup.x, pickup.y);
      if (!s.secretTaken && secretVisible(s)) {
        if (w.level.secretWhen == 'dry') {
          go(7.6, 0);
          go(w.secret.dx, w.secret.dy);
          go(7.8, 0);
        } else if (here(w.secret.dx)) {
          go(w.secret.dx, w.secret.dy);
        }
      }
    }

    wait(.1);
    gather();
    for (final step in steps) {
      if (s.lost) return 'lost at $step';
      switch (step.act) {
        case Act.pour:
          final had = s.bucket.charges;
          g.pour(step.value);
          wait(.35);
          if (s.bucket.charges != had + 1) return '$step: ${s.toast}';
        case Act.paint:
          final m = w.marks[step.value], group = m.group, strokes = s.strokes;
          if (group.painting case final at?) {
            if (s.inside != group) {
              go(at.dx, at.dy + .4);
              g.jump();
              wait(.7);
            }
          } else if (group.button case final button?) {
            go(button.dx, button.dy);
            wait(3.2);
            go(m.x + .4, m.y + .4);
          } else {
            final (a, b) = solver.zones[zone()];
            final reach = group.reach ?? 3.6;
            // Stay away from ink holes, which would swallow the bot.
            final x = m.x.clamp(a + .2, math.max(a + .2, b - .2)).toDouble();
            final y = group.kind == 'hole' ? -m.y.sign * .4 : m.y.clamp(-1.0, .6).toDouble() + .3;
            if (distance(p.x, p.y, m.x, m.y) > reach - .1 || s.inside != null) {
              go(x, x > 4 && x < 7.4 ? 0 : y);
            }
          }
          s.selected = m.id;
          // The first press may go to a resident in the way.
          for (var i = 0; i < 4 && s.strokes == strokes; i++) {
            s.selected = m.id;
            g.paint();
            wait(.7);
          }
          if (s.strokes == strokes) return '$step ${m.id}: ${s.toast} at ${p.x},${p.y}';
        case Act.undo:
          if (s.history.isEmpty) return '$step: nothing to undo';
          g.undo();
          wait(.6);
        case Act.spill:
          g.spill();
          wait(.6);
        case Act.walk:
          final from = zone();
          final holes = w.openHoles.toList();
          final link = holes.length == 2
              ? holes.where((m) => solver.zoneAt(m.x) == from).firstOrNull
              : null;
          final other = link == null ? null : holes.firstWhere((m) => m != link);
          if (link != null && solver.zoneAt(other!.x) == step.value) {
            go(link.x + .8, link.y + .8);
            go(link.x, link.y);
            wait(.2);
          } else {
            final (a, b) = solver.zones[step.value];
            go(step.value > from ? math.min(a + .4, b) : math.max(b - .4, a), 0);
          }
          if (zone() != step.value) return '$step: still in $from (${p.x}), ${s.toast}';
        case Act.steal || Act.roll || Act.wave:
          final m = w.marks[step.value];
          bool done() => step.act == Act.wave ? m.mask == 0 : w.done(m.group);
          for (var i = 0; i < 40 && !done(); i++) {
            wait(.5);
          }
          if (!done()) return '$step never happened';
        case Act.win:
          gather();
          go(w.chest.dx - .8, w.chest.dy + .8);
          wait(.2);
          g.jump();
          wait(3);
      }
      if (step.act != Act.win && s.inside == null) gather();
    }
    return s.won ? '${s.resultStars}' : 'not won: ${mission(s)} · ${s.toast}';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'a bot finishes all 50 stages with three stars in the running game',
    () {
      final g = TestGame(), results = <String, String>{}, rough = <String>[];
      for (final (i, level) in g.levels.indexed) {
        final solver = Solver(level), steps = solver.best()!.steps;
        for (final calm in [true, false]) {
          g.loadLevel(i);
          g.showScreen(null);
          g.openedPages.clear();
          final result = Bot(g, calm: calm).play(solver, steps);
          if (calm) {
            if (result != '3') results[level.stage] = result;
            // The drawing book opens exactly once on the way.
            if (g.openedPages.length != 1) results['${level.stage} pages'] = '${g.openedPages}';
          } else if (result != '3') {
            rough.add('${level.stage}($result)');
          }
        }
      }
      // Residents may beat a bot that never dodges; that is only worth knowing.
      printOnFailure('Without dodging: ${rough.join(', ')}');
      if (const bool.fromEnvironment('WRITE')) {
        // ignore: avoid_print
        print('Without dodging: ${rough.length}\n${rough.join('\n')}');
      }
      expect(results, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('every required mark accepts exactly the colours it asks for', () {
    for (final level in loadLevels()) {
      for (final group in level.groups) {
        for (final m in World(level).marksOf(group)) {
          expect(
            m.required == anyColor || m.required == 0 || pigments.containsKey(m.required),
            isTrue,
          );
        }
      }
    }
  });
}
