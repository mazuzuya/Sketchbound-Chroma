// Plays the game by itself and prints frame times per scene.
// flutter run --profile -t tool/perf_main.dart
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:mewarnai/game/game.dart';
import 'package:mewarnai/game/services.dart';
import 'package:mewarnai/game/state.dart';
import 'package:mewarnai/main.dart';

class _Services extends GameServices {
  // Leaves the player's real progress alone.
  @override
  Future<SavedGame?> load() async => null;
  @override
  Future<bool> save(Progress progress, bool muted) async => true;
}

final _frames = <FrameTiming>[];
Future<void> _wait(int ms) => Future.delayed(Duration(milliseconds: ms));

Future<void> _measure(String name, Future<void> Function() scene) async {
  await _wait(600);
  _frames.clear();
  final watch = Stopwatch()..start();
  await scene();
  final seconds = watch.elapsedMilliseconds / 1000;
  await _wait(300);
  final f = _frames.toList();
  String stat(Duration Function(FrameTiming) of) {
    final v = [for (final t in f) of(t).inMicroseconds / 1000]..sort();
    String at(double q) => v[((v.length - 1) * q).floor()].toStringAsFixed(1);
    return '${at(.5)}/${at(.95)}/${v.last.toStringAsFixed(1)}';
  }

  final late = f.where(
    (t) => t.buildDuration.inMicroseconds > 16667 || t.rasterDuration.inMicroseconds > 16667,
  );
  debugPrint(
    'PERF ${name.padRight(9)} fps ${(f.length / (seconds + .3)).toStringAsFixed(1)}'
    ' ui ${stat((t) => t.buildDuration)} raster ${stat((t) => t.rasterDuration)}'
    ' (ms p50/p95/max) late ${late.length}/${f.length}',
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
  final load = Stopwatch()..start();
  final g = await Game.create(_Services());
  runApp(BristleApp(g));
  Future<void> ready() async {
    while (!g.loaded) {
      await _wait(10);
    }
  }

  await ready();
  debugPrint('PERF load ${load.elapsedMilliseconds} ms');
  await _measure('title', () => _wait(3000));
  // The heaviest pages: many props, foes, effects and a costume.
  for (final level in [7, 14, 24, 34, 38, 49]) {
    g.progress.skin = level == 34 ? 'GALAXY' : '';
    {
      final w = Stopwatch()..start();
      g.loadLevel(level);
      g.showScreen(null);
      await ready();
      debugPrint('PERF level $level load ${w.elapsedMilliseconds} ms');
    }
    await _measure('idle$level', () => _wait(2000));
    await _measure('play$level', () async {
      final s = g.state;
      s.palette.addAll({1: -1, 2: -1, 4: -1});
      for (var i = 0; i < 5; i++) {
        s.input.move = Offset(i.isEven ? -.7 : .7, .2);
        await _wait(300);
        s.input.move = Offset.zero;
        g.pour(4);
        await _wait(200);
        s.selected = null;
        g.paint();
        await _wait(200);
        g.undo();
        g.jump();
        await _wait(300);
      }
    });
  }
  g.openPage(g.state.world.marks.last);
  await _wait(1200);
  await _measure('sketch', () => _wait(3000));
  g.showScreen(null);
  g.showScreen(GameScreen.pause);
  await _measure('pause', () => _wait(3000));
  g.showScreen(GameScreen.gallery);
  await _measure('gallery', () async {
    for (var i = 0; i < 6; i++) {
      g.pickGallery(g.galleryIndex + 3);
      await _wait(500);
    }
  });
  // Once more without the start-up work around it.
  g.openTitle();
  await _measure('title2', () => _wait(3000));
  var bytes = 0;
  for (final i in [...g.art.images.values, ...g.art.fullSheets.values]) {
    bytes += i.width * i.height * 4;
  }
  debugPrint('PERF images ${bytes >> 20} MB');
  debugPrint('PERF done');
}
