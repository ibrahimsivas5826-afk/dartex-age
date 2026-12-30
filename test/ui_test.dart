import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilk_nesil/game.dart';
import 'package:ilk_nesil/main.dart';
import 'package:ilk_nesil/sound.dart';
import 'package:ilk_nesil/sprites.dart';

// Gerçek oyun ekranını açar, düğmelere basar, taşma/hata arar.

void log(String s) {
  // ignore: avoid_print
  print('LOG: $s');
}

final key = GlobalKey();

Future<void> snap(WidgetTester t, String name) async {
  await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage();
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final s = base64Encode(bd!.buffer.asUint8List());
    // ignore: avoid_print
    print('SHOT-BEGIN $name');
    for (var i = 0; i < s.length; i += 800) {
      // ignore: avoid_print
      print('SHOT:${s.substring(i, min(i + 800, s.length))}');
    }
    // ignore: avoid_print
    print('SHOT-END $name');
  });
}

Future<void> fonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  for (final n in ['Regular', 'Bold']) {
    final f = File('$root/bin/cache/artifacts/material_fonts/Roboto-$n.ttf');
    if (f.existsSync()) {
      final l = FontLoader('Roboto')..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      await l.load();
    }
  }
}

void main() {
  for (final size in const [Size(800, 360), Size(1100, 900)]) {
    testWidgets('arayuz $size', (t) async {
      Sfx.on = false;
      await t.runAsync(() async {
        await fonts();
        await Sprites.load();
      });
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final g = Game(42, Difficulty.orta, civ: Civ.smith);
      final f = g.fac[Team.player]!;
      f.wood = f.stone = f.gold = f.food = 99999;
      f.age = 3;
      g.ents.removeWhere((k, e) => (isBot(e.team) && !(e is Building && e.kind == BuildKind.hearth)) || (e is Unit && isAnimal(e.kind)));
      final ef = g.fac[Team.enemy]!;
      ef.food = ef.wood = ef.gold = ef.stone = 0;
      final h = g.findBuilding(Team.player, BuildKind.hearth)!;
      final b = <BuildKind, Building>{};
      var i = 0;
      for (final k in [BuildKind.tent, BuildKind.archery, BuildKind.stable, BuildKind.workshop, BuildKind.university, BuildKind.castle, BuildKind.temple, BuildKind.market, BuildKind.mill, BuildKind.smith, BuildKind.farm, BuildKind.tower]) {
        b[k] = g.addBuilding(Team.player, k, h.x - 260 + (i % 6) * 110, h.y - 170 + (i ~/ 6) * 330, built: true);
        i++;
      }
      b[BuildKind.palisade] = g.addBuilding(Team.player, BuildKind.palisade, h.x + 180, h.y + 60, built: true);
      final army = [for (var j = 0; j < 6; j++) g.addUnit(Team.player, j.isEven ? UnitKind.swordsman : UnitKind.archer, h.x - 80 + j * 30, h.y + 100)];
      final errors = <String>[];
      final old = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.exceptionAsString().split('\n').first);
      await t.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          home: RepaintBoundary(key: key, child: GamePage(diff: Difficulty.orta, loaded: g))));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
      final dynamic st = t.state(find.byType(GamePage));
      String texts() => find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data ?? '')
          .where((x) => x.isNotEmpty)
          .join(' | ');
      Future<bool> tap(String s) async {
        final fd = find.text(s);
        if (fd.evaluate().isEmpty) return false;
        await t.ensureVisible(fd.first);
        await t.tap(fd.first, warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 60));
        return true;
      }

      final sel = st.sel as Set<int>;
      for (final e in b.entries) {
        sel
          ..clear()
          ..add(e.value.id);
        await t.pump(const Duration(milliseconds: 50));
        if (size.width == 800) log('ARAYUZ ${e.key.name}: ${texts().split(' 100 | ').last}');
        if (e.key == BuildKind.castle || e.key == BuildKind.archery) await snap(t, 'ui_${e.key.name}_${size.width.round()}');
      }
      // çit → taş duvar düğmesi
      sel
        ..clear()
        ..add(b[BuildKind.palisade]!.id);
      await t.pump(const Duration(milliseconds: 50));
      final ok = await tap('Taş Duvar Yap');
      log('ARAYUZ tas duvar dugmesi: $ok, tas duvar sayisi ${g.ents.values.where((e) => e is Building && e.kind == BuildKind.wall).length}');
      // ordu düğmeleri
      sel
        ..clear()
        ..addAll(army.map((u) => u.id));
      await t.pump(const Duration(milliseconds: 50));
      if (size.width == 800) log('ARAYUZ ordu: ${texts().split(' 100 | ').last}');
      await tap('Duruş');
      log('ARAYUZ durus: ${army.first.stance}');
      await tap('Düzen');
      log('ARAYUZ duzen: ${g.formation}');
      await tap('1');
      await snap(t, 'ui_ordu_${size.width.round()}');
      await tap('Bırak');
      await tap('1·6');
      log('ARAYUZ grup secimi: ${sel.length}');
      await tap('Devriye');
      await t.tapAt(Offset(size.width * 0.45, size.height * 0.4));
      await t.pump(const Duration(milliseconds: 60));
      log('ARAYUZ devriye: ${army.where((u) => u.patrol).length}/6');
      await tap('Sığın');
      for (var k = 0; k < 150; k++) {
        await t.pump(const Duration(milliseconds: 90));
      }
      log('ARAYUZ siginan: ${g.ents.values.whereType<Building>().fold(0, (int a, x) => a + x.garrison.length)}');
      final tt = await tap('📜 Teknoloji');
      await t.pump(const Duration(milliseconds: 400));
      await snap(t, 'ui_agac_${size.width.round()}');
      log('ARAYUZ agac: $tt');
      await tap('Kapat');
      await t.pump(const Duration(milliseconds: 400));
      FlutterError.onError = old;
      log('ARAYUZ $size hatalar: ${errors.toSet()}');
      await t.pumpWidget(const SizedBox());
    });
  }
}
