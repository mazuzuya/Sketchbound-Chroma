// Fills assets/audio/ with silent placeholder MP3s. Files that exist are kept,
// so running it never overwrites real sounds.
// Run from the project root: dart run tool/generate_sounds.dart
import 'dart:io';
import 'dart:typed_data';

// Keep in step with GameServices.sounds and trackCount.
const sounds = ['tap', 'deny', 'buy', 'pour', 'mix', 'spill', 'paint', 'undo', 'erase', 'seal', 'restore', 'step', 'jump', 'land', 'fall', 'portal', 'collect', 'star', 'hit', 'hurt', 'steal', 'alert', 'win', 'lose'];
const trackCount = 4;

/// Silent MPEG-1 Layer III frames: 128 kbps, 44.1 kHz, mono, 26 ms each.
Uint8List silence(int frames) {
  const size = 417;
  final data = Uint8List(frames * size);
  for (var i = 0; i < frames; i++) {
    data.setAll(i * size, const [0xff, 0xfb, 0x90, 0xc4]);
  }
  return data;
}

void main() {
  final files = {
    for (final name in sounds) name: 4,
    for (var i = 1; i <= trackCount; i++) 'bgm$i': 40,
  };
  for (final MapEntry(key: name, value: frames) in files.entries) {
    final file = File('assets/audio/$name.mp3');
    if (file.existsSync()) continue;
    file.writeAsBytesSync(silence(frames));
    stdout.writeln('$name.mp3');
  }
}
