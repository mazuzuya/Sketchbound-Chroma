import 'dart:math' as math;
import 'dart:ui';

/// Sprites of the effect atlas, in order.
enum Shape { glow, spark, petal, dot }

class Particle {
  Particle(
    this.shape,
    this.x,
    this.y,
    this.vx,
    this.vy,
    this.life,
    this.size,
    this.color, {
    this.gravity = 0,
    this.drag = 0,
    this.spin = 0,
    this.sway = 0,
  });
  final Shape shape;
  double x, y, vx, vy, age = 0, angle = 0;
  final double life, size, gravity, drag, spin, sway;
  final Color color;
}

/// A ring that runs outwards over the ground.
class Wave {
  Wave(this.at, this.color, this.radius, this.life);
  final Offset at;
  final Color color;
  final double radius, life;
  double age = 0;
}

/// A column of light.
class Beam {
  Beam(this.at, this.color, this.life);
  final Offset at;
  final Color color;
  final double life;
  double age = 0;
}

/// The big line across the scene.
class Banner {
  Banner(this.title, this.subtitle, this.color);
  final String title, subtitle;
  final Color color;
  double age = 0;
  static const life = 1.9;
}

const gold = Color(0xffffd36b);

/// Everything that only looks good: particles, light, camera and banners.
/// Positions are stage units. Rules never read any of it.
class Fx {
  static const _most = 240;
  final _random = math.Random();
  final List<Particle> particles = [];
  final List<Wave> waves = [];
  final List<Beam> beams = [];
  Banner? banner;
  Color flashColor = gold;
  double flash = 0, punch = 0, danger = 0, introAge = 0;
  double _ambient = 0;

  double _in(double from, double to) => from + _random.nextDouble() * (to - from);

  void _add(Particle p) {
    if (particles.length >= _most) particles.removeAt(0);
    particles.add(p);
  }

  void burst(
    Offset at,
    List<Color> colors, {
    int count = 16,
    double speed = 150,
    double size = 15,
    Shape shape = Shape.glow,
    double lift = 60,
    double gravity = 260,
  }) {
    for (var i = 0; i < count; i++) {
      final a = _in(0, math.pi * 2), v = speed * _in(.35, 1);
      _add(
        Particle(
          shape,
          at.dx,
          at.dy,
          math.cos(a) * v,
          math.sin(a) * v * .6 - lift,
          _in(.45, .95),
          size * _in(.5, 1.2),
          colors[i % colors.length],
          gravity: gravity,
          drag: 1.6,
          spin: _in(-6, 6),
        ),
      );
    }
  }

  /// Paint flying from [from] to [to].
  void stream(Offset from, Offset to, List<Color> colors, {int count = 14}) {
    for (var i = 0; i < count; i++) {
      final life = _in(.25, .5), g = 420.0;
      _add(
        Particle(
          Shape.glow,
          from.dx,
          from.dy,
          (to.dx - from.dx) / life + _in(-25, 25),
          (to.dy - from.dy) / life - g * life / 2 + _in(-20, 20),
          life,
          _in(9, 20),
          colors[i % colors.length],
          gravity: g,
        ),
      );
    }
  }

  /// Sparks that climb around [at].
  void rise(Offset at, List<Color> colors, {int count = 14, double width = 45}) {
    for (var i = 0; i < count; i++) {
      _add(
        Particle(
          i.isEven ? Shape.spark : Shape.glow,
          at.dx + _in(-width, width),
          at.dy + _in(-8, 12),
          _in(-12, 12),
          _in(-150, -50),
          _in(.6, 1.3),
          _in(9, 20),
          colors[i % colors.length],
          spin: _in(-3, 3),
          sway: 14,
        ),
      );
    }
  }

  void ring(Offset at, Color color, {double radius = 90, double life = .6}) =>
      waves.add(Wave(at, color, radius, life));
  void beam(Offset at, Color color, {double life = 1.1}) => beams.add(Beam(at, color, life));

  void light(Color color, [double strength = .5]) {
    flashColor = color;
    flash = math.max(flash, strength);
  }

  void announce(String title, {String subtitle = '', Color color = gold}) =>
      banner = Banner(title, subtitle, color);

  void dust(Offset at) {
    for (var i = 0; i < 2; i++) {
      _add(
        Particle(
          Shape.glow,
          at.dx + _in(-8, 8),
          at.dy,
          _in(-18, 18),
          _in(-26, -8),
          _in(.3, .55),
          _in(9, 17),
          const Color(0x99fff2d8),
        ),
      );
    }
  }

