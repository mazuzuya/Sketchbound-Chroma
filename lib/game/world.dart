import 'dart:math' as math;
import 'dart:ui';

import 'actions.dart';
import 'colors.dart';
import 'levels.dart';
import 'state.dart';

bool canStand(Attempt s, double x, double y) {
  if (y < -1.65 || y > 1.7 || x < -.3 || x > 10.9) return false;
  if (x <= 4 || x >= 7.4) return true;
  if (y.abs() > .65) return false;
  final w = s.world, crossing = w.level.crossing;
  return w.level.solid || (crossing != null && (w.done(crossing) || (s.crossed && w.canalDry)));
}

void updateWorld(Attempt s, double dt, GameActions actions) {
  final settings = actions.host.settings;
  final p = s.world.player, w = s.world, input = s.input;
  p.animTime += dt * settings.animationSpeed;
  p.lock = math.max(0, p.lock - dt);
  p.invulnerable = math.max(0, p.invulnerable - dt);
  for (final e in s.effects) {
    e.age += dt;
  }
  s.effects.removeWhere((e) => e.age >= .95);
  for (final e in s.returns) {
    e.age += dt;
  }
  s.returns.removeWhere((e) => e.age >= .6);
  for (final m in w.marks) {
    m.pulse = math.max(0, m.pulse - dt);
  }

  if (s.won || s.lost) {
    if (s.resultDelay > 0) {
      s.resultDelay -= dt;
      if (s.resultDelay <= 0) actions.finishResult();
    }
    return;
  }

  final travel = s.goalTravel;
  if (travel != null) {
    travel.age += dt;
    final a = math.min(1.0, travel.age / 1.05), e = 1 - math.pow(1 - a, 3);
    p.x = travel.x + (w.chest.dx - travel.x) * e;
    p.y = travel.y + (w.chest.dy - travel.y) * e;
    p.z = math.sin(a * math.pi) * 1.5;
    if (a == 1) {
      p.z = 0;
      actions.win();
    }
    return;
  }

  if (p.falling) {
    p.z -= dt * 3.5;
    if (p.z < -1.5) {
      p
        ..falling = false
        ..x = w.checkpoint.dx
        ..y = w.checkpoint.dy
        ..z = 0
        ..vz = 0;
      input
        ..destination = null
        ..move = Offset.zero
        ..keys.clear();
      actions.hurt(fell: true);
    }
    return;
  }

  s.bumpRest = math.max(0, s.bumpRest - dt);
  if (s.inside != null) {
    // Bristle stands inside the painting; the page outside waits politely.
    if (p.lock == 0 && p.anim != 'idle') {
      p.anim = 'idle';
      p.animTime = 0;
    }
    if (s.engaged) s.activeTime += dt;
    return;
  }

  double axis(String plus, String plus2, String minus, String minus2) =>
      (input.keys.contains(plus) || input.keys.contains(plus2) ? 1.0 : 0.0) -
      (input.keys.contains(minus) || input.keys.contains(minus2) ? 1.0 : 0.0);
  var ux = input.move.dx + axis('right', 'd', 'left', 'a');
  var vy = input.move.dy + axis('down', 's', 'up', 'w');
  // The pad follows the terrace axes: right naturally follows the bridge.
  final dest = input.destination;
  if (ux != 0 || vy != 0) {
    input.destination = null;
  } else if (dest != null) {
    var waypoint = dest;
    // Meet the bridge at its middle instead of cutting the corner.
    final stray = p.y.abs() > .5;
    if (dest.dx > 4 && (p.x < 3.9 || (p.x <= 4 && stray))) {
      waypoint = Offset(stray ? 3.9 : 4, 0);
    } else if (dest.dx < 7.4 && (p.x > 7.5 || (p.x >= 7.4 && stray))) {
      waypoint = Offset(stray ? 7.5 : 7.4, 0);
    } else if (dest.dx > 7.4 && p.x < 7.4) {
      waypoint = const Offset(7.6, 0);
    } else if (dest.dx < 4 && p.x > 4) {
      waypoint = const Offset(3.9, 0);
    }
    ux = waypoint.dx - p.x;
    vy = waypoint.dy - p.y;
    if (identical(waypoint, dest) && Offset(ux, vy).distance < .08) {
      input.destination = null;
      ux = 0;
      vy = 0;
    }
  }
  final length = Offset(ux, vy).distance;
  final moving = length > .08 && p.lock < .15;
  if (moving) {
    final speed = settings.playerSpeed * dt;
    final mx = ux / math.max(1, length) * speed, my = vy / math.max(1, length) * speed;
    var x = (p.x + mx).clamp(-.1, 10.7);
    final gate = w.blockedBetween(p.x, x);
    if (gate != null) {
      x = gate.gateX + (p.x < gate.gateX ? -.25 : .25);
      input.destination = null;
      if (s.bumpRest == 0) actions.toast('${capital(gate.look.label)} menutup jalan');
      s.bumpRest = 3;
    }
    // A tapped walk stops at the edge; only the stick can lead over it.
    final y = (p.y + my).clamp(-1.55, 1.55);
    if (dest != null &&
        input.destination != null &&
        p.z <= 0 &&
        canStand(s, p.x, p.y) &&
        !canStand(s, x, y)) {
      input.destination = null;
      actions.toast('Sketsa belum bisa dipijak');
      return;
    }
    p.x = x;
    p.y = y;
    if (mx.abs() > .001) p.facing = mx > 0 ? 1 : -1;
    if (p.z <= 0 && (s.time * 9).floor() != ((s.time - dt) * 9).floor()) {
      s.fx.dust(worldPoint(p.x, p.y));
    }
    // Footfalls are slower than the dust they raise.
    if (p.z <= 0 && (s.time * 3.5).floor() != ((s.time - dt) * 3.5).floor()) {
      actions.host.play('step');
    }
    s.engaged = true;
  }

  if (p.z > 0 || p.vz > 0) {
    p.vz -= 7.2 * dt;
    p.z += p.vz * dt;
    if (p.vz < 0 && p.anim != 'fall') {
      p
        ..anim = 'fall'
        ..animTime = 0
        ..animDuration = .445;
    }
    if (p.z <= 0) {
      p.z = 0;
      p.vz = 0;
      actions.animate('land', .22);
      actions.effect('FX_LAND', p.x, p.y, .65);
      actions.host.play('land');
    }
  } else if (p.lock == 0) {
    s.idleTime = moving ? 0 : s.idleTime + dt;
    final next = moving
        ? 'run'
        : s.idleTime > 8
        ? 'inspect'
        : 'idle';
    if (p.anim != next) {
      p.anim = next;
      p.animTime = 0;
    }
  }

  if (!canStand(s, p.x, p.y) && p.z <= 0) {
    p.falling = true;
    final wet = const {'canal', 'ice'}.contains(w.level.crossing?.kind);
    actions.animate(wet ? 'swim' : 'fall', .6);
    actions.host.play('fall');
    actions.toast('Sketsa belum bisa dipijak');
    return;
  }

  if (p.x >= 7.45 && !s.crossed) {
    s.crossed = true;
    if (w.openHoles.isEmpty) w.checkpoint = const Offset(7.8, 0);
    actions.toast(w.level.tips[1]);
  }
  for (final source in w.paints) {
    if (distance(p.x, p.y, source.x, source.y) < .6) actions.collectPaint(source);
  }
  final pickup = w.pickup;
  if (pickup != null && distance(p.x, p.y, pickup.x, pickup.y) < .7) {
    actions.collectPickup(pickup);
  }
  if (!s.secretTaken && secretVisible(s) && distance(p.x, p.y, w.secret.dx, w.secret.dy) < .6) {
    actions.collectSecret();
  }
  if (s.engaged) s.activeTime += dt;

  _updateHoles(s, dt, actions);
  if (w.level.shadow) {
    s.trailTime += dt;
    while (s.trailTime >= 1 / 60) {
      s.trailTime -= 1 / 60;
      s.trail.add(Offset(p.x, p.y));
      if (s.trail.length > Attempt.shadowDelay) s.trail.removeAt(0);
    }
  }
  for (final f in w.foes) {
    f.stunned = math.max(0, f.stunned - dt);
    if (f.stunned == 0) _updateFoe(s, f, dt, actions);
  }
}

