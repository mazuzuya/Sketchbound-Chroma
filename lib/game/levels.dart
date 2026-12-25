import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'coloring.dart';
import 'colors.dart';
import 'state.dart';

/// How a paintable thing looks and what it is called.
class Kind {
  const Kind(this.label, this.asset, this.w, this.h, {this.off});
  final String label;

  /// Empty for things drawn on their marks, such as holes and ice.
  final String asset;
  final double w, h;

  /// Separate sketch art; others are shown grey until painted.
  final String? off;
}

const kinds = <String, Kind>{
  'bridge': Kind('jembatan', '', 0, 0),
  'canal': Kind('kanal', '', 0, 0),
  'ice': Kind('danau jadi es', '', 0, 0),
  'crates': Kind('peti', '', 0, 0),
  'hole': Kind('lubang tinta', '', 0, 0),
  'murk': Kind('Murk', '', 0, 0),
  'vine': Kind('sulur', 'PROP_VINE', 85, 153, off: 'PROP_VINE_SKETCH'),
  'balloon': Kind('balon', 'PROP_BALLOON', 135, 205),
  'spring': Kind('batu pegas', 'PROP_SPRING', 82, 72),
  'lantern': Kind('lentera', 'PROP_LANTERN', 72, 113),
  'furnace': Kind('tungku', 'PROP_FURNACE', 105, 135),
  'gate': Kind('gerbang', 'PROP_GATE', 96, 136),
  'fence': Kind('pagar', 'PROP_FENCE', 110, 84),
  'sun': Kind('matahari', 'PROP_SUN', 150, 150),
  'moon': Kind('bulan', 'PROP_MOON', 140, 150),
  'well': Kind('sumur', 'PROP_WELL', 92, 118),
  'gear': Kind('kincir', 'PROP_GEAR', 96, 96),
  'wax': Kind('bendungan lilin', 'PROP_WAXDAM', 110, 70),
  'tree': Kind('pohon tua', 'PROP_TREE', 190, 220),
  'sail': Kind('layar', 'PROP_SAIL', 105, 165),
  'crane': Kind('derek', 'PROP_CRANE', 120, 140),
  'lighthouse': Kind('mercusuar', 'PROP_LIGHTHOUSE', 95, 170),
  'cushion': Kind('bantalan', 'PROP_CUSHION', 110, 76),
  'snow': Kind('gundukan salju', 'PROP_SNOWPILE', 120, 80),
  'scale': Kind('timbangan', 'PROP_SCALE', 110, 110),
  'stamp': Kind('stempel', 'PROP_STAMP', 92, 118),
  'press': Kind('mesin cetak', 'PROP_CONVEYOR', 150, 100),
  'lift': Kind('lift', 'PROP_LIFT', 92, 140),
  'cage': Kind('sangkar', 'PROP_CAGE', 84, 126),
  'wall': Kind('dinding', 'PROP_RINSEWALL', 108, 100),
  'statue': Kind('patung', 'PROP_STATUE', 72, 118),
  'faucet': Kind('keran raksasa', 'PROP_FAUCET', 115, 150),
  'frame': Kind('pintu bingkai', 'PROP_FRAME', 122, 116),
  'plant': Kind('tanaman kaca', 'PROP_GLASSPLANT', 82, 128),
  'portrait': Kind('potret', 'PROP_MIRROR', 84, 140),
  'throne': Kind('takhta', 'PROP_THRONE', 96, 130),
  'seal_green': Kind('segel daun', 'PROP_SEAL_GREEN', 84, 84),
  'seal_orange': Kind('segel surya', 'PROP_SEAL_ORANGE', 84, 84),
  'seal_purple': Kind('segel bulan', 'PROP_SEAL_PURPLE', 84, 84),
};

enum Role {
  /// Has to be painted to walk over the gap.
  cross,

  /// Blocks the way at [Group.gateX] until painted.
  gate,

  /// Opens the way up to the chest.
  goal,

  /// Has to be right when Bristle leaves, and keeps bats asleep.
  keep,

  /// Useful but not required.
  extra,
}

