import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/coloring.dart';
import '../game/colors.dart';
import '../game/fx.dart' show gold;
import '../game/game.dart';
import '../game/levels.dart';
import '../game/skins.dart';
import '../game/state.dart';
import 'common.dart';

/// Every panel except the gallery and the title, centred on the scrim.
class Panel extends StatelessWidget {
  const Panel(this.game, this.m, {super.key});
  final Game game;
  final Metrics m;

  Widget _img(String key, double w, double h) => ArtImage(game.art, key, width: w, height: h);
  double get _button => m.fit(14, 4.5, 22);

  Color get _aura => switch (game.screen) {
    GameScreen.result => gold,
    GameScreen.retry => const Color(0xffff5a72),
    GameScreen.map || GameScreen.intro => skinOf(_area.skin).aura,
    GameScreen.code => const Color(0xff6bd5ff),
    _ => const Color(0xffa77bff),
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14) + MediaQuery.viewInsetsOf(context),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 490),
        child: Board(
          aura: _aura,
          child: Stack(
            children: [
              SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(m.fit(18, 5.5, 28)) + const EdgeInsets.only(top: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _content(),
                  ),
                ),
              ),
              Positioned(
                right: 10,
                top: 10,
                child: ToolButton(
                  label: 'Tutup',
                  glyph: Glyph.close,
                  size: m.fit(40, 10, 48),
                  inset: 11,
                  fill: const [Color(0xffff6a7d), Color(0xff8a1636)],
                  onTap: () => game.showScreen(null),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _content() => switch (game.screen!) {
    GameScreen.pause => [
      _title('Istirahat sejenak'),
      _hero(),
      _actions([
        ('Lanjut', () => game.showScreen(null)),
        ('Ulang stage', game.restart),
        ('Kostum', () => game.showScreen(GameScreen.skins)),
        ('Kode rahasia', () => game.showScreen(GameScreen.code)),
        ('Galeri aset', () => game.showScreen(GameScreen.gallery)),
        (game.muted ? 'Suara: mati' : 'Suara: hidup', game.toggleSound),
        ('Menu utama', game.openTitle),
      ]),
      _small('WASD / panah · E sapu · Q tarik · Spasi lompat'),
    ],
    GameScreen.map => [
      _title(_area.name),
      _areaHeader(),
      const SizedBox(height: 12),
      for (var i = game.mapPage * 5; i < game.mapPage * 5 + 5; i++)
        Padding(padding: const EdgeInsets.only(bottom: 9), child: _levelCard(i)),
      _small('3 bintang: selesai · rahasia · hemat cat'),
    ],
    GameScreen.skins => [
      _title('Lemari kostum'),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 10,
        children: [
          _chip('UI_COIN', '${game.progress.coins}'),
          _chip(
            'UI_SKIN',
            '${skins.where((s) => ownsSkin(s, game.progress, game.levels)).length}/${skins.length}',
          ),
        ],
      ),
      const SizedBox(height: 12),
      _wardrobe(),
      const SizedBox(height: 14),
      _actions([('Lanjut', () => game.showScreen(null))]),
    ],
    GameScreen.intro => _intro(),
    GameScreen.code => [
      _title('Kode rahasia'),
      SizedBox(
        height: m.short ? 56 : m.fitHeight(70, 13, 120),
        child: Aura(const Color(0xff6bd5ff), child: Center(child: _img('UI_LOCK', 70, 90))),
      ),
      const SizedBox(height: 12),
      _text(
        game.progress.unlocked
            ? 'Semua area sedang terbuka.\nMasukkan kodenya lagi untuk mengunci.'
            : 'Ketik kodenya untuk membuka semua area.',
      ),
      const SizedBox(height: 14),
      _CodeEntry(game, m),
    ],
    GameScreen.recipes => [
      _title('Buku warna'),
      _text('Belahan di tiap tetes adalah bahannya.\nTuang semuanya, dalam urutan apa pun.'),
      const SizedBox(height: 12),
      _recipes(),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Text(
          '1 tetes = 1 sapuan. Ember muat 3.\n'
          'Tarik Balik mengembalikan sapuan terbaru.\n'
          'Tahan ember untuk menumpahkan isinya.',
          textAlign: TextAlign.center,
          style: type(m.fit(12, 3.4, 16), height: 1.4, font: 'Nunito', color: muted),
        ),
      ),
      _actions([('Coba warnanya', () => game.showScreen(null))]),
    ],
    GameScreen.retry => [
      _title('Coba sapuan lain'),
      _hero(),
      _text(
        game.state.fell
            ? 'Sketsa belum bisa dipijak.\nPulihkan jalan sebelum menyeberang.'
            : 'Penghuni halaman menyentuhmu.\nSapu mereka supaya pusing, atau lompati.',
      ),
      const SizedBox(height: 14),
      _actions([('Coba lagi', game.restart), ('Peta', () => game.showScreen(GameScreen.map))]),
    ],
    GameScreen.result => _result(),
    GameScreen.gallery || GameScreen.title || GameScreen.sketch => const [],
  };

  List<Widget> _result() {
    final s = game.state, total = game.levels.length * 3;
    final last = s.levelIndex == game.levels.length - 1;
    final thrifty = s.dropsUsed <= s.world.level.budget;
    final earned = math.max(0, s.resultStars - s.previousBest) * 50;
    Widget goal(bool done, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        _img(done ? 'UI_STAR' : 'UI_STAR_EMPTY', 18, 18),
        Flexible(
          child: Text(
            text,
            style: type(m.fit(12, 3.4, 17), color: done ? cream : muted, height: 1.3),
          ),
        ),
      ],
    );
    return [
      _title('Warna kembali!', gap: 4),
      SizedBox(
        height: m.short ? 70 : m.fit(92, 29, 150),
        child: Aura(
          gold,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              for (var n = 0; n < 3; n++)
                Padding(
                  padding: EdgeInsets.only(bottom: n == 1 ? 16 : 0),
                  child: _PopIn(
                    delay: .15 + n * .22,
                    child: _img(
                      n < s.resultStars ? 'UI_STAR' : 'UI_STAR_EMPTY',
                      m.short ? 48 : m.fit(56, n == 1 ? 21 : 17, 104),
                      m.short ? 48 : m.fit(56, n == 1 ? 21 : 17, 104),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      Text(
        s.world.level.name,
        textAlign: TextAlign.center,
        style: type(m.fit(18, 5, 25), weight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      Glass(
        radius: 14,
        rim: 1,
        fill: const [Color(0x8020104a), Color(0x8020104a)],
        rimColors: const [Color(0x66ffe19a), Color(0x33ffe19a)],
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        child: Column(
          spacing: 3,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            goal(true, 'Stage selesai'),
            goal(s.secretTaken, s.secretTaken ? 'Rahasia ditemukan' : 'Masih ada bintang rahasia'),
            goal(
              thrifty,
              thrifty
                  ? 'Cat hemat · ${s.dropsUsed} tetes'
                  : 'Hemat cat: ${s.world.level.budget} tetes (kamu ${s.dropsUsed})',
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          if (earned > 0) _chip('UI_COIN', '+$earned'),
          _chip('UI_STAR', '${s.totalStars}/$total'),
          if (s.likeness case final likeness?)
            _chip('UI_RECIPE', '$likeness% · ${verdict(likeness)}'),
        ],
      ),
      if (game.newSkin case final skin?) ...[
        const SizedBox(height: 10),
        Glass(
          radius: 16,
          glow: skin.aura,
          padding: const EdgeInsets.all(8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 12,
            children: [
              SizedBox(
                width: 64,
                height: 72,
                child: Aura(skin.aura, child: Center(child: _img(skin.asset, 46, 70))),
              ),
              Flexible(child: _text('Kostum baru:\n${skin.label}!')),
            ],
          ),
        ),
      ],
      if (last && s.won)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _text(
            'Murk pulang membawa satu warna darimu.\nSeluruh buku cerita kembali hidup!',
          ),
        ),
      const SizedBox(height: 14),
      _actions([
        last ? ('Main lagi', game.restart) : ('Halaman berikut', game.nextLevel),
        if (game.newSkin case final skin?)
          (
            'Pakai ${skin.label}',
            () {
              game.pickSkin(skin);
              game.showScreen(GameScreen.skins);
            },
          ),
        ('Simpan kenangan', game.saveSouvenir),
        ('Peta', () => game.showScreen(GameScreen.map)),
      ]),
    ];
  }

  Widget _title(String text, {double gap = 12}) => Padding(
    padding: EdgeInsets.fromLTRB(34, 0, 34, gap),
    child: Column(
      children: [
        GoldText(text, m.fit(22, 6.6, 34)),
        const SizedBox(height: 3),
        const SizedBox(width: 170, height: 8, child: CustomPaint(painter: _OrnamentPainter())),
      ],
    ),
  );

  Widget _hero() {
    final h = m.short ? 64.0 : m.fitHeight(72, 21, 150);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        height: h,
        child: Aura(game.skin.aura, child: Center(child: _img(game.skin.asset, h * .7, h))),
      ),
    );
  }

  Widget _chip(String icon, String text) => Glass(
    radius: 20,
    rim: 1.2,
    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 13),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        _img(icon, 22, 22),
        Text(text, style: type(m.fit(14, 4, 19), weight: FontWeight.w800, height: 1.2)),
      ],
    ),
  );

  Widget _text(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: type(m.fit(13, 3.8, 18), height: 1.4, color: const Color(0xffeee3ff)),
  );

  Widget _small(String text) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: type(m.fit(11, 3, 14), height: 1.4, font: 'Nunito', color: muted),
    ),
  );

  /// The first action is the golden full-width one.
  Widget _actions(List<(String, VoidCallback)> items) => Column(
    children: [
      PanelButton(
        items.first.$1,
        primary: true,
        expand: true,
        fontSize: _button * 1.08,
        onTap: items.first.$2,
      ),
      if (items.length > 1) ...[
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (text, onTap) in items.skip(1))
              PanelButton(text, fontSize: _button * .88, onTap: onTap),
          ],
        ),
      ],
    ],
  );

  Widget _stars(int count, double size, double gap) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: gap,
    children: [
      for (var n = 0; n < 3; n++)
        Opacity(
          opacity: n < count ? 1 : .35,
          child: _img(n < count ? 'UI_STAR' : 'UI_STAR_EMPTY', size, size),
        ),
    ],
  );

  Area get _area => game.levels[game.mapPage * 5].area;

  /// The island with its resident, between the arrows that turn the page.
  Widget _areaHeader() {
    final h = m.short ? 70.0 : m.fitHeight(84, 15, 150);
    final stars = [
      for (var i = game.mapPage * 5; i < game.mapPage * 5 + 5; i++)
        game.progress.stars[game.levels[i].id] ?? 0,
    ].reduce((a, b) => a + b);
    Widget arrow(String label, Glyph glyph, int by) =>
        ToolButton(label: label, glyph: glyph, size: m.tool, onTap: () => game.turnMap(by));
    return Column(
      children: [
        Row(
          children: [
            arrow('Area sebelumnya', Glyph.left, -1),
            Expanded(
              child: SizedBox(
                height: h,
                child: Aura(
                  _aura,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      _img(
                        'ISLAND_${_area.biome}_${stars > 0 || game.progress.unlocked ? 'COLOR' : 'SKETCH'}',
                        double.infinity,
                        h,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: _img('NPC_${_area.npc}', h * .55, h * .55),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            arrow('Area berikutnya', Glyph.right, 1),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _area.rule,
          textAlign: TextAlign.center,
          style: type(m.fit(13, 3.7, 18), weight: FontWeight.w700, height: 1.3),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 5,
          children: [
            for (var i = 0; i < game.areaCount; i++)
              Container(
                width: i == game.mapPage ? 18 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == game.mapPage ? gold : const Color(0x66bcaee0),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const SizedBox(width: 6),
            _img('UI_STAR', 15, 15),
            Text(
              '$stars/15',
              style: type(m.fit(12, 3.3, 16), weight: FontWeight.w700, height: 1.2),
            ),
          ],
        ),
      ],
    );
  }

  Widget _levelCard(int i) {
    final level = game.levels[i], open = game.unlocked(i), here = i == game.state.levelIndex;
    return Press(
      label: open ? level.name : '${level.name}, terkunci',
      onTap: () => open ? game.loadLevel(i) : game.actions.deny('Tamatkan stage sebelumnya dulu'),
      child: Opacity(
        opacity: open ? 1 : .5,
        child: Glass(
          radius: 14,
          rim: here ? 2 : 1.1,
          glow: here ? gold : null,
          fill: here
              ? const [Color(0xff6a45c4), Color(0xff2c1866)]
              : const [Color(0xff3a2673), Color(0xff201246)],
          rimColors: here ? goldRim : const [Color(0x80ffe19a), Color(0x40ffe19a)],
          padding: const EdgeInsets.fromLTRB(7, 6, 13, 6),
          child: Row(
            spacing: 11,
            children: [
              SizedBox(
                width: m.fit(42, 11.5, 54),
                height: 28,
                child: Glass(
                  cut: true,
                  radius: 8,
                  rim: 1.2,
                  fill: open
                      ? [_aura.withValues(alpha: .85), const Color(0xff2a1660)]
                      : const [Color(0xff4d4266), Color(0xff2a2340)],
                  child: Center(
                    child: Text(
                      level.stage,
                      maxLines: 1,
                      style: type(m.fit(13, 3.6, 17), weight: FontWeight.w800, height: 1.1),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  level.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(m.fit(14, 4, 19), weight: FontWeight.w700, height: 1.2),
                ),
              ),
              if (game.progress.pages[level.id] case final likeness?)
                Text(
                  '$likeness%',
                  style: type(m.fit(12, 3.2, 15), weight: FontWeight.w800, color: gold),
                ),
              open ? _stars(game.progress.stars[level.id] ?? 0, 19, 2) : _img('UI_LOCK', 20, 20),
            ],
          ),
        ),
      ),
    );
  }

  /// A new area: who lives there and which rule is new.
  List<Widget> _intro() {
    final h = m.short ? 76.0 : m.fitHeight(100, 19, 190);
    return [
      _title(_area.name),
      SizedBox(
        height: h,
        child: Aura(
          _aura,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 14,
            children: [_img(game.skin.asset, h * .7, h), _img('NPC_${_area.npc}', h, h * .85)],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        'KEMAMPUAN BARU',
        textAlign: TextAlign.center,
        style: type(
          m.fit(10, 2.8, 13),
          weight: FontWeight.w700,
          color: muted,
        ).copyWith(letterSpacing: 2),
      ),
      GoldText(_area.rule, m.fit(17, 4.9, 25)),
      const SizedBox(height: 6),
      _text(_area.story),
      _small('Penghuni: ${_area.npcName} · Hadiah: kostum ${skinOf(_area.skin).label}'),
      const SizedBox(height: 14),
      _actions([('Mulai mewarnai', () => game.showScreen(null))]),
    ];
  }

  Widget _wardrobe() => LayoutBuilder(
    builder: (context, box) {
      const gap = 9.0;
      final columns = box.maxWidth > 380 ? 4 : 3;
      final w = ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final skin in skins) SizedBox(width: w, child: _costume(skin))],
      );
    },
  );

  Widget _costume(Skin skin) {
    final owned = ownsSkin(skin, game.progress, game.levels), worn = game.skin.id == skin.id;
    final h = m.short ? 62.0 : 84.0, note = m.fit(10, 2.7, 13);
    final picture = Center(child: _img(skin.asset, 62, h));
    return Press(
      label: 'Kostum ${skin.label}',
      onTap: () => game.pickSkin(skin),
      child: Glass(
        radius: 14,
        rim: worn ? 2.4 : 1.1,
        glow: worn ? skin.aura : null,
        fill: [
          skin.aura.withValues(alpha: owned ? .5 : .2),
          const Color(0xff1a0f3a),
        ],
        rimColors: worn ? goldRim : const [Color(0x80ffe19a), Color(0x40ffe19a)],
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            SizedBox(
              height: h,
              child: worn
                  ? Aura(skin.aura, child: picture)
                  : Opacity(opacity: owned ? 1 : .38, child: picture),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(skin.label, style: type(m.fit(12, 3.3, 16), weight: FontWeight.w800)),
            ),
            SizedBox(
              height: note * 2.5,
              child: Text(
                worn
                    ? 'Dipakai'
                    : owned
                    ? 'Pakai'
                    : skinCondition(skin, game.levels),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: type(note, height: 1.15, color: worn ? gold : muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const _effects = {
    3: 'Memantulkan',
    6: 'Menumbuhkan',
    5: 'Melayangkan',
    7: 'Mengokohkan',
    12: 'Membekukan',
    9: 'Melembutkan',
    11: 'Memantulkan',
    13: 'Melayangkan',
    14: 'Menumbuhkan',
  };

  Widget _recipes() => LayoutBuilder(
    builder: (context, box) {
      const gap = 8.0;
      final columns = box.maxWidth > 330 ? 3 : 2;
      final w = ((box.maxWidth - gap * (columns - 1)) / columns).floorToDouble();
      Widget card(int mask, String note) => SizedBox(
        width: w,
        child: Glass(
          radius: 14,
          rim: 1.1,
          fill: [colorOf(mask).color.withValues(alpha: .42), const Color(0xff1a0f3a)],
          rimColors: const [Color(0x99ffe19a), Color(0x40ffe19a)],
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 5),
          child: Column(
            children: [
              FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    DropIcon(game.art, mask, width: 32, height: 42),
                    if (partsOf(mask).length > 1) ...[
                      const SizedBox.square(
                        dimension: 13,
                        child: GlyphIcon(Glyph.right, color: gold),
                      ),
                      DropIcon(game.art, mask, width: 32, height: 42, solid: true),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                child: Text(
                  colorOf(mask).name,
                  style: type(m.fit(13, 3.7, 17), weight: FontWeight.w800, height: 1.2),
                ),
              ),
              FittedBox(
                child: Text(note, style: type(m.fit(10, 2.9, 13), color: muted, height: 1.2)),
              ),
            ],
          ),
        ),
      );
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final e in _effects.entries) card(e.key, e.value),
          card(black, 'Membuka lubang'),
          card(clear, 'Membilas'),
        ],
      );
    },
  );
}

/// A line with a diamond in the middle, under every heading.
class _OrnamentPainter extends CustomPainter {
  const _OrnamentPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), paint = Paint()..color = gold;
    canvas.drawPath(
      Path()..addPolygon([
        c + const Offset(0, -4),
        c + const Offset(5, 0),
        c + const Offset(0, 4),
        c + const Offset(-5, 0), //
      ], true),
      paint,
    );
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()..addPolygon([
          c + Offset(side * 10, -1),
          c + Offset(side * size.width / 2, 0),
          c + Offset(side * 10, 1), //
        ], true),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_OrnamentPainter old) => false;
}

/// Lets its child land with a bounce after [delay] seconds.
class _PopIn extends StatelessWidget {
  const _PopIn({required this.delay, required this.child});
  final double delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final total = delay + .5;
    return TweenAnimationBuilder(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: (total * 1000).round()),
      curve: Interval(delay / total, 1, curve: Curves.easeOutBack),
      builder: (context, t, child) => Transform.scale(
        scale: t < .01 ? 0 : 1 + (1 - t) * 1.6,
        child: Opacity(opacity: t.clamp(0, 1), child: child),
      ),
      child: child,
    );
  }
}

class _CodeEntry extends StatefulWidget {
  const _CodeEntry(this.game, this.m);
  final Game game;
  final Metrics m;
  @override
  State<_CodeEntry> createState() => _CodeEntryState();
}

class _CodeEntryState extends State<_CodeEntry> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    if (!widget.game.enterCode(_text.text)) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.m.fit(20, 6, 30);
    return Column(
      spacing: 16,
      children: [
        Glass(
          cut: true,
          radius: 12,
          rim: 1.6,
          fill: const [Color(0xff120a2a), Color(0xff20124a)],
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _text,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 12,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.characters,
            cursorColor: gold,
            style: type(size, weight: FontWeight.w800, color: gold).copyWith(letterSpacing: 4),
            decoration: InputDecoration(
              border: InputBorder.none,
              counterText: '',
              hintText: 'KODE',
              hintStyle: type(
                size,
                weight: FontWeight.w800,
                color: const Color(0x40ffe19a),
              ).copyWith(letterSpacing: 4),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ),
        PanelButton(
          'Buka',
          primary: true,
          expand: true,
          fontSize: widget.m.fit(15, 4.8, 23),
          onTap: _submit,
        ),
      ],
    );
  }
}
