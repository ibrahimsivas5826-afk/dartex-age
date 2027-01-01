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
import 'package:ilk_nesil/painters.dart';
import 'package:ilk_nesil/sound.dart';
import 'package:ilk_nesil/sprites.dart';
import 'package:ilk_nesil/updater.dart';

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
        await Sprites.loadAll();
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
      await t.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(theme: ThemeData.dark(), home: GamePage(diff: Difficulty.orta, loaded: g))));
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
      // --- dokunma isabeti ---
      try {
      for (final x in g.ents.values.whereType<Building>().toList()) {
        g.ungarrison(x);
      }
      for (final d3 in [true, false]) {
        view3d = d3;
        for (final z in [0.6, 1.0, 1.5]) {
          st.zoom = z;
          final cx = h.x, cy = h.y + 330;
          g.ents.removeWhere((k, e) => (e is ResNode || e is Building && e.kind != BuildKind.hearth || e is Unit) && (e.x - cx).abs() < 900 && (e.y - cy).abs() < 500);
          final men = [for (var j = 0; j < 9; j++) g.addUnit(Team.player, j.isEven ? UnitKind.swordsman : UnitKind.archer, cx - 60 + (j % 3) * 28, cy - 30 + (j ~/ 3) * 28)..stance = 3];
          final foe = g.addUnit(Team.enemy, UnitKind.spearman, cx + 70, cy)..stance = 3;
          final tree = ResNode(990000 + (z * 10).round() + (d3 ? 100 : 0), cx + 10, cy - 70, ResType.wood, 100, 12);
          g.ents[tree.id] = tree;
          st.camX = cx - size.width / 2 / z;
          st.camY = cy - size.height / 2 / z;
          for (var k = 0; k < 3; k++) {
            await t.pump(const Duration(milliseconds: 30));
          }
          st.camY = st.camY + 40 / z;
          await t.pump(const Duration(milliseconds: 30));
          Offset at(double x, double y, [double up = 0]) {
            final c = Cam3D(st.camX, st.camY, z, size.width, size.height, d3);
            return c.toScreen(x, y) - Offset(0, up * c.scaleAt(y));
          }

          void pick() {
            sel
              ..clear()
              ..addAll(men.map((u) => u.id));
            for (final u in men) {
              u.state = UState.idle;
              u.targetId = -1;
            }
          }

          final r = <String>[];
          // 1) kalabalığın hemen yanına bas: hepsi gitmeli, seçim bozulmamalı
          pick();
          final p1 = at(men[8].x + 24, men[8].y + 14);
          await t.tapAt(p1);
          final w1 = Cam3D(st.camX, st.camY, z, size.width, size.height, d3).toWorld(p1);
          final av = men.map((u) => Offset(u.destX, u.destY)).reduce((a, b) => a + b) / 9.0;
          r.add('git:${sel.length == 9 && men.every((u) => u.state == UState.move)} sapma ${(av - w1).distance.round()} ${sel.length} ${men.map((u) => u.state.name).toSet()} $p1');
          // 2) kayan parmak
          pick();
          final gs = await t.startGesture(at(cx - 20, cy + 75));
          await gs.moveBy(const Offset(12, 9));
          await gs.moveBy(const Offset(10, 8));
          await gs.up();
          r.add('kayan:${men.every((u) => u.state == UState.move)}');
          if (!men.every((u) => u.state == UState.move)) {
            r.add('[sel ${sel.length} ${men.map((u) => u.state.name).toSet()} hedef ${g.ents[men.first.targetId].runtimeType} kazanan ${g.winner} tapMode ${st.placing} kam ${st.camX.round()},${st.camY.round()} nokta ${at(cx - 20, cy + 75)}]');
          }
          // 3) düşmanın biraz dışına bas
          pick();
          await t.tapAt(at(foe.x, foe.y, 12) + const Offset(17, 6));
          r.add('saldir:${men.every((u) => u.state == UState.attack && u.targetId == foe.id)}');
          // 4) boşken adam seç (biraz ıska)
          sel.clear();
          await t.pump(const Duration(milliseconds: 500));
          await t.tapAt(at(men[6].x, men[6].y, 12) + const Offset(-15, 8));
          r.add('sec:${sel.length == 1 && sel.contains(men[6].id)}');
          // 5) ağacın tepesi
          final v = g.addUnit(Team.player, UnitKind.villager, cx - 100, cy + 40);
          sel
            ..clear()
            ..add(v.id);
          await t.tapAt(at(tree.x, tree.y, 32));
          r.add('agac:${v.state == UState.gather && v.targetId == tree.id}');
          // 6) Ocak çatısı
          sel.clear();
          st.camY = h.y - size.height / 2 / z;
          await t.pump(const Duration(milliseconds: 500));
          await t.tapAt(at(h.x, h.y, h.radius * 1.3));
          r.add('cati:${sel.contains(h.id)}');
          // 7) kutu
          if (z == 1.0) await snap(t, 'ui_dokun_${size.width.round()}_$d3');
          st.camY = cy - size.height / 2 / z;
          sel.clear();
          st.selectMode = true;
          await t.pump(const Duration(milliseconds: 30));
          for (var j = 0; j < 9; j++) {
            men[j]
              ..state = UState.idle
              ..x = cx - 60 + (j % 3) * 28
              ..y = cy - 30 + (j ~/ 3) * 28;
          }
          final b0 = at(cx - 85, cy - 50), b1 = at(cx + 20, cy + 45);
          final gb = await t.startGesture(b0);
          for (var j = 1; j <= 6; j++) {
            await gb.moveTo(Offset.lerp(b0, b1, j / 6)!);
            await t.pump(const Duration(milliseconds: 16));
          }
          await gb.up();
          st.selectMode = false;
          r.add('kutu:${men.where((u) => sel.contains(u.id)).length}/9');
          log('DOKUNMA ${size.width.round()} ${d3 ? '3B' : '2B'} x$z: ${r.join(' ')}');
        }
      }
      } catch (e, tr) {
        log('DOKUNMA HATA: $e ${tr.toString().split('\n').take(6).join(' | ')}');
      }
      sel.clear();
      final tt = await tap('📜 Teknoloji');
      await t.pump(const Duration(milliseconds: 400));
      await snap(t, 'ui_agac_${size.width.round()}');
      log('ARAYUZ agac: $tt');
      await tap('Kapat');
      await t.pump(const Duration(milliseconds: 400));
      FlutterError.onError = old;
      log('ARAYUZ $size hatalar: ${errors.toSet()}');
      await t.pumpWidget(const SizedBox());
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  testWidgets('guncelleme seridi', (t) async {
    await t.runAsync(fonts);
    t.view.physicalSize = const Size(800, 360);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const ch = MethodChannel('dartex/native');
    final calls = <String>[];
    var allowed = false;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(ch, (c) async {
      calls.add('${c.method}${c.arguments ?? ''}');
      return c.method == 'updAllowed' ? allowed : true;
    });
    Future<void> native(Map<String, Object> m) async {
      await t.binding.defaultBinaryMessenger.handlePlatformMessage(
          'dartex/native', const StandardMethodCodec().encodeMethodCall(MethodCall('update', m)), (_) {});
      await t.pump();
    }

    String txt() => find.byType(Text).evaluate().map((e) => (e.widget as Text).data).join(' | ');
    await t.pumpWidget(RepaintBoundary(
        key: key,
        child: MaterialApp(
            theme: ThemeData.dark(),
            home: const Scaffold(body: Center(child: UpdateBanner(url: 'https://x/a.apk', version: 27, name: '1.3.27'))))));
    log('GUNCELLEME 1: ${txt()}');
    await t.tap(find.text('Güncelle'));
    await t.pump();
    log('GUNCELLEME 2 izin: ${txt()}');
    allowed = true;
    await Updater.i.resumed();
    await t.pump();
    await native({'state': 'downloading', 'pct': 42, 'msg': ''});
    log('GUNCELLEME 3 iniyor: ${txt()}');
    await snap(t, 'ui_guncelleme');
    await native({'state': 'installing', 'pct': 100, 'msg': ''});
    log('GUNCELLEME 4: ${txt()}');
    await native({'state': 'ready', 'pct': 100, 'msg': ''});
    log('GUNCELLEME 5: ${txt()} cagrilar $calls');
  });
}
