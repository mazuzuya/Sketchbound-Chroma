import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/colors.dart';
import 'package:mewarnai/game/levels.dart';
import 'package:mewarnai/game/state.dart';

void main() {
  late Bucket bucket;
  late List<Stroke> history;
  late List<Mark> marks;
  setUp(() {
    bucket = Bucket();
    history = [];
    final group = Group('bridge', {'kind': 'bridge', 'marks': []}, 6);
    marks = [
      for (final id in ['a', 'b', 'c']) Mark(id, group, 0, 0, 6),
    ];
  });
  void expectBucket(int mask, int charges) =>
      expect((bucket.mask, bucket.charges), (mask, charges));
  bool undo() => reverseStroke(bucket, history)!.returned;

  test('blue, yellow, blue paints three greens and gives two back', () {
    for (final d in [4, 2, 4]) {
      expect(addDrop(bucket, d), isTrue);
    }
    expectBucket(6, 3);
    expect(addDrop(bucket, 1), isFalse);
    for (final m in marks) {
      applyStroke(bucket, m, history);
    }
    expectBucket(0, 0);
    undo();
    undo();
    expectBucket(6, 2);
    expect(marks[0].mask, 6);
  });

  test('red plus two borrowed blues is purple', () {
    addDrop(bucket, 4);
    addDrop(bucket, 4);
    applyStroke(bucket, marks[0], history);
    applyStroke(bucket, marks[1], history);
    addDrop(bucket, 1);
    undo();
    undo();
    expectBucket(5, 3);
  });

  test('taking back only the red keeps the yellow lantern lit', () {
    addDrop(bucket, 2);
    applyStroke(bucket, marks[0], history);
    addDrop(bucket, 1);
    applyStroke(bucket, marks[1], history);
    undo();
    addDrop(bucket, 2);
    expectBucket(3, 2);
    expect(marks[0].mask, 2);
  });

  test('white freezes blue, clear rinses, black swallows', () {
    expect(paintOver(blue, white), 12);
    expect(paintOver(7, clear), 0);
    expect(mix(red | yellow, black), black);
    expect(satisfies(10, yellow), isTrue, reason: 'pale yellow is still yellow');
    expect(satisfies(9, red), isFalse, reason: 'pink is a colour of its own');
    expect(satisfies(5, anyColor), isTrue);
    expect(satisfies(0, anyColor), isFalse);
  });

  test('one undo takes back a whole stamp', () {
    addDrop(bucket, 7);
    applyStroke(bucket, marks[0], history, copies: marks.skip(1));
    expect(marks.map((m) => m.mask), everyElement(7));
    undo();
    expect(marks.map((m) => m.mask), everyElement(0));
    expectBucket(7, 1);
  });

  test('every mix knows its halves, and pouring them makes it', () {
    expect(partsOf(6), [2, 4]);
    expect(partsOf(13), [1, 4, 8]);
    expect(partsOf(red), [red]);
    expect(partsOf(black), [black]);
    for (var mask = 1; mask < black; mask++) {
      expect(partsOf(mask).fold(0, mix), mask);
    }
  });

  test('pastels are colours of their own', () {
    for (final (pastel, plain) in [(11, 3), (13, 5), (14, 6)]) {
      expect(satisfies(pastel, pastel), isTrue);
      expect(satisfies(plain, pastel), isFalse);
      expect(satisfies(pastel, plain), isFalse);
    }
  });
}
