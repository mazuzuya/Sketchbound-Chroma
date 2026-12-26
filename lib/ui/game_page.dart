import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../game/colors.dart';
import '../game/game.dart';
import '../game/state.dart';
import 'common.dart';
import 'gallery.dart';
import 'hud.dart';
import 'panels.dart';
import 'sketchbook.dart';
import 'title.dart';

class GamePage extends StatefulWidget {
  const GamePage(this.game, {super.key});
  final Game game;
  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _zone = GlobalKey(), _world = GlobalKey();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;
  Object? _signature;

  /// The blurred scene behind an open panel. Blurring once instead of every
  /// frame keeps panels and the gallery smooth.
  final _scene = GlobalKey();
  ui.Image? _frozen;
  Size? _frozenSize;
  bool _freezing = false;

  Game get game => widget.game;
  bool get _winning => game.state.won && game.state.resultDelay > 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    onPress = game.press;
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frozen?.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    game.services.hidden = state != AppLifecycleState.resumed;
    if (state != AppLifecycleState.resumed) {
      game.state.input.clear();
    } else {
      // The GPU copy may not survive the background.
      setState(_thaw);
    }
  }

  void _thaw() {
    _frozen?.dispose();
    _frozen = null;
  }

  /// Runs after a frame in which the scene was painted at its current size.
  void _freeze() {
    _freezing = false;
    final scene = _scene.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (!mounted ||
        game.screen == null ||
        game.atTitle ||
        !game.loaded ||
        _frozen != null ||
        scene == null) {
      return;
    }
    final scale = game.pixelRatio / 2;
    final sharp = scene.toImageSync(pixelRatio: scale);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImage(
      sharp,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 3 * scale,
          sigmaY: 3 * scale,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = recorder.endRecording();
    setState(() {
      _frozen = picture.toImageSync(sharp.width, sharp.height);
      _frozenSize = scene.size;
    });
    picture.dispose();
    sharp.dispose();
  }

  void _onTick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    final world = _world.currentContext?.findRenderObject() as RenderBox?;
    final zone = _zone.currentContext?.findRenderObject() as RenderBox?;
    if (world != null && zone != null && zone.hasSize) {
      game.canvasSize = world.size;
      game.zone = zone.localToGlobal(Offset.zero, ancestor: world) & zone.size;
    }
    // Coming back from the background must not skip the game ahead.
    game.tick(dt.clamp(0, .1));
    uiClock.value = now.inMicroseconds / 1e6;
    final signature = Object.hash(
      hudSignature(game),
      game.screen,
      game.state.fx.banner == null,
      _winning,
      game.loaded,
      game.loadError,
      game.muted,
      game.galleryGroup,
      game.galleryIndex,
      game.mapPage,
      game.progress.skin,
      game.progress.bought.length,
      game.progress.unlocked,
    );
    if (signature != _signature) setState(() => _signature = signature);
    final open = game.screen != null && game.loaded && !game.atTitle;
    if (_frozen != null && (!open || _frozenSize != world?.size)) {
      setState(_thaw);
    } else if (open && _frozen == null && !_freezing && game.state.time > 2) {
      _freezing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _freeze());
    }
  }

  static final _held = {
    LogicalKeyboardKey.arrowLeft: 'left',
    LogicalKeyboardKey.arrowRight: 'right',
    LogicalKeyboardKey.arrowUp: 'up',
    LogicalKeyboardKey.arrowDown: 'down',
    LogicalKeyboardKey.keyA: 'a',
    LogicalKeyboardKey.keyD: 'd',
    LogicalKeyboardKey.keyW: 'w',
    LogicalKeyboardKey.keyS: 's',
  };

  bool _onKey(KeyEvent e) {
    // Letters belong to the text field there.
    if (game.screen == GameScreen.code) return false;
    final held = _held[e.logicalKey], keys = game.state.input.keys;
    if (held != null) {
      e is KeyUpEvent ? keys.remove(held) : keys.add(held);
      return true;
    }
    final action = <LogicalKeyboardKey, VoidCallback>{
      LogicalKeyboardKey.digit1: () => game.pour(1),
      LogicalKeyboardKey.digit2: () => game.pour(2),
      LogicalKeyboardKey.digit3: () => game.pour(4),
      LogicalKeyboardKey.digit4: () => game.pour(8),
      LogicalKeyboardKey.digit5: () => game.pour(16),
      LogicalKeyboardKey.digit6: () => game.pour(32),
      LogicalKeyboardKey.keyH: game.askHelp,
      LogicalKeyboardKey.keyE: game.paint,
      LogicalKeyboardKey.keyQ: game.undo,
      LogicalKeyboardKey.keyX: game.spill,
      LogicalKeyboardKey.space: game.jump,
      LogicalKeyboardKey.escape: game.togglePause,
    }[e.logicalKey];
    if (action == null) return false;
    if (e is KeyDownEvent) action();
    return true;
  }

  /// Back closes a panel, or pauses; pausing leads to the title and out.
  void _onBack() {
    if (game.screen == GameScreen.title) {
      SystemNavigator.pop();
    } else if (game.screen == GameScreen.pause) {
      game.openTitle();
    } else {
      game.togglePause();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    game.pixelRatio = media.devicePixelRatio;
    final m = Metrics(media.size), screen = game.screen, toast = game.state;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _onBack(),
      child: Material(
        color: night,
        textStyle: type(16, color: cream),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Offstage(
              offstage: _frozen != null || game.atTitle,
              child: RepaintBoundary(
                key: _scene,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Semantics(
                      label: 'Dunia Bristle',
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => game.tapWorld(e.localPosition),
                        child: RepaintBoundary(
                          child: CustomPaint(
                            key: _world,
                            size: Size.infinite,
                            painter: _WorldPainter(game),
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      // The winning moment belongs to the picture alone.
                      child: AnimatedOpacity(
                        opacity: _winning ? 0 : 1,
                        duration: const Duration(milliseconds: 250),
                        child: RepaintBoundary(child: Hud(game, m, zoneKey: _zone)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (game.atTitle) TitleScreen(game, m),
            if (screen != null && screen != GameScreen.title) ...[
              if (game.atTitle)
                const SizedBox.shrink()
              else if (_frozen != null)
                RawImage(image: _frozen, fit: BoxFit.fill)
              else
                BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                  child: const SizedBox.expand(),
                ),
              const ModalBarrier(color: Color(0x99120a2a), dismissible: false),
              SafeArea(
                child: screen == GameScreen.gallery
                    ? Gallery(game, m)
                    : screen == GameScreen.sketch
                    ? Sketchbook(game, m, key: ObjectKey(game.state.page))
                    : Panel(game, m, key: ValueKey(screen)),
              ),
            ],
            // A banner says it louder, in the same place.
            if (toast.toastTime > 0 && (toast.fx.banner == null || screen != null))
              SafeArea(child: Toast(toast.toast, m)),
            if (!game.loaded) _LoadingScreen(game, m),
          ],
        ),
      ),
    );
  }
}

class _WorldPainter extends CustomPainter {
  _WorldPainter(this.game) : super(repaint: game);
  final Game game;

  @override
  void paint(Canvas canvas, Size size) =>
      game.renderer.render(canvas, size, game.zone, game.state, game.skin, loaded: game.loaded);

  @override
  bool shouldRepaint(_WorldPainter old) => old.game != game;
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen(this.game, this.m);
  final Game game;
  final Metrics m;

  static const _tips = [
    'Belahan di tetes adalah bahan warnanya',
    'Tarik Balik mengembalikan sapuan terbaru',
    'Tekan ? kalau mentok',
    'Bintang ketiga untuk yang hemat cat',
  ];

  @override
  Widget build(BuildContext context) {
    // The colour Murk was given stays in the sky of the storybook.
    final sky = game.progress.sky == 0 ? const Color(0xff4a2c94) : colorOf(game.progress.sky).color;
    final h = m.fit(120, 38, 230);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(radius: 1.1, colors: [Color.lerp(sky, night, .25)!, night]),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            SizedBox(
              width: h * 1.3,
              height: h,
              child: Aura(
                game.skin.aura,
                child: Center(
                  child: ArtImage(game.art, game.skin.asset, width: h * .7, height: h),
                ),
              ),
            ),
            GoldText(
              game.loadError ? 'Gambar belum termuat' : 'Menyiapkan warna…',
              m.fit(18, 5.4, 28),
            ),
            if (game.loadError)
              PanelButton(
                'Coba lagi',
                primary: true,
                fontSize: m.fit(14, 4.5, 22),
                onTap: game.preload,
              )
            else
              Text(
                _tips[game.state.levelIndex % _tips.length],
                style: type(m.fit(12, 3.5, 17), color: muted),
              ),
          ],
        ),
      ),
    );
  }
}
