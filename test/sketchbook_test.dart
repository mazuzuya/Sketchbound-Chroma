import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/main.dart';

import 'support.dart';

const _tubes = ['merah', 'kuning', 'biru', 'putih', 'hitam'];

void main() {
  testWidgets('a page is mixed, rubbed in, judged and brought to life by touch', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(450, 800);
    addTearDown(t.view.reset);
    final g = TestGame(start: 0)..autoPages = false;
    await t.runAsync(loadFonts);
    await t.pumpWidget(BristleApp(g));
    Future<void> frame([int n = 1]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> open() async {
      g.openPage(g.state.world.marks.last);
      // The picture is decoded outside the test's own clock.
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
        await frame(3);
      }
    }

    Future<void> tap(String label) async {
      await t.tap(find.bySemanticsLabel(label));
      await frame();
    }

    await frame();
    await open();
    final page = g.state.page!;
    Rect paper() => t.getRect(find.bySemanticsLabel('Halaman sketsa'));
    Future<void> mix(int area) async {
      await tap('Kosongkan');
      for (final (i, n) in page.recipes[area].indexed) {
        for (var k = 0; k < n; k++) {
          await tap('Tambah ${_tubes[i]}');
        }
      }
      expect(page.match, 100);
    }

    /// Rubs in rows; most start on blank paper or on another area, which must
    /// not matter.
    Future<void> rub({double from = 0, double to = 1}) async {
      for (var y = from; y < to; y += .06) {
        for (var x = .06; x < 1; x += .1) {
          final finger = await t.startGesture(paper().topLeft + Offset(x, y) * paper().width);
          await finger.moveBy(Offset(paper().width * .12, 0));
          await finger.up();
        }
      }
      await frame();
    }

    // Without paint in the pot nothing is painted.
    await rub(to: .3);
    expect(page.left, page.length);

    // Half an area, a look at another one, and the other half.
    page.selected = 0;
    await mix(0);
    final spot = paper().topLeft + const Offset(.35, .13) * paper().width;
    await t.tapAt(spot);
    await frame();
    expect((page.selected, page.painted[0]), (0, null));
    await rub(to: .45);
    await tap('Bagian 2');
    await tap('Bagian 1');
    await rub(from: .4);
    expect(page.painted[0], page.targets[0]);

    // The closed book remembers finished areas.
    await tap('Tutup');
    await open();
    expect(g.state.page, same(page));
    for (var area = 1; area < page.length; area++) {
      expect(page.selected, area);
      await mix(area);
      await rub();
      expect(page.painted[area], page.targets[area]);
    }
    await frame(40);
    await tap('Selesai!');
    await frame(70);
    expect(page.score, 100);
    await tap('Hidupkan!');
    await frame(3);
    expect((g.screen, g.state.likeness), (null, page.score));
  });
}