void _updateHoles(Attempt s, double dt, GameActions actions) {
  final p = s.world.player, open = s.world.openHoles.toList();
  s.holeTime = open.isEmpty ? 0 : s.holeTime + dt;
  bool on(Mark m, double r) => distance(p.x, p.y, m.x, m.y) < r;
  // Bristle has to step off a hole before it swallows them again.
  if (!open.any((m) => on(m, .65))) s.portalRest = 0;
  if (open.length != 2 || s.portalRest > 0 || p.z > 0) return;
  for (final (i, m) in open.indexed) {
    if (!on(m, .45)) continue;
    final to = open[1 - i];
    actions.travel(Offset(m.x, m.y), Offset(to.x, to.y));
    return;
  }
}

/// Moves [f] towards a point; returns the distance that was left.
double _step(Foe f, double x, double y, double speed, double dt) {
  final d = distance(f.x, f.y, x, y);
  if (d > .05) {
    final k = math.min(1, speed * dt / d);
    if ((x - f.x).abs() > .05) f.facing = x > f.x ? 1 : -1;
    f.x += (x - f.x) * k;
    f.y += (y - f.y) * k;
  }
  return d;
}

void _updateFoe(Attempt s, Foe f, double dt, GameActions actions) {
  final w = s.world, p = w.player;
  f.clock += dt;
  final away = distance(p.x, p.y, f.x, f.y);
  void touch(double reach) {
    if (away < reach && p.z < .4) actions.hurt();
  }

  switch (f.type) {
    case 'FIREFLY':
      // Harmless: gathers around whatever shines yellow.
      final light = w.level.groups.where((g) => g.color == yellow && w.done(g)).lastOrNull;
      final x = light?.x ?? f.homeX, y = light?.y ?? f.homeY;
      _step(f, x + math.sin(f.clock * 1.3 + f.homeY) * .5, y + math.cos(f.clock * .9) * .3, .9, dt);

    case 'SMUDGE':
      if (s.activeTime <= f.delay || s.history.isEmpty) return;
      final m = s.history.last.mark;
      if (_step(f, m.x, m.y, .3, dt) <= .12) {
        actions.eraseNewest('Smudge menghapus sapuan terbaru');
        f.stunned = 6;
      }

    case 'GULL':
      final nest = w.level.groups.where((g) => g.nest).firstOrNull;
      if (nest == null || w.done(nest)) {
        _step(f, f.homeX + math.sin(f.clock * .5) * .5, f.homeY, .6, dt);
        return;
      }
      final mark = w.marksOf(nest).first;
      if (f.carrying != 0) {
        if (_step(f, mark.x, mark.y, 1.6, dt) < .15) {
          mark
            ..mask = f.carrying
            ..pulse = .6;
          f.carrying = 0;
          actions.effect(effectOf(mark.required), mark.x, mark.y, 1.2);
          actions.toast('Camar menaruh warnanya di layar');
          actions.host.play('paint');
        }
      } else if (s.crossed && s.bucket.charges > 0 && s.bucket.mask == mark.required) {
        if (_step(f, p.x, p.y, 1.1, dt) < .3) {
          f.carrying = takeStroke(s.bucket);
          s.bucketPulse = .4;
          actions.host.play('steal');
          actions.toast('Camar mencuri satu sapuan!');
        }
      } else {
        _step(f, f.homeX, f.homeY, .8, dt);
      }

    case 'BAT':
      // The residents only threaten after the first crossing.
      if (s.crossed && !w.allDone(Role.keep)) {
        _step(f, p.x, p.y, .7, dt);
        touch(.65);
      } else {
        _step(f, f.homeX, f.homeY, .5, dt);
      }

    case 'PENGUIN':
      f.x += f.facing * dt * 1.1;
      if (f.x < 7.8) f.facing = 1;
      if (f.x > 10.4) f.facing = -1;
      if (s.crossed) touch(.5);

    case 'ROLLER':
      final track = w.level.groups.where((g) => g.track).firstOrNull;
      final from = track == null ? f.homeX - .4 : 4.2, to = track == null ? 10.2 : 7.0;
      f.x += f.facing * dt * .9;
      if (f.x < from) f.facing = 1;
      if (f.x > to) f.facing = -1;
      touch(.5);
      if (track == null) return;
      for (final m in w.marksOf(track)) {
        if ((m.x - f.x).abs() > .15) continue;
        if (m.mask != 0) {
          f.carrying = m.mask;
        } else if (f.carrying != 0) {
          final before = {for (final g in w.level.groups) g: w.done(g)};
          m
            ..mask = f.carrying
            ..pulse = .6;
          actions.effect('FX_PAINT', m.x, m.y);
          actions.settle(before);
        }
      }

    case 'OCTOPUS':
      final open = w.openHoles.toList();
      if (open.isEmpty) {
        f.active = false;
      } else if (!f.active && s.holeTime > f.delay) {
        f.active = true;
        f.x = open.first.x;
        f.y = open.first.y;
        actions.effect('FX_PORTAL', f.x, f.y);
        actions.host.play('alert');
        s.fx
          ..announce('Gurita Tinta!', subtitle: 'Tutup lubangnya', color: const Color(0xffc59bff))
          ..danger = 1;
      } else if (f.active) {
        _step(f, p.x, p.y, .5, dt);
        touch(.55);
      }

    case 'RINSE':
      _updateWave(s, f, dt, actions);

    case 'GUARD':
      final unseen = (f.x - p.x) * p.facing < 0;
      f.active = unseen && s.crossed && w.blockedBetween(f.x, p.x) == null;
      if (f.active) _step(f, p.x, p.y, .75, dt);
      touch(.5);

    case 'MURK':
      _step(
        f,
        f.homeX + math.sin(f.clock * .35) * .6,
        f.homeY + math.sin(f.clock * .5) * .35,
        .4,
        dt,
      );
      for (final m in w.marks) {
        if (m.group.kind == 'murk') {
          m.x = f.x;
          m.y = f.y;
        }
      }
      if (away < .7 &&
          s.bucket.charges > 0 &&
          !w.level.groups.any((g) => g.kind == 'murk' && w.done(g))) {
        s.bucket
          ..mask = 0
          ..charges = 0;
        f.stunned = 3;
        actions.host.play('spill');
        actions.toast('Murk menelan isi embermu');
      }
  }
}

