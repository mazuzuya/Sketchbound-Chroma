import 'dart:math' as math;
import 'dart:ui';

import 'colors.dart';

/// The tubes beside a page of the drawing book.
const tubes = [red, yellow, blue, white, black];

/// Marks from which a page counts, looks good and is perfect.
const passMark = 60, goodMark = 80, greatMark = 95;

const _corners = [
  // red, yellow and blue as bits: white, then each mix of the game.
  Color(0xfff7f3ea), Color(0xffe5383b), Color(0xffffc914), Color(0xffff8a1f), //
  Color(0xff2f8fef), Color(0xff8a4fd3), Color(0xff5dbb52), Color(0xff8a5a33),
];

/// The paint that [drops] of each tube make together. Unlike the bucket of the
/// stages, the amounts count: two yellow and one blue is a lighter green.
Color blend(List<int> drops) {
  final [r, y, b, w, k] = drops;
  const pale = Color(0xfff7f3ea), dark = Color(0xff2b2733);
  final most = math.max(r, math.max(y, b)), hue = r + y + b, all = hue + w + k;
  if (all == k) return dark;
  var red = 0.0, green = 0.0, blue = 0.0;
  if (most == 0) {
    (red, green, blue) = (pale.r, pale.g, pale.b);
  } else {
    final q = [r / most, y / most, b / most];
    for (final (i, c) in _corners.indexed) {
      var share = 1.0;
      for (var bit = 0; bit < 3; bit++) {
        share *= i >> bit & 1 == 1 ? q[bit] : 1 - q[bit];
      }
      red += c.r * share;
      green += c.g * share;
      blue += c.b * share;
    }
  }
  final hued = Color.from(alpha: 1, red: red, green: green, blue: blue);
  final light = hue == 0 ? hued : Color.lerp(hued, pale, math.pow(w / (hue + w), .8).toDouble())!;
  return Color.lerp(light, dark, math.pow(k / all, .8).toDouble())!;
}

/// Oklab, where distances are what the eye sees.
List<double> _eye(Color c) {
  double linear(double v) => v > .04045 ? math.pow((v + .055) / 1.055, 2.4).toDouble() : v / 12.92;
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final r = linear(c.r), g = linear(c.g), b = linear(c.b);
  final l = root(.4122214708 * r + .5363325363 * g + .0514459929 * b),
      m = root(.2119034982 * r + .6806995451 * g + .1073969566 * b),
      s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
  return [
    .2104542553 * l + .793617785 * m - .0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
    .0259040371 * l + .0782717662 * m - .808675766 * s,
  ];
}

double _apart(List<double> a, List<double> b) {
  var sum = 0.0;
  for (var i = 0; i < 3; i++) {
    sum += (a[i] - b[i]) * (a[i] - b[i]);
  }
  return math.sqrt(sum);
}

/// How alike two colours look, 0 to 100. Only equal ones reach 100.
int similarity(Color a, Color b) {
  final d = _apart(_eye(a), _eye(b));
  if (d < .002) return 100;
  return (100 * math.pow(math.max(0, 1 - d / .42), 1.35)).round().clamp(0, 99);
}

typedef _Mix = ({List<int> drops, Color color, List<double> eye});
final Map<int, List<_Mix>> _mixes = {};

/// Every different mix of at most [most] drops.
List<_Mix> _mixesOf(int most) => _mixes[most] ??= [
  for (var r = 0; r <= most; r++)
    for (var y = 0; y <= most - r; y++)
      for (var b = 0; b <= most - r - y; b++)
        for (var w = 0; w <= most - r - y - b; w++)
          for (var k = 0; k <= most - r - y - b - w; k++)
            if (r + y + b + w + k > 0 && [r, y, b, w, k].reduce((a, b) => a.gcd(b)) == 1)
              () {
                final drops = [r, y, b, w, k], color = blend(drops);
                return (drops: drops, color: color, eye: _eye(color));
              }(),
];

/// The mix closest to a colour of the picture, so that 100% is always possible.
List<int> recipeFor(Color wanted, int most) {
  final eye = _eye(wanted);
  double cost(_Mix m) =>
      _apart(m.eye, eye) +
      // Short mixes are easier to find, and black is rarely the first guess.
      m.drops.fold(0, (a, b) => a + b) * .006 +
      (m.drops[4] > 0 ? .04 : 0);
  return _mixesOf(most).reduce((a, b) => cost(b) < cost(a) ? b : a).drops;
}

