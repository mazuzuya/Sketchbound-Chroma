import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mewarnai/game/art.dart';
import 'package:mewarnai/game/colors.dart';
import 'package:mewarnai/game/skins.dart';

import 'support.dart';

void main() {
  final art = Art.parse(asset('assets'));

  test('200 distinct images are present', () {
    expect(art.inventory, hasLength(200));
    expect({for (final a in art.inventory) a.src}, hasLength(200));
    for (final a in art.inventory) {
      expect(File(a.src).existsSync(), isTrue, reason: a.src);
    }
  });

  test('50 sheets have ten frames each', () {
    final sheets = art.inventory.where((a) => a.sheet).toList();
    expect(sheets, hasLength(50));
    for (final a in sheets) {
      final json = jsonDecode(File(a.framesSrc).readAsStringSync());
      expect(SpriteAnimation.fromJson(json['animations'][0]).frames, hasLength(10), reason: a.key);
    }
  });

  test('every image a stage needs is in the manifest', () {
    for (final level in loadLevels()) {
      for (final skin in skins) {
        expect(art.manifest.keys, containsAll(stageAssets(level, skin)), reason: level.stage);
      }
    }
  });

  test('every one of the 200 images appears in the game itself', () {
    final levels = loadLevels();
    final code = [
      for (final f in Directory('lib/ui').listSync().whereType<File>()) f.readAsStringSync(),
    ].join();
    final used = {
      for (final level in levels) ...{
        for (final skin in skins) ...stageAssets(level, skin),
        'NPC_${level.area.npc}',
      },
      for (final skin in skins) skin.asset,
      ...dropAssets,
      for (final m in RegExp("'((?:UI|BRISTLE)_[A-Z_]+)'").allMatches(code)) m[1]!,
    };
    expect(art.manifest.keys.toSet().difference(used), isEmpty);
  });

  test('the app depends on nothing from gamejs and has no web view', () {
    final files = [
      ...Directory('lib').listSync(recursive: true).whereType<File>(),
      ...Directory('assets/json').listSync(recursive: true).whereType<File>(),
    ];
    for (final f in files) {
      final text = f.readAsStringSync().toLowerCase();
      for (final word in ['gamejs', 'webview', 'http://', 'https://', 'playabl']) {
        expect(text.contains(word), isFalse, reason: '${f.path}: $word');
      }
    }
    expect(File('pubspec.yaml').readAsStringSync(), isNot(contains(RegExp('gamejs|webview'))));
  });
}
