import 'dart:math' as math;
import 'dart:ui';

import 'colors.dart';
import 'fx.dart';
import 'levels.dart';
import 'state.dart';
import 'world.dart' show canStand;

double distance(double ax, double ay, double bx, double by) {
  final dx = ax - bx, dy = (ay - by) * .7;
  return math.sqrt(dx * dx + dy * dy);
}

/// How long the winning scene plays before the result opens.
const winShow = 1.8;

String capital(String text) => text[0].toUpperCase() + text.substring(1);

/// What the rules need from the outside world.
abstract interface class GameHost {
  Settings get settings;
  Progress get progress;
  void play(String sound);
  void vibrate(List<int> pattern);
  void save();
  void showScreen(GameScreen? screen);

  /// Opens the drawing book for the stroke on [mark].
  void openPage(Mark mark);
}

/// The player's verbs, applied to one attempt.
class GameActions {
  GameActions(this.s, this.host);
  final Attempt s;
  final GameHost host;

  Player get _p => s.world.player;

  void animate(String anim, [double lock = .55]) {
    _p
      ..anim = anim
      ..animTime = 0
      ..animDuration = lock
      ..lock = lock;
  }

  void toast(String message) {
    s.toast = message;
    s.toastTime = 2.4;
  }

  void effect(String key, double x, double y, [double size = 1]) {
    s.effects.add(Effect(key, x, y, size));
    _light(key, _spot(x, y), size);
  }

  /// Stage position of a point; marks in a painting are spread out there.
  Offset _spot(double x, double y) {
    final inside = s.inside;
    if (inside == null) return worldPoint(x, y);
    final own = s.world.marksOf(inside).toList();
    final i = own.indexWhere((m) => m.x == x && m.y == y);
    return i < 0 ? const Offset(425, 420) : paintingSpot(i, own.length);
  }

  /// The light show that goes with each effect sheet.
  void _light(String key, Offset at, double size) {
    final fx = s.fx;
    switch (key) {
      case 'FX_COLLECT':
        fx
          ..rise(at, const [gold, Color(0xffffffff)], count: 16)
          ..ring(at, gold, radius: 70 * size);
      case 'FX_LAND':
        fx
          ..ring(at, const Color(0xb3fff2d8), radius: 38, life: .35)
          ..burst(
            at,
            const [Color(0x99fff2d8)],
            count: 6,
            speed: 60,
            size: 13,
            lift: 10,
            gravity: 40,
          );
      case 'FX_HIT':
        fx
          ..burst(
            at,
            const [Color(0xffffffff), gold],
            count: 14,
            speed: 260,
            size: 19,
            shape: Shape.spark,
            gravity: 0,
          )
          ..ring(at, const Color(0xffffffff), radius: 60, life: .3)
          ..punch = .6;
      case 'FX_PORTAL':
        const ink = [Color(0xffa77bff), Color(0xff5a3bd6), Color(0xffffffff)];
        fx
          ..burst(at, ink, count: 26, speed: 200, size: 17, gravity: -80)
          ..ring(at, ink.first, radius: 110)
          ..light(ink[1], .4);
      case 'FX_RINSE':
        fx.burst(
          at,
          const [Color(0xffffffff), Color(0xff8fe9ff)],
          count: 14,
          size: 13,
          shape: Shape.dot,
        );
      case 'FX_ERASE':
        fx.burst(
          at,
          const [Color(0xb36b6470), Color(0xb3a29aa8)],
          count: 14,
          speed: 90,
          size: 22,
          gravity: -30,
        );
      case 'FX_SEAL':
        fx
          ..burst(
            at,
            const [gold, Color(0xffffffff)],
            count: 26,
            speed: 300,
            size: 20,
            shape: Shape.spark,
          )
          ..beam(at, gold)
          ..ring(at, gold, radius: 150)
          ..light(gold, .35)
          ..punch = 1;
    }
  }

  static List<Color> _inks(int mask) => [
    for (final c in partsOf(mask)) colorOf(c).color,
    colorOf(mask).color,
  ];

  void deny(String message) {
    s.fx.banner = null;
    s.shake = .2;
    host.play('deny');
    host.vibrate([30]);
    toast(message);
  }

