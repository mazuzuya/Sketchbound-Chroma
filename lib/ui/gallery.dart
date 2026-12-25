import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/art.dart';
import '../game/game.dart';
import 'common.dart';

/// Browser for all 200 images; sheets play their ten frames.
class Gallery extends StatelessWidget {
  const Gallery(this.game, this.m, {super.key});
  final Game game;
  final Metrics m;

  @override
  Widget build(BuildContext context) {
    final gap = m.short ? 6.0 : 10.0, item = game.galleryItem;
    final footer = type(m.fit(14, 4, 20));
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 850),
          child: Board(
            child: Padding(
              padding: EdgeInsets.all(m.short ? 9 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: gap,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: GoldText(
                          'Galeri · ${game.art.inventory.length} aset',
                          m.fit(20, 5.5, 30),
                        ),
                      ),
                      ToolButton(
                        label: 'Tutup galeri',
                        glyph: Glyph.close,
                        size: m.tool,
                        onTap: () => game.showScreen(null),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      for (final g in galleryGroups)
                        Expanded(
                          child: PanelButton(
                            g,
                            expand: true,
                            selected: g == game.galleryGroup,
                            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
                            fontSize: m.fit(12, 3.4, 17),
                            onTap: () => game.pickGallery(0, group: g),
                          ),
                        ),
                    ],
                  ),
                  Expanded(child: _preview(item)),
                  Text(
                    item.label,
                    textAlign: TextAlign.center,
                    style: type(m.fit(14, 4, 20), weight: FontWeight.w800, height: 1.15),
                  ),
                  _thumbs(item),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 12,
                    children: [
                      ToolButton(
                        label: 'Aset sebelumnya',
                        glyph: Glyph.left,
                        size: m.tool,
                        onTap: () => game.pickGallery(game.galleryIndex - 1),
                      ),
                      Text('${game.galleryIndex + 1} / ${game.galleryItems.length}', style: footer),
                      ToolButton(
                        label: 'Aset berikutnya',
                        glyph: Glyph.right,
                        size: m.tool,
                        onTap: () => game.pickGallery(game.galleryIndex + 1),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: PanelButton(
                            'Simpan',
                            fontSize: m.narrow ? m.fit(12, 3.4, 16) : m.fit(14, 4.5, 22),
                            padding: m.narrow ? const EdgeInsets.all(5) : null,
                            onTap: game.downloadAsset,
                          ),
                        ),
                      ),
                      if (item.sheet)
                        Press(
                          label: 'Simpan data frame JSON',
                          onTap: () => game.downloadAsset(frames: true),
                          child: SizedBox.square(
                            dimension: 44,
                            child: Glass(
                              radius: 12,
                              child: Center(child: Text('JSON', style: type(m.fit(11, 3, 15)))),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(AssetInfo item) => Glass(
    radius: 14,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _CheckerPainter())),
          ),
          Positioned.fill(child: CustomPaint(painter: _AssetPainter(game, item, 6, animate: true))),
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xd91d1142),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
                child: ListenableBuilder(
                  listenable: game,
                  builder: (context, _) => Text(_frameLabel(item), style: type(m.fit(11, 3.2, 15))),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  String _frameLabel(AssetInfo item) {
    final anim = game.art.animations[item.key], image = game.art.images[item.key];
    if (image == null) return 'Memuat gambar…';
    if (anim == null) return '${image.width} × ${image.height}';
    final n = anim.frames.length;
    return '${(game.galleryTime * anim.fps).floor() % n + 1} / $n frame';
  }

  Widget _thumbs(AssetInfo chosen) {
    final columns = m.narrow ? 3 : 6, height = m.short ? 44.0 : m.fitHeight(44, 15, 80);
    final page = game.galleryPage, start = game.galleryPageStart;
    Widget cell(int i) {
      if (i >= page.length) return const SizedBox();
      final selected = page[i].key == chosen.key;
      return Press(
        label: page[i].label,
        onTap: () => game.pickGallery(start + i),
        child: Glass(
          radius: 10,
          rim: selected ? 2.5 : 1,
          glow: selected ? const Color(0xffffb52e) : null,
          fill: const [Color(0xff6b55a8), Color(0xff3a2673)],
          padding: const EdgeInsets.all(4),
          child: CustomPaint(size: Size.infinite, painter: _AssetPainter(game, page[i], 3)),
        ),
      );
    }

    return Column(
      spacing: 12,
      children: [
        for (var row = 0; row < math.max(1, (page.length / columns).ceil()); row++)
          SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                for (var i = 0; i < columns; i++) Expanded(child: cell(row * columns + i)),
              ],
            ),
          ),
      ],
    );
  }
}

class _AssetPainter extends CustomPainter {
  _AssetPainter(this.game, this.item, this.inset, {this.animate = false}) : super(repaint: game);
  final Game game;
  final AssetInfo item;
  final double inset;
  final bool animate;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (item.sheet) {
      drawAnimation(
        canvas,
        game.art,
        item.key,
        animate ? game.galleryTime : 0,
        size.width / 2,
        size.height * .95,
        size.height * .86,
        forceLoop: true,
      );
    } else {
      drawArt(
        canvas,
        game.art,
        item.key,
        inset,
        inset,
        size.width - inset * 2,
        size.height - inset * 2,
      );
    }
  }

  @override
  bool shouldRepaint(_AssetPainter old) => old.item != item;
}

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xfff2e2c6));
    final dark = Paint()..color = const Color(0xffead7b7);
    for (var y = 0; y * 12 < size.height; y++) {
      for (var x = (y + 1) % 2; x * 12 < size.width; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * 12, y * 12, 12, 12), dark);
      }
    }
  }

  @override
  bool shouldRepaint(_CheckerPainter old) => false;
}
