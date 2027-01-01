import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilk_nesil/game.dart';
import 'package:ilk_nesil/painters.dart';
import 'package:ilk_nesil/setup.dart';
import 'package:ilk_nesil/sprites.dart';

// Bu test oyunu çizer ve ekran görüntülerini günlüğe yazar (geliştirme için).

Future<ui.Image> fogImage(Game g) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(buildFogPixels(g), fogN * fogUp, fogN * fogUp,
      ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

Future<void> shot(String name, Game g, double cx, double cy, double zoom,
    {Size size = const Size(900, 500), Set<int>? sel, bool tilt = false}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final fog = await fogImage(g);
  final p = WorldPainter(g, cx - size.width / zoom / 2, cy - size.height / zoom / 2,
      zoom, sel ?? <int>{}, null, null, false, null, fog, null, tilt: tilt);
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
      await Sprites.loadAll();
      log('3B bina resimleri: ${Sprites.img.length}, birim seritleri: ${Sprites.unitImg.length}, maske: ${Sprites.unitMask.length}');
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
      await shot('duvar_halka_3b', g, h.x + 40, h.y, 1.0, tilt: true);
      await shot('duvar_yakin_3b', g, h.x + r, h.y - 20, 1.8, tilt: true);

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

      // ---------------- mancınık ve koçbaşı kapıdan geçebiliyor mu?
      for (final big in [UnitKind.trebuchet, UnitKind.ram, UnitKind.horseman]) {
        final u = g.addUnit(Team.player, big, h.x - 40, h.y + 40);
        g.orderMove(u, tx, ty);
        var tb = 0.0;
        while (tb < 90 && u.state == UState.move) {
          g.update(0.05);
          tb += 0.05;
        }
        log('${big.name} kapidan cikis: ${u.state == UState.idle && (u.x - tx).abs() < 60 ? "BASARILI" : "BASARISIZ"} (${tb.toStringAsFixed(1)} sn, konum ${u.x.round()},${u.y.round()})');
        g.ents.remove(u.id);
      }
      // kilitli kapı: kendi köylüsü de geçemez, kilit açılınca geçer
      final gate = g.ents.values.whereType<Building>().firstWhere((e) => e.kind == BuildKind.gate);
      log('kilitle: ${g.toggleGateLock(Team.player, gate)}, kilitli=${gate.locked}');
      g.orderMove(v, tx, ty);
      t = 0;
      while (t < 30 && v.state == UState.move) {
        g.update(0.05);
        t += 0.05;
      }
      final outLocked = (v.x - h.x).abs() > r + 10 || (v.y - h.y).abs() > r;
      log('kilitli kapidan koylu cikti mi: $outLocked (olmamali)');
      g.toggleGateLock(Team.player, gate);
      g.orderMove(v, tx, ty);
      t = 0;
      while (t < 40 && v.state == UState.move) {
        g.update(0.05);
        t += 0.05;
      }
      log('kilit acilinca cikis: ${v.state == UState.idle && (v.x - tx).abs() < 40 ? "BASARILI" : "BASARISIZ"} (durum ${v.state.name}, konum ${v.x.round()},${v.y.round()}, hedef ${tx.round()},${ty.round()}, yol ${v.hasWp} ${v.path.length})');
      g.orderMove(v, h.x - 60, h.y + 40);
      t = 0;
      while (t < 40 && v.state == UState.move) {
        g.update(0.05);
        t += 0.05;
      }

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

      // ---------------- açılış animasyonu kareleri
      for (final ti in [0.25, 0.6, 0.95]) {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        IntroPainter(ti).paint(c, const Size(900, 420));
        final img = await rec.endRecording().toImage(900, 420);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        final b64 = base64Encode(bd!.buffer.asUint8List());
        // ignore: avoid_print
        print('SHOT-BEGIN intro_${(ti * 100).round()}');
        for (var i = 0; i < b64.length; i += 800) {
          // ignore: avoid_print
          print('SHOT:${b64.substring(i, min(i + 800, b64.length))}');
        }
        // ignore: avoid_print
        print('SHOT-END intro_${(ti * 100).round()}');
      }

      // ---------------- harita türleri genel görünüm
      for (final mt in MapType.values) {
        final gm = Game(3, Difficulty.orta, mapType: mt, size: MapSize.medium, civ: Civ.river, rivalCiv: Civ.smith);
        revealAll(gm);
        gm.update(0.05);
        await shot('harita_${mt.name}', gm, worldW / 2, worldH / 2, 500 / worldH);
        log('harita ${mt.name}: agac ${gm.ents.values.where((e) => e is ResNode && e.type == ResType.wood).length}, '
            'su hucresi ${gm.water.where((v) => v == 1).length}, geyik ${gm.ents.values.where((e) => e is Unit && e.kind == UnitKind.deer).length}');
        if (mt == MapType.river) {
          // nehri geçitten geçme
          final hp = hearthOf(gm, Team.player), he = hearthOf(gm, Team.enemy);
          final sc = gm.addUnit(Team.player, UnitKind.scout, hp.x + 100, hp.y - 100);
          gm.orderMove(sc, he.x - 150, he.y + 150);
          var tt = 0.0;
          var wet = false;
          while (tt < 90 && sc.state == UState.move) {
            gm.update(0.05);
            tt += 0.05;
            if (gm.isWater(sc.x, sc.y)) wet = true;
          }
          log('nehir gecidi: ${sc.state == UState.idle ? "BASARILI" : "BASARISIZ"} (${tt.toStringAsFixed(1)} sn), suya girdi: $wet');
        }
      }
      for (final sz in MapSize.values) {
        final gs = Game(9, Difficulty.orta, size: sz);
        log('boyut ${sz.name}: dunya ${worldW.round()}, ev ${hearthOf(gs, Team.player).x.round()},${hearthOf(gs, Team.player).y.round()} '
            'rakip ${hearthOf(gs, Team.enemy).x.round()},${hearthOf(gs, Team.enemy).y.round()}, agac ${gs.ents.values.where((e) => e is ResNode && e.type == ResType.wood).length}');
      }
      // medeniyet bonusu kontrolü
      final gc = Game(4, Difficulty.orta, civ: Civ.steppe, rivalCiv: Civ.mountain);
      final scout = gc.ents.values.whereType<Unit>().firstWhere((u) => u.team == Team.player && u.kind == UnitKind.scout);
      final escout = gc.ents.values.whereType<Unit>().firstWhere((u) => u.team == Team.enemy && u.kind == UnitKind.scout);
      log('bozkir kesif cani ${scout.maxHp.round()} (rakip ${escout.maxHp.round()}), dag ocak cani ${hearthOf(gc, Team.enemy).maxHp.round()} (oyuncu ${hearthOf(gc, Team.player).maxHp.round()})');

      // ---------------- sahne 0: oyun başlangıcı
      final g0 = Game(5, Difficulty.orta);
      g0.update(0.05);
      final h0 = hearthOf(g0, Team.player);
      await shot('baslangic', g0, h0.x + 60, h0.y - 40, 1.0);
      await shot('baslangic_3b', g0, h0.x + 60, h0.y - 40, 1.0, tilt: true);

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

      // ---------------- sahne 2: rakip köyü (ilerlemiş oyun, zor)
      final g3 = Game(11, Difficulty.zor);
      for (var i = 0; i < 10 * 60 * 9; i++) {
        g3.update(0.1);
        if (g3.winner != null) break;
      }
      final eh = g3.findBuilding(Team.enemy, BuildKind.hearth);
      revealAll(g3);
      if (eh != null) await shot('rakip_koy', g3, eh.x, eh.y, 0.8);
      if (eh != null) {
        await shot('rakip_koy_3b', g3, eh.x, eh.y, 0.8, tilt: true);
        await shot('rakip_koy_3b_yakin', g3, eh.x, eh.y + 60, 1.3, tilt: true);
        // kamera dönüşümü gidiş-dönüş testi
        final cam = Cam3D(eh.x - 450 / 0.8, eh.y - 250 / 0.8, 0.8, 900, 500, true);
        var worst = 0.0;
        for (final pt in [const Offset(10, 10), const Offset(450, 250), const Offset(880, 490), const Offset(120, 470)]) {
          final w = cam.toWorld(pt);
          final back = cam.toScreen(w.dx, w.dy);
          worst = max(worst, (back - pt).distance);
        }
        log('3B kamera gidis-donus hatasi: ${worst.toStringAsFixed(3)} px, gorunen alan ${cam.worldView()}');
      }
      // akşam ışığı ve yanan binalar
      if (eh != null) {
        var k = 0;
        for (final e in g3.ents.values) {
          if (e is Building && e.team == Team.enemy && e.built && !isWall(e.kind) &&
              e.kind != BuildKind.hearth && k < 3 && (e.x - eh.x).abs() < 300 && (e.y - eh.y).abs() < 200) {
            e.hp = e.maxHp * (k == 0 ? 0.15 : 0.35);
            k++;
          }
        }
        g3.time = dayLength * 0.557;
        await shot('aksam_yangin', g3, eh.x, eh.y, 1.1);
        g3.time = dayLength * 0.75;
        await shot('gece', g3, eh.x, eh.y, 1.1);
      }
    });
  });

  testWidgets('bot zekasi', (tester) async {
    await tester.runAsync(() async {
      String kinds(Game g, Team t) {
        final m = <String, int>{};
        for (final e in g.ents.values) {
          if (e is Unit && !e.dead && e.team == t && !isAnimal(e.kind)) {
            m[e.kind.name] = (m[e.kind.name] ?? 0) + 1;
          }
        }
        return m.entries.map((e) => '${e.key}:${e.value}').join(' ');
      }

      String blds(Game g, Team t) {
        final m = <String, int>{};
        for (final e in g.ents.values) {
          if (e is Building && !e.dead && e.team == t && !isWall(e.kind)) {
            m[e.kind.name] = (m[e.kind.name] ?? 0) + 1;
          }
        }
        return m.entries.map((e) => '${e.key}:${e.value}').join(' ');
      }

      // 1) üç zorlukta ekonomi ve gelişme (oyuncu pasif, ocağı yıkılmaz)
      for (final d in Difficulty.values) {
        final gb = Game(11, d);
        final ph = hearthOf(gb, Team.player);
        ph.maxHp = 1e8;
        ph.hp = 1e8;
        var first = -1.0;
        final ages = <String>[];
        var lastAge = 1;
        for (var i = 0; i < 10 * 60 * 16; i++) {
          gb.update(0.1);
          if (first < 0 && gb.botAttacks > 0) first = gb.time;
          final a = gb.fac[Team.enemy]!.age;
          if (a != lastAge) {
            ages.add('cag$a@${(gb.time / 60).toStringAsFixed(1)}dk');
            lastAge = a;
          }
        }
        final f = gb.fac[Team.enemy]!;
        log('BOT ${d.name}: ${ages.join(", ")} | ilk saldiri ${(first / 60).toStringAsFixed(1)} dk, saldiri ${gb.botAttacks}, geri cekilme ${gb.botRetreats}');
        log('BOT ${d.name} birlikler: ${kinds(gb, Team.enemy)}');
        log('BOT ${d.name} binalar: ${blds(gb, Team.enemy)}');
        log('BOT ${d.name} gelistirme: ${f.techs.map((t) => t.name).join(",")} | kaynak y${f.food.round()} o${f.wood.round()} t${f.stone.round()} a${f.gold.round()} | toplanan ${f.gathered.round()}');
      }

      // 2) karşı birlik seçimi: oyuncunun ordusuna göre
      for (final pk in [UnitKind.horseman, UnitKind.archer, UnitKind.spearman]) {
        final gc = Game(12, Difficulty.zor);
        final ph = hearthOf(gc, Team.player);
        for (var i = 0; i < 14; i++) {
          gc.addUnit(Team.player, pk, ph.x + (i % 7) * 20, ph.y - 120 - (i ~/ 7) * 20);
        }
        final f = gc.fac[Team.enemy]!;
        f.age = 3;
        f.food = 5000;
        f.wood = 5000;
        f.gold = 5000;
        f.stone = 500;
        final eh2 = hearthOf(gc, Team.enemy);
        gc.addBuilding(Team.enemy, BuildKind.tent, eh2.x - 130, eh2.y + 40, built: true);
        gc.addBuilding(Team.enemy, BuildKind.archery, eh2.x + 40, eh2.y + 130, built: true);
        gc.addBuilding(Team.enemy, BuildKind.stable, eh2.x + 140, eh2.y + 20, built: true);
        for (var i = 0; i < 6; i++) {
          gc.addBuilding(Team.enemy, BuildKind.hut, eh2.x - 200 + i * 45, eh2.y - 170, built: true);
        }
        for (var i = 0; i < 10 * 150; i++) {
          gc.update(0.1);
        }
        log('KARSI ${pk.name} x14 -> bot: ${kinds(gc, Team.enemy)}');
      }

      // 3) savunma ve geri çekilme: oyuncunun güçlü ordusuna saldıran bot
      final gr = Game(13, Difficulty.zor);
      final prh = hearthOf(gr, Team.player);
      final erh = hearthOf(gr, Team.enemy);
      for (var i = 0; i < 26; i++) {
        gr.addUnit(Team.player, UnitKind.guard, prh.x - 120 + (i % 9) * 26, prh.y - 160 - (i ~/ 9) * 26);
      }
      for (var i = 0; i < 9; i++) {
        gr.addUnit(Team.enemy, UnitKind.spearman, erh.x - 60 + (i % 3) * 25, erh.y + 90 + (i ~/ 3) * 25);
      }
      gr.time = 300;
      var survivors = 0;
      for (var i = 0; i < 10 * 200; i++) {
        gr.update(0.1);
      }
      survivors = gr.ents.values.where((e) => e is Unit && !e.dead && e.team == Team.enemy && e.kind == UnitKind.spearman).length;
      log('GERI CEKILME: saldiri ${gr.botAttacks}, geri cekilme ${gr.botRetreats}, hayatta kalan mizrakli $survivors / 9');

      // 5) nehir haritası: köşedeki askerler karşı kıyıdaki hedefe geçitten ulaşabiliyor mu?
      final gv = Game(3, Difficulty.zor, mapType: MapType.river);
      double fx = 0, fy = 0;
      // batı kıyısında, sağ alt köşeye yakın kara noktası
      for (var k = 0; k < 400; k++) {
        final x = worldW - 260.0 - (k % 20) * 10, y = worldH - 80.0 - (k ~/ 20) * 10;
        if (y - x > 140 && !gv.isWater(x, y) && !gv.waterBetween(x, y, x - 1, y + 1)) {
          fx = x;
          fy = y;
          break;
        }
      }
      final mk = gv.addBuilding(Team.player, BuildKind.market, fx, fy, built: true);
      final squad = <Unit>[];
      for (var i = 0; i < 10; i++) {
        final x = worldW - 90.0 - (i % 3) * 20, y = worldH - 520.0 + (i ~/ 3) * 20;
        squad.add(gv.addUnit(Team.enemy, UnitKind.spearman, x, y));
      }
      for (final u in squad) {
        gv.orderAttackMove(u, mk.x, mk.y);
      }
      var reach = -1.0;
      for (var i = 0; i < 10 * 150; i++) {
        gv.update(0.1);
        if (reach < 0 && squad.any((u) => !u.dead && (u.x - mk.x).abs() + (u.y - mk.y).abs() < 90)) reach = gv.time;
        if (mk.dead) break;
      }
      final corner = squad.where((u) => !u.dead && u.x > worldW - 140 && u.y > worldH - 140).length;
      log('NEHIR KOSE: pazar ${fx.round()},${fy.round()} | hedefe varis ${reach < 0 ? "YOK" : "${reach.toStringAsFixed(0)} sn"} | pazar yikildi: ${mk.dead} | koseye sikisan $corner');
      revealAll(gv);
      await shot('nehir_kose', gv, worldW - 450, worldH - 280, 0.7);

      // 6) her harita türünde bot (zor) 11 dk: takılan ya da köşeye sıkışan asker var mı?
      for (final mt in MapType.values) {
        final gw = Game(3, Difficulty.zor, mapType: mt);
        final pwh = hearthOf(gw, Team.player);
        pwh.maxHp = 1e8;
        pwh.hp = 1e8;
        final lastPos = <int, List<double>>{};
        var maxStuck = 0, maxEdge = 0;
        for (var i = 0; i < 10 * 60 * 11; i++) {
          gw.update(0.1);
          if (i % 300 == 0) {
            var stuck = 0, edge = 0;
            for (final e in gw.ents.values) {
              if (e is! Unit || e.dead || e.team != Team.enemy || !isSoldier(e.kind)) continue;
              final lp = lastPos[e.id];
              final busy = e.state == UState.move || e.state == UState.attackMove || (e.state == UState.attack && !e.working);
              if (lp != null && busy && (lp[0] - e.x).abs() + (lp[1] - e.y).abs() < 10) stuck++;
              if (e.x < 60 || e.y < 60 || e.x > worldW - 60 || e.y > worldH - 60) edge++;
              lastPos[e.id] = [e.x, e.y];
            }
            maxStuck = max(maxStuck, stuck);
            maxEdge = max(maxEdge, edge);
          }
        }
        log('HARITA ${mt.name} BOT: saldiri ${gw.botAttacks}, en fazla takili $maxStuck, kenarda $maxEdge | ${kinds(gw, Team.enemy)} | ${blds(gw, Team.enemy)}');
      }

      // 7) çoklu bot: 3 bot, herkes herkese ve birlikte
      for (final al in [false, true]) {
        final gm = Game(21, Difficulty.orta, bots: 3, allied: al, mapType: MapType.plains);
        final pmh = hearthOf(gm, Team.player);
        pmh.maxHp = 1e8;
        pmh.hp = 1e8;
        for (var i = 0; i < 10 * 60 * 12; i++) {
          gm.update(0.1);
        }
        final parts = <String>[];
        for (final t in gm.bots) {
          final f = gm.fac[t]!;
          final h = gm.findBuilding(t, BuildKind.hearth);
          parts.add('${t.name}: cag ${f.age}, ocak ${h == null ? "YIKILDI" : "var"}, oldurme ${f.kills}, yikim ${f.razed}, ${kinds(gm, t)}');
        }
        log('COKLU BOT (${al ? "birlikte" : "herkes herkese"}): saldiri ${gm.botAttacks} | ${parts.join(" || ")}');
        if (!al) {
          revealAll(gm);
          await shot('coklu_bot_harita', gm, worldW / 2, worldH / 2, 500 / worldH);
        }
      }

      // 8) deniz: liman, balıkçı gemisi, savaş gemisi
      final gs = Game(5, Difficulty.orta, mapType: MapType.sea);
      final psh = hearthOf(gs, Team.player);
      final pf = gs.fac[Team.player]!;
      pf.wood = 3000;
      pf.food = 3000;
      pf.gold = 3000;
      pf.age = 2;
      final spot = gs.shoreSpot(psh.x, psh.y, 1400);
      log('liman yeri: ${spot == null ? "YOK" : "${spot.x.round()},${spot.y.round()}"}');
      if (spot != null) {
        final dock = gs.addBuilding(Team.player, BuildKind.dock, spot.x, spot.y, built: true);
        log('liman kurulabilir mi (bos yer): ${gs.spaceError(BuildKind.dock, spot.x, spot.y)}');
        for (var i = 0; i < 6; i++) {
          gs.addBuilding(Team.player, BuildKind.hut, psh.x - 150 + i * 50, psh.y + 160, built: true);
        }
        gs.update(0.1);
        final r1 = gs.train(Team.player, dock, UnitKind.fishShip);
        final r2 = gs.train(Team.player, dock, UnitKind.fishShip);
        final r3 = gs.train(Team.player, dock, UnitKind.warShip);
        log('gemi uretimi: $r1 / $r2 / $r3, kuyruk ${dock.queue.length}, nufus ${pf.pop}/${pf.popCap}');
        final food0 = pf.food;
        for (var i = 0; i < 10 * 120; i++) {
          gs.update(0.1);
        }
        final ships = gs.ents.values.whereType<Unit>().where((u) => u.team == Team.player && isNaval(u.kind)).toList();
        final onLand = ships.where((u) => !gs.isWater(u.x, u.y)).length;
        log('GEMI: ${ships.map((u) => "${u.kind.name}(${u.state.name})").join(", ")} | karada olan: $onLand | balik getirilen yiyecek: ${(pf.food - food0).round()}');
        // savaş gemisi rakip balıkçı gemisine saldırır
        final war = ships.where((u) => u.kind == UnitKind.warShip).firstOrNull ?? gs.addUnit(Team.player, UnitKind.warShip, gs.dockWater(spot.x, spot.y)!.x, gs.dockWater(spot.x, spot.y)!.y);
        final wpt = gs.dockWater(spot.x, spot.y)!;
        Offset2? far;
        for (var gy = 0; gy < Game.gridN && far == null; gy++) {
          for (var gx = 0; gx < Game.gridN; gx++) {
            final px = gx * wallSeg + 12.0, py = gy * wallSeg + 12.0;
            if (gs.isWater(px, py) && (px - wpt.x).abs() + (py - wpt.y).abs() > 500 && (px - wpt.x).abs() + (py - wpt.y).abs() < 700) {
              far = Offset2(px, py);
              break;
            }
          }
        }
        if (far != null) {
          final foe = gs.addUnit(Team.enemy, UnitKind.fishShip, far.x, far.y);
          gs.orderAttack(war, foe);
          var tt = 0.0;
          while (tt < 60 && !foe.dead) {
            gs.update(0.1);
            tt += 0.1;
          }
          log('SAVAS GEMISI: rakip balikci gemisi batti mi: ${foe.dead} (${tt.toStringAsFixed(0)} sn), savas gemisi karada mi: ${!gs.isWater(war.x, war.y)}');
        }
        revealAll(gs);
        await shot('liman_gemiler', gs, spot.x + 60, spot.y - 40, 1.4);
        await shot('liman_gemiler_3b', gs, spot.x + 60, spot.y, 1.4, tilt: true);
      }
      // bot deniz haritasında gemi kullanıyor mu?
      final gbs = Game(6, Difficulty.zor, mapType: MapType.sea);
      final gph = hearthOf(gbs, Team.player);
      gph.maxHp = 1e8;
      gph.hp = 1e8;
      for (var i = 0; i < 10 * 60 * 12; i++) {
        gbs.update(0.1);
      }
      log('BOT DENIZ: ${blds(gbs, Team.enemy)} | ${kinds(gbs, Team.enemy)}');

      // 4) köy savunması: oyuncu askerleri rakip köylülere gidiyor
      final gd = Game(14, Difficulty.orta);
      final edh = hearthOf(gd, Team.enemy);
      for (var i = 0; i < 5; i++) {
        gd.addUnit(Team.enemy, UnitKind.archer, edh.x + 60 + i * 20, edh.y + 60);
      }
      final raiders = <Unit>[];
      for (var i = 0; i < 4; i++) {
        final u = gd.addUnit(Team.player, UnitKind.spearman, edh.x - 500 + i * 20, edh.y + 300);
        raiders.add(u);
        gd.orderAttackMove(u, edh.x, edh.y);
      }
      var defenders = 0;
      for (var i = 0; i < 10 * 40; i++) {
        gd.update(0.1);
        final n = gd.ents.values.where((e) => e is Unit && e.team == Team.enemy && e.kind == UnitKind.archer && e.state == UState.attack).length;
        defenders = max(defenders, n);
      }
      log('SAVUNMA: saldiran 4 mizrakli, savunan okcu (en fazla) $defenders / 5, hayatta kalan saldiran ${raiders.where((u) => !u.dead).length}');
    });
  });

  testWidgets('hareket ve takilma', (tester) async {
    await tester.runAsync(() async {
      // A) kalabalık kapıdan geçiş: mancınık, koçbaşı, atlı, piyade, köylü
      final g = Game(42, Difficulty.orta);
      final h = hearthOf(g, Team.player);
      final f = g.fac[Team.player]!;
      f.wood = 99999;
      f.stone = 99999;
      f.age = 4;
      const r = 220.0;
      final cs = [
        Offset(h.x - r, h.y - r),
        Offset(h.x + r, h.y - r),
        Offset(h.x + r, h.y + r * 0.7),
        Offset(h.x - r, h.y + r * 0.7),
      ];
      for (var i = 0; i < 4; i++) {
        g.placeWall(Team.player, BuildKind.palisade, cs[i].dx, cs[i].dy, cs[(i + 1) % 4].dx, cs[(i + 1) % 4].dy, []);
      }
      finishAll(g);
      // üst kenarın ortasına kapı
      Building? gw;
      var bd = 1e9;
      for (final e in g.ents.values) {
        if (e is Building && e.kind == BuildKind.palisade) {
          final d = (e.x - h.x).abs() + (e.y - (h.y - r)).abs();
          if (d < bd) {
            bd = d;
            gw = e;
          }
        }
      }
      log('kapi: ${g.makeGate(Team.player, gw!)}');
      // çit → taş duvar (tüm hat)
      final anyPal = g.ents.values.whereType<Building>().firstWhere((e) => e.kind == BuildKind.palisade);
      final n0 = g.palisadeLine(anyPal);
      final st0 = f.stone;
      log('tas duvara cevir: ${g.upgradeWall(Team.player, anyPal, all: true)} | hat $n0 parca, harcanan tas ${(st0 - f.stone).round()}, kalan cit ${g.ents.values.where((e) => e is Building && e.kind == BuildKind.palisade).length}, tas duvar ${g.ents.values.where((e) => e is Building && e.kind == BuildKind.wall).length}');
      final gate = g.ents.values.whereType<Building>().firstWhere((e) => e.kind == BuildKind.gate);
      log('kapi tas oldu mu: ${g.upgradeWall(Team.player, gate)} amount=${gate.amount}');
      final crowd = <Unit>[];
      final kinds = [UnitKind.trebuchet, UnitKind.trebuchet, UnitKind.ram, UnitKind.horseman, UnitKind.horseman, UnitKind.horseman];
      for (var i = 0; i < 24; i++) {
        final k = i < kinds.length ? kinds[i] : (i.isEven ? UnitKind.spearman : (i % 3 == 0 ? UnitKind.villager : UnitKind.archer));
        crowd.add(g.addUnit(Team.player, k, h.x - 120 + (i % 6) * 40, h.y - 40 + (i ~/ 6) * 40));
      }
      final tx = h.x, ty = h.y - r - 260;
      g.groupMove(crowd, tx, ty);
      var t = 0.0;
      while (t < 150) {
        g.update(0.1);
        t += 0.1;
        if (crowd.every((u) => u.state == UState.idle)) break;
      }
      final out = crowd.where((u) => u.y < h.y - r - 30).length;
      final trebOut = crowd.where((u) => u.kind == UnitKind.trebuchet && u.y < h.y - r - 30).length;
      log('KALABALIK KAPI: disari cikan $out / ${crowd.length} (${t.toStringAsFixed(0)} sn), mancinik $trebOut / 2, kocbasi ${crowd.where((u) => u.kind == UnitKind.ram && u.y < h.y - r - 30).length} / 1');
      revealAll(g);
      await shot('kalabalik_kapi', g, h.x, h.y - r - 60, 1.0);

      // B-C) dağlık ve nehir haritası: 20 kişilik grup karşı tarafa
      for (final mt in [MapType.highlands, MapType.river, MapType.forest]) {
        final gm = Game(7, Difficulty.orta, mapType: mt);
        final ph = hearthOf(gm, Team.player);
        final eh = hearthOf(gm, Team.enemy);
        gm.fac[Team.player]!.age = 3;
        final grp = <Unit>[];
        for (var i = 0; i < 20; i++) {
          final k = [UnitKind.spearman, UnitKind.archer, UnitKind.horseman, UnitKind.villager, UnitKind.ram][i % 5];
          grp.add(gm.addUnit(Team.player, k, ph.x + 80 + (i % 5) * 30, ph.y - 120 - (i ~/ 5) * 30));
        }
        final gx = (ph.x + eh.x) / 2 + 300, gy = (ph.y + eh.y) / 2 - 300;
        gm.groupMove(grp, gx, gy);
        var tt = 0.0;
        while (tt < 200) {
          gm.update(0.1);
          tt += 0.1;
          if (grp.every((u) => u.state == UState.idle)) break;
        }
        final arrived = grp.where((u) => (u.x - gx).abs() + (u.y - gy).abs() < 200).length;
        log('GRUP ${mt.name}: varan $arrived / 20 (${tt.toStringAsFixed(0)} sn)');
      }

      // D) ormanda odun toplayan köylüler: takılıp boşta kalan var mı?
      final gf = Game(8, Difficulty.orta, mapType: MapType.forest);
      final fh = hearthOf(gf, Team.player);
      final vs = <Unit>[];
      for (var i = 0; i < 14; i++) {
        vs.add(gf.addUnit(Team.player, UnitKind.villager, fh.x + (i % 7) * 20, fh.y + 60 + (i ~/ 7) * 20));
      }
      for (final v in vs) {
        final tree = gf.ents.values.whereType<ResNode>().where((r) => r.type == ResType.wood).reduce((a, b) =>
            (a.x - v.x).abs() + (a.y - v.y).abs() < (b.x - v.x).abs() + (b.y - v.y).abs() ? a : b);
        gf.orderGather(v, tree);
      }
      final w0 = gf.fac[Team.player]!.wood;
      for (var i = 0; i < 10 * 240; i++) {
        gf.update(0.1);
      }
      log('ORMAN TOPLAMA: 4 dk odun ${(gf.fac[Team.player]!.wood - w0).round()}, bosta kalan ${vs.where((v) => v.state == UState.idle).length} / 14');

      // E) botlar geyik avlıyor mu?
      final gh = Game(9, Difficulty.zor, mapType: MapType.plains);
      final deer0 = gh.ents.values.where((e) => e is Unit && e.kind == UnitKind.deer).length;
      for (var i = 0; i < 10 * 60 * 5; i++) {
        gh.update(0.1);
      }
      final deer1 = gh.ents.values.where((e) => e is Unit && e.kind == UnitKind.deer).length;
      log('GEYIK AVI: 5 dk sonra geyik $deer0 -> $deer1');
    });
  });

  testWidgets('yeni ozellikler', (tester) async {
    await tester.runAsync(() async {
      await Sprites.loadAll();
      Game mk({Civ civ = Civ.steppe, Difficulty d = Difficulty.orta, int seed = 42}) {
        final g = Game(seed, d, civ: civ);
        final f = g.fac[Team.player]!;
        f.wood = f.stone = f.gold = f.food = 99999;
        f.age = 4;
        return g;
      }

      void run(Game g, double sec, [bool Function()? stop]) {
        for (var t = 0.0; t < sec; t += 0.1) {
          g.update(0.1);
          if (stop != null && stop()) break;
        }
      }

      void noBots(Game g) {
        // karşı Ocak kalır (yoksa oyun biter) ama hiçbir şey üretemez
        g.ents.removeWhere((k, e) => (isBot(e.team) && !(e is Building && e.kind == BuildKind.hearth)) || (e is Unit && isAnimal(e.kind) && e.kind != UnitKind.sheep));
        for (final b in g.bots) {
          final f = g.fac[b]!;
          f.food = f.wood = f.gold = f.stone = 0;
          hearthOf(g, b).queue.clear();
        }
        final h = hearthOf(g, Team.player);
        for (final u in g.ents.values.whereType<Unit>().toList()) {
          if (u.team == Team.player && u.kind == UnitKind.scout) g.ents.remove(u.id);
        }
        h.garrison.clear();
      }

      // 1) emanetler: sayı, dağılım, taşıma, altın, kayıt, zafer sayacı
      for (final m in MapType.values) {
        final g = Game(5, Difficulty.orta, mapType: m);
        final rs = g.ents.values.whereType<Relic>().toList();
        final h = hearthOf(g, Team.player);
        log('YENI emanet ${m.name}: ${rs.length} adet, ocaga uzaklik ${rs.map((r) => sqrt(pow(r.x - h.x, 2) + pow(r.y - h.y, 2)).round()).join("/")}');
      }
      {
        final g = mk();
        noBots(g);
        final h = hearthOf(g, Team.player);
        final tm = g.addBuilding(Team.player, BuildKind.temple, h.x + 150, h.y - 60, built: true);
        final p = g.addUnit(Team.player, UnitKind.priest, h.x + 100, h.y + 80);
        final n = g.ents.values.whereType<Relic>().length;
        for (var i = 0; i < n; i++) {
          final r = g.ents.values.whereType<Relic>().first;
          final e = g.orderRelic(p, r);
          if (e != null) log('YENI emanet emri hata: $e');
          run(g, 200, () => p.state == UState.idle);
          if (i == 0) {
            // yarı yolda kaydet/yükle
            final g2 = Game.fromJson(jsonDecode(jsonEncode(g.toJson())) as Map<String, dynamic>);
            log('YENI kayit: emanet ${g2.relicsOf(Team.player)} yerde ${g2.ents.values.whereType<Relic>().length}');
          }
        }
        final g0 = g.fac[Team.player]!.gold;
        run(g, 60);
        log('YENI emanet toplandi ${tm.relics}/$n, 60 sn altin +${(g.fac[Team.player]!.gold - g0).round()}, sayac ${g.relicT[Team.player]?.round()}');
        // tapınak yıkılınca yere düşer
        tm.hp = 0;
        run(g, 0.3);
        log('YENI tapinak yikildi: yerde ${g.ents.values.whereType<Relic>().length}, sayac ${g.relicT.length}');
      }
      // 2) ikna
      {
        final times = <int>[];
        for (var i = 0; i < 6; i++) {
          final g = mk(seed: 50 + i);
          noBots(g);
          final h = hearthOf(g, Team.player);
          final e = g.addUnit(Team.enemy, UnitKind.horseman, h.x + 330, h.y)..stance = 3;
          final p = g.addUnit(Team.player, UnitKind.priest, h.x + 200, h.y);
          final id = e.id;
          g.orderAttack(p, e);
          final t0 = g.time;
          run(g, 40, () => !g.ents.containsKey(id));
          final mine = g.ents.values.where((u) => u is Unit && u.team == Team.player && u.kind == UnitKind.horseman).length;
          times.add(mine == 1 ? (g.time - t0).round() : -1);
        }
        log('YENI ikna sureleri (sn): $times');
      }
      // 3) ticaret
      {
        final g = mk();
        noBots(g);
        final h = hearthOf(g, Team.player);
        final a = g.addBuilding(Team.player, BuildKind.market, h.x + 150, h.y - 100, built: true);
        final c = g.addUnit(Team.player, UnitKind.tradeCart, a.x, a.y + 60);
        log('YENI ticaret tek pazar: ${g.orderTrade(c)}');
        Building? b;
        for (var r = 1000.0; r > 400 && b == null; r -= 50) {
          for (var an = 0.0; an < 6.28 && b == null; an += 0.3) {
            final x = h.x + cos(an) * r, y = h.y + sin(an) * r;
            if (g.canPlace(Team.player, BuildKind.market, x, y) == null) b = g.addBuilding(Team.player, BuildKind.market, x, y, built: true);
          }
        }
        if (b != null) {
          final d = sqrt(pow(a.x - b.x, 2) + pow(a.y - b.y, 2));
          final e = g.orderTrade(c);
          final g0 = g.fac[Team.player]!.gold;
          run(g, 180);
          log('YENI ticaret uzaklik ${d.round()}: hata=$e, 3 dk altin +${(g.fac[Team.player]!.gold - g0).round()}, sefer basi ${g.tradeGold(d).round()}');
        } else {
          log('YENI ticaret: ikinci pazar yeri bulunamadi');
        }
      }
      // 4) birebir güç dengesi
      {
        String duel(UnitKind x, int nx, UnitKind y, int ny) {
          final g = mk(civ: Civ.river);
          noBots(g);
          final h = hearthOf(g, Team.player);
          for (var i = 0; i < nx; i++) {
            g.orderAttackMove(g.addUnit(Team.player, x, h.x + 230, h.y - 60 + i * 26), h.x + 480, h.y);
          }
          for (var i = 0; i < ny; i++) {
            g.orderAttackMove(g.addUnit(Team.enemy, y, h.x + 480, h.y - 60 + i * 26), h.x + 230, h.y);
          }
          int c(Team t) => g.ents.values.where((u) => u is Unit && u.team == t && isSoldier(u.kind)).length;
          run(g, 150, () => c(Team.player) == 0 || c(Team.enemy) == 0);
          return '${x.name} x$nx ${c(Team.player)} - ${c(Team.enemy)} ${y.name} x$ny';
        }

        log('YENI denge: ${duel(UnitKind.skirmisher, 5, UnitKind.archer, 5)}');
        log('YENI denge: ${duel(UnitKind.spearman, 5, UnitKind.horseman, 5)}');
        log('YENI denge: ${duel(UnitKind.archer, 5, UnitKind.swordsman, 5)}');
        log('YENI denge: ${duel(UnitKind.swordsman, 5, UnitKind.spearman, 5)}');
        log('YENI denge: ${duel(UnitKind.horseman, 5, UnitKind.archer, 5)}');
        log('YENI denge: ${duel(UnitKind.mangonel, 2, UnitKind.archer, 8)}');
        log('YENI denge: ${duel(UnitKind.horseman, 3, UnitKind.mangonel, 2)}');
        for (final u in uniqueUnit.values) {
          log('YENI ozel birim: ${duel(u, 5, UnitKind.swordsman, 5)} | ${duel(u, 5, UnitKind.horseman, 5)} | ${duel(u, 5, UnitKind.archer, 5)}');
        }
      }
      // 5) bütün geliştirmeler araştırılabiliyor mu, özel birim yetişiyor mu
      for (final civ in Civ.values) {
        final g = mk(civ: civ);
        noBots(g);
        final h = hearthOf(g, Team.player);
        final at = <BuildKind, Building>{BuildKind.hearth: h};
        var i = 0;
        for (final k in [BuildKind.tent, BuildKind.archery, BuildKind.stable, BuildKind.castle, BuildKind.temple, BuildKind.market, BuildKind.mill, BuildKind.smith, BuildKind.university, BuildKind.workshop]) {
          at[k] = g.addBuilding(Team.player, k, h.x - 250 + (i % 5) * 120, h.y - 200 + (i ~/ 5) * 420, built: true);
          i++;
        }
        final ar = g.addUnit(Team.player, UnitKind.archer, h.x, h.y + 90);
        final hp0 = ar.maxHp, at0 = g.unitAttack(Team.player, UnitKind.archer);
        final errs = <String>[];
        for (var round = 0; round < 3; round++) {
          for (final k in Tech.values) {
            if (g.fac[Team.player]!.techs.contains(k)) continue;
            final e = g.research(Team.player, at[techInfo[k]!.at]!, k);
            if (e != null && round == 2) errs.add('${k.name}: $e');
            run(g, 70, () => g.fac[Team.player]!.techs.contains(k));
          }
        }
        final uq = uniqueUnit[civ]!;
        final e = g.train(Team.player, at[BuildKind.castle]!, uq);
        run(g, 40);
        log('YENI ${civ.name}: gelistirme ${g.fac[Team.player]!.techs.length}/${Tech.values.length} $errs | ${g.unitName(Team.player, UnitKind.archer)} can ${hp0.round()}→${ar.maxHp.round()} sald ${at0.round()}→${g.unitAttack(Team.player, UnitKind.archer).round()} | ${g.unitName(Team.player, uq)}: ${e ?? "tamam"} x${g.ents.values.where((u) => u is Unit && u.kind == uq).length} | yabanci: ${g.train(Team.player, at[BuildKind.castle]!, uniqueUnit.values.firstWhere((x) => x != uq))}');
      }
      // 6) sığınma, bina yıkılınca dışarı çıkma, devriye, tarla
      {
        final g = mk();
        noBots(g);
        final h = hearthOf(g, Team.player);
        final tw = g.addBuilding(Team.player, BuildKind.tower, h.x + 200, h.y, built: true);
        final us = [for (var i = 0; i < 7; i++) g.addUnit(Team.player, UnitKind.archer, h.x + 150, h.y + 40 + i * 20)..hp = 20];
        for (final u in us) {
          g.orderGarrison(u, tw);
        }
        run(g, 20);
        final inn = tw.garrison.length;
        final hpIn = tw.garrison.isEmpty ? 0 : tw.garrison.first.hp.round();
        tw.hp = 0;
        run(g, 1);
        log('YENI siginma: iceride $inn (can 20→$hpIn), kule yikilinca disarida ${g.ents.values.where((u) => u is Unit && u.kind == UnitKind.archer).length}/7');
        final p = g.addUnit(Team.player, UnitKind.horseman, h.x + 100, h.y + 120);
        final ox = p.x;
        g.orderPatrol(p, h.x + 320, h.y + 120);
        var legs = 0, far = false;
        run(g, 40, () {
          if (!far && p.x > ox + 170) {
            far = true;
            legs++;
          }
          if (far && p.x < ox + 50) {
            far = false;
            legs++;
          }
          return false;
        });
        log('YENI devriye: 40 sn icinde $legs gecis, durum ${p.state.name}');
        final fm = g.addBuilding(Team.player, BuildKind.farm, h.x - 150, h.y + 60, built: true)..amount = 3;
        final v = g.ents.values.whereType<Unit>().firstWhere((u) => u.team == Team.player && u.kind == UnitKind.villager);
        g.orderGather(v, fm);
        final w0 = g.fac[Team.player]!.wood;
        run(g, 40);
        log('YENI tarla: kalan ${fm.amount.round()} odun -${(w0 - g.fac[Team.player]!.wood).round()}');
      }
      // 7) görüntüler
      {
        final g = mk(seed: 9);
        noBots(g);
        revealAll(g);
        final h = hearthOf(g, Team.player);
        g.ents.removeWhere((k, e) => e is ResNode && (e.x - h.x).abs() < 420 && (e.y - h.y).abs() < 300);
        final ks = [UnitKind.swordsman, UnitKind.skirmisher, UnitKind.horseArcher, UnitKind.longbow, UnitKind.rockGuard, UnitKind.raider, UnitKind.hammerer, UnitKind.priest, UnitKind.mangonel, UnitKind.tradeCart];
        for (var i = 0; i < ks.length; i++) {
          final u = g.addUnit(i.isEven ? Team.player : Team.enemy, ks[i], h.x - 230 + i * 50, h.y + 110)..stance = 3;
          if (ks[i] == UnitKind.priest) u.relic = true;
          u.stance = 3;
        }
        g.addBuilding(Team.player, BuildKind.workshop, h.x + 130, h.y - 20, built: true);
        g.addBuilding(Team.player, BuildKind.university, h.x - 130, h.y - 20, built: true);
        g.addBuilding(Team.player, BuildKind.temple, h.x + 235, h.y - 20, built: true).relics = 2;
        final r = g.ents.values.whereType<Relic>().first;
        r.x = h.x - 230;
        r.y = h.y + 40;
        await shot('yeni_birimler', g, h.x, h.y + 40, 1.7, tilt: true);
        final p = g.addUnit(Team.player, UnitKind.priest, h.x, h.y + 200);
        final e = g.addUnit(Team.enemy, UnitKind.rockGuard, h.x + 90, h.y + 200)..stance = 3;
        g.orderAttack(p, e);
        final m = g.addUnit(Team.player, UnitKind.mangonel, h.x - 160, h.y + 210);
        final t2 = g.addUnit(Team.enemy, UnitKind.swordsman, h.x - 40, h.y + 230)..stance = 3;
        g.orderAttack(m, t2);
        run(g, 1.2);
        await shot('ikna', g, h.x, h.y + 180, 2.2, tilt: true);
      }
      // 7b) çit halkası, dikey/yatay kapı, tarla evreleri, liman yönleri, gemi yönleri
      {
        final g = Game(42, Difficulty.orta, mapType: MapType.sea);
        noBots(g);
        g.fac[Team.player]!..wood = 99999..stone = 99999..age = 3;
        revealAll(g);
        final h = hearthOf(g, Team.player);
        g.ents.removeWhere((k, e) => e is ResNode && (e.x - h.x).abs() < 420 && (e.y - h.y).abs() < 320);
        for (final (m, ox) in [(BuildKind.palisade, -190.0), (BuildKind.wall, 80.0)]) {
          final x0 = h.x + ox, y0 = h.y + 70;
          g.placeWall(Team.player, m, x0, y0, x0 + 144, y0, []);
          g.placeWall(Team.player, m, x0 + 144, y0, x0 + 144, y0 + 96, []);
          g.placeWall(Team.player, m, x0, y0, x0, y0 + 96, []);
          g.placeWall(Team.player, m, x0, y0 + 96, x0 + 48, y0 + 144, []);
          finishAll(g);
          for (final (gx, gy) in [(x0 + 72, y0), (x0 + 144, y0 + 48)]) {
            final w = g.ents.values.whereType<Building>().where((b) => isWall(b.kind)).reduce((a, b) =>
                (a.x - gx).abs() + (a.y - gy).abs() < (b.x - gx).abs() + (b.y - gy).abs() ? a : b);
            g.makeGate(Team.player, w);
          }
        }
        finishAll(g);
        for (var i = 0; i < 4; i++) {
          g.addBuilding(Team.player, BuildKind.farm, h.x - 170 + i * 70, h.y - 110, built: true).amount = [0.0, 100.0, 250.0, 600.0][i];
        }
        await shot('duvar_tarla_3b', g, h.x, h.y + 40, 1.7, tilt: true);
        await shot('duvar_tarla_2b', g, h.x, h.y + 40, 1.7);
        final sea = <Unit>[];
        final cx = worldW / 2, cy = worldH / 2;
        for (var i = 0; i < 16; i++) {
          final a = i % 8 * pi / 4;
          final u = g.addUnit(i < 8 ? Team.player : Team.enemy, i < 8 ? UnitKind.warShip : UnitKind.fishShip,
              cx + cos(a) * (i < 8 ? 60 : 130), cy + sin(a) * (i < 8 ? 60 : 130))
            ..stance = 3;
          sea.add(u);
        }
        await shot('gemi_yon0', g, cx, cy, 1.6, tilt: true);
        for (var i = 0; i < 16; i++) {
          final a = i % 8 * pi / 4;
          sea[i].x += cos(a) * 12;
          sea[i].y += sin(a) * 12;
        }
        await shot('gemi_yon', g, cx, cy, 1.6, tilt: true);
      }
      // 7c) yeni insan modelleri: yürüyen, çalışan, savaşan, sırtı dönük
      {
        final g = mk(seed: 9);
        noBots(g);
        revealAll(g);
        final h = hearthOf(g, Team.player);
        g.ents.removeWhere((k, e) => e is ResNode && e.type != ResType.wood && (e.x - h.x).abs() < 420 && (e.y - h.y).abs() < 300);
        final ks = [UnitKind.villager, UnitKind.villager, UnitKind.spearman, UnitKind.swordsman, UnitKind.archer, UnitKind.skirmisher, UnitKind.guard, UnitKind.priest, UnitKind.scout, UnitKind.horseman];
        final up = <Unit>[];
        for (var i = 0; i < ks.length; i++) {
          final u = g.addUnit(Team.player, ks[i], h.x - 180 + i * 40, h.y + 210)..stance = 3;
          final d = g.addUnit(Team.enemy, ks[i], h.x - 180 + i * 40, h.y + 90)..stance = 3;
          g.orderMove(u, u.x, u.y - 200);
          g.orderMove(d, d.x + 30, d.y + 200);
          up.add(u);
        }
        await shot('insan_dur', g, h.x, h.y + 150, 2.2, tilt: true);
        run(g, 0.5);
        await shot('insanlar_yurur', g, h.x, h.y + 150, 2.2, tilt: true);
        final a = g.addUnit(Team.player, UnitKind.swordsman, h.x - 60, h.y + 330);
        final b = g.addUnit(Team.enemy, UnitKind.swordsman, h.x - 20, h.y + 330);
        g.orderAttack(a, b);
        g.orderAttack(b, a);
        final c = g.addUnit(Team.player, UnitKind.archer, h.x + 30, h.y + 380);
        g.orderAttack(c, b);
        final e = g.addUnit(Team.player, UnitKind.horseman, h.x + 30, h.y + 340);
        g.orderAttack(e, b);
        run(g, 0.8);
        await shot('insan_savas', g, h.x, h.y + 340, 3.0, tilt: true);
      }
      // 8) botlar yeni şeyleri kullanıyor mu
      for (final d in Difficulty.values) {
        for (final seed in [21, 22, 23]) {
          final g = Game(seed, d, civ: Civ.steppe, rivalCiv: Civ.values[seed % 5]);
          final ph = hearthOf(g, Team.player);
          ph.maxHp = ph.hp = 1e8;
          final seen = <String>{};
          var fa = -1.0;
          for (var i = 0; i < 24 * 600; i++) {
            g.update(0.1);
            if (fa < 0 && g.botAttacks > 0) fa = g.time / 60;
            if (d == Difficulty.zor && i % 300 == 0 && i > 1800 && i < 5700 && fa < 0) {
              final f = g.fac[Team.enemy]!;
              final m = g.ents.values.where((e) => e is Unit && e.team == Team.enemy && isSoldier(e.kind) && e.kind != UnitKind.priest);
              log('ORDU zor/$seed ${(g.time / 60).toStringAsFixed(1)}dk: asker ${m.length} ${m.map((e) => (e as Unit).state.name).toSet()} pop ${f.pop}/${f.popCap} cag ${f.age} y${f.food.round()} o${f.wood.round()} a${f.gold.round()} oldurulen ${g.me.kills}');
            }
            if (i % 50 == 0) {
              for (final e in g.ents.values) {
                if (e is Unit && e.team == Team.enemy && (e.kind.index >= UnitKind.swordsman.index || isSiege(e.kind))) seen.add(e.kind.name);
                if (e is Building && e.team == Team.enemy && e.built && (e.kind == BuildKind.workshop || e.kind == BuildKind.university || e.kind == BuildKind.castle)) seen.add(e.kind.name);
              }
            }
            if (g.winner != null) break;
          }
          final f = g.fac[Team.enemy]!;
          log('YENI bot ${d.name}/$seed: cag ${f.age} nufus ${f.pop}/${f.popCap} emanet ${g.relicsOf(Team.enemy)} ilk saldiri ${fa.toStringAsFixed(1)}dk gorulen $seen gelistirme ${f.techs.length} ${f.techs.map((t) => t.name).join(",")} skor ${g.score(Team.enemy)} bitis ${g.winner?.name} ${(g.time / 60).toStringAsFixed(1)}dk');
        }
      }
    });
  }, timeout: const Timeout(Duration(minutes: 20)));
}