/// A thing in a stage together with the flowers that have to be painted.
class Group {
  Group(this.id, Map<String, dynamic> json, int fallbackColor)
    : kind = json['kind'] as String,
      role = Role.values.byName(json['role'] as String? ?? 'goal'),
      color = json['color'] as int? ?? fallbackColor,
      start = json['start'] as int? ?? 0,
      x = (json['at']?[0] as num? ?? 0).toDouble(),
      y = (json['at']?[1] as num? ?? 0).toDouble(),
      marks = [
        for (final m in json['marks'] as List? ?? const []) [for (final v in m as List) v as num],
      ],
      needs = json['needs'] as String?,
      stamps = json['stamps'] as String?,
      painting = json['painting'] == null
          ? null
          : Offset(
              (json['painting'][0] as num).toDouble(),
              (json['painting'][1] as num).toDouble(),
            ),
      button = json['button'] == null
          ? null
          : Offset((json['button'][0] as num).toDouble(), (json['button'][1] as num).toDouble()),
      seal = json['seal'] == true,
      remote = json['remote'] == true,
      weak = json['weak'] == true,
      nest = json['nest'] == true,
      track = json['track'] == true,
      reach = (json['reach'] as num?)?.toDouble();

  final String id, kind;
  final Role role;
  final int color, start;
  final double x, y;
  final List<List<num>> marks;

  /// Another group that must be right before this one can be painted.
  final String? needs;

  /// The group that receives a copy of every stroke on this one.
  final String? stamps;

  /// The painting Bristle has to enter to reach these marks.
  final Offset? painting;

  /// A floor button that has to be held down while painting.
  final Offset? button;

  /// [seal]: one right stroke is enough forever. [remote]: out of the brush's
  /// reach. [weak]: a wall the current can wash away. [nest]: where the gull
  /// drops what it steals. [track]: the wild roller spreads its colour.
  final bool seal, remote, weak, nest, track;
  final double? reach;

  double get gateX => x;

  /// A gate that a furnace beside its mark opens.
  bool get heated => role == Role.gate && kind == 'furnace';
  Kind get look => kinds[kind]!;
}

class FoeSpec {
  FoeSpec(List<dynamic> v)
    : type = v[0] as String,
      x = (v[1] as num).toDouble(),
      y = (v[2] as num).toDouble(),
      delay = v.length > 3 ? (v[3] as num).toDouble() : 0;
  final String type;
  final double x, y, delay;
}

/// Decor of an area: asset, x, y, width, height.
typedef Decor = (String, double, double, double, double);

/// One entry of assets/json/areas.json.
class Area {
  Area.fromJson(Map<String, dynamic> json)
    : name = json['name'] as String,
      biome = json['biome'] as String,
      npc = json['npc'] as String,
      npcName = json['npcName'] as String,
      rule = json['rule'] as String,
      story = json['story'] as String,
      skin = json['skin'] as String,
      decor = [
        for (final d in json['decor'] as List)
          (
            'PROP_${d[0]}',
            (d[1] as num).toDouble(),
            (d[2] as num).toDouble(),
            (d[3] as num).toDouble(),
            (d[4] as num).toDouble(),
          ),
      ];
  final String name, biome, npc, npcName, rule, story, skin;
  final List<Decor> decor;
}

/// One entry of assets/json/levels.json.
class Level {
  Level.fromJson(Map<String, dynamic> json, this.area, this.page)
    : id = json['id'] as String,
      name = json['name'] as String,
      stage = json['stage'] as String,
      solid = json['solid'] == true,
      budget = json['budget'] as int? ?? 99,
      palette = {
        for (final e in (json['palette'] as Map<String, dynamic>).entries)
          int.parse(e.key): e.value as int,
      },
      start = _point(json['start']) ?? const Offset(3.4, 0),
      chest = _point(json['chest']) ?? const Offset(10.2, -.7),
      secret = _point(json['secret'])!,
      secretWhen = (json['secret'] as List).length > 2 ? json['secret'][2] as String : '',
      paints = [
        for (final p in json['paints'] as List)
          PaintSource((p[1] as num).toDouble(), (p[2] as num).toDouble(), p[0] as int),
      ],
      pickup = json['pickup'] == null
          ? null
          : PaintSource(
              (json['pickup'][1] as num).toDouble(),
              (json['pickup'][2] as num).toDouble(),
              json['pickup'][0] as int,
            ),
      groups = [
        for (final e in (json['groups'] as Map<String, dynamic>).entries)
          Group(e.key, e.value as Map<String, dynamic>, 0),
      ],
      foes = [for (final f in json['foes'] as List? ?? const []) FoeSpec(f as List)],
      shadow = json['shadow'] == true,
      tips = [for (final t in json['tips'] as List) t as String];

