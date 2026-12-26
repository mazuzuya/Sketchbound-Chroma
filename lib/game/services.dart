import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'colors.dart';
import 'state.dart';

typedef SavedGame = ({Progress progress, bool muted});

/// Device features the game uses. Failing ones never stop the game.
class GameServices {
  static const _device = MethodChannel('bristle/device');
  static const _saveKey = 'bristle.save.v1';

  /// One file per sound: assets/audio/`name`.mp3.
  static const sounds = [
    'tap', 'deny', 'buy', //
    'pour', 'mix', 'spill', 'paint', 'undo', 'erase', 'seal', 'restore',
    'step', 'jump', 'land', 'fall', 'portal',
    'collect', 'star', 'hit', 'hurt', 'steal', 'alert',
    'win', 'lose',
  ];

  /// Music in assets/audio/bgm1.mp3 … bgm4.mp3.
  static const trackCount = 4;

  final Map<String, List<AudioPlayer>> _players = {};
  final Map<String, int> _next = {};

  AudioPlayer? _bgm;
  int? _wanted, _loaded;
  bool _hidden = false;
  Future<void> _musicQueue = Future.value();

  Future<void> initSound(double volume) async {
    try {
      // Mix with the player's own music instead of stopping it.
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
      );
      final bgm = AudioPlayer();
      await bgm.setReleaseMode(ReleaseMode.loop);
      // Quieter than the effects, so they stay readable over it.
      await bgm.setVolume(volume * .6);
      _bgm = bgm;
      _syncMusic();
    } catch (e) {
      debugPrint('Musik tidak tersedia: $e');
    }
    for (final name in sounds) {
      // One broken file only silences itself.
      try {
        final voices = <AudioPlayer>[];
        for (var i = 0; i < 2; i++) {
          final p = AudioPlayer();
          await p.setPlayerMode(PlayerMode.lowLatency);
          await p.setReleaseMode(ReleaseMode.stop);
          await p.setVolume(volume);
          await p.setSource(AssetSource('audio/$name.mp3'));
          voices.add(p);
        }
        _players[name] = voices;
      } catch (e) {
        debugPrint('Suara $name tidak tersedia: $e');
      }
    }
  }

  /// Plays music [track] (1 … [trackCount]) in a loop; null pauses it.
  void music(int? track) {
    _wanted = track;
    _syncMusic();
  }

  /// Holds the music while the app is in the background.
  set hidden(bool value) {
    _hidden = value;
    _syncMusic();
  }

  /// One change at a time, always towards the latest wish.
  void _syncMusic() {
    final bgm = _bgm;
    if (bgm == null) return;
    _musicQueue = _musicQueue.then((_) async {
      try {
        final track = _wanted;
        if (track == null || _hidden) {
          await bgm.pause();
        } else if (track == _loaded) {
          await bgm.resume();
        } else {
          await bgm.stop();
          await bgm.play(AssetSource('audio/bgm$track.mp3'));
          _loaded = track;
        }
      } catch (e) {
        debugPrint('Musik gagal: $e');
      }
    });
  }

  Future<void> play(String kind) async {
    final name = sounds.contains(kind) ? kind : 'tap';
    final voices = _players[name];
    if (voices == null) return;
    final i = _next[name] ?? 0;
    _next[name] = (i + 1) % voices.length;
    try {
      await voices[i].stop();
      await voices[i].resume();
    } catch (e) {
      debugPrint('Suara gagal: $e');
    }
  }

  /// Durations in ms: on, off, on, ...
  Future<void> vibrate(List<int> pattern) async {
    try {
      await _device.invokeMethod('vibrate', pattern);
    } on MissingPluginException {
      await HapticFeedback.lightImpact();
    } catch (_) {}
  }

  /// Lets the player pick where to store a file. False if they cancelled.
  Future<bool> saveFile(Uint8List bytes, String name, String mime) async =>
      await _device.invokeMethod<bool>('saveFile', {'bytes': bytes, 'name': name, 'mime': mime}) ??
      false;

  Future<SavedGame?> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_saveKey);
      return raw == null ? null : decodeSave(raw);
    } catch (e) {
      debugPrint('Progres tidak terbaca: $e');
      return null;
    }
  }

  Future<bool> save(Progress progress, bool muted) async {
    try {
      return await (await SharedPreferences.getInstance()).setString(
        _saveKey,
        encodeSave(progress, muted),
      );
    } catch (_) {
      return false;
    }
  }
}

String encodeSave(Progress progress, bool muted) => jsonEncode({
  'version': 1,
  'progress': {
    'stars': progress.stars,
    'coins': progress.coins,
    'bought': progress.bought.toList(),
    'skin': progress.skin,
    'sky': progress.sky,
    'unlocked': progress.unlocked,
    'pages': progress.pages,
  },
  'muted': muted,
});

SavedGame? decodeSave(String raw) {
  final json = jsonDecode(raw);
  if (json is! Map || json['version'] != 1 || json['progress'] is! Map) return null;
  Map<String, int> scores(String key, int most) => {
    if (json['progress'][key] case final Map saved)
      for (final e in saved.entries)
        if (e.value case final int n when n >= 0 && n <= most) '${e.key}': n,
  };
  final {'coins': coins, 'bought': bought, 'skin': skin, 'sky': sky} = {
    'coins': null, 'bought': null, 'skin': null, 'sky': null, //
    ...json['progress'] as Map,
  };
  return (
    progress: Progress(
      stars: scores('stars', 3),
      pages: scores('pages', 100),
      coins: coins is num ? coins.toInt().clamp(0, 99999) : 0,
      bought: {if (bought is List) ...bought.whereType<String>()},
      skin: skin is String ? skin : '',
      unlocked: (json['progress'] as Map)['unlocked'] == true,
      sky: sky is int && pigments.containsKey(sky) ? sky : 0,
    ),
    muted: json['muted'] == true,
  );
}
