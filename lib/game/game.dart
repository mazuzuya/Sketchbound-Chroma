import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'actions.dart';
import 'art.dart';
import 'coloring.dart';
import 'levels.dart';
import 'renderer.dart';
import 'services.dart';
import 'skins.dart';
import 'solver.dart';
import 'state.dart';
import 'world.dart';

const galleryGroups = ['Animasi', 'Karakter', 'Dunia', 'Ikon'];

/// Owns the running attempt, the open screen and progress. Notifies once per
/// frame, after [tick].
class Game extends ChangeNotifier implements GameHost {
  Game({
    required this.art,
    required this.levels,
    required this.settings,
    required this.services,
    SavedGame? saved,
    int? start,
    bool title = false,
  }) : renderer = WorldRenderer(art, settings) {
    if (saved != null) {
      progress = saved.progress;
      muted = saved.muted;
    }
    final next = levels.indexWhere((l) => !progress.stars.containsKey(l.id));
    loadLevel(start ?? math.max(0, next));
    if (title) openTitle();
  }

  static Future<Game> create(GameServices services) async {
    final (texts, saved) = await (
      Future.wait([
        for (final name in ['assets', 'areas', 'levels', 'tweaks', 'pages'])
          rootBundle.loadString('assets/json/$name.json'),
      ]),
      services.load(),
    ).wait;
    final settings = Settings.fromJson(jsonDecode(texts[3]));
    services.initSound(settings.soundVolume);
    return Game(
      art: Art.parse(texts[0]),
      levels: parseLevels(texts[1], texts[2], texts[4]),
      settings: settings,
      services: services,
      saved: saved,
      title: true,
    );
  }

  final Art art;
  final List<Level> levels;
  @override
  final Settings settings;
  final GameServices services;
  final WorldRenderer renderer;

  late Attempt state;
  late GameActions actions;
  @override
  Progress progress = Progress();
  bool muted = false;
  GameScreen? screen;
  bool loaded = false, loadError = false;
  int _loadEpoch = 0;

  /// Free area for the stage and the full canvas, set by the page's layout.
  Rect zone = Rect.zero;
  Size canvasSize = Size.zero;
  double pixelRatio = 1;

  String galleryGroup = galleryGroups.first;
  int galleryIndex = 0;
  double galleryTime = 0;
  bool _saving = false;

  // --- Stage flow ---

  void loadLevel(int index) {
    final at = index.clamp(0, levels.length - 1), level = levels[at];
    state = Attempt(at, level);
    actions = GameActions(state, this);
    help = null;
    atTitle = false;
    mapPage = at ~/ 5;
    _shuffleMusic();
    // A new area introduces its resident and its rule once.
    screen = level.opensArea && !progress.stars.containsKey(level.id) && _introduced.add(level.id)
        ? GameScreen.intro
        : null;
    preload();
  }

  // --- Music ---

  int _track = 0;
  final _random = math.Random();

  /// Every stage entry draws a track other than the one just heard.
  void _shuffleMusic() {
    var next = 1 + _random.nextInt(GameServices.trackCount - 1);
    if (next >= _track && _track != 0) next++;
    _track = next;
    _syncMusic();
  }

  /// Music belongs to the stages, not to the title screen.
  void _syncMusic() => services.music(muted || atTitle ? null : _track);

  void restart() => loadLevel(state.levelIndex);
  void nextLevel() => loadLevel(state.levelIndex + 1);

  // --- Title screen ---

  GameScreen? _behindTitle;

  /// The title lies over the stage that comes next.
  void openTitle() {
    _behindTitle = screen == GameScreen.intro ? screen : null;
    showScreen(GameScreen.title);
  }

  /// Panels opened on the title close back onto it.
  bool atTitle = false;

  void leaveTitle() {
    atTitle = false;
    showScreen(_behindTitle);
  }

  // --- Drawing book ---

  @override
  void openPage(Mark mark) {
    final level = state.world.level;
    // A page that was closed halfway keeps its paint.
    state.page ??= Coloring(
      level.page!,
      area: state.levelIndex ~/ 5,
      mark: mark.id,
      best: progress.pages[level.id] ?? 0,
    );
    play('tap');
    showScreen(GameScreen.sketch);
  }