  void pour(int mask) {
    if (s.won || s.lost) return;
    if (s.bucket.charges == 3) return deny('Ember penuh · maksimal 3 sapuan');
    final left = s.palette[mask];
    if (left == null) {
      return deny(
        s.world.paints.any((p) => p.color == mask)
            ? 'Ambil ${colorOf(mask).name.toLowerCase()} dari ember dulu'
            : 'Kamu belum punya warna ${colorOf(mask).name.toLowerCase()}',
      );
    }
    if (left == 0) return deny('Tetes habis · gunakan Tarik Balik');
    if (!addDrop(s.bucket, mask)) return;
    if (left > 0) s.palette[mask] = left - 1;
    s.dropsUsed++;
    s.bucketPulse = .4;
    s.engaged = true;
    animate('pour', .3);
    s.fx.rise(_spot(_p.x, _p.y), _inks(s.bucket.mask), count: 9, width: 26);
    host.play('pour');
    host.vibrate([12]);
    const mixes = {
      6: 'Biru + kuning = hijau!',
      5: 'Merah + biru = ungu!',
      3: 'Merah + kuning = oranye!',
      7: 'Tiga warna = coklat yang kokoh!',
      9: 'Merah + putih = merah muda!',
      12: 'Biru + putih = biru muda!',
      11: 'Oranye + putih = persik!',
      13: 'Ungu + putih = lavender!',
      14: 'Hijau + putih = mint!',
    };
    final found = mixes[s.bucket.mask];
    if (found != null && s.discoveries.add(s.bucket.mask)) {
      effect('FX_BUCKET_MIX', _p.x, _p.y, .9);
      host.play('mix');
      s.fx.ring(_spot(_p.x, _p.y), colorOf(s.bucket.mask).color, radius: 95);
      toast(found);
    }
  }

  /// Takes the paint out of a bucket in the world into the owned colours.
  void collectPaint(PaintSource source) {
    if (s.palette.containsKey(source.color)) return;
    s.palette[source.color] = s.world.level.palette[source.color] ?? 0;
    effect('FX_COLLECT', source.x, source.y);
    host.play('collect');
    host.vibrate([25]);
    final ink = _inks(source.color);
    s.fx
      ..burst(worldPoint(source.x, source.y) - const Offset(0, 55), ink, count: 20, lift: 120)
      ..ring(worldPoint(source.x, source.y), ink.first, radius: 80);
    animate('carry', .6);
    toast('${colorOf(source.color).name} masuk ke daftar warnamu');
  }

  static const _tooFar = 'Dekati tanda bunga';

  /// Walks towards a mark that is out of reach, over the gap once it is open.
  void approach(Mark m) {
    if (_blocked(m) != _tooFar || (_p.x > 4 && _p.x < 7.4)) return;
    final left = canStand(s, 5.7, 0) ? m.x < 5.7 : _p.x <= 4;
    final x = left ? m.x.clamp(0.0, 3.6) : m.x.clamp(7.7, 10.5);
    s.input.destination = Offset(x.toDouble(), m.y.clamp(-1.0, 1.0).toDouble());
  }

  /// Why [m] cannot be painted from here, or null when it can.
  String? _blocked(Mark m) {
    final g = m.group, w = s.world;
    if (g.painting != null) {
      if (!identical(s.inside, g)) return 'Tanda ini ada di dalam lukisan';
    } else if (s.inside != null) {
      return 'Lompat keluar dari lukisan dulu';
    }
    if (g.remote) {
      return g.weak
          ? 'Terlalu rapuh untuk disapu · tunggu arusnya'
          : 'Kuas tidak sampai · pakai stempelnya';
    }
    if (g.nest) return 'Terlalu tinggi · biarkan camar membawanya';
    if (g.needs != null && !w.complete(g.needs!)) {
      final before = w.group(g.needs!);
      return before.seal ? 'Segelnya masih utuh' : 'Bereskan ${before.look.label} dulu';
    }
    if (g.painting == null &&
        distance(m.x, m.y, _p.x, _p.y) > (g.reach ?? host.settings.brushReach)) {
      return _tooFar;
    }
    if (g.button != null && !buttonHeld(g)) return 'Bayanganmu belum menginjak tombol';
    return null;
  }

  bool buttonHeld(Group g) {
    final at = s.shadow;
    return at != null && distance(at.dx, at.dy, g.button!.dx, g.button!.dy) < .85;
  }

  /// The picked mark, or the one this colour helps most, nearest first. Marks
  /// that are right already are only painted over when picked.
  Mark? target() {
    if (s.selected != null) return s.world.marks.where((m) => m.id == s.selected).firstOrNull;
    final stroke = s.bucket.mask;
    int rank(Mark m) => m.cracked
        ? 30
        : strokeRank(m.mask, m.required, stroke) * 10 +
              (m.group.role == Role.goal && !s.crossed ? 1 : 0);
    double d(Mark m) => distance(m.x, m.y, _p.x, _p.y);
    final able = s.world.marks.where((m) => !m.right && _blocked(m) == null).toList()
      ..sort((a, b) => rank(a) != rank(b) ? rank(a) - rank(b) : d(a).compareTo(d(b)));
    if (able.isNotEmpty) return able.first;
    // Nothing in reach: the nearest one can at least say why.
    final near = s.world.marks.where((m) => !m.right && d(m) < 2).toList()
      ..sort((a, b) => d(a).compareTo(d(b)));
    return near.firstOrNull;
  }

