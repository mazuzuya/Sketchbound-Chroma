import 'dart:collection';
import 'dart:math' as math;

import 'colors.dart';
import 'levels.dart';
import 'state.dart';

enum Act { pour, paint, undo, spill, walk, steal, roll, wave, win }

/// One step of a solution. [value] is the colour, mark index or zone.
typedef Step = ({Act act, int value});

const _colors = [red, yellow, blue, white, black, clear];

class _Node {
  _Node(
    this.masks,
    this.cracked,
    this.palette,
    this.history,
    this.zone,
    this.mask,
    this.charges,
    this.secret,
    this.crossed,
    this.took, [
    this.parent,
    this.step,
  ]);
  final List<int> masks;
  final int cracked;
  final List<int> palette; // -2 not fetched, -1 endless
  final List<List<int>> history; // stroke, then (mark, previous) pairs
  final int zone, mask, charges;
  final bool secret, crossed, took;
  final _Node? parent;
  final Step? step;
  int drops = 0, steps = 0;

  String get key => '$masks$cracked$palette$history$zone,$mask,$charges,$secret$crossed$took';
}

/// Works out stages the way a player does: which strokes, in which order.
/// Positions are reduced to zones, the stretches between obstacles.
class Solver {
  Solver(this.level) {
    for (final g in level.groups) {
      final from = _required.length;
      for (final m in g.marks) {
        _groupOf.add(g);
        _markX.add(m[0].toDouble());
        _required.add(m.length > 2 ? m[2].toInt() : g.color);
      }
      _range[g.id] = (from, _required.length);
    }
    final cuts = <(double, double, Group?)>[
      if (!level.solid) (4, 7.4, level.crossing),
      for (final g in level.gates) (g.gateX - .25, g.gateX + .25, g),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    var from = -.1;
    for (final (a, b, g) in cuts) {
      zones.add((from, a));
      _between.add(g);
      from = b;
    }
    zones.add((from, 10.7));
  }

  final Level level;

  /// The last search ran out of patience instead of possibilities.
  bool gaveUp = false;
  final List<(double, double)> zones = [];
  final List<Group?> _between = [];
  final List<Group> _groupOf = [];
  final List<double> _markX = [];
  final List<int> _required = [];
  final Map<String, (int, int)> _range = {};

  int zoneAt(double x) {
    for (var i = 0; i < zones.length; i++) {
      if (x <= zones[i].$2) return i;
    }
    return zones.length - 1;
  }

  bool _right(_Node n, int i) => n.cracked >> i & 1 == 1 || satisfies(n.masks[i], _required[i]);

  bool _done(_Node n, Group g) {
    final (a, b) = _range[g.id]!;
    for (var i = a; i < b; i++) {
      if (!_right(n, i)) return false;
    }
    return b > a;
  }

  bool _doneId(_Node n, String id) => _done(n, level.groups.firstWhere((g) => g.id == id));

  bool _dry(_Node n) {
    final g = level.crossing;
    if (g == null || g.kind != 'canal') return false;
    final (a, b) = _range[g.id]!;
    for (var i = a; i < b; i++) {
      if (n.masks[i] != 0) return false;
    }
    return true;
  }

  bool _open(_Node n, int cut) {
    final g = _between[cut];
    if (g == null) return false;
    return _done(n, g) || (g.role == Role.cross && n.crossed && _dry(n));
  }

  bool _canPaint(_Node n, int i) {
    final g = _groupOf[i];
    if (g.remote || g.nest || (g.needs != null && !_doneId(n, g.needs!))) return false;
    final (a, b) = zones[n.zone];
    if (g.painting != null) return g.painting!.dx >= a && g.painting!.dx <= b;
    final x = _markX[i];
    final away = math.max(0, math.max(a + .15 - x, x - (b - .15)));
    return away <= (g.reach ?? 3.6) - .2;
  }

  /// Whether a stroke brings mark [i] closer to its colour.
  bool _helps(_Node n, int i, int stroke) {
    if (_right(n, i)) return false;
    final want = _required[i], next = paintOver(n.masks[i], stroke);
    if (want == anyColor) return next != 0;
    if (next == n.masks[i]) return false;
    return want == 0 || want == black ? next == want : next < black && next & ~want == 0;
  }

  bool _useful(int mask) => _required.any(
    (want) =>
        want == anyColor && mask != 0 ||
        (want == 0
            ? mask == clear
            : want == black
            ? mask == black
            : mask & ~want == 0),
  );

  /// Fetches paint, pickups and the star that the zone offers for free.
  _Node _settle(_Node n) {
    final (a, b) = zones[n.zone];
    bool here(double x) => x >= a - .3 && x <= b + .3;
    var palette = n.palette, secret = n.secret, took = n.took;
    for (final p in level.paints) {
      final c = _colors.indexOf(p.color);
      if (palette[c] == -2 && here(p.x)) {
        palette = [...palette]..[c] = level.palette[p.color] ?? 0;
      }
    }
    final pickup = level.pickup;
    if (pickup != null && !took && here(pickup.x)) {
      final c = _colors.indexOf(pickup.color);
      palette = [...palette]..[c] = math.max(0, palette[c]) + 1;
      took = true;
    }
    final crossed = n.crossed || a >= 7.3 || b > 9;
    if (!secret) {
      // The canal bed is open ground between the islands once it is drained.
      final at = level.secret.dx;
      secret = switch (level.secretWhen) {
        '' => here(at),
        'dry' => crossed && _dry(n),
        final id => here(at) && _doneId(n, id),
      };
    }
    return _Node(
        n.masks,
        n.cracked,
        palette,
        n.history,
        n.zone,
        n.mask,
        n.charges,
        secret,
        crossed,
        took,
        n.parent,
        n.step,
      )
      ..drops = n.drops
      ..steps = n.steps;
  }

  int _crack(List<int> masks, int cracked) {
    for (var i = 0; i < masks.length; i++) {
      if (_groupOf[i].seal && satisfies(masks[i], _required[i])) cracked |= 1 << i;
    }
    return cracked;
  }

  bool _won(_Node n) =>
      n.zone == zoneAt(level.chest.dx) &&
      level.groups.every((g) => (g.role != Role.goal && g.role != Role.keep) || _done(n, g));

  Iterable<_Node> _next(_Node n) sync* {
    _Node make(
      Step step, {
      List<int>? masks,
      List<int>? palette,
      List<List<int>>? history,
      int? zone,
      int? mask,
      int? charges,
      int drops = 0,
    }) => _settle(
      _Node(
          masks ?? n.masks,
          masks == null ? n.cracked : _crack(masks, n.cracked),
          palette ?? n.palette,
          history ?? n.history,
          zone ?? n.zone,
          mask ?? n.mask,
          charges ?? n.charges,
          n.secret,
          n.crossed,
          n.took,
          n,
          step,
        )
        ..drops = n.drops + drops
        ..steps = n.steps + 1,
    );

    for (final z in [n.zone - 1, n.zone + 1]) {
      if (z >= 0 && z < zones.length && _open(n, math.min(z, n.zone))) {
        yield make((act: Act.walk, value: z), zone: z);
      }
    }
    final holes = [
      for (var i = 0; i < n.masks.length; i++)
        if (_groupOf[i].kind == 'hole' && n.masks[i] == black) i,
    ];
    if (holes.length == 2) {
      final a = zoneAt(_markX[holes[0]]), b = zoneAt(_markX[holes[1]]);
      if (a != b && (n.zone == a || n.zone == b)) {
        final z = n.zone == a ? b : a;
        yield make((act: Act.walk, value: z), zone: z);
      }
    }
    if (n.charges < 3) {
      for (final (c, color) in _colors.indexed) {
        if (n.palette[c] == 0 || n.palette[c] == -2) continue;
        final mixed = mix(n.mask, color);
        if (!_useful(mixed)) continue;
        yield make(
          (act: Act.pour, value: color),
          mask: mixed,
          charges: n.charges + 1,
          drops: 1,
          palette: n.palette[c] < 0 ? null : ([...n.palette]..[c] -= 1),
        );
      }
    }
    if (n.charges > 0) {
      final left = n.charges - 1, rest = left == 0 ? 0 : n.mask;
      for (var i = 0; i < n.masks.length; i++) {
        final g = _groupOf[i];
        if (g.nest) {
          // The gull carries off a stroke it likes.
          if (n.crossed && n.mask == _required[i] && !_right(n, i)) {
            yield make(
              (act: Act.steal, value: i),
              masks: [...n.masks]..[i] = n.mask,
              charges: left,
              mask: rest,
            );
          }
          continue;
        }
        if (!_canPaint(n, i)) continue;
        final touched = [i];
        if (g.stamps != null) {
          final (a, b) = _range[g.stamps]!;
          touched.addAll([for (var k = a; k < b; k++) k]);
        }
        if (!touched.any((k) => _helps(n, k, n.mask))) continue;
        final masks = [...n.masks];
        final entry = [n.mask];
        for (final k in touched) {
          entry.addAll([k, masks[k]]);
          masks[k] = paintOver(masks[k], n.mask);
        }
        yield make(
          (act: Act.paint, value: i),
          masks: masks,
          history: [...n.history, entry],
          charges: left,
          mask: rest,
        );
      }
      yield make((act: Act.spill, value: 0), charges: 0, mask: 0);
    }
    if (n.history.isNotEmpty) {
      final last = n.history.last;
      final masks = [...n.masks];
      for (var k = 1; k < last.length; k += 2) {
        masks[last[k]] = last[k + 1];
      }
      final full = n.charges == 3;
      yield make(
        (act: Act.undo, value: 0),
        masks: masks,
        history: n.history.sublist(0, n.history.length - 1),
        mask: full ? n.mask : mix(n.mask, last[0]),
        charges: full ? 3 : n.charges + 1,
      );
    }
    for (final g in level.groups) {
      final (a, b) = _range[g.id]!;
      if (g.track) {
        final wet = [
          for (var i = a; i < b; i++)
            if (n.masks[i] != 0) n.masks[i],
        ];
        if (wet.isNotEmpty && !_done(n, g)) {
          final masks = [...n.masks];
          for (var i = a; i < b; i++) {
            masks[i] = paintOver(masks[i], wet.first);
          }
          yield make((act: Act.roll, value: a), masks: masks);
        }
      }
      if (g.weak && !_done(n, g)) {
        final before = level.gates.where((o) => o.gateX < g.gateX);
        if (before.every((o) => _done(n, o))) {
          final masks = [...n.masks];
          for (var i = 0; i < masks.length; i++) {
            if (i >= a && i < b || _markX[i] < g.gateX) masks[i] = 0;
          }
          yield make((act: Act.wave, value: a), masks: masks);
        }
      }
    }
  }

  _Node get _start => _Node(
    [for (final (i, g) in _groupOf.indexed) i < 0 ? 0 : g.start],
    0,
    [for (final _ in _colors) -2],
    [],
    zoneAt(level.start.dx),
    0,
    0,
    false,
    false,
    false,
  );

  /// Fewest drops from the start, with the hidden star when [withSecret].
  ({int drops, List<Step> steps})? best({bool withSecret = true}) =>
      _search(_start, thrifty: true, withSecret: withSecret);

  /// Shortest way to finish from the current situation.
  List<Step>? fromHere(Attempt s) {
    final w = s.world;
    var cracked = 0;
    for (final (i, m) in w.marks.indexed) {
      if (m.cracked) cracked |= 1 << i;
    }
    final node = _Node(
      [for (final m in w.marks) m.mask],
      cracked,
      [for (final c in _colors) s.palette[c] ?? -2],
      [
        for (final h in s.history)
          [
            h.mask,
            for (final e in h.previous.entries) ...[w.marks.indexOf(e.key), e.value],
          ],
      ],
      zoneAt(w.player.x),
      s.bucket.mask,
      s.bucket.charges,
      s.secretTaken,
      s.crossed,
      s.pickupTaken,
    );
    return _search(node, thrifty: false, withSecret: false, limit: 60000)?.steps;
  }

  ({int drops, List<Step> steps})? _search(
    _Node start, {
    required bool thrifty,
    required bool withSecret,
    int limit = 400000,
  }) {
    gaveUp = false;
    final queue = SplayTreeMap<int, Queue<_Node>>();
    int cost(_Node n) => thrifty ? n.drops * 1000 + n.steps : n.steps;
    void push(_Node n) => (queue[cost(n)] ??= Queue()).add(n);
    final seen = <String>{};
    push(_settle(start));
    while (queue.isNotEmpty && seen.length < limit) {
      final at = queue.firstKey()!;
      final n = queue[at]!.removeFirst();
      if (queue[at]!.isEmpty) queue.remove(at);
      if (!seen.add(n.key)) continue;
      if (_won(n) && (n.secret || !withSecret)) {
        final steps = <Step>[(act: Act.win, value: 0)];
        for (_Node? k = n; k?.step != null; k = k.parent) {
          steps.add(k!.step!);
        }
        return (drops: n.drops, steps: steps.reversed.toList());
      }
      if (n.history.length > n.masks.length + 3) continue;
      for (final next in _next(n)) {
        if (!seen.contains(next.key)) push(next);
      }
    }
    gaveUp = queue.isNotEmpty;
    return null;
  }

  /// The step in the player's words.
  String describe(Step step) {
    final v = step.value;
    switch (step.act) {
      case Act.pour:
        return 'Tuang ${colorOf(v).name.toLowerCase()} ke ember';
      case Act.paint:
        final g = _groupOf[v];
        if (g.kind == 'hole') return 'Sapu lubang ke-${v - _range[g.id]!.$1 + 1} dari kiri';
        final where = g.painting != null ? 'Di dalam lukisan, sapu' : 'Sapu';
        return '$where ${g.look.label}';
      case Act.undo:
        return 'Tarik Balik satu sapuan';
      case Act.spill:
        return 'Tahan ember untuk mengosongkannya';
      case Act.walk:
        return v == zones.length - 1 ? 'Jalan ke sisi peti' : 'Jalan ke bagian berikutnya';
      case Act.steal:
        return 'Tunggu camar mencuri satu sapuan';
      case Act.roll:
        return 'Tunggu Rol Liar meratakan warnanya';
      case Act.wave:
        return 'Tunggu arus membilas dindingnya';
      case Act.win:
        return 'Dekati peti, lalu lompat';
    }
  }
}