  static Offset? _point(dynamic v) =>
      v == null ? null : Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());

  final Area area;

  /// The page of the drawing book that finishes the stage's picture.
  final PageArt? page;
  final String id, name, stage;

  /// The islands are already joined by a finished bridge.
  final bool solid;
  final int budget;
  final Map<int, int> palette;
  final Offset start, chest, secret;

  /// '' always, 'dry' once the canal is drained, or a group that must be right.
  final String secretWhen;
  final List<PaintSource> paints;
  final PaintSource? pickup;
  final List<Group> groups;
  final List<FoeSpec> foes;
  final bool shadow;

  /// Before and after the crossing.
  final List<String> tips;

  /// In the frost the star waits inside a block of ice.
  bool get frozenSecret => area.biome == 'FROST' && secretWhen.isNotEmpty;
  bool get opensArea => stage.endsWith('–1');

  String get biome => area.biome;
  Group? get crossing => groups.where((g) => g.role == Role.cross).firstOrNull;
  Iterable<Group> get gates => groups.where((g) => g.role == Role.gate);

  /// Everything this stage draws besides the shared set.
  Set<String> get assets => {
    'BG_$biome', 'ISLAND_${biome}_COLOR', 'ISLAND_${biome}_SKETCH', //
    ...switch (area.biome) {
      'GARDEN' => const ['PROP_WATERFALL', 'PROP_LILYPAD', 'PROP_FLOWERS', 'PROP_LANTERN'],
      'MEADOW' => const ['PROP_FLOWERS'],
      'RINSE' => const ['PROP_LILYPAD'],
      _ => const <String>[],
    },
    for (final d in area.decor) d.$1,
    if (solid || crossing?.kind == 'bridge') ...const ['PROP_BRIDGE_COLOR', 'PROP_BRIDGE_SKETCH'],
    for (final g in groups) ...[
      if (g.look.asset.isNotEmpty) g.look.asset,
      if (g.look.off != null) g.look.off!,
      if (g.painting != null) 'PROP_PAINTING',
      if (g.heated) 'PROP_GATE',
      if (g.nest) 'PROP_NEST',
      ...switch (g.kind) {
        'canal' => const ['PROP_BOAT', 'PROP_DOCK'],
        'ice' => const ['PROP_ICE'],
        'crates' => const ['PROP_CRATE'],
        'hole' => const ['PROP_FLOORHOLE', 'PROP_WALLHOLE', 'PROP_PORTAL'],
        _ => const <String>[],
      },
    ],
    for (final f in foes) 'ANIM_${f.type}',
    if (frozenSecret) 'PROP_FROZEN_STAR',
    if (shadow) 'SKIN_SKETCH',
  };
}

/// The changing part of a stage.
class World {
  World(this.level)
    : player = Player(level.start.dx, level.start.dy),
      checkpoint = level.start,
      foes = [for (final f in level.foes) Foe(f.type, f.x, f.y, f.delay)] {
    for (final g in level.groups) {
      for (final (i, m) in g.marks.indexed) {
        marks.add(
          Mark(
            '${g.id}_$i',
            g,
            m[0].toDouble(),
            m[1].toDouble(),
            m.length > 2 ? m[2].toInt() : g.color,
          ),
        );
      }
    }
  }

  final Level level;
  final Player player;
  Offset checkpoint;
  final List<Mark> marks = [];
  final List<Foe> foes;

  List<PaintSource> get paints => level.paints;
  PaintSource? get pickup => level.pickup;
  Offset get chest => level.chest;
  Offset get secret => level.secret;

  Iterable<Mark> marksOf(Group g) => marks.where((m) => identical(m.group, g));
  Group group(String id) => level.groups.firstWhere((g) => g.id == id);
  bool done(Group g) => marksOf(g).isNotEmpty && marksOf(g).every((m) => m.right);
  bool complete(String id) => done(group(id));
  bool allDone(Role role) => level.groups.where((g) => g.role == role).every(done);

  bool get canalDry {
    final g = level.crossing;
    return g != null && g.kind == 'canal' && marksOf(g).every((m) => m.mask == 0);
  }

  Iterable<Mark> get openHoles => marks.where((m) => m.group.kind == 'hole' && m.mask == black);

