import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilk_nesil/game.dart';
import 'package:ilk_nesil/painters.dart';

// Bu test oyunu çizer ve ekran görüntülerini günlüğe yazar (geliştirme için).

Future<void> shot(String name, Game g, double cx, double cy, double zoom,
    {Size size = const Size(900, 500)}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final p = WorldPainter(g, cx - size.width / zoom / 2, cy - size.height / zoom / 2,
      zoom, <int>{}, null, null, false, null, null, null);
  p.paint(c, size);
  final img =
      await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  final b64 = base64Encode(bd!.buffer.asUint8List());
  // ignore: avoid_print
  print('SHOT-BEGIN $name');
  for (var i = 0; i < b64.length; i += 800) {
    // ignore: avoid_print
    print('SHOT:${b64.substring(i, min(i + 800, b64.length))}');
  }
  // ignore: avoid_print
  print('SHOT-END $name');
}

void revealAll(Game g) {
  for (var i = 0; i < g.explored.length; i++) {
    g.explored[i] = true;
    g.visible[i] = true;
  }
}

void finishAll(Game g) {
  for (final e in g.ents.values) {
    if (e is Building && !e.built) {
      e.built = true;
      e.progress = 1;
      e.hp = e.maxHp;
    }
  }
}

void log(String s) {
  // ignore: avoid_print
  print('LOG: $s');
}

Building hearthOf(Game g, Team t) => g.findBuilding(t, BuildKind.hearth)!;