  void celebrate(Offset at) {
    const party = [
      gold,
      Color(0xffff6b9d),
      Color(0xff6bd5ff),
      Color(0xff9bf28f),
      Color(0xffc59bff),
    ];
    burst(at, party, count: 60, speed: 420, size: 16, shape: Shape.petal, lift: 230, gravity: 330);
    burst(
      at,
      const [gold, Color(0xffffffff)],
      count: 26,
      speed: 300,
      size: 24,
      shape: Shape.spark,
      lift: 120,
    );
    beam(at, gold, life: 2);
    for (final (r, l) in const [(160.0, .7), (420.0, 1.2), (900.0, 1.8)]) {
      ring(at, gold, radius: r, life: l);
    }
  }

  void update(double dt, String biome, {required bool calm}) {
    flash = math.max(0, flash - dt * 1.7);
    punch = math.max(0, punch - dt * 2.4);
    danger = math.max(0, danger - dt * 1.3);
    introAge += dt;
    for (final p in particles) {
      p.age += dt;
      p.vy += p.gravity * dt;
      final slow = math.max(0.0, 1 - p.drag * dt);
      p.vx *= slow;
      p.vy *= slow;
      p.x += (p.vx + (p.sway == 0 ? 0 : math.sin(p.age * 2.6 + p.life * 9) * p.sway)) * dt;
      p.y += p.vy * dt;
      p.angle += p.spin * dt;
    }
    particles.removeWhere((p) => p.age >= p.life);
    for (final w in waves) {
      w.age += dt;
    }
    waves.removeWhere((w) => w.age >= w.life);
    for (final b in beams) {
      b.age += dt;
    }
    beams.removeWhere((b) => b.age >= b.life);
    final line = banner;
    if (line != null && (line.age += dt) >= Banner.life) banner = null;
    if (calm) return;
    _ambient += dt * 9;
    while (_ambient >= 1) {
      _ambient--;
      _breathe(biome);
    }
  }

  /// The air of each area.
  void _breathe(String biome) {
    final x = _in(120, 1040);
    void fall(Shape shape, List<Color> colors, double size, double speed) => _add(
      Particle(
        shape,
        x,
        _in(-120, 200),
        _in(-30, 5),
        speed * _in(.7, 1.3),
        _in(4, 6),
        size * _in(.6, 1.2),
        colors[_random.nextInt(colors.length)],
        spin: _in(-2, 2),
        sway: 26,
      ),
    );
    void climb(Shape shape, List<Color> colors, double size, double speed) => _add(
      Particle(
        shape,
        x,
        _in(330, 640),
        _in(-10, 14),
        -speed * _in(.7, 1.3),
        _in(3, 5),
        size * _in(.6, 1.2),
        colors[_random.nextInt(colors.length)],
        spin: _in(-1, 1),
        sway: 18,
      ),
    );
    switch (biome) {
      case 'MEADOW':
        climb(Shape.glow, const [Color(0xb3fff0a8), Color(0xb3ffffff), Color(0x99c8f08a)], 11, 26);
      case 'GARDEN':
        fall(Shape.petal, const [Color(0xd9ffb7d0), Color(0xd9ffe3ee), Color(0xcca8dc7a)], 13, 42);
      case 'HARBOR':
        climb(Shape.spark, const [Color(0xccffffff), Color(0xb3bfe9ff)], 13, 12);
      case 'CANYON':
        climb(Shape.glow, const [Color(0xccff9a3d), Color(0xccffd36b), Color(0xccff5b32)], 10, 60);
      case 'FROST':
        fall(Shape.dot, const [Color(0xf2ffffff), Color(0xccd9efff)], 8, 48);
      case 'PRINT':
        fall(Shape.petal, const [Color(0xb3fff6df), Color(0x99ffd36b)], 10, 26);
      case 'INK':
        climb(Shape.spark, const [Color(0xccd9b8ff), Color(0xb38fb7ff), Color(0xccffffff)], 14, 16);
      case 'RINSE':
        climb(Shape.dot, const [Color(0x99ffffff), Color(0x998fe9ff)], 10, 34);
      case 'GALLERY':
        fall(Shape.glow, const [Color(0xb3ffd98a), Color(0x99fff3cf)], 10, 14);
      default:
        climb(Shape.spark, const [Color(0xb3ffe7ad), Color(0x99ffffff)], 13, 22);
    }
  }
}