  /// Coins the open page would earn now.
  int get pageReward {
    final page = state.page!;
    return math.max(0, pageCoins(page.score) - pageCoins(page.best));
  }

  /// Closes a page that is alike enough, or one that was finished on an
  /// earlier visit, and lets its thing come to life in the stage.
  void finishPage({bool skip = false}) {
    final page = state.page;
    if (page == null) return;
    if (skip ? page.best < passMark : !page.complete || page.score < passMark) return;
    if (!skip) {
      progress.coins += pageReward;
      progress.pages[state.world.level.id] = math.max(page.best, page.score);
      save();
    }
    state
      ..likeness = skip ? page.best : page.score
      ..page = null
      ..selected = page.mark;
    showScreen(null);
    actions.paint();
  }

  // --- Secret code ---

  static const secretCode = 'PELANGI';

  /// Opens every stage; entering the code again closes them.
  bool enterCode(String text) {
    if (text.trim().toUpperCase() != secretCode) {
      actions.deny('Kode salah · coba lagi');
      return false;
    }
    progress.unlocked = !progress.unlocked;
    save();
    play('win');
    showScreen(GameScreen.map);
    actions.toast(progress.unlocked ? 'Semua area terbuka!' : 'Stage kembali terkunci');
    return true;
  }

  final Set<String> _introduced = {};

  /// Area shown on the map.
  int mapPage = 0;
  int get areaCount => levels.length ~/ 5;
  void turnMap(int by) => mapPage = (mapPage + by) % areaCount;

  static const _unlockAll = bool.fromEnvironment('UNLOCK_ALL');

  /// Two stages past the finished ones are open, so one hard stage never
  /// stops the journey.
  bool unlocked(int index) {
    if (_unlockAll || progress.unlocked || progress.stars.containsKey(levels[index].id)) {
      return true;
    }
    final cleared = levels.where((l) => (progress.stars[l.id] ?? 0) > 0).length;
    return index < cleared + 2;
  }

  // --- Costumes ---

  Skin get skin => skinOf(progress.skin);

  /// The costume that finishing this stage has just earned.
  Skin? get newSkin {
    final s = state;
    if (!s.won || s.resultStars <= s.previousBest) return null;
    final area = skinOf(s.world.level.area.skin), all = skinOf('SKETCH');
    if (ownsSkin(all, progress, levels)) return all;
    return s.previousBest == 0 && ownsSkin(area, progress, levels) ? area : null;
  }

  void pickSkin(Skin value) {
    if (!ownsSkin(value, progress, levels)) {
      if (value.price == 0) return actions.deny(skinCondition(value, levels));
      if (progress.coins < value.price) {
        return actions.deny('Kurang ${value.price - progress.coins} koin');
      }
      progress.coins -= value.price;
      progress.bought.add(value.id);
      play('buy');
    }
    progress.skin = value.id;
    save();
    if (loaded) _loadCostume();
  }

  Future<void> _loadCostume() async {
    final keys = _stageAssets;
    try {
      await art.loadMany(keys);
    } catch (e) {
      debugPrint('Kostum gagal dimuat: $e');
    }
  }

  // --- Help ---

  /// The next step of the way out, worked out from the current situation.
  String? help;
  bool thinking = false;

  Future<void> askHelp() async {
    if (!playing || thinking) return;
    final s = state;
    if (s.won || s.lost) return;
    thinking = true;
    actions.toast('Bristle berpikir…');
    try {
      final text = await think(s);
      if (!identical(s, state)) return;
      help = text;
      s.toast = text;
      s.toastTime = 5;
    } finally {
      thinking = false;
    }
  }

  /// Runs beside the game so that the frame rate does not suffer.
  Future<String> think(Attempt s) => _solveAside(s);
  static Future<String> _solveAside(Attempt s) => Isolate.run(() => solve(s));

  static String solve(Attempt s) {
    if (s.inside != null && s.world.done(s.inside!)) return 'Lompat untuk keluar dari lukisan';
    final solver = Solver(s.world.level);
    final steps = solver.fromHere(s);
    if (steps != null) return solver.describe(steps.first);
    return solver.gaveUp ? hint(s) : 'Catnya sudah tidak cukup · ulang stage dari menu jeda';
  }