/// One entry of assets/json/pages.json: the sketch that belongs to a stage.
class PageArt {
  PageArt.fromJson(Map<String, dynamic> json)
    : src = json['src'] as String,
      group = json['group'] as String,
      colors = [for (final c in json['colors'] as List) Color(int.parse('ff$c', radix: 16))];
  final String src;

  /// The thing in the stage that comes to life with this page.
  final String group;

  /// The colour of each area in the original picture.
  final List<Color> colors;
}

/// One page while it is being painted.
class Coloring {
  Coloring(this.art, {required int area, required this.mark, this.best = 0})
    : recipes = [for (final c in art.colors) recipeFor(c, dropsIn(area))],
      painted = List.filled(art.colors.length, null);

  /// Later areas ask for finer mixes.
  static int dropsIn(int area) => area < 2
      ? 3
      : area < 5
      ? 4
      : area < 8
      ? 5
      : 6;

  final PageArt art;

  /// The mark in the stage that waits for this page.
  final String mark;

  /// The best result so far, 0 when the page is new.
  final int best;
  final List<List<int>> recipes;
  late final List<Color> targets = [for (final r in recipes) blend(r)];

  /// The colour each area was painted with.
  final List<Color?> painted;

  /// Drops in the pot, oldest first.
  final List<int> pot = [];
  static const potSize = 8;

  /// The area whose colour is being mixed.
  int selected = 0;

  int get length => painted.length;
  List<int> get _drops => [for (final t in tubes) pot.where((d) => d == t).length];
  Color? get mixed => pot.isEmpty ? null : blend(_drops);

  /// How well the pot fits the selected area.
  int get match => mixed == null ? 0 : similarity(mixed!, targets[selected]);
  int matchOf(int area) => painted[area] == null ? 0 : similarity(painted[area]!, targets[area]);

  bool add(int tube) {
    if (pot.length >= potSize) return false;
    pot.add(tube);
    return true;
  }

  int get left => painted.where((c) => c == null).length;
  bool get complete => left == 0;
  int get score =>
      ([for (var i = 0; i < length; i++) matchOf(i)].reduce((a, b) => a + b) / length).floor();

  /// Fills an area and moves on to the next blank one, with a clean pot unless
  /// its paint fits there too.
  void fill(int area, Color color) {
    painted[area] = color;
    for (var i = 1; i < length; i++) {
      final next = (area + i) % length;
      if (painted[next] == null) {
        selected = next;
        if (match < 100) pot.clear();
        return;
      }
    }
  }

  /// The next step on the shortest way from the pot to the right mix.
  String get advice {
    final want = recipes[selected], have = _drops;
    String name(int i) => colorOf(tubes[i]).name.toLowerCase();
    if (match == 100) return 'Pas! Gosok gambarnya';
    final size = want.reduce((a, b) => a + b);
    List<int> gaps(int times) => [for (var i = 0; i < 5; i++) want[i] * times - have[i]];
    int steps(List<int> gaps) => gaps.fold(0, (sum, g) => sum + g.abs());
    final gap = [
      for (var times = 1; times * size <= potSize; times++) gaps(times),
    ].reduce((a, b) => steps(b) < steps(a) ? b : a);
    final most = gap.reduce(math.max), least = gap.reduce(math.min);
    if (pot.isEmpty) return 'Mulai dari ${name(gap.indexOf(most))}';
    return most > 0 && pot.length < potSize
        ? 'Tambah ${name(gap.indexOf(most))}'
        : 'Kurangi ${name(gap.indexOf(least))}';
  }
}

String verdict(int score) => score >= greatMark
    ? 'Sempurna!'
    : score >= goodMark
    ? 'Mirip banget!'
    : score >= passMark
    ? 'Lumayan mirip'
    : 'Belum mirip';

/// Coins for a page; a better try only earns the difference.
int pageCoins(int score) => score >= greatMark
    ? 50
    : score >= goodMark
    ? 30
    : score >= passMark
    ? 10
    : 0;
