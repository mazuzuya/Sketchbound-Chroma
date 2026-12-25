// Renders the game's tonal feedback to assets/audio/*.wav.
// Run from the project root: dart run tool/generate_sounds.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const rate = 44100;

class Note {
  const Note(this.freq, this.duration, [this.delay = 0, this.triangle = false]);
  final double freq, duration, delay;
  final bool triangle;
}

const sounds = {
  'win': [Note(523, .32), Note(659, .32, .09), Note(784, .32, .18), Note(1047, .32, .27)],
  'paint': [Note(660, .13), Note(880, .17, .06)],
  'undo': [Note(780, .1), Note(520, .16, .06)],
  'deny': [Note(180, .09, 0, true)],
  'jump': [Note(440, .13, 0, true)],
  'collect': [Note(880, .12), Note(1175, .2, .07)],
  'tap': [Note(460, .075, 0, true)],
};

/// 6 ms linear attack to .16, exponential decay to .001, 20 ms tail.
double sample(Note n, double t) {
  t -= n.delay;
  if (t < 0 || t > n.duration + .02) return 0;
  const attack = .006, peak = .16, floor = .001;
  final gain = t < attack
      ? peak * t / attack
      : peak * math.pow(floor / peak, math.min(1, (t - attack) / (n.duration - attack)));
  final phase = n.freq * t % 1;
  final wave = n.triangle
      ? (phase < .25
            ? 4 * phase
            : phase < .75
            ? 2 - 4 * phase
            : 4 * phase - 4)
      : math.sin(2 * math.pi * phase);
  return gain * wave;
}

void main() {
  for (final MapEntry(key: name, value: notes) in sounds.entries) {
    final length = notes.map((n) => n.delay + n.duration + .02).reduce(math.max);
    final count = (length * rate).ceil();
    final data = ByteData(44 + count * 2);
    void text(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    data.setUint32(4, 36 + count * 2, Endian.little);
    text(8, 'WAVEfmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    text(36, 'data');
    data.setUint32(40, count * 2, Endian.little);
    for (var i = 0; i < count; i++) {
      final v = notes.fold(0.0, (sum, n) => sum + sample(n, i / rate));
      data.setInt16(44 + i * 2, (v.clamp(-1, 1) * 32767).round(), Endian.little);
    }
    File('assets/audio/$name.wav').writeAsBytesSync(data.buffer.asUint8List());
    stdout.writeln('$name.wav  ${(length * 1000).round()} ms');
  }
}
