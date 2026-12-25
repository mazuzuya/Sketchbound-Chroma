import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/solver.dart';

import 'support.dart';

/// Proves that every stage can be finished with all three stars.
/// `flutter test test/solve_test.dart --dart-define=WRITE=true` also stores the
/// fewest drops needed as each stage's budget.
void main() {
  test('all 50 stages can be finished with three stars', () {
    final levels = loadLevels();
    expect(levels, hasLength(50));
    final json = jsonDecode(asset('levels')) as Map<String, dynamic>;
    final failed = <String>[];
    final report = StringBuffer();
    for (final (i, level) in levels.indexed) {
      final solver = Solver(level);
      final watch = Stopwatch()..start();
      final best = solver.best();
      if (best == null) {
        final plain = solver.best(withSecret: false);
        failed.add('${level.stage}: ${plain == null ? 'cannot be won' : 'star out of reach'}');
        continue;
      }
      json['levels'][i]['budget'] = best.drops;
      report.writeln(
        '${level.stage} ${level.name}: ${best.drops} drops, '
        '${best.steps.length} steps, ${watch.elapsedMilliseconds} ms  '
        '${best.steps.map((s) => '${s.act.name}${s.value}').join(' ')}',
      );
      if (level.budget != best.drops) {
        failed.add('${level.stage}: budget ${level.budget}, fewest ${best.drops}');
      }
    }
    if (const bool.fromEnvironment('WRITE')) {
      final lines = [for (final l in json['levels'] as List) jsonEncode(l)].join(',\n');
      File('assets/json/levels.json').writeAsStringSync('{"version":2,"levels":[\n$lines\n]}\n');
      File('build/solutions.txt').writeAsStringSync('$report\n${failed.join('\n')}');
      return;
    }
    expect(failed, isEmpty);
  });
}