  /// Hits a resident that is close enough.
  bool _attack() {
    if (s.inside != null) return false;
    for (final f in s.world.foes) {
      if (f.stunned > 0 ||
          f.type == 'FIREFLY' ||
          f.type == 'RINSE' ||
          f.type == 'MURK' ||
          (f.type == 'OCTOPUS' && !f.active) ||
          distance(_p.x, _p.y, f.x, f.y) >= .9) {
        continue;
      }
      f.stunned = 4;
      _p.facing = f.x >= _p.x ? 1 : -1;
      animate('attack', .6);
      effect('FX_HIT', f.x, f.y);
      host.play('hit');
      host.vibrate([18]);
      return true;
    }
    return false;
  }

  void paint() {
    if (s.won || s.lost || _p.falling || s.goalTravel != null) return;
    s.engaged = true;
    if (_attack()) return;
    if (s.bucket.charges == 0) return deny('Tuang warna ke ember dulu');
    final m = target();
    if (m == null) {
      deny(_tooFar);
      final open = s.world.marks.where((m) => !m.right && _blocked(m) == _tooFar).toList()
        ..sort((a, b) => distance(a.x, a.y, _p.x, _p.y).compareTo(distance(b.x, b.y, _p.x, _p.y)));
      if (open.isNotEmpty) approach(open.first);
      return;
    }
    final blocked = _blocked(m);
    if (blocked == _tooFar) {
      deny(_tooFar);
      return approach(m);
    }
    if (blocked != null) {
      s.selected = null;
      return deny(blocked);
    }
    final w = s.world, stamped = m.group.stamps == null ? null : w.group(m.group.stamps!);
    if (_finishesPage([m, if (stamped != null) ...w.marksOf(stamped)])) return host.openPage(m);
    final before = {for (final g in w.level.groups) g: w.done(g)};
    final stroke = s.bucket.mask;
    applyStroke(s.bucket, m, s.history, copies: stamped == null ? const [] : w.marksOf(stamped));
    m.pulse = .6;
    if (stamped != null) {
      for (final copy in w.marksOf(stamped)) {
        copy.pulse = .6;
        effect('FX_PAINT', copy.x, copy.y);
      }
    }
    s.selected = null;
    s.strokes++;
    s.bucketPulse = .3;
    if (m.group.painting == null) _p.facing = m.x >= _p.x ? 1 : -1;
    animate('paint', .55);
    effect('FX_PAINT', m.x, m.y);
    final spot = _spot(m.x, m.y), ink = _inks(stroke);
    s.fx
      ..stream(
        (s.inside == null ? worldPoint(_p.x, _p.y) : const Offset(425, 474)) - const Offset(0, 60),
        spot,
        ink,
      )
      ..burst(spot, ink, count: 14, speed: 130)
      ..ring(spot, ink.last, radius: m.right ? 85 : 48);
    if (m.right) s.fx.rise(spot, [ink.last, const Color(0xffffffff)], count: 10, width: 28);
    host.play('paint');
    host.vibrate([18]);
    if (!m.right) {
      final closer = m.required > 0 && m.mask & ~m.required == 0;
      final want = colorOf(m.required).name.toLowerCase();
      toast(
        m.required == 0
            ? 'Hanya bening yang bisa membilasnya'
            : closer
            ? '${colorOf(m.mask).name} · timpa lagi sampai jadi $want'
            : '${colorOf(m.mask).name} · tanda ini butuh $want',
      );
    }
    settle(before);
  }

  /// Whether the next stroke on [touched] completes the thing that is on this
  /// stage's page. It comes to life in the drawing book first.
  bool _finishesPage(List<Mark> touched) {
    final page = s.world.level.page;
    if (page == null || s.likeness != null) return false;
    final marks = s.world.marksOf(s.world.group(page.group));
    return !marks.every((m) => m.right) &&
        marks.every(
          (m) => touched.contains(m)
              ? m.cracked || satisfies(paintOver(m.mask, s.bucket.mask), m.required)
              : m.right,
        );
  }