/// The current runs over the page until a wall stops it, washing out paint.
void _updateWave(Attempt s, Foe f, double dt, GameActions actions) {
  final w = s.world;
  if (!f.active) {
    if (!s.engaged) f.clock = 0;
    if (f.clock > f.delay) {
      f
        ..active = true
        ..x = -.8
        ..facing = 1;
      actions.host.play('alert');
      s.fx.announce(
        'Arus Bilas datang!',
        subtitle: 'Lindungi warnamu',
        color: const Color(0xff8fe9ff),
      );
    }
    return;
  }
  final before = {for (final g in w.level.groups) g: w.done(g)};
  final from = f.x, to = from + dt * 3;
  final wall = w.level.gates
      .where((g) => g.kind == 'wall' && !w.done(g) && g.gateX > from && g.gateX <= to)
      .firstOrNull;
  void wash(Mark m) {
    if (m.mask == 0) return;
    m
      ..mask = 0
      ..pulse = .6;
    actions.effect('FX_RINSE', m.x, m.y);
  }

  for (final m in w.marks) {
    if (m.x > from &&
        m.x <= to &&
        m.mask != m.group.start &&
        !(wall != null && m.x >= wall.gateX)) {
      wash(m);
    }
  }
  f.x = to;
  if (wall != null && wall.weak) w.marksOf(wall).forEach(wash);
  if (wall != null || f.x > 11) {
    if (wall != null) actions.effect('FX_RINSE', wall.gateX - .3, 0, 1.4);
    f
      ..active = false
      ..clock = 0;
  }
  actions.settle(before);
}
