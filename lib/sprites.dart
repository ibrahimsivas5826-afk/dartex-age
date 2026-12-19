import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'game.dart';
import 'sprite_info.dart';

/// 3D modellerden çekilmiş bina resimleri (assets/buildings).
class Sprites {
  static final Map<String, ui.Image> img = {};
  static Future<void>? _job;

  /// Oyun birimi başına piksel (resimler 4.8 px/BU, modeller 1.4 kat büyük çizilir)
  static const double ppu = 4.8 / 1.4;

  static Future<void> load() => _job ??= _load();

  static Future<void> _load() async {
    for (final k in spriteInfo.keys) {
      try {
        final data = await rootBundle.load('assets/buildings/$k.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final fr = await codec.getNextFrame();
        img[k] = fr.image;
      } catch (_) {
        // resim yoksa eski çizim kullanılır
      }
    }
  }

  static const Map<BuildKind, String> names = {
    BuildKind.hut: 'hut',
    BuildKind.storage: 'storage',
    BuildKind.tent: 'tent',
    BuildKind.tower: 'tower',
    BuildKind.smith: 'smith',
    BuildKind.temple: 'temple',
    BuildKind.market: 'market',
    BuildKind.castle: 'castle',
    BuildKind.wonder: 'wonder',
    BuildKind.archery: 'archery',
    BuildKind.stable: 'stable',
    BuildKind.lumber: 'lumber',
    BuildKind.mine: 'mine',
    BuildKind.mill: 'mill',
  };

  /// Bu bina ve çağ için en uygun resim anahtarı
  static String? keyFor(BuildKind k, int age) {
    final n = names[k];
    if (n == null) return null;
    String? best;
    var bestAge = -1;
    String? lowest;
    var lowAge = 99;
    for (var a = 1; a <= 4; a++) {
      final key = '${n}_$a';
      if (!img.containsKey(key)) continue;
      if (a <= age && a > bestAge) {
        bestAge = a;
        best = key;
      }
      if (a < lowAge) {
        lowAge = a;
        lowest = key;
      }
    }
    return best ?? lowest;
  }
}