  /// The gate that stops a walk from [from] to [to], if any.
  Group? blockedBetween(double from, double to) {
    for (final g in level.gates) {
      if ((from < g.gateX) != (to < g.gateX) && !done(g)) return g;
    }
    return null;
  }

  bool get exitOpen => allDone(Role.goal) && allDone(Role.keep);
}

/// The next colour to fetch: one that is needed for the way ahead.
PaintSource? nextPaint(Attempt s) {
  if (s.crossed) return null;
  return s.world.paints.where((p) => !s.palette.containsKey(p.color)).firstOrNull;
}

/// What to paint next, nearest obstacle first.
Group? nextGroup(Attempt s) {
  final w = s.world, x = w.player.x;
  bool ahead(Group g) => g.role == Role.cross ? !s.crossed : g.gateX > x;
  final order = [
    for (final g in w.level.groups)
      if (g.role == Role.keep && !s.crossed) g,
    ...w.level.groups.where((g) => (g.role == Role.cross || g.role == Role.gate) && ahead(g)),
    for (final g in w.level.groups)
      if (g.role == Role.goal || g.role == Role.keep) g,
  ];
  for (var g in order) {
    if (w.done(g)) continue;
    while (g.needs != null && !w.complete(g.needs!)) {
      g = w.group(g.needs!);
    }
    return g;
  }
  return null;
}

String mission(Attempt s) {
  if (s.won) return 'Halaman kembali berwarna!';
  if (s.inside != null && s.world.done(s.inside!)) return 'Lompat untuk keluar lukisan';
  final paint = nextPaint(s);
  if (paint != null) return 'Ambil ${colorOf(paint.color).name.toLowerCase()} dari ember';
  final g = nextGroup(s);
  if (g == null) {
    return s.world.player.x < s.world.chest.dx - 2.3
        ? 'Lanjut ke seberang'
        : 'Dekati peti · lalu lompat';
  }
  final stuck = s.bucket.charges == 0 && !s.palette.values.any((n) => n != 0);
  if (stuck && s.history.isNotEmpty) return 'Tarik Balik sapuanmu';
  final marks = s.world.marksOf(g);
  final required = (marks.where((m) => !m.right).firstOrNull ?? marks.firstOrNull)?.required;
  if (required == null) return 'Pindahkan lubang ke balik ${g.look.label}';
  if (required == anyColor) return 'Beri ${g.look.label} satu warna';
  final color = colorOf(required).name.toLowerCase();
  if (g.kind == 'hole') return 'Buka dua lubang tinta';
  if (required == 0) return g.weak ? 'Biarkan arus membilas dinding' : 'Bilas ${g.look.label}';
  if (g.nest) return 'Biarkan camar mencuri $color';
  if (g.painting != null && s.inside == null) return 'Lompat ke dalam lukisan';
  if (g.remote) return 'Cap ${g.look.label} dengan $color';
  if (g.kind == 'ice') return 'Bekukan danau jadi es';
  return 'Warnai ${g.look.label} $color';
}

/// The colour the mission asks for next, 0 when it asks for none.
int missionColor(Attempt s) {
  if (s.won) return 0;
  final paint = nextPaint(s);
  if (paint != null) return paint.color;
  final g = nextGroup(s);
  if (g == null) return 0;
  final wanted = s.world.marksOf(g).where((m) => !m.right).firstOrNull?.required ?? 0;
  return wanted == 0 && g.start != 0 ? clear : math.max(0, wanted);
}

String hint(Attempt s) => s.world.level.tips[s.crossed ? 1 : 0];

/// The star may be hidden until something in the stage reveals it.
bool secretVisible(Attempt s) => switch (s.world.level.secretWhen) {
  '' => true,
  'dry' => s.crossed && s.world.canalDry,
  final id => s.world.complete(id),
};

/// Five stages per area, in order.
List<Level> parseLevels(String areasJson, String levelsJson, String pagesJson) {
  final pages = jsonDecode(pagesJson) as Map<String, dynamic>;
  final areas = [for (final a in jsonDecode(areasJson)['areas'] as List) Area.fromJson(a)];
  return [
    for (final (i, l) in (jsonDecode(levelsJson)['levels'] as List).indexed)
      Level.fromJson(
        l,
        areas[i ~/ 5],
        pages[l['stage']] == null ? null : PageArt.fromJson(pages[l['stage']]),
      ),
  ];
}