  Set<String> get _stageAssets => stageAssets(state.world.level, skin);

  Future<void> preload() async {
    final epoch = ++_loadEpoch;
    loaded = false;
    loadError = false;
    final keys = _stageAssets;
    art.sheetScale = _sheetScale;
    try {
      await Future.wait([art.loadDrops(), art.loadMany(keys)]);
      if (epoch != _loadEpoch) return;
      art.evictExcept(keys);
      loaded = true;
    } catch (e) {
      debugPrint('Gambar gagal dimuat: $e');
      if (epoch == _loadEpoch) loadError = true;
    }
  }

  /// Enough pixels for the largest sprite (190 units of a 340 px cell) at the
  /// stage's size on this display, in either orientation.
  double get _sheetScale {
    final view = ui.PlatformDispatcher.instance.views.firstOrNull;
    if (view == null || view.display.size.isEmpty) return .75;
    final dpr = view.devicePixelRatio, size = view.display.size / dpr;
    double fit(double w, double h) => math.min(math.min(w / 730, (h - 250) / 460), 1.5);
    final stage = math.max(fit(size.width, size.height), fit(size.height, size.width));
    return (stage * dpr * 190 / 340).clamp(.4, 1);
  }

  void tick(double dt) {
    final s = state;
    s.time += dt;
    galleryTime += dt;
    s.toastTime = math.max(0, s.toastTime - dt);
    s.shake = math.max(0, s.shake - dt);
    s.bucketPulse = math.max(0, s.bucketPulse - dt);
    if (loaded && screen == null) {
      if (s.input.bucketHeld) {
        s.input.bucketTime += dt;
        if (s.input.bucketTime > .7) {
          s.input.bucketHeld = false;
          s.input.bucketTime = 0;
          actions.spill();
        }
      }
      s.fx.update(dt, s.world.level.biome, calm: settings.reducedMotion);
      updateWorld(s, math.min(dt, .05), actions);
    }
    notifyListeners();
  }

  // --- Input ---

  bool get playing => screen == null && loaded;

  void pour(int mask) => playing ? actions.pour(mask) : null;
  void paint() => playing ? actions.paint() : null;
  void undo() => playing ? actions.undo() : null;
  void jump() => playing ? actions.jump() : null;
  void spill() => playing ? actions.spill() : null;

  /// A tap in the world picks the mark or paint bucket under the finger, or
  /// walks there.
  void tapWorld(Offset at) {
    if (!playing || zone.isEmpty) return;
    final view = WorldView(zone);
    double d(Mark m) {
      final spot = view.markSpot(state, m);
      return spot == null ? double.infinity : (spot - at).distance;
    }

    final near = state.world.marks.reduce((a, b) => d(b) < d(a) ? b : a);
    if (state.inside != null) {
      if (d(near) < 60 * view.scale) {
        state.selected = near.id;
        play('tap');
      }
      return;
    }
    // Things to pick up float above the ground they have to be fetched from.
    final pickup = state.world.pickup;
    for (final spot in [
      if (!state.secretTaken && secretVisible(state)) state.world.secret,
      if (pickup != null && !state.pickupTaken) Offset(pickup.x, pickup.y),
    ]) {
      final reach = (view.project(spot.dx, spot.dy) - Offset(0, 34 * view.scale) - at).distance;
      if (reach < 24 && reach < d(near)) {
        state.input.destination = spot;
        return;
      }
    }
    for (final source in state.world.paints) {
      final body = view.project(source.x, source.y) - Offset(0, 38 * view.scale);
      final reach = (body - at).distance;
      if (reach < math.max(26, 48 * view.scale) &&
          reach < d(near) &&
          !state.palette.containsKey(source.color)) {
        state.input.destination = Offset(source.x, source.y);
        return;
      }
    }
    if (d(near) < 30) {
      state.selected = near.id;
      actions.approach(near);
      play('tap');
    } else {
      state.input.destination = view.unproject(at);
    }
  }

  @override
  void showScreen(GameScreen? value) {
    if (value == GameScreen.title) atTitle = true;
    screen = value ?? (atTitle ? GameScreen.title : null);
    state.input.clear();
    _syncMusic();
    if (value == GameScreen.gallery) {
      _loadGalleryPage();
    } else {
      art.evictFullSheets();
      if (loaded) art.evictExcept(_stageAssets);
    }
  }