  /// Cracks seals and celebrates everything that has just become right.
  void settle(Map<Group, bool> before) {
    final w = s.world;
    for (final g in w.level.groups) {
      for (final m in w.marksOf(g)) {
        if (g.seal && !m.cracked && satisfies(m.mask, m.required)) {
          m.cracked = true;
          effect('FX_SEAL', m.x, m.y, 1.3);
          host.play('seal');
          toast('Segel retak · warnanya boleh ditarik lagi');
        }
      }
      if (before[g]! || !w.done(g)) continue;
      final at = g.x == 0 && g.y == 0 ? w.marksOf(g).last : null;
      final fx = effectOf(g.color);
      if (!g.seal) {
        effect(fx, at?.x ?? g.x, at?.y ?? g.y, 1.2);
        host.play('restore');
      }
      if (g.role == Role.goal && w.allDone(Role.goal)) animate('skill', .8);
      final cheer = switch (g.role) {
        Role.cross => switch (g.kind) {
          'canal' => ('Perahu siap!', 'Berjalan ke seberang'),
          'ice' => ('Airnya membeku!', 'Seberangi sekarang'),
          _ => ('Jembatan hidup!', 'Seberangi sekarang'),
        },
        Role.gate => ('Jalan terbuka!', 'Terus maju'),
        _ =>
          g.kind == 'hole'
              ? ('Portal terbuka!', 'Masuk ke lubangnya')
              : w.exitOpen
              ? ('Warna pulih!', 'Lompat ke peti harta')
              : null,
      };
      final shine = g.color > 0 ? colorOf(g.color).color : const Color(0xffc9f4ff);
      final spot = at == null ? worldPoint(g.x, g.y) : _spot(at.x, at.y);
      s.fx
        ..beam(spot, shine)
        ..ring(spot, shine, radius: 190, life: .9)
        ..rise(spot, [shine, const Color(0xffffffff)], count: 20)
        ..light(shine, .28)
        ..punch = 1;
      if (cheer != null) s.fx.announce(cheer.$1, subtitle: cheer.$2, color: shine);
    }
  }

  void undo() {
    if (s.won || s.lost) return;
    final result = reverseStroke(s.bucket, s.history);
    if (result == null) return deny('Belum ada sapuan untuk ditarik');
    for (final m in result.stroke.previous.keys) {
      m.pulse = .5;
      effect('FX_UNDO', m.x, m.y);
    }
    final from = result.stroke.mark;
    s.returns.add(ReturningDrop(from.x, from.y, result.stroke.mask));
    final home = s.inside == null ? worldPoint(_p.x, _p.y) : const Offset(425, 474);
    s.fx.stream(_spot(from.x, from.y), home - const Offset(0, 50), _inks(result.stroke.mask));
    if (!result.returned) {
      s.wasted++;
      toast('Ember penuh · sapuan terbuang');
    }
    s.undoCount++;
    s.bucketPulse = .4;
    animate('undo', .5);
    host.play('undo');
    host.vibrate([18]);
  }

  void spill() {
    if (s.bucket.charges == 0) return deny('Ember sudah kosong');
    s.wasted += s.bucket.charges;
    s.bucket
      ..mask = 0
      ..charges = 0;
    animate('spill', .6);
    host.play('spill');
    toast('Ember dikosongkan');
  }

  /// A painting close enough to jump into.
  Group? get _painting {
    for (final g in s.world.level.groups) {
      final at = g.painting;
      if (at != null && !s.world.done(g) && distance(_p.x, _p.y, at.dx, at.dy) < 1.1) return g;
    }
    return null;
  }

  void jump() {
    if (_p.z > 0 || _p.falling || s.won || s.lost || s.goalTravel != null) return;
    s.engaged = true;
    s.input.destination = null;
    final w = s.world, enter = _painting;
    if (s.inside != null) {
      s.inside = null;
      animate('exit', .6);
      effect('FX_PORTAL', _p.x, _p.y, .9);
      host.play('portal');
      return;
    }
    if (enter != null) {
      s.inside = enter;
      s.selected = null;
      animate('enter', .6);
      effect('FX_PORTAL', _p.x, _p.y, .9);
      host.play('portal');
      return;
    }
    if (_p.x > w.chest.dx - 2.3 &&
        w.allDone(Role.goal) &&
        w.blockedBetween(_p.x, w.chest.dx) == null) {
      if (!w.exitOpen) {
        final keep = w.level.groups.firstWhere((g) => g.role == Role.keep && !w.done(g));
        return deny('${capital(keep.look.label)} harus tetap menyala');
      }
      s.goalTravel = GoalTravel(_p.x, _p.y);
      final climbs = w.level.groups.any((g) => g.kind == 'vine' || g.kind == 'tree');
      animate(climbs ? 'climb' : 'jump', 1.1);
      host.play('jump');
      return;
    }
    _p.vz = 3.2;
    _p.z = .01;
    animate('jump', .35);
    host.play('jump');
    host.vibrate([12]);
  }

