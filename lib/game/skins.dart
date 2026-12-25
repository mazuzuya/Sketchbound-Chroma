import 'dart:ui';

import 'levels.dart';
import 'state.dart';

/// A costume of Bristle. Costumes only change looks: the hair, and the trail
/// that strokes leave.
class Skin {
  const Skin(this.id, this.label, this.aura, {this.decal = 'DECAL_STROKE', this.price = 0});

  /// Empty for Classic, otherwise the image is SKIN_[id].
  final String id;
  final String label, decal;

  /// Light around the feet of whoever wears it.
  final Color aura;

  /// In coins; 0 when it is earned by playing.
  final int price;
  String get asset => id.isEmpty ? 'BRISTLE_BASE' : 'SKIN_$id';
}

const skins = [
  Skin('', 'Classic', Color(0xffffd36b)),
  Skin('SAKURA', 'Sakura', Color(0xffff9cc4), decal: 'DECAL_SAKURA'),
  Skin('FOREST', 'Forest', Color(0xff8fe06a), decal: 'DECAL_FOREST'),
  Skin('PAPER', 'Paper', Color(0xff9fc4ff), decal: 'DECAL_PAPER'),
  Skin('LAVA', 'Lava', Color(0xffff7a2f), decal: 'DECAL_LAVA'),
  Skin('FROST', 'Frost', Color(0xff8fe3ff), decal: 'DECAL_FROST'),
  Skin('ROLLER', 'Roller', Color(0xffffc94d)),
  Skin('INK', 'Ink', Color(0xff9d8cff), decal: 'DECAL_INK'),
  Skin('TOOTHBRUSH', 'Toothbrush', Color(0xff63e6d8), decal: 'DECAL_FOAM'),
  Skin('BATIK', 'Batik', Color(0xffe0a45c), decal: 'DECAL_BATIK'),
  Skin('ROYAL', 'Royal', Color(0xff5f8bff)),
  Skin('LIDI', 'Sapu Lidi', Color(0xffd9c06a), price: 800),
  Skin('GALAXY', 'Galaxy', Color(0xffc77bff), decal: 'DECAL_GALAXY', price: 3000),
  Skin('SKETCH', 'Sketch', Color(0xffe6e6f0)),
];

Skin skinOf(String id) => skins.firstWhere((s) => s.id == id, orElse: () => skins.first);

bool ownsSkin(Skin skin, Progress progress, List<Level> levels) {
  if (skin.id.isEmpty) return true;
  if (skin.price > 0) return progress.bought.contains(skin.id);
  if (skin.id == 'SKETCH') return progress.total >= levels.length * 3;
  return levels.where((l) => l.area.skin == skin.id).every((l) => (progress.stars[l.id] ?? 0) > 0);
}

String skinCondition(Skin skin, List<Level> levels) => skin.price > 0
    ? '${skin.price} koin'
    : skin.id == 'SKETCH'
    ? 'Semua ${levels.length * 3} bintang'
    : 'Tamatkan ${levels.firstWhere((l) => l.area.skin == skin.id).area.name}';