void main() {
  testWidgets('ekran goruntuleri ve duvar davranisi', (tester) async {
    await tester.runAsync(() async {
      // ---------------- sahne 1: taş duvar halkası + kapı, çağ 3
      final g = Game(42, Difficulty.orta);
      final h = hearthOf(g, Team.player);
      final f = g.fac[Team.player]!;
      f.wood = 99999;
      f.stone = 99999;
      f.gold = 9999;
      f.food = 9999;
      f.age = 3;
      // köşeli halka
      const r = 200.0;
      final corners = [
        Offset(h.x - r, h.y - r),
        Offset(h.x + r, h.y - r),
        Offset(h.x + r, h.y + r * 0.6),
        Offset(h.x - r, h.y + r * 0.6),
      ];
      for (var i = 0; i < 4; i++) {
        final a = corners[i], b = corners[(i + 1) % 4];
        g.placeWall(Team.player, BuildKind.wall, a.dx, a.dy, b.dx, b.dy, []);
      }
      // çapraz çit
      g.placeWall(Team.player, BuildKind.palisade, h.x + 260, h.y - 260,
          h.x + 420, h.y - 120, []);
      finishAll(g);
      // kapı: halkanın sağ kenarının ortası
      Building? gateWall;
      var bd = 1e9;
      for (final e in g.ents.values) {
        if (e is Building && e.kind == BuildKind.wall) {
          final d = (e.x - (h.x + r)).abs() + (e.y - h.y).abs();
          if (d < bd) {
            bd = d;
            gateWall = e;
          }
        }
      }
      log('kapi yap: ${g.makeGate(Team.player, gateWall!)}');
      revealAll(g);
      g.update(0.05);
      await shot('duvar_halka', g, h.x + 40, h.y - 40, 1.0);
      await shot('duvar_yakin', g, h.x + r, h.y - 20, 1.8);

      // ---------------- davranış 1: içerideki köylü dışarı çıkabiliyor mu?
      final v = g.ents.values
          .whereType<Unit>()
          .firstWhere((u) => u.team == Team.player && u.kind == UnitKind.villager);
      v.x = h.x;
      v.y = h.y + 60;
      final tx = h.x + r + 220, ty = h.y - 150;
      g.orderMove(v, tx, ty);
      var t = 0.0;
      while (t < 40 && v.state == UState.move) {
        g.update(0.05);
        t += 0.05;
      }
      log('kapili halkadan cikis: ${v.state == UState.idle ? "BASARILI" : "BASARISIZ"} '
          '(${t.toStringAsFixed(1)} sn, konum ${v.x.round()},${v.y.round()}, hedef ${tx.round()},${ty.round()})');

      // geri giriş
      g.orderMove(v, h.x - 60, h.y + 40);
      t = 0;
      while (t < 40 && v.state == UState.move) {
        g.update(0.05);
        t += 0.05;
      }
      log('halkaya geri giris: ${v.state == UState.idle ? "BASARILI" : "BASARISIZ"} (${t.toStringAsFixed(1)} sn)');

      // ---------------- davranış 2: düşman askeri kapalı halkaya giremez, duvarı yıkar
      final en = g.addUnit(Team.enemy, UnitKind.spearman, h.x + r + 150, h.y - 100);
      g.orderAttackMove(en, h.x, h.y);
      t = 0;
      var hitWall = false;
      var inside = false;
      while (t < 30 && !en.dead) {
        g.update(0.05);
        t += 0.05;
        final tg = g.ents[en.targetId];
        if (tg is Building && isWall(tg.kind)) hitWall = true;
        if ((en.x - h.x).abs() < r - 20 && (en.y - h.y).abs() < r * 0.6 - 20) inside = true;
      }
      log('dusman: duvara saldirdi=$hitWall, iceri girdi=$inside');

      // ---------------- davranış 3: yapım halindeki duvar, yapan köylüyü engellemez
      final g2 = Game(7, Difficulty.kolay);
      final h2 = hearthOf(g2, Team.player);
      g2.fac[Team.player]!.wood = 9999;
      final b = g2.ents.values
          .whereType<Unit>()
          .firstWhere((u) => u.team == Team.player && u.kind == UnitKind.villager);
      g2.placeWall(Team.player, BuildKind.palisade, h2.x - 150, h2.y - 150,
          h2.x + 150, h2.y - 150, [b]);
      t = 0;
      int unbuilt() => g2.ents.values
          .where((e) => e is Building && e.kind == BuildKind.palisade && !e.built)
          .length;
      final before = unbuilt();
      while (t < 120 && unbuilt() > 0) {
        g2.update(0.05);
        t += 0.05;
      }
      log('cit duvar yapimi: $before parcanin ${before - unbuilt()} tanesi '
          '${t.toStringAsFixed(0)} sn icinde bitti, mesaj: "${g2.message}"');

      // ---------------- sahne 0: oyun başlangıcı
      final g0 = Game(5, Difficulty.orta);
      g0.update(0.05);
      final h0 = hearthOf(g0, Team.player);
      await shot('baslangic', g0, h0.x + 60, h0.y - 40, 1.0);

      // ---------------- sahne 3: göl, balıkçılar, demir çağı ordusu, mancınık, anıt
      final g4 = Game(21, Difficulty.orta);
      final h4 = hearthOf(g4, Team.player);
      const n = Game.gridN;
      var lx = 0.0, ly = 0.0, best = 1e9;
      var waterCells = 0;
      for (var i = 0; i < n * n; i++) {
        if (g4.water[i] == 0) continue;
        waterCells++;
        final x = (i % n) * 24.0 + 12, y = (i ~/ n) * 24.0 + 12;
        final d = (x - h4.x).abs() + (y - h4.y).abs();
        if (d < best) {
          best = d;
          lx = x;
          ly = y;
        }
      }
      log('su hucresi: $waterCells, en yakin gol: ${lx.round()},${ly.round()}');
      // balıkçılar
      final fishes = g4.ents.values.whereType<ResNode>().where((r) => g4.isWater(r.x, r.y)).toList();
      log('balik sayisi: ${fishes.length}');
      fishes.sort((a, b) => ((a.x - lx).abs() + (a.y - ly).abs()).compareTo((b.x - lx).abs() + (b.y - ly).abs()));
      final fv = g4.ents.values.whereType<Unit>().where((u) => u.team == Team.player && u.kind == UnitKind.villager).toList();
      for (var i = 0; i < fv.length && i < fishes.length; i++) {
        fv[i].x = fishes[i].x + 60;
        fv[i].y = fishes[i].y + 60;
        g4.orderGather(fv[i], fishes[i]);
      }
      final f4 = g4.fac[Team.player]!;
      f4.age = 4;
      f4.techs.addAll([Tech.armor, Tech.ironSword, Tech.chainMail]);
      for (var i = 0; i < 4; i++) {
        g4.addUnit(Team.player, UnitKind.spearman, lx - 60 + i * 22, ly - 120);
      }
      g4.addUnit(Team.player, UnitKind.archer, lx - 30, ly - 150);
      g4.addUnit(Team.player, UnitKind.guard, lx + 10, ly - 150);
      g4.addUnit(Team.player, UnitKind.horseman, lx + 50, ly - 150);
      g4.addUnit(Team.player, UnitKind.trebuchet, lx + 120, ly - 130);
      g4.addBuilding(Team.player, BuildKind.wonder, lx - 200, ly - 160, built: true);
      g4.decals.add(Decal(lx + 140, ly - 40, 0, 1, 1, 10));
      g4.decals.add(Decal(lx + 160, ly - 30, 0, 0, 1, 10));
      g4.decals.add(Decal(lx + 200, ly - 60, 1, 1, 28, 45));
      for (var i = 0; i < 80; i++) {
        g4.update(0.05);
      }
      revealAll(g4);
      var fishing = 0;
      for (final v in fv) {
        if (v.state == UState.gather && v.working) fishing++;
      }
      log('balik tutan koylu: $fishing / ${min(fv.length, fishes.length)}');
      await shot('gol_ve_ordu', g4, lx, ly - 70, 1.0);
      // gölün karşı tarafına yürüyüş
      final walker = g4.addUnit(Team.player, UnitKind.spearman, lx, ly - 200);
      double lakeMinY = 1e9, lakeMaxY = 0;
      for (var i = 0; i < n * n; i++) {
        if (g4.water[i] == 0) continue;
        final x = (i % n) * 24.0 + 12, y = (i ~/ n) * 24.0 + 12;
        if ((x - lx).abs() < 40) {
          lakeMinY = min(lakeMinY, y);
          lakeMaxY = max(lakeMaxY, y);
        }
      }
      walker.y = lakeMinY - 60;
      g4.orderMove(walker, lx, lakeMaxY + 60);
      var tt = 0.0;
      var wet = false;
      while (tt < 60 && walker.state == UState.move) {
        g4.update(0.05);
        tt += 0.05;
        if (g4.isWater(walker.x, walker.y)) wet = true;
      }
      log('golun karsisina yuruyus: ${walker.state == UState.idle ? "BASARILI" : "BASARISIZ"} '
          '(${tt.toStringAsFixed(1)} sn), suya girdi mi: $wet');

      // ---------------- sahne 2: rakip köyü (ilerlemiş oyun)
      final g3 = Game(11, Difficulty.zor);
      for (var i = 0; i < 20 * 60 * 9; i++) {
        g3.update(0.05);
        if (g3.winner != null) break;
      }
      final ef = g3.fac[Team.enemy]!;
      log('rakip kaynak: yiyecek ${ef.food.round()} odun ${ef.wood.round()} tas ${ef.stone.round()} '
          'altin ${ef.gold.round()}, koylu ${g3.ents.values.where((e) => e is Unit && e.team == Team.enemy && e.kind == UnitKind.villager).length}, '
          'oyuncu yenildi mi: ${g3.winner}');
      final eh = g3.findBuilding(Team.enemy, BuildKind.hearth);
      log('9 dk sonra rakip: cag ${g3.fac[Team.enemy]!.age}, nufus ${g3.fac[Team.enemy]!.pop}, '
          'duvar ${g3.ents.values.where((e) => e is Building && e.team == Team.enemy && isWall(e.kind)).length}');
      revealAll(g3);
      if (eh != null) await shot('rakip_koy', g3, eh.x, eh.y, 0.8);
      final ph = g3.findBuilding(Team.player, BuildKind.hearth);
      if (ph != null) await shot('oyuncu_koy_baslangic', g3, ph.x, ph.y, 1.0);
    });
  });
}
