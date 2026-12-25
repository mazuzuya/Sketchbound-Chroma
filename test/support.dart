import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:mewarnai/game/art.dart';
import 'package:mewarnai/game/game.dart';
import 'package:mewarnai/game/levels.dart';
import 'package:mewarnai/game/services.dart';
import 'package:mewarnai/game/state.dart';

String asset(String name) => File('assets/json/$name.json').readAsStringSync();

List<Level> loadLevels() => parseLevels(asset('areas'), asset('levels'), asset('pages'));

/// Records instead of touching the device.
class FakeServices extends GameServices {
  final sounds = <String>[];
  String? saved;

  @override
  Future<void> play(String kind) async => sounds.add(kind);
  @override
  Future<void> vibrate(List<int> pattern) async {}
  @override
  Future<bool> save(Progress progress, bool muted) async {
    saved = encodeSave(progress, muted);
    return true;
  }

  @override
  Future<bool> saveFile(Uint8List bytes, String name, String mime) async => true;
}

/// The real game without waiting for images.
class TestGame extends Game {
  TestGame._(this.fake, int start, SavedGame? saved)
    : super(
        art: Art.parse(asset('assets')),
        levels: loadLevels(),
        settings: Settings.fromJson(jsonDecode(asset('tweaks'))),
        services: fake,
        start: start,
        saved: saved,
      );

  /// Starts at The Sketch Bridge, the stage the original game began with.
  factory TestGame({int start = 7, SavedGame? saved}) => TestGame._(FakeServices(), start, saved);
  final FakeServices fake;

  @override
  Future<void> preload() async => loaded = true;
  @override
  Future<String> think(Attempt s) async => Game.solve(s);

  /// Paints the drawing book perfectly as soon as it opens.
  bool autoPages = true;
  final openedPages = <String>[];

  @override
  void openPage(Mark mark) {
    super.openPage(mark);
    openedPages.add(state.world.level.stage);
    if (!autoPages) return;
    final page = state.page!;
    for (var i = 0; i < page.length; i++) {
      page.fill(i, page.targets[i]);
    }
    finishPage();
  }

  void run(double seconds) {
    for (var t = 0.0; t < seconds; t += 1 / 60) {
      tick(1 / 60);
    }
  }

  void walk(double x, double y) {
    state.input.destination = Offset(x, y);
    for (var i = 0; i < 1200 && state.input.destination != null; i++) {
      tick(1 / 60);
    }
    run(.1);
  }

  /// Walks to every paint bucket of the stage.
  void fetchPaint() {
    for (final p in state.world.paints) {
      walk(p.x, p.y);
    }
  }

  void pourAll(List<int> drops) {
    for (final d in drops) {
      pour(d);
      run(.35);
    }
  }

  void paintMark(String id) {
    state.selected = id;
    paint();
    run(.7);
  }

  void undoTimes(int n) {
    for (var i = 0; i < n; i++) {
      undo();
      run(.6);
    }
  }
}

Future<void> loadFonts() async {
  for (final (family, weights) in [
    ('Baloo2', [500, 600, 700, 800]),
    ('Nunito', [500, 700, 800]),
  ]) {
    final loader = FontLoader(family);
    for (final w in weights) {
      loader.addFont(File('assets/fonts/$family-$w.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }
}
