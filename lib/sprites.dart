import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'game.dart';
import 'sprite_info.dart';

/// 3D modellerden çekilmiş bina resimleri (assets/buildings).
class Sprites {
  static final Map<String, ui.Image> img = {};
  /// Birim şeritleri (8 kare) ve takım rengi maskeleri
  static final Map<String, ui.Image> unitImg = {};
  static final Map<String, ui.Image> unitMask = {};

  /// Birimler: 1 Blender birimi = 17.5 oyun birimi; şeritler 56 px/BU
  static const double unitPpu = 56 / 17.5;

  /// Yeni insan/at şeritleri (2 satır x 14 kare) 68 px/BU
  static const double humanPpu = 68 / 17.5;

  static const Map<UnitKind, String> unitNames = {
    UnitKind.villager: 'villager',
    UnitKind.spearman: 'spearman',
    UnitKind.archer: 'archer',
    UnitKind.priest: 'priest',
    UnitKind.guard: 'guard',
    UnitKind.scout: 'scout',
    UnitKind.horseman: 'horseman',
    UnitKind.deer: 'deer',
    UnitKind.wolf: 'wolf',
    UnitKind.sheep: 'sheep',
    UnitKind.ram: 'ram',
    UnitKind.trebuchet: 'trebuchet',
    UnitKind.swordsman: 'swordsman',
    UnitKind.skirmisher: 'skirmisher',
    UnitKind.mangonel: 'mangonel',
    UnitKind.tradeCart: 'cart',
    UnitKind.horseArcher: 'horsearcher',
    UnitKind.longbow: 'longbow',
    UnitKind.rockGuard: 'rockguard',
    UnitKind.raider: 'raider',
    UnitKind.hammerer: 'hammerer',
  };
  static Future<void>? _job;

  /// Oyun birimi başına piksel (resimler 4.8 px/BU, modeller 1.4 kat büyük çizilir)
  static const double ppu = 4.8 / 1.4;

  static Future<void> load() => _job ??= _load();

  static Future<ui.Image?> _img(String path) async {
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final fr = await codec.getNextFrame();
      return fr.image;
    } catch (_) {
      return null;
    }
  }

  static final Set<String> _asked = {};

  static Future<void> _loadUnit(String k) async {
    if (!_asked.add(k)) return;
    final inf = unitSpriteInfo[k];
    if (inf == null) return;
    final a = await _img('assets/units/$k.webp');
    final m = inf[4] > 0 ? await _img('assets/units/${k}_m.webp') : null;
    if (m != null) unitMask[k] = m;
    if (a != null) unitImg[k] = a;
  }

  /// Birim resmi; bellekte yoksa yüklemeyi başlatır (o ana dek eski çizim kullanılır)
  static ui.Image? unit(String k) {
    final im = unitImg[k];
    if (im == null && !_asked.contains(k)) _loadUnit(k);
    return im;
  }

  /// Testler için: hepsini yükler
  static Future<void> loadAll() async {
    await load();
    for (final k in unitSpriteInfo.keys) {
      await _loadUnit(k);
    }
  }

  static Future<void> _load() async {
    // birim resimleri büyük: yalnızca oyunda görünenler, ilk görüldüğünde yüklenir
    for (final k in const ['villager', 'villager2', 'scout', 'sheep', 'spearman']) {
      await _loadUnit(k);
    }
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
    BuildKind.hearth: 'hearth',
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
    BuildKind.workshop: 'workshop',
    BuildKind.university: 'university',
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