  void togglePause() => showScreen(screen == null ? GameScreen.pause : null);

  void toggleSound() {
    muted = !muted;
    _syncMusic();
    save();
  }

  // --- GameHost ---

  @override
  void play(String sound) {
    _sounded++;
    if (!muted) services.play(sound);
  }

  int _sounded = 0;

  /// A button press clicks, unless what it does has a sound of its own.
  void press(VoidCallback action) {
    final before = _sounded;
    action();
    if (before == _sounded) play('tap');
  }

  @override
  void vibrate(List<int> pattern) => services.vibrate(pattern);

  @override
  Future<void> save() async {
    if (!await services.save(progress, muted)) {
      state.toast = 'Progres tersimpan selama sesi ini';
      state.toastTime = 3;
    }
  }

  // --- Gallery ---

  List<AssetInfo> get galleryItems => [
    for (final a in art.inventory)
      if (a.group == galleryGroup) a,
  ];
  AssetInfo get galleryItem => galleryItems[galleryIndex];
  int get galleryPageStart => galleryIndex ~/ 6 * 6;
  List<AssetInfo> get galleryPage => galleryItems.skip(galleryPageStart).take(6).toList();

  void pickGallery(int index, {String? group}) {
    galleryGroup = group ?? galleryGroup;
    galleryIndex = index % galleryItems.length;
    galleryTime = 0;
    _loadGalleryPage();
  }

  Future<void> _loadGalleryPage() async {
    final page = {for (final a in galleryPage) a.key};
    art.evictExcept({..._stageAssets, ...page});
    try {
      final item = galleryItem;
      await art.loadMany(page);
      if (item.sheet) await art.loadFullSheet(item.key);
      art.evictFullSheets(keep: screen == GameScreen.gallery ? galleryItem.key : null);
    } catch (_) {
      state.toast = 'Aset belum termuat · coba lagi';
      state.toastTime = 3;
    }
  }

  Future<void> downloadAsset({bool frames = false}) async {
    if (_saving) return;
    _saving = true;
    final a = galleryItem, name = a.key.toLowerCase();
    try {
      final data = await rootBundle.load(frames ? a.framesSrc : a.src);
      final saved = await services.saveFile(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        frames ? '$name.frames.json' : '$name.webp',
        frames ? 'application/json' : 'image/webp',
      );
      if (saved) {
        state.toast = 'Aset disimpan';
        state.toastTime = 2;
      }
    } catch (_) {
      state.toast = 'Simpan aset belum didukung di perangkat ini';
      state.toastTime = 3;
    } finally {
      _saving = false;
    }
  }

  /// Saves a picture of the finished stage with a caption band.
  Future<void> saveSouvenir() async {
    if (_saving) return;
    _saving = true;
    try {
      final w = canvasSize.width * pixelRatio, h = canvasSize.height * pixelRatio;
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder);
      c.save();
      c.scale(pixelRatio);
      renderer.render(c, canvasSize, zone, state, skin, loaded: true);
      c.restore();
      final band = (h * .13).roundToDouble();
      c.drawRect(Rect.fromLTWH(0, h - band, w, band), Paint()..color = const Color(0xfff6e6c8));
      void line(String text, TextStyle style, double up) {
        final t = TextPainter(
          text: TextSpan(
            text: text,
            style: style.copyWith(color: const Color(0xff573520)),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final base = t.computeDistanceToActualBaseline(TextBaseline.alphabetic);
        t.paint(c, Offset((w - t.width) / 2, h - band * up - base));
      }

      line(
        'Sketchbound-Chroma',
        TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold, fontSize: w * .045),
        .62,
      );
      line(
        '${state.world.level.name} · ${state.resultStars}/3 bintang',
        TextStyle(fontFamily: 'sans-serif', fontSize: w * .032),
        .24,
      );
      final image = await recorder.endRecording().toImage(w.round(), h.round());
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await services.saveFile(png!.buffer.asUint8List(), 'Sketchbound-Chroma-kenangan.png', 'image/png');
    } catch (_) {
      actions.toast('Simpan gambar belum didukung di perangkat ini');
    } finally {
      _saving = false;
    }
  }
}