  /// The newest stroke is gone for good, without coming back to the bucket.
  void eraseNewest(String message) {
    if (s.history.isEmpty) return;
    final last = s.history.removeLast();
    last.previous.forEach((m, mask) {
      m.mask = mask;
      m.pulse = .5;
      effect('FX_ERASE', m.x, m.y);
    });
    host.play('erase');
    toast(message);
  }

  /// Steps out of the other open ink hole.
  void travel(Offset from, Offset to) {
    effect('FX_PORTAL', from.dx, from.dy);
    effect('FX_PORTAL', to.dx, to.dy);
    _p
      ..x = to.dx
      ..y = to.dy;
    s.portalRest = 1;
    s.input.destination = null;
    s.world.checkpoint = to;
    animate('land', .3);
    host.play('portal');
    host.vibrate([15]);
  }

  void hurt({bool fell = false}) {
    if (_p.invulnerable > 0 || s.won || s.lost || s.inside != null || s.goalTravel != null) return;
    s.hearts--;
    s.fell = fell;
    _p.invulnerable = 2.2;
    s.shake = .3;
    s.fx
      ..danger = 1
      ..light(const Color(0xffff3b4e), .45);
    effect('FX_HIT', _p.x, _p.y);
    host.play(s.hearts <= 0 ? 'lose' : 'hurt');
    host.vibrate([25, 40, 25]);
    if (s.hearts <= 0) {
      s.lost = true;
      animate('defeat', 2);
      s.resultDelay = 1.1;
    } else {
      animate('hit', .6);
    }
  }

  void collectPickup(PaintSource pickup) {
    if (s.pickupTaken) return;
    s.pickupTaken = true;
    s.palette[pickup.color] = math.max(0, s.palette[pickup.color] ?? 0) + 1;
    effect('FX_COLLECT', _p.x, _p.y);
    host.play('collect');
    toast('Satu tetes ${colorOf(pickup.color).name.toLowerCase()} ditemukan');
  }

  void collectSecret() {
    if (s.secretTaken) return;
    s.secretTaken = true;
    effect('FX_COLLECT', s.world.secret.dx, s.world.secret.dy, 1.4);
    host.play('star');
    host.vibrate([25]);
    s.fx
      ..celebrate(worldPoint(s.world.secret.dx, s.world.secret.dy))
      ..announce('Bintang rahasia!', subtitle: 'Satu bintang untukmu');
  }

  void win() {
    if (s.won) return;
    s.won = true;
    s.goalTravel = null;
    s.resultDelay = winShow;
    s.input.clear();
    final economical = s.dropsUsed <= s.world.level.budget;
    s.resultStars = 1 + (s.secretTaken ? 1 : 0) + (economical ? 1 : 0);
    final progress = host.progress, id = s.world.level.id;
    s.previousBest = progress.stars[id] ?? 0;
    progress.stars[id] = math.max(s.previousBest, s.resultStars);
    progress.coins += math.max(0, s.resultStars - s.previousBest) * 50;
    s.totalStars = progress.total;
    for (final m in s.world.marks) {
      if (m.group.kind == 'murk') progress.sky = m.mask;
    }
    animate('win', 2);
    effect('FX_CHEST', s.world.chest.dx, s.world.chest.dy, 1.2);
    effect('FX_CONFETTI', s.world.chest.dx, s.world.chest.dy, 2);
    s.fx
      ..celebrate(worldPoint(s.world.chest.dx, s.world.chest.dy))
      ..light(gold, .7)
      ..announce('Halaman pulih!', subtitle: s.world.level.name)
      ..punch = 1;
    host.play('win');
    host.vibrate([20, 40, 30]);
    host.save();
  }

  void finishResult() => host.showScreen(s.lost ? GameScreen.retry : GameScreen.result);
}

/// The burst that fits a colour's effect on the world.
String effectOf(int color) => switch (color) {
  red => 'FX_FIRE',
  yellow => 'FX_LIGHT',
  blue => 'FX_WATER',
  6 || 14 => 'FX_GROW',
  3 || 11 => 'FX_BOUNCE',
  5 || 13 => 'FX_LEVITATE',
  9 => 'FX_SOFTEN',
  12 => 'FX_FREEZE',
  black => 'FX_PORTAL',
  0 => 'FX_RINSE',
  _ => 'FX_LAND',
};
