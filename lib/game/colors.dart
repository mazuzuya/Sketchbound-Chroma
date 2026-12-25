import 'dart:ui';

import 'state.dart';

/// Pigment sets, not ratios: repeated drops add charges, not hue.
const red = 1, yellow = 2, blue = 4, white = 8, black = 16, clear = 32;

/// Marks with this requirement accept any colour.
const anyColor = -1;

class Pigment {
  const Pigment(this.name, this.color, this.key);
  final String name;
  final Color color;
  final String key;
}

const Map<int, Pigment> pigments = {
  0: Pigment('Kosong', Color(0xffede1ca), 'UI_BUCKET'),
  1: Pigment('Merah', Color(0xffe5383b), 'UI_RED'),
  2: Pigment('Kuning', Color(0xffffc914), 'UI_YELLOW'),
  4: Pigment('Biru', Color(0xff2f8fef), 'UI_BLUE'),
  3: Pigment('Oranye', Color(0xffff8a1f), 'UI_ORANGE'),
  6: Pigment('Hijau', Color(0xff5dbb52), 'UI_GREEN'),
  5: Pigment('Ungu', Color(0xff8a4fd3), 'UI_PURPLE'),
  7: Pigment('Coklat', Color(0xff8a5a33), 'UI_BROWN'),
  8: Pigment('Putih', Color(0xfff7f3ea), 'UI_WHITE'),
  9: Pigment('Merah muda', Color(0xffffb3c7), 'UI_PINK'),
  12: Pigment('Biru muda', Color(0xffbde9ff), 'UI_CYAN'),
  10: Pigment('Krem', Color(0xffffeb9a), 'UI_WHITE'),
  11: Pigment('Persik', Color(0xffffbd8a), 'UI_WHITE'),
  13: Pigment('Lavender', Color(0xffc7a3f5), 'UI_WHITE'),
  14: Pigment('Mint', Color(0xff9be8b4), 'UI_WHITE'),
  15: Pigment('Susu coklat', Color(0xffcfa684), 'UI_WHITE'),
  16: Pigment('Hitam', Color(0xff2b2733), 'UI_BLACK'),
  32: Pigment('Bening', Color(0xffe3faff), 'UI_CLEAR'),
};

Pigment colorOf(int mask) => pigments[mask] ?? pigments[mask & 7] ?? pigments[0]!;

/// The colours a mix is made of, in the order they are shown side by side.
List<int> partsOf(int mask) => mask <= 0 || mask >= black
    ? [if (mask > 0) mask]
    : [
        for (final c in const [red, yellow, blue, white])
          if (mask & c != 0) c,
      ];

/// Pictures of drops. Mixes are shown as slices of their parts.
final dropAssets = {
  for (final p in pigments.entries)
    if (p.key != 0) p.value.key,
};

/// Black swallows every colour and clear washes everything out.
int mix(int a, int b) {
  final m = a | b;
  return m & clear != 0
      ? clear
      : m & black != 0
      ? black
      : m;
}

/// What a mark looks like after a stroke: clear turns it back into a sketch.
int paintOver(int mark, int stroke) => stroke == clear ? 0 : mix(mark, stroke);

bool satisfies(int mask, int required) {
  if (required == anyColor) return mask != 0;
  if (mask == required) return true;
  // Cream still works as yellow and milk brown as brown. Every other pastel is
  // a colour of its own.
  return (mask == 10 || mask == 15) && mask & 7 == required;
}

/// How useful [stroke] is on a mark: 0 finishes it, 1 brings it closer,
/// 2 spoils it, 3 it is right already.
int strokeRank(int mask, int required, int stroke) {
  if (satisfies(mask, required)) return 3;
  final next = paintOver(mask, stroke);
  if (satisfies(next, required)) return 0;
  return required > 0 && next != mask && next < black && next & ~required == 0 ? 1 : 2;
}

bool addDrop(Bucket bucket, int mask) {
  if (bucket.charges >= 3) return false;
  bucket.mask = mix(bucket.mask, mask);
  bucket.charges++;
  return true;
}

int takeStroke(Bucket bucket) {
  if (bucket.charges == 0) return 0;
  final mask = bucket.mask;
  if (--bucket.charges == 0) bucket.mask = 0;
  return mask;
}

/// Spends one stroke on [mark] and, for a stamp, on every mark in [copies].
bool applyStroke(
  Bucket bucket,
  Mark mark,
  List<Stroke> history, {
  Iterable<Mark> copies = const [],
}) {
  final mask = takeStroke(bucket);
  if (mask == 0) return false;
  final touched = [mark, ...copies];
  history.add(Stroke(mark, mask, {for (final m in touched) m: m.mask}));
  for (final m in touched) {
    m.mask = paintOver(m.mask, mask);
  }
  return true;
}

/// Undoes the newest stroke. `returned` is false when the bucket was full.
({Stroke stroke, bool returned})? reverseStroke(Bucket bucket, List<Stroke> history) {
  if (history.isEmpty) return null;
  final last = history.removeLast();
  last.previous.forEach((mark, mask) => mark.mask = mask);
  return (stroke: last, returned: addDrop(bucket, last.mask));
}
