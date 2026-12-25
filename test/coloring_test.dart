import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/coloring.dart';
import 'package:mewarnai/game/colors.dart';

import 'support.dart';

void main() {
  test('amounts change the paint, repeats of the whole mix do not', () {
    expect(blend([0, 1, 1, 0, 0]), colorOf(6).color);
    expect(blend([1, 1, 0, 0, 0]), colorOf(3).color);
    expect(blend([2, 0, 2, 0, 0]), colorOf(5).color);
    expect(blend([0, 2, 1, 0, 0]), isNot(blend([0, 1, 1, 0, 0])));
    expect(blend([0, 0, 0, 0, 3]), colorOf(black).color);
    expect(blend([0, 0, 0, 2, 0]), colorOf(white).color);
  });

  test('similarity follows the eye', () {
    int alike(List<int> a, List<int> b) => similarity(blend(a), blend(b));
    expect(alike([1, 1, 0, 0, 0], [2, 2, 0, 0, 0]), 100);
    expect(alike([1, 1, 0, 0, 0], [1, 2, 0, 0, 0]), inInclusiveRange(70, 94));
    expect(alike([0, 1, 1, 0, 0], [0, 1, 0, 0, 0]), lessThan(passMark));
    expect(alike([1, 0, 0, 0, 0], [0, 0, 1, 0, 0]), lessThan(30));
    expect(alike([0, 0, 0, 1, 0], [0, 0, 0, 0, 1]), lessThan(10));
  });

  test('every page has a sketch, a thing to bring to life and a perfect answer', () {
    final levels = loadLevels();
    expect({for (final l in levels) l.page!.src}, hasLength(50));
    for (final (i, l) in levels.indexed) {
      final page = l.page!;
      expect(File(page.src).existsSync(), isTrue, reason: page.src);
      expect(l.groups.map((g) => g.id), contains(page.group), reason: l.stage);
      expect(page.colors.length, inInclusiveRange(3, 6));
      final c = Coloring(page, area: i ~/ 5, mark: '');
      for (var a = 0; a < c.length; a++) {
        c.pot.clear();
        for (final (t, n) in c.recipes[a].indexed) {
          for (var k = 0; k < n; k++) {
            expect(c.add(tubes[t]), isTrue);
          }
        }
        c.selected = a;
        expect(c.match, 100, reason: '${l.stage} area $a');
        // The paint is close to the picture it was made from.
        expect(similarity(c.targets[a], page.colors[a]), greaterThan(65), reason: '${l.stage} $a');
        c.fill(a, c.mixed!);
      }
      expect((c.complete, c.score), (true, 100));
    }
  });

  test('following the advice leads to the right mix', () {
    for (final (i, l) in loadLevels().indexed) {
      final c = Coloring(l.page!, area: i ~/ 5, mark: '');
      for (var a = 0; a < c.length; a++) {
        c.selected = a;
        c.pot.clear();
        for (var step = 0; step < 20 && c.match < 100; step++) {
          final words = c.advice.split(' ');
          final tube = tubes.where((t) => colorOf(t).name.toLowerCase() == words.last).firstOrNull;
          if (tube == null) break;
          words.first == 'Kurangi' ? c.pot.remove(tube) : c.add(tube);
        }
        expect(c.match, 100, reason: '${l.stage} area $a ${c.recipes[a]}');
      }
    }
  });
}
