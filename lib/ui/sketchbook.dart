import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/coloring.dart';
import '../game/colors.dart';
import '../game/fx.dart' show gold;
import '../game/game.dart';
import 'common.dart';

/// The drawing book: mix a colour, compare it with the example and rub it into
/// the sketch. Areas keep the paint inside their lines.
class Sketchbook extends StatefulWidget {
  const Sketchbook(this.game, this.m, {super.key});
  final Game game;
  final Metrics m;
  @override
  State<Sketchbook> createState() => _SketchbookState();
}

class _SketchbookState extends State<Sketchbook> {
  Game get game => widget.game;
  Metrics get m => widget.m;

  /// Kept here because the game lets go of it before this widget is gone.
  late final Coloring page = game.state.page!;
  late final _brush = _Brush(page);
  _Sheet? _sheet;
  bool _failed = false, _hint = false;

  /// Seconds on [uiClock] when the finished page was held up for judging.
  double? _judged;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final sheet = await _Sheet.load(page.art);
      if (!mounted) return sheet.dispose();
      setState(() => _sheet = _brush.sheet = sheet);
    } catch (e) {
      debugPrint('Halaman sketsa gagal dimuat: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _sheet?.dispose();
    super.dispose();
  }

  // --- What the fingers do ---

  void _pour(int tube) {
    if (_judged != null) return;
    if (!page.add(tube)) {
      return game.actions.deny('Mangkuk penuh · maksimal ${Coloring.potSize} tetes');
    }
    game.play('pour');
    setState(() {});
  }

  void _select(int area) {
    if (_judged != null) return;
    game.play('tick');
    setState(() => page.selected = area);
  }

  /// Another area under the finger: a tap picks it, a rub ignores it.
  int? _tapped;
  Offset _start = Offset.zero;

  void _down(Offset at) {
    final sheet = _sheet;
    if (sheet == null || _judged != null) return;
    final hit = sheet.areaAt(at, prefer: page.selected), color = page.mixed;
    _start = at;
    _tapped = hit == page.selected ? null : hit;
    if (color == null) {
      if (hit == page.selected) game.actions.deny('Campur warnanya dulu');
      return;
    }
    // Paint that suits a blank neighbour better was meant for it.
    if (_tapped case final other?
        when page.painted[other] == null && similarity(color, page.targets[other]) > page.match) {
      _select(other);
      _tapped = null;
    }
    if (page.painted[page.selected] == color) return;
    _brush.begin(page.selected, color, at);
    if (hit == page.selected) game.vibrate([8]);
    _filled();
  }

  void _move(Offset at) {
    if ((at - _start).distance > .03) _tapped = null;
    if (!_brush.rubbing) return;
    _brush.moveTo(at);
    _filled();
  }

  void _up() {
    _brush.lift();
    if (_tapped case final other?) _select(other);
    _tapped = null;
  }

  /// Once most of an area is covered the paint runs into the corners.
  void _filled() {
    final area = _brush.takeFull(uiClock.value);
    if (area == null) return;
    game
      ..play('paint')
      ..vibrate([22]);
    setState(() => page.fill(area.$1, area.$2));
  }

  void _judge() {
    if (!page.complete) return;
    game.play(page.score >= passMark ? 'win' : 'deny');
    setState(() => _judged = uiClock.value);
  }

  // --- What the eyes see ---

  @override
  Widget build(BuildContext context) {
    final wide = m.size.width > m.size.height * .82;
    return Padding(
      padding: EdgeInsets.all(m.short ? 8 : 12),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 980 : 620),
          child: Board(
            aura: _judged != null ? gold : const Color(0xffff9d5c),
            child: Padding(
              padding: EdgeInsets.all(m.short ? 10 : 14),
              child: wide
                  ? Row(
                      spacing: 14,
                      children: [
                        Expanded(flex: 11, child: Center(child: _paper())),
                        Expanded(flex: 10, child: _fit(_controls(header: true))),
                      ],
                    )
                  : Column(
                      spacing: 10,
                      children: [
                        _header(),
                        Expanded(child: Center(child: _paper())),
                        SizedBox(
                          height: math.min(m.size.height * .4, 300),
                          child: _fit(_controls()),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// The controls are laid out once at a comfortable size and scaled to fit.
  Widget _fit(Widget child) => FittedBox(child: SizedBox(width: 390, child: child));

  Widget _header() => SizedBox(
    height: m.fitHeight(64, 11, 104),
    child: Row(
      spacing: 12,
      children: [
        _example(),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'BUKU SKETSA',
                style: type(
                  11,
                  weight: FontWeight.w700,
                  color: muted,
                  height: 1.2,
                ).copyWith(letterSpacing: 2),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: GoldText(game.state.world.level.name, 24, lines: 1),
              ),
              if (!m.short)
                Text(
                  'Samakan warnanya dengan contoh',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(13, color: const Color(0xffeee3ff), height: 1.3),
                ),
            ],
          ),
        ),
        ToolButton(
          label: 'Tutup',
          glyph: Glyph.close,
          size: 44,
          inset: 12,
          fill: const [Color(0xffff6a7d), Color(0xff8a1636)],
          onTap: () => game.showScreen(null),
        ),
      ],
    ),
  );

  /// The finished picture, pinned beside the page.
  Widget _example() => AspectRatio(
    aspectRatio: 1,
    child: Transform.rotate(
      angle: -.05,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xfffdf7e8),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: gold, width: 2),
          boxShadow: const [
            BoxShadow(color: Color(0x80000000), blurRadius: 8, offset: Offset(0, 3)),
          ],
        ),
        child: Semantics(
          label: 'Contoh gambar',
          child: _sheet == null
              ? null
              : RepaintBoundary(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _ExamplePainter(_sheet!, page.targets),
                  ),
                ),
        ),
      ),
    ),
  );

  Widget _paper() => AspectRatio(
    aspectRatio: 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffffcf2), Color(0xfff3e6c8)],
        ),
        border: Border.all(color: const Color(0xffd9a441), width: 3),
        boxShadow: const [
          BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: _failed
            ? Center(child: PanelButton('Coba lagi', primary: true, fontSize: 16, onTap: _load))
            : _sheet == null
            ? null
            : Stack(
                fit: StackFit.expand,
                children: [
                  LayoutBuilder(
                    builder: (context, box) {
                      Offset on(PointerEvent e) => e.localPosition / box.maxWidth;
                      return Semantics(
                        label: 'Halaman sketsa',
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) => _down(on(e)),
                          onPointerMove: (e) => _move(on(e)),
                          onPointerUp: (_) => _up(),
                          onPointerCancel: (_) => _brush.lift(),
                          child: RepaintBoundary(
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _PagePainter(
                                _sheet!,
                                page,
                                _brush,
                                judging: _judged != null,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  if (_judged != null) IgnorePointer(child: _Stamp(page.score)),
                ],
              ),
      ),
    ),
  );

  Widget _controls({bool header = false}) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 11,
    children: [
      if (header) _header(),
      if (_judged != null)
        ..._result()
      else ...[
        _areas(),
        _mixer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (final t in tubes) _tube(t)],
        ),
        Row(
          spacing: 10,
          children: [
            if (page.best >= passMark)
              Expanded(
                flex: 2,
                child: PanelButton(
                  'Lewati · ${page.best}%',
                  expand: true,
                  fontSize: 15,
                  padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                  onTap: () => game.finishPage(skip: true),
                ),
              ),
            Expanded(
              flex: 3,
              child: PanelButton(
                page.complete ? 'Selesai!' : 'Warnai ${page.left} bagian lagi',
                primary: page.complete,
                expand: true,
                fontSize: 18,
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
                onTap: _judge,
              ),
            ),
          ],
        ),
      ],
    ],
  );

  /// One bead per area: the example on the left half, the paint on the right.
  Widget _areas() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    spacing: 10,
    children: [
      for (var i = 0; i < page.length; i++)
        Press(
          label: 'Bagian ${i + 1}',
          quick: true,
          onTap: () => _select(i),
          child: SizedBox(
            width: 46,
            child: Column(
              children: [
                SizedBox.square(
                  dimension: 38,
                  child: CustomPaint(
                    painter: _HalvesPainter(
                      page.targets[i],
                      page.painted[i],
                      selected: i == page.selected,
                    ),
                  ),
                ),
                Text(
                  page.painted[i] == null ? '·' : '${page.matchOf(i)}%',
                  style: type(
                    12,
                    weight: FontWeight.w800,
                    height: 1.3,
                    color: _tone(page.matchOf(i)),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  static Color _tone(int match) => match >= greatMark
      ? const Color(0xff7dffa0)
      : match >= goodMark
      ? gold
      : match >= passMark
      ? const Color(0xffffb067)
      : const Color(0xffff8a98);

  Widget _mixer() => Glass(
    radius: 18,
    rim: 1.2,
    fill: const [Color(0xff2f1c66), Color(0xff180d38)],
    rimColors: const [Color(0x99ffe19a), Color(0x40ffe19a)],
    padding: const EdgeInsets.all(10),
    child: Row(
      spacing: 12,
      children: [
        Semantics(
          label: 'Kemiripan ${page.match} persen',
          child: SizedBox.square(
            dimension: 104,
            child: TweenAnimationBuilder(
              tween: Tween(end: page.match / 100),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut,
              builder: (context, value, _) => CustomPaint(
                painter: _HalvesPainter(
                  page.targets[page.selected],
                  page.mixed,
                  gauge: value,
                  tone: _tone(page.match),
                ),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xd9180d38),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${(value * 100).round()}%',
                      style: type(
                        17,
                        weight: FontWeight.w800,
                        height: 1.25,
                        color: _tone(page.match),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              SizedBox(
                height: 24,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _hint || page.match == 100
                        ? page.advice
                        : page.pot.isEmpty
                        ? 'Tuang cat ke mangkuk'
                        : 'Kiri contoh · kanan punyamu',
                    style: type(15, weight: FontWeight.w700, height: 1.3, color: cream),
                  ),
                ),
              ),
              Row(
                spacing: 4,
                children: [
                  for (var i = 0; i < Coloring.potSize; i++)
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: .8,
                        child: i < page.pot.length
                            ? DropIcon(game.art, page.pot[i])
                            : const Center(
                                child: SizedBox.square(
                                  dimension: 7,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Color(0x40ffffff),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
              Row(
                spacing: 7,
                children: [
                  _small('Ambil 1', () {
                    if (page.pot.isNotEmpty) page.pot.removeLast();
                  }),
                  _small('Kosongkan', page.pot.clear),
                  _small(_hint ? 'Petunjuk ✓' : 'Petunjuk', () => _hint = !_hint),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _small(String text, VoidCallback change) => Expanded(
    child: Press(
      label: text,
      quick: true,
      onTap: () {
        game.play('tick');
        setState(change);
      },
      child: Glass(
        radius: 10,
        rim: 1,
        fill: const [Color(0xff4d3396), Color(0xff2a1862)],
        rimColors: const [Color(0x80ffe19a), Color(0x40ffe19a)],
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            style: type(13, weight: FontWeight.w700, height: 1.2, color: cream),
          ),
        ),
      ),
    ),
  );

  Widget _tube(int tube) {
    final pigment = colorOf(tube);
    return Press(
      label: 'Tambah ${pigment.name.toLowerCase()}',
      quick: true,
      onTap: () => _pour(tube),
      child: SizedBox(
        width: 68,
        height: 62,
        child: Glass(
          radius: 16,
          rim: 1.8,
          fill: [pigment.color.withValues(alpha: .6), const Color(0xff1a0f3a)],
          padding: const EdgeInsets.all(7),
          child: DropIcon(game.art, tube),
        ),
      ),
    );
  }

  List<Widget> _result() {
    final score = page.score,
        good = score >= passMark,
        coins = game.state.page == null ? 0 : game.pageReward;
    void again() => setState(() {
      _judged = null;
      // Continue with the area that is furthest off.
      final marks = [for (var i = 0; i < page.length; i++) page.matchOf(i)];
      page.selected = marks.indexOf(marks.reduce(math.min));
    });
    return [
      _areas(),
      GoldText(verdict(score), 32, lines: 1),
      Text(
        good
            ? score == 100
                  ? 'Persis seperti contohnya.'
                  : 'Kemiripan $score%. Bisa diperbaiki kalau mau.'
            : 'Kemiripan $score%, butuh $passMark%. Perbaiki bagian yang merah.',
        textAlign: TextAlign.center,
        style: type(15, height: 1.3, color: const Color(0xffeee3ff)),
      ),
      if (coins > 0)
        Glass(
          radius: 20,
          rim: 1.2,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              ArtImage(game.art, 'UI_COIN', width: 24, height: 24),
              Text(
                '+$coins',
                style: type(17, weight: FontWeight.w800, height: 1.2, color: cream),
              ),
            ],
          ),
        ),
      Row(
        spacing: 10,
        children: [
          if (score < 100)
            Expanded(
              flex: 2,
              child: PanelButton(
                'Perbaiki',
                expand: true,
                primary: !good,
                fontSize: 18,
                onTap: again,
              ),
            ),
          if (good)
            Expanded(
              flex: 3,
              child: PanelButton(
                'Hidupkan!',
                expand: true,
                primary: true,
                fontSize: 20,
                onTap: game.finishPage,
              ),
            ),
        ],
      ),
    ];
  }
}

/// The decoded page: shading with lines first, then one mask per area.
class _Sheet {
  _Sheet._(this.image, this.tile, this._areas);
  final ui.Image image;
  final double tile;

  /// Area number per cell of a [grid] by [grid] raster, -1 outside.
  final Int8List _areas;
  static const grid = 100;

  static Future<_Sheet> load(PageArt art) async {
    final codec = await ui.instantiateImageCodecFromBuffer(await rootBundle.loadBuffer(art.src));
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = (await image.toByteData())!, tile = image.width ~/ 4;
    final areas = Int8List(grid * grid);
    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < grid; x++) {
        var most = 110;
        areas[y * grid + x] = -1;
        for (var i = 0; i < art.colors.length; i++) {
          final px = (i + 1) % 4 * tile + (x + .5) * tile ~/ grid;
          final py = (i + 1) ~/ 4 * tile + (y + .5) * tile ~/ grid;
          final alpha = data.getUint8((py * image.width + px) * 4 + 3);
          if (alpha <= most) continue;
          most = alpha;
          areas[y * grid + x] = i;
        }
      }
    }
    return _Sheet._(image, tile.toDouble(), areas);
  }

  void dispose() => image.dispose();

  int cell(int x, int y) => x < 0 || y < 0 || x >= grid || y >= grid ? -1 : _areas[y * grid + x];
  int sizeOf(int area) => _areas.where((a) => a == area).length;

  /// The area under a finger; near misses count as well, and most of all for
  /// the one that is being painted.
  int? areaAt(Offset at, {required int prefer}) {
    final x = (at.dx * grid).floor(), y = (at.dy * grid).floor();
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        if (cell(x + dx, y + dy) == prefer) return prefer;
      }
    }
    for (var r = 0; r <= 4; r++) {
      for (var dy = -r; dy <= r; dy++) {
        for (var dx = -r; dx <= r; dx++) {
          if (math.max(dx.abs(), dy.abs()) == r && cell(x + dx, y + dy) >= 0) {
            return cell(x + dx, y + dy);
          }
        }
      }
    }
    return null;
  }

  /// Tile 0 is the drawing, tile i + 1 the mask of area i.
  void draw(Canvas canvas, Size size, int index, Paint paint) => canvas.drawImageRect(
    image,
    Rect.fromLTWH(index % 4 * tile, index ~/ 4 * tile, tile, tile),
    Offset.zero & size,
    paint..filterQuality = FilterQuality.medium,
  );

  void tint(Canvas canvas, Size size, int area, Color color) =>
      draw(canvas, size, area + 1, Paint()..colorFilter = ColorFilter.mode(color, BlendMode.srcIn));
}

/// Paint that is still being rubbed into one area.
class _Wet {
  _Wet(this.color, this.size);
  final Color color;
  final int size;
  final List<List<Offset>> lines = [];
  final Set<int> covered = {};
}

class _Brush {
  _Brush(this.page);
  final Coloring page;
  _Sheet? sheet;

  /// Everything is measured in parts of the page's width.
  static const radius = .062;

  /// Unfinished areas keep their strokes while others are painted.
  final Map<int, _Wet> wet = {};
  int _area = 0;
  bool rubbing = false;

  /// The last full area floods from where the finger was.
  ({int area, Color color, Color? under, Offset from, double at})? flood;

  void begin(int area, Color color, Offset at) {
    _area = area;
    if (wet[area]?.color != color) wet[area] = _Wet(color, sheet!.sizeOf(area));
    wet[area]!.lines.add([at]);
    rubbing = true;
    _cover(at);
  }

  void moveTo(Offset at) {
    final line = wet[_area]!.lines.last, last = line.last;
    final steps = ((at - last).distance / (radius * .6)).ceil();
    if (steps == 0) return;
    line.add(at);
    for (var i = 1; i <= steps; i++) {
      _cover(Offset.lerp(last, at, i / steps)!);
    }
  }

  void _cover(Offset at) {
    const g = _Sheet.grid, r = radius * g;
    final cx = at.dx * g, cy = at.dy * g, covered = wet[_area]!.covered;
    for (var y = (cy - r).floor(); y <= cy + r; y++) {
      for (var x = (cx - r).floor(); x <= cx + r; x++) {
        final dx = x + .5 - cx, dy = y + .5 - cy;
        if (dx * dx + dy * dy <= r * r && sheet!.cell(x, y) == _area) covered.add(y * g + x);
      }
    }
  }

  void lift() => rubbing = false;

  (int, Color)? takeFull(double now) {
    final paint = wet[_area]!;
    if (paint.covered.length < paint.size * .7) return null;
    flood = (
      area: _area,
      color: paint.color,
      under: page.painted[_area],
      from: paint.lines.last.last,
      at: now,
    );
    wet.remove(_area);
    rubbing = false;
    return (_area, paint.color);
  }
}

class _PagePainter extends CustomPainter {
  _PagePainter(this.sheet, this.page, this.brush, {required this.judging})
    : super(repaint: uiClock);
  final _Sheet sheet;
  final Coloring page;
  final _Brush brush;
  final bool judging;

  @override
  void paint(Canvas canvas, Size size) {
    final now = uiClock.value, flood = brush.flood;
    final spread = flood == null ? 1.0 : ((now - flood.at) / .45).clamp(0.0, 1.0);
    for (var i = 0; i < page.length; i++) {
      final flooding = flood != null && spread < 1 && flood.area == i;
      final color = flooding ? flood.under : page.painted[i];
      sheet.tint(canvas, size, i, color ?? const Color(0xfffffef9));
      if (flooding) {
        _inside(canvas, size, i, () {
          canvas.drawCircle(
            flood.from * size.width,
            Curves.easeOut.transform(spread) * size.width * 1.2 + size.width * .06,
            Paint()..color = flood.color,
          );
        });
      }
      if (brush.wet[i] case final wet?) {
        final paint = Paint()
          ..color = wet.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = _Brush.radius * 2 * size.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        _inside(canvas, size, i, () {
          for (final line in wet.lines) {
            final at = line.first * size.width;
            final path = Path()..moveTo(at.dx, at.dy);
            for (final p in line.skip(1)) {
              path.lineTo(p.dx * size.width, p.dy * size.width);
            }
            if (line.length == 1) path.lineTo(at.dx + .1, at.dy);
            canvas.drawPath(path, paint);
          }
        });
      }
      // The area to paint now breathes in its own colour.
      if (!judging && i == page.selected && page.painted[i] == null) {
        sheet.tint(
          canvas,
          size,
          i,
          page.targets[i].withValues(alpha: .3 + .18 * math.sin(now * 4)),
        );
      }
    }
    sheet.draw(canvas, size, 0, Paint());
    if (flood != null && spread < 1) {
      final at = flood.from * size.width, r = size.width * (.05 + spread * .3);
      canvas.drawCircle(
        at,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5 * (1 - spread) + 1
          ..color = Colors.white.withValues(alpha: 1 - spread),
      );
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6 + flood.at;
        canvas.drawCircle(
          at + Offset(math.cos(a), math.sin(a)) * r * (1 + i % 3 * .25),
          size.width * .012 * (1 - spread) + 1,
          Paint()..color = (i.isEven ? flood.color : gold).withValues(alpha: 1 - spread * .8),
        );
      }
    }
  }

  /// Draws only within the lines of one area.
  void _inside(Canvas canvas, Size size, int area, VoidCallback draw) {
    canvas.saveLayer(Offset.zero & size, Paint());
    draw();
    sheet.draw(canvas, size, area + 1, Paint()..blendMode = BlendMode.dstIn);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PagePainter old) => true;
}

class _ExamplePainter extends CustomPainter {
  _ExamplePainter(this.sheet, this.colors);
  final _Sheet sheet;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (i, c) in colors.indexed) {
      sheet.tint(canvas, size, i, c);
    }
    sheet.draw(canvas, size, 0, Paint());
  }

  @override
  bool shouldRepaint(_ExamplePainter old) => old.sheet != sheet;
}

/// A bead split down the middle: the wanted colour left, the paint right.
class _HalvesPainter extends CustomPainter {
  _HalvesPainter(this.left, this.right, {this.selected = false, this.gauge, this.tone});
  final Color left;
  final Color? right, tone;
  final bool selected;
  final double? gauge;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    final inner = r - (gauge == null ? 4 : 10);
    final body = Rect.fromCircle(center: c, radius: inner);
    if (selected) {
      canvas.drawCircle(c, r + 2, Paint()..color = gold.withValues(alpha: .45));
    }
    canvas
      ..drawArc(body, math.pi / 2, math.pi, true, Paint()..color = left)
      ..drawArc(
        body,
        -math.pi / 2,
        math.pi,
        true,
        Paint()..color = right ?? const Color(0x33ffffff),
      )
      ..drawCircle(
        c,
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 3 : 2
          ..color = selected ? gold : const Color(0xccffe19a),
      )
      ..drawOval(
        Rect.fromCenter(
          center: c - Offset(0, inner * .58),
          width: inner * 1.1,
          height: inner * .42,
        ),
        Paint()..color = const Color(0x40ffffff),
      );
    if (gauge case final value?) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round;
      final track = Rect.fromCircle(center: c, radius: r - 3.5);
      canvas.drawArc(track, 0, math.pi * 2, false, ring..color = const Color(0x33ffffff));
      if (value > 0) {
        canvas.drawArc(track, -math.pi / 2, math.pi * 2 * value, false, ring..color = tone ?? gold);
      }
    }
  }

  @override
  bool shouldRepaint(_HalvesPainter old) =>
      old.left != left || old.right != right || old.selected != selected || old.gauge != gauge;
}

/// The likeness is stamped onto the finished page.
class _Stamp extends StatelessWidget {
  const _Stamp(this.score);
  final int score;

  @override
  Widget build(BuildContext context) {
    final good = score >= passMark;
    return LayoutBuilder(
      builder: (context, box) {
        final d = box.maxWidth * .36;
        return TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 900),
          builder: (context, t, _) {
            final land = Curves.easeOutBack.transform((t / .45).clamp(0, 1));
            return Align(
              alignment: const Alignment(.92, -.92),
              child: Opacity(
                opacity: (t * 5).clamp(0, 1),
                child: Transform.rotate(
                  angle: .16,
                  child: Transform.scale(
                    scale: 2.2 - 1.2 * land,
                    child: SizedBox.square(
                      dimension: d,
                      child: Aura(
                        good ? gold : const Color(0xffff5a72),
                        strength: .8,
                        child: Padding(
                          padding: EdgeInsets.all(d * .1),
                          child: Glass(
                            oval: true,
                            rim: 3,
                            fill: good
                                ? const [Color(0xff6a45c4), Color(0xff2a1660)]
                                : const [Color(0xffb8324d), Color(0xff5c1029)],
                            child: Center(
                              child: GoldText('${(score * t).round()}%', d * .25, lines: 1),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
