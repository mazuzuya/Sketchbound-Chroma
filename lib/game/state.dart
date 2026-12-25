import 'dart:ui';

import 'coloring.dart';
import 'colors.dart';
import 'fx.dart';
import 'levels.dart';

class Bucket {
  int mask = 0;
  int charges = 0;
}

class Stroke {
  Stroke(this.mark, this.mask, this.previous);
  final Mark mark;
  final int mask;

  /// Every mark the stroke changed, with its colour before.
  final Map<Mark, int> previous;
}

class Mark {
  Mark(this.id, this.group, this.x, this.y, this.required) : mask = group.start;
  final String id;
  final Group group;
  double x, y;
  final int required;
  int mask;
  double pulse = 0;

  /// A cracked seal stays cracked whatever happens to its colour.
  bool cracked = false;

  bool get right => cracked || satisfies(mask, required);
}

/// A bucket of paint standing in the world. Bristle has to fetch a colour
/// here before it joins the colours they own.
class PaintSource {
  PaintSource(this.x, this.y, this.color);
  final double x, y;
  final int color;
}

class Player {
  Player(this.x, this.y);
  double x, y;
  double z = 0, vz = 0;
  int facing = 1;
  String anim = 'idle';
  double animTime = 0, animDuration = 0, lock = 0, invulnerable = 0;
  bool falling = false;
}

class Foe {
  Foe(this.type, this.x, this.y, this.delay) : homeX = x, homeY = y;
  final String type;
  double x, y;
  final double homeX, homeY;

  /// Seconds before it acts, or between its passes.
  final double delay;
  double stunned = 0, clock = 0;
  int facing = -1;
  int carrying = 0;
  bool active = false;

  String get asset => 'ANIM_$type';
  bool get flies => type == 'GULL' || type == 'BAT' || type == 'FIREFLY';
}

class Effect {
  Effect(this.key, this.x, this.y, this.size);
  final String key;
  final double x, y, size;
  double age = 0;
}

class ReturningDrop {
  ReturningDrop(this.x, this.y, this.mask);
  final double x, y;
  final int mask;
  double age = 0;
}

class GoalTravel {
  GoalTravel(this.x, this.y);
  final double x, y;
  double age = 0;
}

class InputState {
  final Set<String> keys = {};
  Offset move = Offset.zero;
  Offset? destination;
  bool bucketHeld = false;
  double bucketTime = 0;

  void clear() {
    keys.clear();
    move = Offset.zero;
    destination = null;
    bucketHeld = false;
  }
}

class Progress {
  Progress({
    Map<String, int>? stars,
    this.coins = 0,
    Set<String>? bought,
    this.skin = '',
    this.sky = 0,
    this.unlocked = false,
    Map<String, int>? pages,
  }) : stars = stars ?? {},
       pages = pages ?? {},
       bought = bought ?? {};
  final Map<String, int> stars;
  int coins;

  /// Best likeness of each stage's page in the drawing book.
  final Map<String, int> pages;

  /// Costumes paid for with coins; the others are earned by finishing areas.
  final Set<String> bought;

  /// Worn costume, empty for Classic.
  String skin;

  /// The colour Murk was given at the end.
  int sky;

  /// Every stage is open, thanks to the secret code.
  bool unlocked;
  int get total => stars.values.fold(0, (a, b) => a + b);
}

/// Creator tweaks (assets/json/tweaks.json).
class Settings {
  Settings.fromJson(Map<String, dynamic> json)
    : playerSpeed = _n(json, 'playerSpeed'),
      brushReach = _n(json, 'brushReach'),
      animationSpeed = _n(json, 'animationSpeed'),
      effectStrength = _n(json, 'effectStrength'),
      soundVolume = _n(json, 'soundVolume'),
      reducedMotion = json['reducedMotion']['value'] as bool;
  static double _n(Map<String, dynamic> json, String key) => (json[key]['value'] as num).toDouble();
  final double playerSpeed, brushReach, animationSpeed, effectStrength, soundVolume;
  final bool reducedMotion;
}

/// One oblique projection owns feet, targets, effects, hit tests and scenery.
Offset worldPoint(double x, [double y = 0, double z = 0]) =>
    Offset(150 + x * 66 + y * 32, 450 - x * 25 + y * 24 - z * 65);

/// Marks inside a painting are spread out while Bristle stands in it.
Offset paintingSpot(int index, int count) => Offset(600 + (index - (count - 1) / 2) * 100, 350);

enum GameScreen { title, code, sketch, pause, map, recipes, gallery, result, retry, skins, intro }

/// Everything one attempt at a stage changes. A restart builds a new one.
class Attempt {
  Attempt(this.levelIndex, Level level) : world = World(level);

  final int levelIndex;
  final World world;

  /// Colours Bristle owns and the drops left of each; -1 never runs out.
  final Map<int, int> palette = {};
  final Bucket bucket = Bucket();
  final List<Stroke> history = [];
  final InputState input = InputState();
  final Fx fx = Fx();
  final List<Effect> effects = [];
  final List<ReturningDrop> returns = [];
  final Set<int> discoveries = {};
  double time = 0, activeTime = 0, shake = 0, bucketPulse = 0, toastTime = 0, resultDelay = 0;
  int hearts = 3, strokes = 0, dropsUsed = 0, wasted = 0, undoCount = 0;
  int resultStars = 0, previousBest = 0, totalStars = 0;
  bool crossed = false, pickupTaken = false, secretTaken = false;
  bool won = false, lost = false, engaged = false;
  String toast = '';
  String? selected;
  GoalTravel? goalTravel;

  /// The open page of the drawing book, and how alike it became.
  Coloring? page;
  int? likeness;

  /// The painting Bristle is inside of.
  Group? inside;
  double portalRest = 0, idleTime = 0, holeTime = 0;

  /// Keeps a closed gate from repeating its message every frame.
  double bumpRest = 0;

  /// What took the last heart, for the retry panel.
  bool fell = false;

  /// Where Bristle has been, newest last, for the shadow that follows.
  final List<Offset> trail = [];
  double trailTime = 0;
  Offset? get shadow => trail.length >= shadowDelay ? trail[trail.length - shadowDelay] : null;
  static const shadowDelay = 180;
}
