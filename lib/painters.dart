import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'game.dart';
import 'sprite_info.dart';
import 'sprites.dart';

const Color playerCol = Color(0xFF3F7FD6);
const Color enemyCol = Color(0xFFD64545);

const Color enemy2Col = Color(0xFF8E44AD);
const Color enemy3Col = Color(0xFFE5A50A);
Color teamColor(Team t) {
  switch (t) {
    case Team.player:
      return playerCol;
    case Team.enemy2:
      return enemy2Col;
    case Team.enemy3:
      return enemy3Col;
    default:
      return enemyCol;
  }
}

/// Sis çözünürlüğü çarpanı: sis hücreleri büyütülüp yumuşatılır.
const int fogUp = 4;

/// Yumuşak kenarlı sis görüntüsü için RGBA pikseller ((fogN*fogUp)²).
Uint8List buildFogPixels(Game g) {
  const n = fogN, s = fogN * fogUp;
  final base = Uint8List(n * n);
  for (var i = 0; i < n * n; i++) {
    base[i] = g.visible[i] ? 0 : (g.explored[i] ? 118 : 250);
  }
  // büyüt (en yakın komşu), sonra iki kez kutu bulanıklığı = yumuşak kenar
  var a = Uint8List(s * s);
  for (var y = 0; y < s; y++) {
    final row = (y ~/ fogUp) * n;
    for (var x = 0; x < s; x++) {
      a[y * s + x] = base[row + x ~/ fogUp];
    }
  }
  final b = Uint8List(s * s);
  const r = 3, w = r * 2 + 1;
  for (var pass = 0; pass < 2; pass++) {
    for (var y = 0; y < s; y++) {
      final o = y * s;
      var sum = 0;
      for (var k = -r; k <= r; k++) {
        sum += a[o + k.clamp(0, s - 1)];
      }
      for (var x = 0; x < s; x++) {
        b[o + x] = sum ~/ w;
        sum += a[o + min(s - 1, x + r + 1)] - a[o + max(0, x - r)];
      }
    }
    for (var x = 0; x < s; x++) {
      var sum = 0;
      for (var k = -r; k <= r; k++) {
        sum += b[k.clamp(0, s - 1) * s + x];
      }
      for (var y = 0; y < s; y++) {
        a[y * s + x] = sum ~/ w;
        sum += b[min(s - 1, y + r + 1) * s + x] - b[max(0, y - r) * s + x];
      }
    }
  }
  final px = Uint8List(s * s * 4);
  for (var i = 0; i < s * s; i++) {
    final v = a[i];
    // keşfedilmiş ama görünmeyen yerler hafif mavimsi, hiç bilinmeyen yerler koyu
    px[i * 4] = 10 + (v >> 5);
    px[i * 4 + 1] = 13 + (v >> 5);
    px[i * 4 + 2] = 22 - (v >> 5);
    px[i * 4 + 3] = v;
  }
  return px;
}

/// 3 boyutlu görünüm ayarı (açık: zemin eğik ve derinlikli, binalar dik durur).
bool view3d = true;

/// Eğik (perspektifli) kamera: zemin noktası ↔ ekran noktası dönüşümü.
class Cam3D {
  static const double ang = 0.70; // eğim açısı (radyan, ~40°)
  final double camX, camY, zoom, w, h;
  final bool on;
  final double s, c, d;
  Cam3D(this.camX, this.camY, this.zoom, this.w, this.h, this.on)
      : s = sin(ang),
        c = cos(ang),
        d = h * 1.45;

  Offset toScreen(double x, double y) {
    final u = (x - camX) * zoom - w / 2, v = (y - camY) * zoom - h / 2;
    if (!on) return Offset(u + w / 2, v + h / 2);
    final ww = 1 - v * s / d;
    return Offset(w / 2 + u / ww, h / 2 + v * c / ww);
  }

  /// Bu derinlikte bir dünya pikselinin ekrandaki büyüklüğü
  double scaleAt(double y) {
    if (!on) return zoom;
    final v = (y - camY) * zoom - h / 2;
    return zoom / (1 - v * s / d);
  }

  Offset toWorld(Offset p) {
    if (!on) return Offset(p.dx / zoom + camX, p.dy / zoom + camY);
    final X = p.dx - w / 2, Y = p.dy - h / 2;
    final den = max(0.08, c + Y * s / d);
    final v = Y / den;
    final ww = 1 - v * s / d;
    final u = X * ww;
    return Offset(camX + (u + w / 2) / zoom, camY + (v + h / 2) / zoom);
  }

  /// Ekranda görünen zemin alanını kaplayan dünya dikdörtgeni
  Rect worldView() {
    final pts = [
      toWorld(Offset.zero),
      toWorld(Offset(w, 0)),
      toWorld(Offset(0, h)),
      toWorld(Offset(w, h)),
    ];
    var l = pts.first.dx, r = l, t = pts.first.dy, b = t;
    for (final q in pts) {
      l = min(l, q.dx);
      r = max(r, q.dx);
      t = min(t, q.dy);
      b = max(b, q.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  /// Zemin çizimi için 4x4 perspektif matrisi (sütun sıralı)
  Float64List groundMatrix() {
    // M = T(w/2,h/2) · P · Rx(-ang) · T(-w/2,-h/2) · S(zoom) · T(-camX,-camY)
    final m = List<double>.filled(16, 0);
    // satır-sütun yardımcıları (satır öncelikli hesap, sonra sütun sırasına çevir)
    List<List<double>> mul(List<List<double>> a, List<List<double>> b) => [
          for (var i = 0; i < 4; i++)
            [for (var j = 0; j < 4; j++) a[i][0] * b[0][j] + a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j]]
        ];
    List<List<double>> tr(double x, double y) => [
          [1, 0, 0, x],
          [0, 1, 0, y],
          [0, 0, 1, 0],
          [0, 0, 0, 1]
        ];
    final sc = [
      [zoom, 0.0, 0.0, 0.0],
      [0.0, zoom, 0.0, 0.0],
      [0.0, 0.0, 1.0, 0.0],
      [0.0, 0.0, 0.0, 1.0]
    ];
    // Rx(-ang): y' = y c, z' = -y s
    final rx = [
      [1.0, 0.0, 0.0, 0.0],
      [0.0, c, s, 0.0],
      [0.0, -s, c, 0.0],
      [0.0, 0.0, 0.0, 1.0]
    ];
    final pr = [
      [1.0, 0.0, 0.0, 0.0],
      [0.0, 1.0, 0.0, 0.0],
      [0.0, 0.0, 1.0, 0.0],
      [0.0, 0.0, 1 / d, 1.0]
    ];
    var r = tr(w / 2, h / 2);
    r = mul(r, pr);
    r = mul(r, rx);
    r = mul(r, tr(-w / 2, -h / 2));
    r = mul(r, sc);
    r = mul(r, tr(-camX, -camY));
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 4; j++) {
        m[j * 4 + i] = r[i][j];
      }
    }
    return Float64List.fromList(m);
  }
}

class _Bird {
  double x, y, vx, vy, ph;
  _Bird(this.x, this.y, this.vx, this.vy, this.ph);
}

class _Deco {
  final double x, y, s;
  final int kind;
  const _Deco(this.x, this.y, this.s, this.kind);
}

class WorldPainter extends CustomPainter {
  final Game g;
  final double camX, camY, zoom;
  final Set<int> sel;
  final Offset? ghost;
  final BuildKind? ghostKind;
  final bool ghostOk;
  final Rect? box;
  final ui.Image? fogImg;
  final Offset? wallStart;

  final bool tilt;

  WorldPainter(this.g, this.camX, this.camY, this.zoom, this.sel, this.ghost,
      this.ghostKind, this.ghostOk, this.box, this.fogImg, this.wallStart,
      {this.tilt = false});

  late Cam3D _cam;

  void _groundSpace(Canvas canvas) {
    if (tilt) {
      canvas.transform(_cam.groundMatrix());
    } else {
      canvas.scale(zoom);
      canvas.translate(-camX, -camY);
    }
  }

  /// Dik duran nesneyi (birim, bina, ağaç) derinliğine göre ölçekleyip çizer.
  void _upright(Canvas canvas, double x, double y, void Function() draw) {
    if (!tilt) {
      draw();
      return;
    }
    final q = _cam.toScreen(x, y);
    final k = _cam.scaleAt(y);
    canvas.save();
    canvas.translate(q.dx, q.dy);
    canvas.scale(k);
    canvas.translate(-x, -y);
    draw();
    canvas.restore();
  }

  static ui.Image? _groundImg;

  static const double _gScale = 0.32;

  static int _groundKey = 0;

  static ui.Image _bakeGround(Game g) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(_gScale);
    final r = Random(11);
    final theme = mapTheme(g.mapType);
    final base = [const Color(0xFF6A8E48), const Color(0xFFD8B878), const Color(0xFFE8EEF2)][theme];
    c.drawRect(Rect.fromLTWH(0, 0, worldW, worldH), Paint()..color = base);
    final tones = [
      const [Color(0x30FFF3B0), Color(0x302E5A1E), Color(0x28A8C868), Color(0x1E1E3A12), Color(0x22C9B370)],
      const [Color(0x30FFF0C0), Color(0x30A07840), Color(0x28E8C890), Color(0x20805A30), Color(0x22C9A060)],
      const [Color(0x40FFFFFF), Color(0x28A8B8C8), Color(0x30D0E0F0), Color(0x1E708090), Color(0x22B8C8D8)],
    ][theme];
    for (var i = 0; i < 420; i++) {
      final rad = 60 + r.nextDouble() * 200;
      c.drawCircle(
          Offset(r.nextDouble() * worldW, r.nextDouble() * worldH),
          rad,
          Paint()
            ..color = tones[r.nextInt(tones.length)]
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, rad * 0.45));
    }
    for (var i = 0; i < 45; i++) {
      final rad = 40 + r.nextDouble() * 70;
      c.drawOval(
          Rect.fromCenter(
              center: Offset(r.nextDouble() * worldW, r.nextDouble() * worldH),
              width: rad * 2.2,
              height: rad * 1.4),
          Paint()
            ..color = const Color(0x40957249)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, rad * 0.4));
    }
    // ince çim dokusu ve çiçekli çayırlar
    for (var i = 0; i < (worldW * worldH / 900).round(); i++) {
      final x = r.nextDouble() * worldW, y = r.nextDouble() * worldH;
      final l = 5 + r.nextDouble() * 7;
      final a = -pi / 2 + (r.nextDouble() - 0.5) * 0.9;
      c.drawLine(
          Offset(x, y),
          Offset(x + cos(a) * l, y + sin(a) * l),
          Paint()
            ..color = theme == 0
                ? (r.nextBool() ? const Color(0x2A2C4E18) : const Color(0x22C8E08A))
                : (theme == 1
                    ? (r.nextBool() ? const Color(0x22906830) : const Color(0x22FFF0C8))
                    : (r.nextBool() ? const Color(0x18607080) : const Color(0x30FFFFFF)))
            ..strokeWidth = 3.2);
    }
    final dirt = Paint()
      ..color = const Color(0x55957249)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 26
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    for (final h in [for (final b in g.bases) Offset(b.x, b.y)]) {
      c.drawCircle(
          h,
          190,
          Paint()
            ..color = const Color(0x66957249)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 60));
      for (var k = 0; k < 4; k++) {
        final a = r.nextDouble() * 2 * pi;
        final path = Path()..moveTo(h.dx, h.dy);
        var p = h;
        var ang = a;
        for (var s = 0; s < 8; s++) {
          ang += (r.nextDouble() - 0.5) * 0.7;
          p = p + Offset(cos(ang), sin(ang)) * 90;
          path.lineTo(p.dx, p.dy);
        }
        c.drawPath(path, dirt);
      }
    }
    // kayalıklar (dağlık harita): gölgeli kaya sırtları
    const n = Game.gridN;
    final rockDark = Paint()..color = const Color(0xFF5E5A55);
    final rockMid = Paint()..color = const Color(0xFF8A847C);
    final rockLite = Paint()..color = const Color(0xFFB5AEA4);
    final snow = Paint()..color = const Color(0xFFF4F6F8);
    for (var pass = 0; pass < 3; pass++) {
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          if (g.water[y * n + x] != 2) continue;
          final cx = x * wallSeg + wallSeg / 2, cy = y * wallSeg + wallSeg / 2;
          final rr = Random(x * 977 + y * 131);
          final s = 20 + rr.nextDouble() * 12;
          if (pass == 0) {
            c.drawCircle(Offset(cx + 6, cy + 8), s, Paint()
              ..color = const Color(0x55000000)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
          } else if (pass == 1) {
            c.drawCircle(Offset(cx, cy + 3), s, rockDark);
            c.drawCircle(Offset(cx - 2, cy - 1), s * 0.85, rockMid);
          } else {
            c.drawCircle(Offset(cx - 5, cy - 6), s * 0.45, rockLite);
            if (rr.nextDouble() < 0.35) c.drawCircle(Offset(cx - 6, cy - 9), s * 0.22, snow);
          }
        }
      }
    }
    final edge = Paint()
      ..shader = ui.Gradient.radial(
        Offset(worldW / 2, worldH / 2),
        worldW * 0.75,
        const [Color(0x00000000), Color(0x00000000), Color(0x55000000)],
        const [0, 0.75, 1],
      );
    c.drawRect(Rect.fromLTWH(0, 0, worldW, worldH), edge);
    final pic = rec.endRecording();
    final img = pic.toImageSync(
        (worldW * _gScale).round(), (worldH * _gScale).round());
    pic.dispose();
    return img;
  }

  static final Map<String, TextPainter> _tp = {};
  static List<_Deco> _decos = const [];
  static final Map<int, List<Offset>> _rockShapes = {};

  static List<_Deco> _makeDecos() {
    final r = Random(7);
    final out = <_Deco>[];
    for (var i = 0; i < 260; i++) {
      out.add(_Deco(r.nextDouble() * worldW, r.nextDouble() * worldH,
          50 + r.nextDouble() * 90, 0));
    }
    for (var i = 0; i < 90; i++) {
      out.add(_Deco(r.nextDouble() * worldW, r.nextDouble() * worldH,
          30 + r.nextDouble() * 50, 1));
    }
    for (var i = 0; i < 1400; i++) {
      out.add(_Deco(r.nextDouble() * worldW, r.nextDouble() * worldH,
          3 + r.nextDouble() * 4, 2 + r.nextInt(3)));
    }
    return out;
  }

  double get t => g.time;

  // ---------------------------------------------------------------- yardımcı

  void _text(Canvas c, String s, double size, Offset center,
      {Color color = Colors.white, bool bold = false}) {
    final key = '$s|$size|${color.toARGB32()}|$bold';
    var tp = _tp[key];
    if (tp == null) {
      tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontSize: size,
            color: color,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            shadows: const [Shadow(blurRadius: 2, color: Colors.black)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (_tp.length > 500) _tp.clear();
      _tp[key] = tp;
    }
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  Paint _p(Color c) => Paint()..color = c;

  Paint _stroke(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  void _shadow(Canvas c, double x, double y, double w, double h) {
    c.save();
    c.translate(x, y);
    c.scale(1, h / w);
    c.drawCircle(
        Offset.zero,
        w * 0.58,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, w * 0.58,
              const [Color(0x58000000), Color(0x38000000), Color(0x00000000)], const [0, 0.55, 1]));
    c.restore();
  }

  void _bar(Canvas c, double cx, double cy, double w, double frac, Color col) {
    final fr = frac.clamp(0.0, 1.0);
    final r = Rect.fromLTWH(cx - w / 2, cy, w, 4.5);
    c.drawRRect(RRect.fromRectAndRadius(r.inflate(1.2), const Radius.circular(3)),
        _p(const Color(0xB0000000)));
    var cc = col;
    if (col == const Color(0xFF66BB6A)) {
      // can çubuğu: yeşil → sarı → kırmızı
      cc = fr > 0.6
          ? const Color(0xFF66BB6A)
          : (fr > 0.3 ? const Color(0xFFFFC107) : const Color(0xFFE53935));
    }
    if (fr > 0) {
      final fill = Rect.fromLTWH(r.left, r.top, w * fr, r.height);
      c.drawRRect(RRect.fromRectAndRadius(fill, const Radius.circular(2.2)), _p(cc));
      c.drawRect(Rect.fromLTWH(fill.left + 1, fill.top + 0.6, max(0.0, fill.width - 2), 1.2),
          _p(const Color(0x55FFFFFF)));
    }
  }

  // ---------------------------------------------------------------- ana çizim

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _p(const Color(0xFF111111)));
    _cam = Cam3D(camX, camY, zoom, size.width, size.height, tilt);
    if (tilt) {
      // uzakta gökyüzü/sis tonu
      canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height * 0.5),
                const [Color(0xFF6F8FA8), Color(0xFF2B3A2A)]));
    }
    canvas.save();
    _groundSpace(canvas);

    final vw = size.width / zoom, vh = size.height / zoom;
    final view = tilt
        ? _cam.worldView().inflate(120)
        : Rect.fromLTWH(camX - 100, camY - 100, vw + 200, vh + 200);

    _ground(canvas, view);
    _drawWater(canvas, view);
    _drawDecals(canvas, view);
    _wallMap.clear();
    for (final e in g.ents.values) {
      if (e is Building && !e.dead && isWall(e.kind)) {
        _wallMap[_cellKey(e.x, e.y)] = e;
      }
    }

    final res = <ResNode>[];
    final blds = <Building>[];
    final units = <Unit>[];
    final relics = <Relic>[];
    for (final e in g.ents.values) {
      if (e.dead) continue;
      if (!view.contains(Offset(e.x, e.y))) continue;
      if (!g.known(e.x, e.y)) continue;
      if (e is Unit && e.team != Team.player && !g.seen(e.x, e.y)) continue;
      if (e is ResNode) {
        res.add(e);
      } else if (e is Building) {
        blds.add(e);
      } else if (e is Unit) {
        units.add(e);
      } else if (e is Relic) {
        relics.add(e);
      }
    }

    final farms = blds.where((b) => b.kind == BuildKind.farm).toList();
    _wallShadows(canvas, view);
    for (final k in g.marks) {
      final f = (k.life / 0.8).clamp(0.0, 1.0);
      final col = Color(k.color).withAlpha((255 * min(1.0, f * 1.6)).round());
      final r = k.r * (0.55 + 0.75 * f);
      final o = Offset(k.x, k.y);
      canvas.drawCircle(o, r, _p(col.withAlpha((50 * f).round())));
      canvas.drawCircle(o, r, _stroke(col, 3));
      canvas.drawCircle(o, 3, _p(col));
    }
    if (tilt) {
      // zemin bitti: dik nesneler ekran uzayında, derinliğe göre ölçekli çizilir
      canvas.restore();
      canvas.save();
    }
    farms.sort((a, b) => a.y.compareTo(b.y));
    for (final b in farms) {
      _upright(canvas, b.x, b.y, () => _drawBuilding(canvas, b));
    }
    for (final r in res) {
      if (r.type == ResType.stone || r.type == ResType.gold) {
        _upright(canvas, r.x, r.y, () => _drawStone(canvas, r));
      }
    }

    final draw = <Entity>[
      ...res.where((r) => r.type == ResType.wood || r.type == ResType.food),
      ...blds.where((b) => b.kind != BuildKind.farm),
      ...units,
      ...relics,
    ];
    draw.sort((a, b) => a.y.compareTo(b.y));
    for (final e in draw) {
      _upright(canvas, e.x, e.y, () {
        if (e is Relic) {
          _shadow(canvas, e.x, e.y + 6, 20, 7);
          _relicIcon(canvas, Offset(e.x, e.y - 1), 1.15);
        } else if (e is ResNode) {
          if (e.type == ResType.wood) {
            _drawTree(canvas, e);
          } else {
            _drawBush(canvas, e);
          }
        } else if (e is Building) {
          _drawBuilding(canvas, e);
        } else if (e is Unit) {
          _drawUnit(canvas, e);
        }
      });
    }
    if (tilt) {
      canvas.restore();
      canvas.save();
      _groundSpace(canvas);
    }

    for (final b in g.beams) {
      final a = g.ents[b.from], z = g.ents[b.to];
      if (a == null || z == null) continue;
      if (!g.seen(a.x, a.y) && !g.seen(z.x, z.y)) continue;
      final k = (b.life / 0.5).clamp(0.0, 1.0);
      final p0 = Offset(a.x + 6, a.y - 22), p1 = Offset(z.x, z.y - 6);
      canvas.drawLine(p0, p1, _stroke(b.conv ? Color.fromARGB((k * 110).round(), 255, 200, 70) : Color.fromARGB((k * 90).round(), 120, 255, 140), 6));
      canvas.drawLine(p0, p1, _stroke(b.conv ? Color.fromARGB((k * 240).round(), 255, 244, 190) : Color.fromARGB((k * 230).round(), 220, 255, 220), 1.8));
      canvas.drawCircle(p1, 6 * k + 2, _p(Color.fromARGB((k * 120).round(), 140, 255, 160)));
    }
    for (final p in g.projs) {
      _drawArrow(canvas, p);
    }

    _celebrate(canvas, view);
    _ambient(canvas, view);
    _light(canvas, view);
    _night(canvas, view);
    _fog(canvas, view);

    if (tilt) {
      canvas.restore();
      canvas.save();
    }
    for (final f in g.floats) {
      final k = f.life / 1.4;
      final a = (k.clamp(0.0, 1.0) * 255).round();
      _upright(canvas, f.x, f.y, () {
        _text(canvas, f.text, 13, Offset(f.x, f.y - (1 - k) * 34),
            color: Color(f.color).withAlpha(a), bold: true);
      });
    }
    if (tilt) {
      canvas.restore();
      canvas.save();
      _groundSpace(canvas);
    }

    if (ghost != null && ghostKind != null && isWall(ghostKind!)) {
      final st0 = wallStart ?? ghost!;
      final pts = g.wallPoints(st0.dx, st0.dy, ghost!.dx, ghost!.dy);
      _ghostCells.clear();
      for (final pt in pts) {
        _ghostCells.add(_cellKey(pt.x, pt.y));
      }
      final order = [...pts]..sort((a, b) => a.y.compareTo(b.y));
      if (tilt) {
        canvas.restore();
        canvas.save();
      }
      canvas.saveLayer(null, _p(const Color(0xAAFFFFFF)));
      for (final pt in order) {
        _upright(canvas, pt.x, pt.y,
            () => _buildingArt(canvas, ghostKind!, pt.x, pt.y, Team.player, 0));
      }
      canvas.restore();
      _ghostCells.clear();
      if (tilt) _groundSpace(canvas);
      for (final pt in pts) {
        final ok = g.wallSpotOk(pt.x, pt.y) || g.wallSpotTaken(pt.x, pt.y);
        canvas.drawRect(Rect.fromCenter(center: Offset(pt.x, pt.y), width: 24, height: 24),
            _stroke(ghostOk && ok ? const Color(0xFF44FF44) : const Color(0xFFFF4444),
                ok ? 1.2 : 2.5));
        if (!ok) {
          final xp = _stroke(const Color(0xFFFF4444), 2.5);
          canvas.drawLine(Offset(pt.x - 8, pt.y - 8), Offset(pt.x + 8, pt.y + 8), xp);
          canvas.drawLine(Offset(pt.x + 8, pt.y - 8), Offset(pt.x - 8, pt.y + 8), xp);
        }
      }
      if (wallStart != null) {
        canvas.drawCircle(wallStart!, 6, _p(const Color(0xFFFFEB3B)));
      }
    } else if (ghost != null && ghostKind != null) {
      final s = buildStats[ghostKind!]!;
      final rect =
          Rect.fromCenter(center: ghost!, width: s.size, height: s.size);
      canvas.drawRect(
          rect, _p(ghostOk ? const Color(0x5544FF44) : const Color(0x66FF4444)));
      canvas.drawRect(
          rect,
          _stroke(ghostOk ? const Color(0xFF44FF44) : const Color(0xFFFF4444),
              2));
      if (tilt) {
        canvas.restore();
        canvas.save();
        _upright(canvas, ghost!.dx, ghost!.dy, () {
          canvas.saveLayer(rect.inflate(40), _p(const Color(0x99FFFFFF)));
          _buildingArt(canvas, ghostKind!, ghost!.dx, ghost!.dy, Team.player, 600);
          canvas.restore();
        });
      } else {
        canvas.saveLayer(rect.inflate(40), _p(const Color(0x99FFFFFF)));
        _buildingArt(canvas, ghostKind!, ghost!.dx, ghost!.dy, Team.player, 600);
        canvas.restore();
      }
    }
    canvas.restore();

    final vig = Paint()
      ..shader = ui.Gradient.radial(
        Offset(size.width / 2, size.height / 2),
        size.longestSide * 0.62,
        const [Color(0x00000000), Color(0x00000000), Color(0x50000000)],
        const [0, 0.6, 1],
      );
    canvas.drawRect(Offset.zero & size, vig);

    if (box != null) {
      canvas.drawRect(box!, _p(const Color(0x2200FF88)));
      canvas.drawRect(box!, _stroke(const Color(0xFF00FF88), 2));
    }
  }

  // ---------------------------------------------------------------- zemin

  static Game? _waterFor;
  static ui.Image? _waterImg;
  static ui.Image? _foamImg;

  ui.Image _bakeWater() {
    const sc = 0.5;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(sc);
    const n = Game.gridN;
    final shallow = Paint()
      ..color = const Color(0xFF4F9AB8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final deep = Paint()
      ..color = const Color(0xFF2E6F97)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    bool w(int x, int y) => x >= 0 && y >= 0 && x < n && y < n && g.water[y * n + x] == 1;
    final all = Path(), inner = Path();
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (!w(x, y)) continue;
        final r = Rect.fromLTWH(x * wallSeg - 1, y * wallSeg - 1, wallSeg + 2, wallSeg + 2);
        all.addRect(r);
        var inr = true;
        for (var dy = -1; dy <= 1 && inr; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            if (!w(x + dx, y + dy)) {
              inr = false;
              break;
            }
          }
        }
        if (inr) inner.addRect(r);
      }
    }
    all.fillType = PathFillType.nonZero;
    inner.fillType = PathFillType.nonZero;
    c.drawPath(
        all,
        Paint()
          ..color = const Color(0xFFD9C38F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    c.drawPath(all, shallow);
    c.drawPath(inner, deep);
    final pic = rec.endRecording();
    final img = pic.toImageSync((worldW * sc).round(), (worldH * sc).round());
    pic.dispose();
    // kıyı köpüğü: su alanının kenarındaki ince beyaz şerit
    final rec2 = ui.PictureRecorder();
    final c2 = Canvas(rec2);
    c2.scale(sc);
    c2.saveLayer(null, Paint());
    c2.drawPath(all, Paint()..color = const Color(0xFFFFFFFF));
    c2.drawPath(
        all,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.fill);
    c2.restore();
    final pic2 = rec2.endRecording();
    _foamImg?.dispose();
    _foamImg = pic2.toImageSync((worldW * sc).round(), (worldH * sc).round());
    pic2.dispose();
    return img;
  }

  void _drawWater(Canvas c, Rect view) {
    if (!identical(_waterFor, g)) {
      _waterImg?.dispose();
      _waterImg = null;
      _waterFor = g;
      var any = false;
      for (final v in g.water) {
        if (v == 1) {
          any = true;
          break;
        }
      }
      if (any) _waterImg = _bakeWater();
    }
    final wi = _waterImg;
    if (wi == null) return;
    c.drawImageRect(wi, Rect.fromLTWH(0, 0, wi.width.toDouble(), wi.height.toDouble()),
        Rect.fromLTWH(0, 0, worldW, worldH), Paint()..filterQuality = FilterQuality.medium);
    final fo = _foamImg;
    if (fo != null) {
      final src = Rect.fromLTWH(0, 0, fo.width.toDouble(), fo.height.toDouble());
      for (var k = 0; k < 2; k++) {
        final ph = (t * 0.22 + k * 0.5) % 1.0;
        final a = (sin(ph * pi) * 150).round();
        final grow = ph * 7;
        c.drawImageRect(
            fo,
            src,
            Rect.fromLTWH(-grow, -grow, worldW + grow * 2, worldH + grow * 2),
            Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = ColorFilter.mode(Color.fromARGB(a, 255, 255, 255), BlendMode.modulate));
      }
    }
    // dalgacıklar
    const n = Game.gridN;
    final c0 = (view.left / wallSeg).floor().clamp(0, n - 1);
    final c1 = (view.right / wallSeg).floor().clamp(0, n - 1);
    final r0 = (view.top / wallSeg).floor().clamp(0, n - 1);
    final r1 = (view.bottom / wallSeg).floor().clamp(0, n - 1);
    for (var y = r0; y <= r1; y++) {
      for (var x = c0; x <= c1; x++) {
        final i = y * n + x;
        if (g.water[i] == 0 || (x + y * 3) % 3 != 0) continue;
        final ph = (t * 0.25 + (x * 0.37 + y * 0.61)) % 1.0;
        final a = (sin(ph * pi) * 120).round();
        final o = Offset(x * wallSeg + 6 + ph * 10, y * wallSeg + 10 + (x % 2) * 5);
        c.drawArc(Rect.fromCenter(center: o, width: 12, height: 5), pi * 1.1, pi * 0.8, false,
            _stroke(Color.fromARGB(a, 220, 240, 255), 1.2));
      }
    }
    // güneş parıltısı
    bool w(int x, int y) => x >= 0 && y >= 0 && x < n && y < n && g.water[y * n + x] == 1;
    for (var y = r0; y <= r1; y++) {
      for (var x = c0; x <= c1; x++) {
        if (!w(x, y)) continue;
        final cx = x * wallSeg + wallSeg / 2, cy = y * wallSeg + wallSeg / 2;
        if ((x * 7 + y * 13) % 11 == 0) {
          final sp = (sin(t * 2.2 + x * 1.3 + y * 0.7) + 1) / 2;
          if (sp > 0.82) {
            final k = (sp - 0.82) / 0.18;
            final o = Offset(cx + 4, cy - 3);
            final pp = _stroke(Color.fromARGB((k * 230).round(), 255, 255, 240), 1.3);
            c.drawLine(o - Offset(4 * k, 0), o + Offset(4 * k, 0), pp);
            c.drawLine(o - Offset(0, 4 * k), o + Offset(0, 4 * k), pp);
          }
        }
      }
    }
  }



  void _drawDecals(Canvas c, Rect view) {
    for (final d in g.decals) {
      if (!view.contains(Offset(d.x, d.y))) continue;
      if (!g.known(d.x, d.y)) continue;
      final k = (d.life / min(3.0, d.total)).clamp(0.0, 1.0);
      final a = (k * 255).round();
      if (d.kind == 0) {
        final col = d.team == Team.nature.index ? const Color(0xFF8D6E63) : teamColor(Team.values[d.team]);
        c.drawOval(Rect.fromCenter(center: Offset(d.x + 2, d.y + 6), width: 16 * d.size, height: 6 * d.size),
            _p(Color.fromARGB((a * 0.45).round(), 110, 20, 20)));
        c.save();
        c.translate(d.x, d.y + 4);
        c.rotate(((d.x * 7) % 2 > 1 ? 1 : -1) * 0.25);
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 15 * d.size, height: 5.5 * d.size), const Radius.circular(2.5)),
            _p(col.withAlpha((a * 0.9).round())));
        c.drawCircle(Offset(8.5 * d.size, 0), 3 * d.size, _p(Color.fromARGB((a * 0.9).round(), 200, 160, 120)));
        c.restore();
      } else {
        final rr = Random((d.x * 31 + d.y).round());
        final r = d.size;
        c.drawOval(Rect.fromCenter(center: Offset(d.x, d.y + 4), width: r * 2.2, height: r * 1.3),
            _p(Color.fromARGB((a * 0.5).round(), 60, 50, 40)));
        for (var i = 0; i < (r / 2.5).clamp(4, 22); i++) {
          final o = Offset(d.x + (rr.nextDouble() - 0.5) * r * 1.8, d.y + (rr.nextDouble() - 0.5) * r * 1.0);
          final sz = 2.5 + rr.nextDouble() * 4;
          c.drawRect(Rect.fromCenter(center: o, width: sz, height: sz * 0.8),
              _p(Color.fromARGB(a, 120 + rr.nextInt(50), 105 + rr.nextInt(40), 85 + rr.nextInt(30))));
        }
        final age = d.total - d.life;
        if (age < 12 && d.size > 15) {
          for (var i = 0; i < 3; i++) {
            final ph = (t * 0.4 + i * 0.33) % 1.0;
            final sa = ((1 - ph) * 90 * (1 - age / 12)).round();
            c.drawCircle(Offset(d.x - 8 + i * 8 + ph * 6, d.y - 6 - ph * 40), 4 + ph * 8,
                _p(Color.fromARGB(sa, 70, 65, 60)));
          }
        }
      }
    }
  }

  void _ground(Canvas c, Rect view) {
    final key = Object.hash(identityHashCode(g), worldW);
    if (_groundImg == null || _groundKey != key) {
      _groundImg?.dispose();
      _groundImg = _bakeGround(g);

      _groundKey = key;
      _decos = _makeDecos();
    }
    final gi = _groundImg!;
    c.drawImageRect(
        gi,
        Rect.fromLTWH(0, 0, gi.width.toDouble(), gi.height.toDouble()),
        Rect.fromLTWH(0, 0, worldW, worldH),
        Paint()..filterQuality = FilterQuality.low);
    for (final d in _decos) {
      if (!view.inflate(150).contains(Offset(d.x, d.y))) continue;
      switch (d.kind) {
        case 0:
        case 1:
          break;
        case 2:
          if (mapTheme(g.mapType) == 2) break;
          final sw = sin(t * 1.5 + d.x * 0.05) * 1.2;
          final desert = mapTheme(g.mapType) == 1;
          final p = _stroke(desert ? const Color(0x88907040) : const Color(0x88476B2E), 1.4);
          final p2 = _stroke(desert ? const Color(0x66C8A868) : const Color(0x669CC46A), 1.0);
          c.drawLine(Offset(d.x, d.y), Offset(d.x - 2 + sw, d.y - d.s), p);
          c.drawLine(Offset(d.x, d.y), Offset(d.x + 2 + sw, d.y - d.s * 0.8), p2);
          c.drawLine(Offset(d.x, d.y), Offset(d.x + sw, d.y - d.s * 1.1), p);
          break;
        case 3:
          if (mapTheme(g.mapType) != 0) break;
          c.drawCircle(Offset(d.x, d.y), 1.8,
              _p(d.y.toInt() % 3 == 0
                  ? const Color(0xFFF5E663)
                  : const Color(0xFFF2F2F2)));
          break;
        default:
          c.drawCircle(Offset(d.x, d.y), 1.6, _p(const Color(0x667A7A6A)));
      }
    }
    c.drawRect(Rect.fromLTWH(0, 0, worldW, worldH),
        _stroke(const Color(0xFF3B2A14), 8));
  }

  void _celebrate(Canvas c, Rect view) {
    if (g.ageFx > 0) {
      final k = 1 - g.ageFx / 3.0;
      for (final e in g.ents.values) {
        if (e is! Building || e.team != Team.player || e.dead || !e.built) continue;
        if (!view.inflate(120).contains(Offset(e.x, e.y))) continue;
        for (var i = 0; i < 8; i++) {
          final ph = (k * 1.5 + i / 8) % 1.0;
          final a = i / 8 * 2 * pi + e.id;
          c.drawCircle(
              Offset(e.x + cos(a) * (14 + ph * 20), e.y - 10 - ph * 50),
              2.2 * (1 - ph) + 0.6,
              _p(Color.fromARGB(((1 - ph) * 255).round(), 255, 236, 140)));
        }
      }
    }
    if (g.techFx > 0) {
      final k = 1 - g.techFx / 2.0;
      for (final e in g.ents.values) {
        if (e is! Unit || e.team != Team.player || e.dead) continue;
        if (!view.contains(Offset(e.x, e.y))) continue;
        for (var i = 0; i < 4; i++) {
          final ph = (k * 2 + i / 4) % 1.0;
          c.drawCircle(
              Offset(e.x + sin(i * 1.7 + e.id) * 9, e.y + 6 - ph * 30),
              1.8 * (1 - ph) + 0.5,
              _p(Color.fromARGB(((1 - ph) * 255).round(), 255, 230, 120)));
        }
      }
    }
  }

  static List<_Bird> _birds = const [];

  /// Kuş sürüleri (gölgeleriyle) ve çiçeklerin üstünde kelebekler.
  void _ambient(Canvas c, Rect view) {
    if (_birds.isEmpty || _birds.length != 14) {
      final r = Random(5);
      _birds = List.generate(14, (i) {
        final a = r.nextDouble() * 2 * pi;
        return _Bird(r.nextDouble() * worldW, r.nextDouble() * worldH,
            cos(a) * 55, sin(a) * 30, r.nextDouble() * 6);
      });
    }
    final n = g.night;
    if (n < 0.5) {
      for (var i = 0; i < _birds.length; i++) {
        final b = _birds[i];
        final span = worldW + 600;
        final bx = (b.x + b.vx * t) % span - 300;
        final by = (b.y + b.vy * t + sin(t * 0.3 + b.ph) * 60) % (worldH + 400) - 200;
        final flock = i % 4 == 0 ? 5 : 1;
        for (var k = 0; k < flock; k++) {
          final ox = bx - k * 14 * b.vx.sign, oy = by + (k.isOdd ? k : -k) * 7.0;
          final o = Offset(ox, oy);
          if (!view.inflate(60).contains(o)) continue;
          final flap = sin(t * 9 + b.ph + k) * 4;
          // gölge yerde, kuş havada
          c.drawOval(Rect.fromCenter(center: o + const Offset(26, 70), width: 9, height: 3),
              _p(const Color(0x30000000)));
          final wp = _stroke(Color.fromARGB(((1 - n * 2) * 230).round(), 40, 34, 30), 1.6);
          c.drawLine(o, o + Offset(-6, -3 + flap), wp);
          c.drawLine(o, o + Offset(6, -3 + flap), wp);
        }
      }
      // kelebekler (sabit çiçek kümelerinde)
      for (var i = 0; i < _decos.length; i += 37) {
        final d = _decos[i];
        if (d.kind != 3) continue;
        final o0 = Offset(d.x, d.y);
        if (!view.contains(o0)) continue;
        final ph = t * 1.7 + i;
        final o = o0 + Offset(sin(ph) * 16, -14 + cos(ph * 1.3) * 8);
        final fl = (sin(t * 18 + i) * 0.5 + 0.5) * 3.5 + 0.8;
        final col = i % 3 == 0 ? const Color(0xEEFFE04A) : (i % 3 == 1 ? const Color(0xEEFFFFFF) : const Color(0xEEFF8A65));
        c.drawOval(Rect.fromCenter(center: o + Offset(-fl / 2 - 1, 0), width: fl, height: 4), _p(col));
        c.drawOval(Rect.fromCenter(center: o + Offset(fl / 2 + 1, 0), width: fl, height: 4), _p(col));
      }
    }
  }

  /// Güneş ışığı: gündüz sıcak ton, şafak ve akşam vakti turuncu ışık.
  void _light(Canvas c, Rect view) {
    final n = g.night;
    final dusk = (1 - (n - 0.35).abs() / 0.35).clamp(0.0, 1.0); // gece geçişlerinde tepe yapar
    final rect = view.inflate(200);
    if (dusk > 0.02) {
      c.drawRect(
          rect,
          Paint()
            ..color = Color.lerp(const Color(0xFFFFFFFF), const Color(0xFFFFA86A), dusk * 0.75)!
            ..blendMode = BlendMode.multiply);
      c.drawRect(
          rect,
          Paint()
            ..color = Color.fromARGB((dusk * 60).round(), 255, 150, 60)
            ..blendMode = BlendMode.softLight);
    }
    if (n < 0.3) {
      final k = 1 - n / 0.3;
      c.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
              Color.fromARGB((k * 46).round(), 255, 236, 170),
              Color.fromARGB(0, 255, 236, 170),
              Color.fromARGB((k * 34).round(), 20, 40, 80),
            ], const [0, 0.5, 1])
            ..blendMode = BlendMode.softLight);
    }
  }

  void _night(Canvas c, Rect view) {
    final n = g.night;
    if (n <= 0.01) return;
    c.drawRect(
        view.inflate(200),
        Paint()
          ..color = Color.lerp(const Color(0xFFFFFFFF), const Color(0xFF26315E), n * 0.9)!
          ..blendMode = BlendMode.multiply);
    void glow(double x, double y, double r, Color col, double a) {
      final o = Offset(x, y);
      if (!view.inflate(r).contains(o)) return;
      c.drawCircle(
          o,
          r,
          Paint()
            ..shader = ui.Gradient.radial(o, r, [
              col.withAlpha((n * a).round()),
              col.withAlpha(0),
            ]));
    }

    for (final e in g.ents.values) {
      if (e.dead) continue;
      if (e is Building && e.built) {
        if (!g.known(e.x, e.y)) continue;
        final fl = 0.9 + 0.1 * sin(t * 8 + e.id);
        switch (e.kind) {
          case BuildKind.hearth:
            glow(e.x, e.y - 6, 170 * fl, const Color(0xFFFFB347), 120);
            break;
          case BuildKind.temple:
            glow(e.x, e.y - 10, 120, const Color(0xFFFFF2B3), 100);
            break;
          case BuildKind.smith:
            glow(e.x - 10, e.y + 6, 70 * fl, const Color(0xFFFF7A2E), 110);
            break;
          case BuildKind.tower:
          case BuildKind.hut:
            glow(e.x, e.y - 4, 45 * fl, const Color(0xFFFFC266), 70);
            break;
          default:
            break;
        }
      } else if (e is Unit && e.kind == UnitKind.priest && g.seen(e.x, e.y)) {
        glow(e.x + 6, e.y - 22, 34, const Color(0xFFB9FFC0), 110);
      }
    }
  }

  void _clouds(Canvas c, Rect view) {
    for (var i = 0; i < 7; i++) {
      final span = worldW + 900;
      final cx = (i * 517.0 + t * (9 + i * 1.3)) % span - 450;
      final cy = (i * 389.0 + 260) % worldH;
      final o = Offset(cx, cy + sin(t * 0.05 + i) * 40);
      if (!view.inflate(300).contains(o)) continue;
      final p = Paint()
        ..color = const Color(0x1C102008)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 45);
      c.drawOval(Rect.fromCenter(center: o, width: 340, height: 170), p);
      c.drawOval(
          Rect.fromCenter(center: o + const Offset(120, 30), width: 220, height: 120), p);
    }
  }

  void _fog(Canvas c, Rect view) {
    _clouds(c, view);
    final fi = fogImg;
    if (fi != null) {
      c.drawImageRect(
          fi,
          Rect.fromLTWH(0, 0, fi.width.toDouble(), fi.height.toDouble()),
          const Rect.fromLTWH(0, 0, fogN * fogCell, fogN * fogCell),
          Paint()..filterQuality = FilterQuality.medium);
      return;
    }
    final c0 = (view.left / fogCell).floor().clamp(0, fogN - 1);
    final c1 = (view.right / fogCell).floor().clamp(0, fogN - 1);
    final r0 = (view.top / fogCell).floor().clamp(0, fogN - 1);
    final r1 = (view.bottom / fogCell).floor().clamp(0, fogN - 1);
    final dark = _p(const Color(0xFF0D0F0A));
    final dim = _p(const Color(0x7A000000));
    for (var cy = r0; cy <= r1; cy++) {
      for (var cx = c0; cx <= c1; cx++) {
        final i = cy * fogN + cx;
        if (g.visible[i]) continue;
        final rect = Rect.fromLTWH(
            cx * fogCell - 0.5, cy * fogCell - 0.5, fogCell + 1, fogCell + 1);
        c.drawRect(rect, g.explored[i] ? dim : dark);
      }
    }
  }

  // ---------------------------------------------------------------- kaynaklar

  Color _tintCol = const Color(0x00000000);
  double _tintAmt = 0;
  Color _lt(Color c) => _tintAmt <= 0 ? c : Color.lerp(c, _tintCol, _tintAmt)!;

  void _drawTree(Canvas c, ResNode r) {
    final v = (r.id * 2654435761) % 1000 / 1000.0;
    final autumn = g.mapType == MapType.forest ? v > 0.86 : v > 0.95;
    if (autumn) {
      _tintCol = v > 0.93 ? const Color(0xFFD9822B) : const Color(0xFFC9A227);
      _tintAmt = 0.55;
    } else if (v < 0.3) {
      _tintCol = const Color(0xFF6FA83A);
      _tintAmt = 0.22;
    } else if (v > 0.75) {
      _tintCol = const Color(0xFF1C4A2A);
      _tintAmt = 0.2;
    } else {
      _tintAmt = 0;
    }
    _drawTreeArt(c, r);
    _tintAmt = 0;
  }

  void _drawTreeArt(Canvas c, ResNode r) {
    final k = 0.6 + 0.4 * (r.amount / r.maxAmount).clamp(0.0, 1.0);
    final sway = sin(t * 1.3 + r.id) * 1.6;
    final x = r.x, y = r.y;
    final theme = mapTheme(g.mapType);
    if (theme == 1) {
      // çöl: hurma ağacı
      _shadow(c, x + 6, y + 6, 34 * k, 10 * k);
      final top = Offset(x + 4 * k + sway, y - 34 * k);
      final trunk = Path()
        ..moveTo(x - 3, y + 4)
        ..quadraticBezierTo(x - 1, y - 16 * k, top.dx - 1, top.dy)
        ..lineTo(top.dx + 2, top.dy)
        ..quadraticBezierTo(x + 3, y - 16 * k, x + 3, y + 4)
        ..close();
      c.drawPath(trunk, _p(const Color(0xFF8B6A3E)));
      for (var i = 0; i < 5; i++) {
        c.drawLine(Offset(x - 2 + i * 0.6, y - 4 - i * 6 * k), Offset(x + 3 + i * 0.6, y - 5 - i * 6 * k),
            _stroke(const Color(0xFF6D4F2B), 1));
      }
      for (var i = 0; i < 7; i++) {
        final a = -pi / 2 + (i - 3) * 0.55 + sway * 0.02;
        final len = (20 + (i % 2) * 5) * k;
        final tip = top + Offset(cos(a) * len, sin(a) * len * 0.55 + len * 0.35);
        final ctrl = top + Offset(cos(a) * len * 0.5, sin(a) * len * 0.5 - 6 * k);
        final leaf = Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy - 3, tip.dx, tip.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy + 3, top.dx, top.dy + 2);
        c.drawPath(leaf, _p(i.isEven ? const Color(0xFF3D7A2E) : const Color(0xFF4F9238)));
      }
      c.drawCircle(top + const Offset(0, 3), 3, _p(const Color(0xFF6D3F1E)));
      return;
    }
    _shadow(c, x + 4, y + 6, 30 * k, 11 * k);
    c.drawRect(Rect.fromLTWH(x - 2.5, y - 8 * k, 5, 14 * k),
        _p(const Color(0xFF5D4027)));
    if (r.id % 3 == 0) {
      for (var i = 0; i < 3; i++) {
        final w = (22 - i * 5) * k;
        final top = y - (16 + i * 9) * k;
        final path = Path()
          ..moveTo(x - w + sway * (i + 1) * 0.3, top + 12 * k)
          ..lineTo(x + sway * (i + 1) * 0.5, top - 8 * k)
          ..lineTo(x + w + sway * (i + 1) * 0.3, top + 12 * k)
          ..close();
        c.drawPath(
            path,
            _p(i == 0
                ? _lt(const Color(0xFF1F4A26))
                : (i == 1 ? _lt(const Color(0xFF285C30)) : _lt(const Color(0xFF32703A)))));
      }
      if (theme == 2) {
        for (var i = 0; i < 3; i++) {
          final w = (22 - i * 5) * k;
          final top = y - (16 + i * 9) * k;
          final cap = Path()
            ..moveTo(x - w * 0.45 + sway * (i + 1) * 0.4, top + 2 * k)
            ..lineTo(x + sway * (i + 1) * 0.5, top - 8 * k)
            ..lineTo(x + w * 0.45 + sway * (i + 1) * 0.4, top + 2 * k)
            ..quadraticBezierTo(x, top + 5 * k, x - w * 0.45 + sway * (i + 1) * 0.4, top + 2 * k);
          c.drawPath(cap, _p(const Color(0xF2F6FAFF)));
        }
      }
    } else {
      final cx = x + sway;
      final ol = _p(_lt(const Color(0xFF173A17)));
      c.drawCircle(Offset(cx, y - 18 * k), 17.5 * k, ol);
      c.drawCircle(Offset(cx - 7 * k, y - 14 * k), 11.5 * k, ol);
      c.drawCircle(Offset(cx + 7 * k, y - 15 * k), 11.5 * k, ol);
      c.drawCircle(Offset(cx, y - 18 * k), 16 * k, _p(_lt(const Color(0xFF2B5E2B))));
      c.drawCircle(
          Offset(cx - 7 * k, y - 14 * k), 10 * k, _p(_lt(const Color(0xFF2F6A2F))));
      c.drawCircle(
          Offset(cx + 7 * k, y - 15 * k), 10 * k, _p(_lt(const Color(0xFF2F6A2F))));
      c.drawCircle(
          Offset(cx - 3 * k, y - 24 * k), 9 * k, _p(_lt(const Color(0xFF3F8A3B))));
      c.drawCircle(
          Offset(cx - 6 * k, y - 26 * k), 4 * k, _p(_lt(const Color(0x5592C76F))));
      c.drawCircle(
          Offset(cx + 6 * k, y - 20 * k), 3 * k, _p(_lt(const Color(0x3392C76F))));
      if (theme == 2) {
        c.drawOval(Rect.fromCenter(center: Offset(cx - 2 * k, y - 30 * k), width: 22 * k, height: 9 * k),
            _p(const Color(0xF2F6FAFF)));
        c.drawOval(Rect.fromCenter(center: Offset(cx + 8 * k, y - 22 * k), width: 10 * k, height: 5 * k),
            _p(const Color(0xE6F6FAFF)));
      }
      if (r.id % 4 == 1 && theme == 0) {
        for (final o in const [Offset(-6, -16), Offset(5, -12), Offset(1, -22)]) {
          c.drawCircle(Offset(cx + o.dx * k, y + o.dy * k), 1.8,
              _p(const Color(0xFFD84C3A)));
        }
      }
    }
  }

  void _drawBush(Canvas c, ResNode r) {
    final x = r.x, y = r.y;
    if (g.isWater(x, y)) {
      final k = (r.amount / r.maxAmount).clamp(0.0, 1.0);
      for (var i = 0; i < 1 + (k * 3).ceil(); i++) {
        final ph = t * 0.6 + i * 2.1 + r.id;
        final fx = x + cos(ph) * 7, fy = y + sin(ph * 1.3) * 4;
        final dir = -sin(ph) >= 0 ? 1.0 : -1.0;
        c.drawOval(Rect.fromCenter(center: Offset(fx, fy), width: 9, height: 4),
            _p(const Color(0xCC1B3B4F)));
        final tail = Path()
          ..moveTo(fx - dir * 4, fy)
          ..lineTo(fx - dir * 7, fy - 2.5)
          ..lineTo(fx - dir * 7, fy + 2.5)
          ..close();
        c.drawPath(tail, _p(const Color(0xCC1B3B4F)));
      }
      final rip = (t * 0.8 + r.id) % 1.0;
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 10 + rip * 16, height: 5 + rip * 7),
          _stroke(Color.fromARGB(((1 - rip) * 150).round(), 230, 245, 255), 1));
      return;
    }
    if (r.carcass) {
      _shadow(c, x + 2, y + 5, 26, 8);
      final k = 0.5 + 0.5 * (r.amount / r.maxAmount).clamp(0.0, 1.0);
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 22 * k, height: 11 * k),
          _p(const Color(0xFF8D5A3B)));
      c.drawOval(Rect.fromCenter(center: Offset(x - 2, y - 1), width: 12 * k, height: 6 * k),
          _p(const Color(0xFFB5523B)));
      c.drawLine(Offset(x + 8 * k, y - 2), Offset(x + 13 * k, y - 7),
          _stroke(const Color(0xFFEDE3D0), 2));
      return;
    }
    _shadow(c, x + 2, y + 6, 28, 9);
    c.drawCircle(Offset(x - 6, y), 8, _p(const Color(0xFF2E6A2A)));
    c.drawCircle(Offset(x + 6, y), 8, _p(const Color(0xFF2E6A2A)));
    c.drawCircle(Offset(x, y - 5), 9, _p(const Color(0xFF3A7D32)));
    final n = (8 * r.amount / r.maxAmount).ceil();
    const offs = [
      Offset(-7, -2), Offset(5, -6), Offset(-1, 2), Offset(8, 1),
      Offset(-4, -8), Offset(2, -10), Offset(-9, 3), Offset(4, 4),
    ];
    for (var i = 0; i < n && i < offs.length; i++) {
      final o = Offset(x, y) + offs[i];
      c.drawCircle(o, 2.4, _p(const Color(0xFFD32F2F)));
      c.drawCircle(o + const Offset(-0.7, -0.7), 0.8, _p(const Color(0xAAFFFFFF)));
    }
  }

  void _drawStone(Canvas c, ResNode r) {
    final k = 0.55 + 0.45 * (r.amount / r.maxAmount).clamp(0.0, 1.0);
    final shape = _rockShapes.putIfAbsent(r.id, () {
      final rr = Random(r.id);
      return List<Offset>.generate(7, (i) {
        final a = i / 7 * 2 * pi;
        final d = 0.75 + rr.nextDouble() * 0.35;
        return Offset(cos(a) * d, sin(a) * d * 0.75);
      });
    });
    final rad = r.radius * 1.1 * k;
    _shadow(c, r.x + 3, r.y + rad * 0.6, rad * 2.4, rad);
    final path = Path();
    for (var i = 0; i < shape.length; i++) {
      final p = Offset(r.x, r.y) + shape[i] * rad;
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    final gold = r.type == ResType.gold;
    c.drawPath(path, _p(gold ? const Color(0xFF8A7A52) : const Color(0xFF7E7E7E)));
    c.save();
    c.clipPath(path);
    c.drawCircle(Offset(r.x - rad * 0.35, r.y - rad * 0.45), rad * 0.7,
        _p(gold ? const Color(0xFFB5A26E) : const Color(0xFFA8A8A8)));
    if (gold) {
      final rr = Random(r.id * 7);
      for (var i = 0; i < 6; i++) {
        final o = Offset(r.x + (rr.nextDouble() - 0.5) * rad * 1.5,
            r.y + (rr.nextDouble() - 0.5) * rad);
        c.drawCircle(o, 1.6 + rr.nextDouble() * 1.8, _p(const Color(0xFFFFC928)));
      }
    }
    c.restore();
    c.drawPath(path, _stroke(const Color(0xFF4A4A4A), 1.2));
    if (gold) {
      final tw = (sin(t * 3 + r.id) + 1) / 2;
      final sp = Offset(r.x + rad * 0.3, r.y - rad * 0.4);
      final a = (tw * 230).round();
      final st = _stroke(Color.fromARGB(a, 255, 250, 200), 1.2);
      c.drawLine(sp - const Offset(4, 0), sp + const Offset(4, 0), st);
      c.drawLine(sp - const Offset(0, 4), sp + const Offset(0, 4), st);
    }
  }

  // ---------------------------------------------------------------- binalar

  final Map<int, Building> _wallMap = {};

  int _cellKey(double x, double y) =>
      (x / wallSeg).floor() * 100000 + (y / wallSeg).floor();

  static const List<List<int>> _dirs = [
    [1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1],
  ];

  /// Yerleştirilmekte olan duvar hattının hücreleri (önizlemede birleşsin)
  final Set<int> _ghostCells = {};

  static const Map<String, List<int>> _dir8 = {
    'nw': [-1, -1], 'n': [0, -1], 'ne': [1, -1], 'w': [-1, 0],
    'e': [1, 0], 'sw': [-1, 1], 's': [0, 1], 'se': [1, 1],
  };

  bool _wallAt(int cx, int cy, Team team) {
    final k = cx * 100000 + cy;
    final n = _wallMap[k];
    return (n != null && n.team == team) || (team == Team.player && _ghostCells.contains(k));
  }

  List<String> _wallLinks(double x, double y, Team team) {
    final cx = (x / wallSeg).floor(), cy = (y / wallSeg).floor();
    final r = <String>[];
    for (final e in _dir8.entries) {
      final dx = e.value[0], dy = e.value[1];
      if (!_wallAt(cx + dx, cy + dy, team)) continue;
      // çapraz bağlantıyı, aynı köşeyi dik komşular zaten kapatıyorsa atla
      if (dx != 0 && dy != 0 && (_wallAt(cx + dx, cy, team) || _wallAt(cx, cy + dy, team))) continue;
      r.add(e.key);
    }
    return r;
  }

  /// Zemine yayılan 3B parçalar: kuş bakışında (2B) dikey uzatılır ki hücreler birleşsin.
  void _flatScale(Canvas c, double y, void Function() draw) {
    if (tilt) {
      draw();
      return;
    }
    c.save();
    c.translate(0, y);
    c.scale(1, 1 / 0.766);
    c.translate(0, -y);
    draw();
    c.restore();
  }

  /// 3B görünümde uzağa giden parçaları perspektife göre eğer: basamak oluşmaz.
  void _slant(Canvas c, double x, double y, void Function() draw) {
    if (!tilt) {
      draw();
      return;
    }
    final a = _cam.toScreen(x, y - wallSeg / 2), b = _cam.toScreen(x, y + wallSeg / 2);
    final dy = b.dy - a.dy;
    if (dy < 0.01) {
      draw();
      return;
    }
    final sy = (dy / _cam.scaleAt(y) / (wallSeg * 0.766)).clamp(0.7, 1.4) * 1.03;
    c.save();
    c.translate(x, y);
    c.skew((b.dx - a.dx) / dy, 0);
    c.scale(1, sy);
    c.translate(-x, -y);
    draw();
    c.restore();
  }

  /// Bütün duvarların zemin gölgesi tek seferde (üst üste binip koyulaşmasın)
  void _wallShadows(Canvas c, Rect view) {
    final st = Path(), wd = Path();
    var any = false;
    for (final b in _wallMap.values) {
      if (!b.built || b.kind == BuildKind.gate) continue;
      if (!view.contains(Offset(b.x, b.y)) || !g.known(b.x, b.y)) continue;
      final path = b.kind == BuildKind.wall ? st : wd;
      for (final d in _wallLinks(b.x, b.y, b.team)) {
        final v = _dir8[d]!;
        path.moveTo(b.x + 5, b.y + 5);
        path.lineTo(b.x + 5 + v[0] * wallSeg / 2, b.y + 5 + v[1] * wallSeg / 2);
        any = true;
      }
    }
    if (!any) return;
    c.drawPath(st, _stroke(const Color(0x38000000), 15)..strokeJoin = StrokeJoin.round);
    c.drawPath(wd, _stroke(const Color(0x38000000), 8)..strokeJoin = StrokeJoin.round);
  }

  /// 3D parçalardan duvar: arka kollar, köşe kulesi, ön kollar.
  bool _wallSprite(Canvas c, double x, double y, Team team, bool stone) {
    final m = stone ? 'ws' : 'wp';
    if (!Sprites.img.containsKey('${m}_t') || !Sprites.img.containsKey('${m}_e')) return false;
    final links = _wallLinks(x, y, team);
    var tower = links.length != 2;
    var bent = false;
    if (!tower) {
      final a = _dir8[links[0]]!, b = _dir8[links[1]]!;
      final dot = a[0] * b[0] + a[1] * b[1];
      tower = dot >= 0;
      bent = !(a[0] == -b[0] && a[1] == -b[1]);
    }
    void arm(String key, String d) {
      if (d == 'e' || d == 'w') {
        _drawKey(c, key, x, y, team);
      } else {
        _slant(c, x, y, () => _drawKey(c, key, x, y, team));
      }
    }

    _flatScale(c, y, () {
      for (final d in links) {
        if (!d.startsWith('s')) arm('${m}_$d', d);
      }
      if (tower) {
        _drawKey(c, '${m}_t', x, y, team);
      } else if (stone && bent) {
        _drawKey(c, 'ws_c', x, y, team);
      }
      for (final d in links) {
        if (d.startsWith('s')) arm(stone && tower ? 'wsx_$d' : '${m}_$d', d);
      }
    });
    final cx = (x / wallSeg).floor(), cy = (y / wallSeg).floor();
    if (!tower && (cx + cy) % 6 == 0) {
      // düz bölümlerde seyrek takım bayrakları
      _flag(c, x, y - (stone ? 11 : 12), teamColor(team), 13);
    }
    return true;
  }

  void _drawWallPiece(Canvas c, Building b) {
    if (_wallSprite(c, b.x, b.y, b.team, b.kind == BuildKind.wall)) return;
    final cx = (b.x / wallSeg).floor(), cy = (b.y / wallSeg).floor();
    final links = <Offset>[];
    for (final d in _dirs) {
      final n = _wallMap[(cx + d[0]) * 100000 + (cy + d[1])];
      if (n == null || n.team != b.team) continue;
      // çapraz bağlantıyı, aynı köşeyi dik komşular zaten kapatıyorsa atla
      if (d[0] != 0 && d[1] != 0) {
        final h = _wallMap[(cx + d[0]) * 100000 + cy];
        final v = _wallMap[cx * 100000 + (cy + d[1])];
        if ((h != null && h.team == b.team) || (v != null && v.team == b.team)) continue;
      }
      links.add(Offset(n.x - b.x, n.y - b.y) / 2);
    }
    final o = Offset(b.x, b.y);
    final col = teamColor(b.team);
    final stone = b.kind == BuildKind.wall;
    // gölge
    for (final l in links) {
      c.drawLine(o + const Offset(4, 10), o + l + const Offset(4, 10),
          _stroke(const Color(0x30000000), stone ? 22 : 14));
    }
    if (stone) {
      const top = Color(0xFFCFC7B4), face = Color(0xFFA39A87), edge = Color(0xFF6E685B);
      const hgt = 13.0, thick = 13.0;
      final topY = const Offset(0, -hgt);
      final butt = (Color cc, double w) => Paint()
        ..color = cc
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.butt;
      // ön yüzler (yalnızca yatay/çapraz bölümlerde görünür)
      for (final l in links) {
        final len = l.distance;
        if (len < 1) continue;
        final u = l / len;
        var n = Offset(-u.dy, u.dx);
        if (n.dy < 0) n = -n;
        if (n.dy < 0.3) continue;
        final a = o + n * (thick / 2), b = o + l + n * (thick / 2);
        final quad = Path()
          ..moveTo(a.dx, a.dy + topY.dy)
          ..lineTo(b.dx, b.dy + topY.dy)
          ..lineTo(b.dx, b.dy)
          ..lineTo(a.dx, a.dy)
          ..close();
        c.drawPath(quad, _p(face));
        c.save();
        c.clipPath(quad);
        final lp = _stroke(const Color(0xFF857C6B), 0.9);
        for (var yy = -hgt + 4.3; yy < 0; yy += 4.3) {
          c.drawLine(a + Offset(0, yy), b + Offset(0, yy), lp);
        }
        for (var t0 = 0.0; t0 < len; t0 += 7) {
          final q = a + u * t0;
          final off = ((t0 / 7).floor().isEven) ? 0.0 : 3.5;
          c.drawLine(q + Offset(off, -hgt), q + Offset(off, -hgt + 4.3), lp);
          c.drawLine(q + Offset(off + 3.5, -hgt + 4.3), q + Offset(off + 3.5, -hgt + 8.6), lp);
        }
        c.restore();
        c.drawLine(a, b, butt(col, 2));
        c.drawLine(a, b, _stroke(const Color(0x66000000), 0.8));
      }
      // üst yürüyüş yolu
      for (final l in links) {
        c.drawLine(o + topY, o + l + topY, butt(edge, thick + 2));
      }
      c.drawRect(Rect.fromCenter(center: o + topY, width: thick + 2, height: thick + 2), _p(edge));
      for (final l in links) {
        c.drawLine(o + topY, o + l + topY, butt(top, thick - 1));
        c.drawLine(o + topY, o + l + topY, butt(const Color(0xFFB9B19D), 3));
      }
      c.drawRect(Rect.fromCenter(center: o + topY, width: thick - 1, height: thick - 1), _p(top));
      // mazgallar: ön kenar boyunca
      for (final l in links) {
        final len = l.distance;
        if (len < 1) continue;
        final u = l / len;
        var n = Offset(-u.dy, u.dx);
        if (n.dy < 0) n = -n;
        if (n.dy.abs() < 0.3) n = Offset(n.dx.sign, 0);
        for (var t0 = 2.0; t0 < len; t0 += 6) {
          final q = o + topY + u * t0 + n * (thick / 2 - 2);
          final rr = Rect.fromCenter(center: q + const Offset(0, -2), width: 3.6, height: 4.5);
          c.drawRect(rr, _p(top));
          c.drawRect(rr, _stroke(edge, 0.8));
        }
      }
      var tower = links.length != 2;
      if (links.length == 2) {
        final a0 = links[0] / links[0].distance, a1 = links[1] / links[1].distance;
        final dot = a0.dx * a1.dx + a0.dy * a1.dy;
        tower = dot > -0.5; // 120 dereceden keskin köşe
      }
      if (tower) {
        // uç, köşe ya da tek parça: küçük kule
        _stoneWall(c, Rect.fromLTWH(b.x - 10, b.y - 22, 20, 26));
        for (var i = 0; i < 3; i++) {
          c.drawRect(Rect.fromLTWH(b.x - 10 + i * 7.5, b.y - 27, 5, 6), _p(top));
          c.drawRect(Rect.fromLTWH(b.x - 10 + i * 7.5, b.y - 27, 5, 6), _stroke(edge, 0.9));
        }
        c.drawRect(Rect.fromLTWH(b.x - 10, b.y + 2, 20, 2), _p(col));
      }
    } else {
      final stake = _p(const Color(0xFF8B6A3E));
      final tipP = _p(const Color(0xFFA67C4E));
      final line = _stroke(const Color(0xFF5D4027), 0.8);
      void drawStake(Offset q, int i) {
        final h = 20.0 + ((i * 7 + q.dx.toInt()) % 5);
        c.drawRect(Rect.fromLTWH(q.dx - 2.6, q.dy + 8 - h, 5.2, h), stake);
        final tip = Path()
          ..moveTo(q.dx - 2.6, q.dy + 8 - h)
          ..lineTo(q.dx, q.dy + 3 - h)
          ..lineTo(q.dx + 2.6, q.dy + 8 - h)
          ..close();
        c.drawPath(tip, tipP);
        c.drawLine(Offset(q.dx + 2, q.dy + 8 - h), Offset(q.dx + 2, q.dy + 8), line);
      }

      final pts = <Offset>[o];
      for (final l in links) {
        final len = l.distance;
        if (len < 1) continue;
        final dir = l / len;
        for (var t0 = 5.0; t0 <= len + 0.1; t0 += 5) {
          pts.add(o + dir * t0);
        }
      }
      pts.sort((a, b) => a.dy.compareTo(b.dy));
      var i = 0;
      for (final q in pts) {
        drawStake(q, i++);
      }
      for (final l in links) {
        c.drawLine(o + const Offset(0, -3), o + l + const Offset(0, -3),
            _stroke(const Color(0xFF5D4027), 1.6));
        c.drawLine(o + const Offset(0, 8), o + l + const Offset(0, 8), _stroke(col, 2));
      }
      if (links.isEmpty) {
        c.drawRect(Rect.fromLTWH(b.x - 6, b.y + 8, 12, 2), _p(col));
      }
    }
  }

  void _drawBuilding(Canvas c, Building b) {
    final s = buildStats[b.kind]!;
    if (b.built && (b.kind == BuildKind.wall || b.kind == BuildKind.palisade)) {
      _drawWallPiece(c, b);
    } else if (b.built) {
      _buildingArt(c, b.kind, b.x, b.y, b.team, b.amount);
    } else {
      final rect = Rect.fromCenter(
          center: Offset(b.x, b.y), width: s.size, height: s.size);
      c.drawRect(rect, _p(const Color(0x669C7A4A)));
      c.drawRect(rect, _stroke(const Color(0xFF5D4027), 1.5));
      final a = (60 + 195 * b.progress).round().clamp(0, 255);
      c.saveLayer(rect.inflate(60), _p(Color.fromARGB(a, 255, 255, 255)));
      c.save();
      c.clipRect(Rect.fromLTRB(rect.left - 40,
          rect.bottom - (rect.height + 50) * b.progress, rect.right + 40,
          rect.bottom + 20));
      _buildingArt(c, b.kind, b.x, b.y, b.team, 600);
      c.restore();
      c.restore();
      final sp = _stroke(const Color(0xFF8B6A3E), 2);
      for (final dx in [-s.size / 2, s.size / 2]) {
        c.drawLine(Offset(b.x + dx, b.y + s.size / 2),
            Offset(b.x + dx, b.y - s.size / 2 - 10), sp);
      }
      c.drawLine(Offset(b.x - s.size / 2, b.y - s.size / 4),
          Offset(b.x + s.size / 2, b.y - s.size / 4), sp);
      _bar(c, b.x, b.y + s.size / 2 + 4, s.size, b.progress,
          const Color(0xFFFFD54F));
    }
    if (b.built && b.hp < b.maxHp) {
      _bar(c, b.x, b.y - s.size / 2 - 16, s.size, b.hp / b.maxHp,
          const Color(0xFF66BB6A));
    }
    if (b.queue.isNotEmpty && b.built) {
      final j = b.queue.first;
      _bar(c, b.x, b.y + s.size / 2 + 4, s.size, 1 - j.left / j.total,
          const Color(0xFF4FC3F7));
    }
    _hitSparks(c, b, b.y - 8);
    for (var i = 0; i < b.relics; i++) {
      _relicIcon(c, Offset(b.x + (i - (b.relics - 1) / 2) * 15, b.y - s.size / 2 - 26), 0.7);
    }
    if (b.garrison.isNotEmpty && b.team == Team.player) {
      final o = Offset(b.x + s.size / 2, b.y - s.size / 2 - 6);
      c.drawCircle(o, 9, _p(const Color(0xDD1E4E8C)));
      _text(c, '${b.garrison.length}', 10, o - const Offset(0, 6), bold: true);
    }
    if (b.kind == BuildKind.gate && b.locked && b.built) {
      final o = Offset(b.x, b.y - 30);
      c.drawCircle(o, 9, _p(const Color(0xCC000000)));
      c.drawArc(Rect.fromCenter(center: o + const Offset(0, -2), width: 8, height: 9), pi, pi, false,
          _stroke(const Color(0xFFFFD54F), 1.8));
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o + const Offset(0, 2), width: 10, height: 7),
          const Radius.circular(1.5)), _p(const Color(0xFFFFD54F)));
    }
    if (b.built && b.hp < b.maxHp * 0.5) {
      final fire = b.hp < b.maxHp * 0.25;
      for (var i = 0; i < 3; i++) {
        final ph = (t * 0.5 + i * 0.33 + b.id * 0.1) % 1.0;
        c.drawCircle(
            Offset(b.x - s.size * 0.2 + i * s.size * 0.2 + ph * 6, b.y - s.size * 0.3 - ph * 45),
            3 + ph * 8,
            _p(Color.fromARGB(((1 - ph) * 110).round(), 60, 55, 50)));
      }
      if (fire || b.hp < b.maxHp * 0.4) {
        final spots = fire ? 3 : 1;
        for (var i = 0; i < spots; i++) {
          final fx = b.x + s.size * (i == 0 ? 0.15 : (i == 1 ? -0.22 : 0.0));
          final fy = b.y - s.size * (i == 2 ? 0.32 : 0.12);
          final sc = (s.size / 50).clamp(0.7, 1.8) * (i == 0 ? 1.0 : 0.8);
          c.drawCircle(
              Offset(fx, fy - 6 * sc),
              20 * sc,
              Paint()
                ..shader = ui.Gradient.radial(Offset(fx, fy - 6 * sc), 20 * sc,
                    [Color.fromARGB((90 + sin(t * 9 + i) * 25).round(), 255, 150, 40), const Color(0x00FF9628)]));
          for (var j = 0; j < 3; j++) {
            final f = sin(t * (11 + j * 2) + b.id + i * 1.7) * 2.2;
            final h = (16 - j * 4.0 + f) * sc, wd = (7 - j * 2.0) * sc;
            final path = Path()
              ..moveTo(fx - wd, fy + 3)
              ..quadraticBezierTo(fx - wd * 0.9, fy - h * 0.45, fx + f * 0.5, fy - h)
              ..quadraticBezierTo(fx + wd * 0.9, fy - h * 0.45, fx + wd, fy + 3)
              ..close();
            c.drawPath(path, _p(j == 0 ? const Color(0xEEE64A19) : (j == 1 ? const Color(0xEEFFA000) : const Color(0xEEFFF176))));
          }
          for (var j = 0; j < 4; j++) {
            final ph = (t * 0.9 + j * 0.25 + i * 0.13) % 1.0;
            c.drawCircle(Offset(fx + sin(ph * 9 + j) * 6 * sc, fy - 10 * sc - ph * 38 * sc), 1.3,
                _p(Color.fromARGB(((1 - ph) * 255).round(), 255, 200, 90)));
          }
        }
      }
    }
    if (b.kind == BuildKind.hearth && (b.garrison.isNotEmpty || b.alarm)) {
      final bo = Offset(b.x - s.size / 2 + 6, b.y - s.size / 2 - 4);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: bo, width: 30, height: 15),
          const Radius.circular(7)), _p(b.alarm ? const Color(0xDDB71C1C) : const Color(0xCC000000)));
      _text(c, '🏠${b.garrison.length}', 10, bo, bold: true);
    }
    if (sel.contains(b.id) && b.hasRally && b.team == Team.player) {
      final from = Offset(b.x, b.y);
      final to = Offset(b.rallyX, b.rallyY);
      final d = (to - from).distance;
      if (d > 1) {
        final dir = (to - from) / d;
        final dp = _stroke(const Color(0xCCFFFFFF), 1.5);
        for (var p = 0.0; p < d; p += 14) {
          c.drawLine(from + dir * p, from + dir * min(d, p + 7), dp);
        }
      }
      _flag(c, b.rallyX, b.rallyY + 4, teamColor(b.team), 22);
    }
    if (sel.contains(b.id) && b.kind == BuildKind.temple && b.built) {
      c.drawCircle(Offset(b.x, b.y), templeRange, _p(const Color(0x1866FF88)));
      c.drawCircle(Offset(b.x, b.y), templeRange, _stroke(const Color(0x8866FF88), 1.5));
    }
    if (sel.contains(b.id)) {
      c.drawOval(
          Rect.fromCenter(
              center: Offset(b.x, b.y + s.size * 0.3),
              width: s.size * 1.3,
              height: s.size * 0.6),
          _stroke(const Color(0xFFFFEB3B), 2));
    }
  }

  void _flag(Canvas c, double x, double y, Color col, double h) {
    c.drawLine(Offset(x, y), Offset(x, y - h), _stroke(const Color(0xFF4E3620), 2));
    final w = sin(t * 4 + x) * 2;
    final path = Path()
      ..moveTo(x, y - h)
      ..quadraticBezierTo(x + 7, y - h - 2 + w, x + 15, y - h + 1)
      ..lineTo(x + 15, y - h + 9)
      ..quadraticBezierTo(x + 7, y - h + 7 + w, x, y - h + 9)
      ..close();
    c.drawPath(path, _p(col));
  }

  static const List<Color> _roofCols = [
    Color(0xFFC9A24E),
    Color(0xFFC9A24E),
    Color(0xFF8B5E34),
    Color(0xFFB5523B),
  ];
  static const List<Color> _roofLines = [
    Color(0xFF9E7B32),
    Color(0xFF9E7B32),
    Color(0xFF5E3C1E),
    Color(0xFF7E3324),
  ];
  static const Color copper = Color(0xFFD08A4A);

  void _roofRows(Canvas c, Path roof, Rect bounds, int age) {
    c.save();
    c.clipPath(roof);
    final p = _stroke(_roofLines[age], age == 3 ? 1.4 : 1.1);
    for (var yy = bounds.top + 4; yy < bounds.bottom; yy += age == 3 ? 4 : 5) {
      c.drawLine(Offset(bounds.left, yy), Offset(bounds.right, yy), p);
    }
    if (age == 3) {
      final pv = _stroke(const Color(0x557E3324), 1);
      for (var xx = bounds.left; xx < bounds.right; xx += 5) {
        c.drawLine(Offset(xx, bounds.top), Offset(xx, bounds.bottom), pv);
      }
    }
    c.restore();
  }

  void _stoneWall(Canvas c, Rect r) {
    c.drawRect(r, _p(const Color(0xFFBDB5A3)));
    final lp = _stroke(const Color(0xFF8E8676), 0.9);
    var row = 0;
    for (var yy = r.top; yy < r.bottom; yy += 5) {
      c.drawLine(Offset(r.left, yy), Offset(r.right, yy), lp);
      final off = row.isEven ? 0.0 : 4.0;
      for (var xx = r.left + off; xx < r.right; xx += 8) {
        c.drawLine(Offset(xx, yy), Offset(xx, min(r.bottom, yy + 5)), lp);
      }
      row++;
    }
    c.drawRect(r, _stroke(const Color(0xFF6E685B), 1.2));
  }

  void _plankWall(Canvas c, Rect r) {
    c.drawRect(r, _p(const Color(0xFFA07A50)));
    final lp = _stroke(const Color(0xFF6D5235), 0.9);
    for (var yy = r.top + 4; yy < r.bottom; yy += 4) {
      c.drawLine(Offset(r.left, yy), Offset(r.right, yy), lp);
    }
    c.drawRect(r, _stroke(const Color(0xFF5D4027), 1.2));
  }

  void _foundation(Canvas c, double x, double y, double w) {
    final r = Rect.fromLTWH(x - w / 2, y, w, 4);
    c.drawRect(r, _p(const Color(0xFF8E8676)));
    for (var xx = r.left + 3; xx < r.right; xx += 6) {
      c.drawLine(Offset(xx, r.top), Offset(xx, r.bottom), _stroke(const Color(0xFF6E685B), 0.8));
    }
  }

  void _window(Canvas c, double x, double y, bool lit) {
    c.drawRect(Rect.fromLTWH(x - 3, y - 3, 6, 6),
        _p(lit ? const Color(0xFFFFD27A) : const Color(0xFF2B1D10)));
    c.drawRect(Rect.fromLTWH(x - 3, y - 3, 6, 6), _stroke(const Color(0xFF5D4027), 1));
    c.drawLine(Offset(x, y - 3), Offset(x, y + 3), _stroke(const Color(0xFF5D4027), 0.8));
  }

  /// 3D modelden çekilmiş resimle çiz; resim yoksa false döner.
  bool _drawSprite(Canvas c, BuildKind k, double x, double y, Team team) {
    final key = Sprites.keyFor(k, g.fac[team]?.age ?? 1);
    if (key == null) return false;
    return _drawKey(c, key, x, y, team, k);
  }

  bool _drawKey(Canvas c, String key, double x, double y, Team team, [BuildKind? k]) {
    final im = Sprites.img[key];
    final inf = spriteInfo[key];
    if (im == null || inf == null) return false;
    const ppu = Sprites.ppu;
    final left = x - inf[2] / ppu, top = y - inf[3] / ppu;
    c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromLTWH(left, top, inf[0] / ppu, inf[1] / ppu), Paint()..filterQuality = FilterQuality.medium);
    if (k == BuildKind.hearth && inf[6] >= 0) {
      // bacadan duman
      final hub = Offset(left + inf[6] / ppu, top + inf[7] / ppu);
      for (var i = 0; i < 5; i++) {
        final ph = (t * 0.35 + i / 5 + x * 0.001) % 1.0;
        c.drawCircle(hub + Offset(sin(ph * 5 + i) * 4 + ph * 10, -ph * 46), 3 + ph * 9,
            _p(Color.fromARGB(((1 - ph) * 120).round(), 225, 225, 225)));
      }
    }
    if (k == BuildKind.mill && inf[6] >= 0) {
      final hub = Offset(left + inf[6] / ppu, top + inf[7] / ppu);
      final rot = t * 1.4 + x * 0.01;
      for (var i = 0; i < 4; i++) {
        final a = rot + i * pi / 2;
        final tip = hub + Offset(cos(a) * 30, sin(a) * 30);
        c.drawLine(hub, tip, _stroke(const Color(0xFF5D4027), 2.2));
        final nx = -sin(a), ny = cos(a);
        final sail = Path()
          ..moveTo(hub.dx + cos(a) * 9, hub.dy + sin(a) * 9)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx + nx * 8, tip.dy + ny * 8)
          ..lineTo(hub.dx + cos(a) * 9 + nx * 8, hub.dy + sin(a) * 9 + ny * 8)
          ..close();
        c.drawPath(sail, _p(const Color(0xE6F5F0E1)));
        c.drawPath(sail, _stroke(const Color(0xFF8D6E4A), 0.8));
      }
      c.drawCircle(hub, 3.2, _p(const Color(0xFF4E342E)));
    }
    if (inf[4] >= 0) {
      // takım bayrağı (dalgalanan kumaş)
      final p0 = Offset(left + inf[4] / ppu, top + inf[5] / ppu);
      final w = sin(t * 4 + x * 0.05) * 1.6;
      final cloth = Path()
        ..moveTo(p0.dx, p0.dy)
        ..quadraticBezierTo(p0.dx + 6, p0.dy - 1 + w, p0.dx + 12, p0.dy + 1 + w)
        ..lineTo(p0.dx + 12, p0.dy + 8 + w)
        ..quadraticBezierTo(p0.dx + 6, p0.dy + 6 - w * 0.5, p0.dx, p0.dy + 7)
        ..close();
      c.drawPath(cloth, _p(teamColor(team)));
      c.drawPath(cloth, _stroke(const Color(0x66000000), 0.8));
    }
    return true;
  }

  /// Duvar, kapı, tarla ve liman: duruma göre seçilen 3D parçalar
  bool _drawPart(Canvas c, BuildKind k, double x, double y, Team team, double amount) {
    switch (k) {
      case BuildKind.wall:
      case BuildKind.palisade:
        return _wallSprite(c, x, y, team, k == BuildKind.wall);
      case BuildKind.farm:
        final st = amount <= 0 ? 0 : (amount < 150 ? 1 : (amount < 350 ? 2 : 3));
        if (!Sprites.img.containsKey('farm_$st')) return false;
        _flatScale(c, y, () => _drawKey(c, 'farm_$st', x, y, team));
        return true;
      case BuildKind.dock:
        final wp = g.dockWater(x, y);
        final a = wp == null ? 0.0 : atan2(wp.y - y, wp.x - x);
        const names = ['e', 'se', 's', 'sw', 'w', 'nw', 'n', 'ne'];
        final d = names[((a / (pi / 4)).round() + 8) % 8];
        final age = (g.fac[team]?.age ?? 1).clamp(1, 3);
        return _drawKey(c, 'dock${d}_$age', x, y, team);
      case BuildKind.gate:
        var open = false;
        for (final e in g.ents.values) {
          if (e is Unit && e.team == team && !e.dead && (e.x - x).abs() + (e.y - y).abs() < 60) {
            open = true;
            break;
          }
        }
        final cell = _wallMap[_cellKey(x, y)];
        if (cell != null && cell.locked) open = false;
        final l = _wallLinks(x, y, team);
        final vert = (l.contains('n') || l.contains('s')) && !l.contains('e') && !l.contains('w');
        final key = 'gate${amount >= 1 ? 's' : 'p'}${vert ? 'v' : 'h'}${open ? 'o' : 'c'}';
        if (!Sprites.img.containsKey(key)) return false;
        _flatScale(c, y, () {
          if (vert) {
            _slant(c, x, y, () => _drawKey(c, key, x, y, team));
          } else {
            _drawKey(c, key, x, y, team);
          }
        });
        return true;
      default:
        return false;
    }
  }

  void _buildingArt(
      Canvas c, BuildKind k, double x, double y, Team team, double amount) {
    if (_drawSprite(c, k, x, y, team)) return;
    if (_drawPart(c, k, x, y, team, amount)) return;
    final col = teamColor(team);
    final age = (g.fac[team]?.age ?? 1).clamp(1, 3);
    final lit = g.night > 0.2;
    switch (k) {
      case BuildKind.hearth:
        _shadow(c, x + 4, y + 18, 80, 26);
        // stone circle
        for (var i = 0; i < 12; i++) {
          final a = i / 12 * 2 * pi;
          c.drawOval(
              Rect.fromCenter(
                  center: Offset(x + cos(a) * 26, y + 6 + sin(a) * 15),
                  width: 12,
                  height: 9),
              _p(i.isEven ? const Color(0xFF8A8A8A) : const Color(0xFF6E6E6E)));
        }
        c.drawOval(Rect.fromCenter(center: Offset(x, y + 6), width: 38, height: 20),
            _p(const Color(0xFF3B2A1A)));
        // logs
        final lp = _stroke(const Color(0xFF6D4C2F), 5);
        c.drawLine(Offset(x - 12, y + 10), Offset(x + 10, y + 2), lp);
        c.drawLine(Offset(x + 12, y + 10), Offset(x - 10, y + 2), lp);
        // flames
        for (var i = 0; i < 3; i++) {
          final f = sin(t * 9 + i * 2.1) * 3;
          final h = 22.0 - i * 5 + f;
          final w = 11.0 - i * 3;
          final path = Path()
            ..moveTo(x - w, y + 4)
            ..quadraticBezierTo(x - w * 0.8, y - h * 0.5, x + f * 0.4, y - h)
            ..quadraticBezierTo(x + w * 0.8, y - h * 0.5, x + w, y + 4)
            ..close();
          c.drawPath(
              path,
              _p(i == 0
                  ? const Color(0xFFE65100)
                  : (i == 1 ? const Color(0xFFFFA000) : const Color(0xFFFFEB3B))));
        }
        c.drawCircle(Offset(x, y - 2), 30,
            _p(Color.fromARGB((30 + sin(t * 7) * 10).round(), 255, 180, 60)));
        // smoke
        for (var i = 0; i < 4; i++) {
          final ph = (t * 0.35 + i * 0.25) % 1.0;
          c.drawCircle(Offset(x + sin(ph * 6 + i) * 6 + ph * 10, y - 26 - ph * 55),
              4 + ph * 9, _p(Color.fromARGB(((1 - ph) * 70).round(), 200, 200, 200)));
        }
        if (age >= 2) {
          for (var i = 0; i < 4; i++) {
            final a = pi / 4 + i * pi / 2;
            final px = x + cos(a) * 42, py = y + 8 + sin(a) * 26;
            if (age == 3) {
              c.drawRect(Rect.fromLTWH(px - 3.5, py - 22, 7, 22), _p(const Color(0xFFBDB5A3)));
              c.drawRect(Rect.fromLTWH(px - 3.5, py - 22, 7, 22), _stroke(const Color(0xFF6E685B), 1));
              c.drawOval(Rect.fromCenter(center: Offset(px, py - 23), width: 12, height: 5),
                  _p(copper));
              final f = sin(t * 10 + i) * 1.5;
              final fl = Path()
                ..moveTo(px - 4, py - 24)
                ..quadraticBezierTo(px, py - 33 - f, px + 4, py - 24)
                ..close();
              c.drawPath(fl, _p(const Color(0xFFFFA000)));
            } else {
              c.drawLine(Offset(px, py), Offset(px, py - 22), _stroke(const Color(0xFF6D4C2F), 2.5));
              c.drawCircle(Offset(px, py - 23), 3,
                  _p(lit ? const Color(0xFFFFD27A) : const Color(0xFFB08A4A)));
            }
          }
        }
        _flag(c, x + 34, y + 14, col, age == 3 ? 56 : 46);
        break;
      case BuildKind.hut:
        _shadow(c, x + 5, y + 14, 52, 18);
        if (age == 1) {
          c.drawRect(Rect.fromLTWH(x - 17, y - 6, 34, 20), _p(const Color(0xFF8D6E4A)));
          for (var i = 0; i < 5; i++) {
            c.drawLine(Offset(x - 17 + i * 8.5, y - 6), Offset(x - 17 + i * 8.5, y + 14),
                _stroke(const Color(0xFF6D5235), 1));
          }
        } else {
          final wall = Rect.fromLTWH(x - 18, y - 8, 36, 22);
          if (age == 2) {
            _plankWall(c, wall);
          } else {
            _stoneWall(c, wall);
          }
          _foundation(c, x, y + 12, 40);
          _window(c, x + 11, y, lit);
          _window(c, x - 11, y, lit);
          if (age == 3) {
            c.drawRect(Rect.fromLTWH(x + 8, y - 34, 6, 14), _p(const Color(0xFF8E8676)));
            for (var i = 0; i < 2; i++) {
              final ph = (t * 0.4 + i * 0.5 + x * 0.01) % 1.0;
              c.drawCircle(Offset(x + 11 + ph * 6, y - 37 - ph * 22), 2 + ph * 4,
                  _p(Color.fromARGB(((1 - ph) * 70).round(), 200, 200, 200)));
            }
          }
        }
        final roof = Path()
          ..moveTo(x - 24, y - 4)
          ..lineTo(x, y - 32)
          ..lineTo(x + 24, y - 4)
          ..close();
        c.drawPath(roof, _p(_roofCols[age]));
        if (age == 1) {
          final rs = _stroke(const Color(0xFF9E7B32), 1.2);
          for (var i = 1; i < 5; i++) {
            c.drawLine(Offset(x, y - 32), Offset(x - 24 + i * 9.6, y - 4), rs);
          }
        } else {
          _roofRows(c, roof, Rect.fromLTRB(x - 24, y - 32, x + 24, y - 4), age);
        }
        c.drawPath(roof, _stroke(_roofLines[age], 1.5));
        if (age == 3) c.drawCircle(Offset(x, y - 33), 2.5, _p(copper));
        c.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTWH(x - 5, y + 2, 10, 12),
                topLeft: const Radius.circular(5), topRight: const Radius.circular(5)),
            _p(const Color(0xFF2B1D10)));
        c.drawRect(Rect.fromLTWH(x - 18, y + 12, 36, 2), _p(col));
        break;
      case BuildKind.storage:
        _shadow(c, x + 4, y + 16, 54, 16);
        c.drawRect(Rect.fromLTWH(x - 21, y + 4, 42, 10), _p(const Color(0xFF6D4C2F)));
        for (final o in [const Offset(-14, -6), const Offset(2, -6), const Offset(-6, -18)]) {
          final r = Rect.fromLTWH(x + o.dx, y + o.dy, 13, 12);
          c.drawRect(r, _p(const Color(0xFFA67C4E)));
          c.drawRect(r, _stroke(const Color(0xFF5D4027), 1.2));
          c.drawLine(r.topLeft, r.bottomRight, _stroke(const Color(0xFF5D4027), 1));
        }
        c.drawOval(Rect.fromLTWH(x + 13, y - 6, 10, 13), _p(const Color(0xFFD9C08A)));
        c.drawLine(Offset(x - 22, y + 4), Offset(x - 22, y - 24), _stroke(const Color(0xFF5D4027), 2));
        c.drawLine(Offset(x + 22, y + 4), Offset(x + 22, y - 24), _stroke(const Color(0xFF5D4027), 2));
        if (age >= 2) _foundation(c, x, y + 13, 46);
        final sr = Path()
          ..moveTo(x - 27, y - 22)
          ..lineTo(x - 20, y - 32)
          ..lineTo(x + 20, y - 32)
          ..lineTo(x + 27, y - 22)
          ..close();
        c.drawPath(sr, _p(age == 1 ? const Color(0xFFB08A4A) : _roofCols[age]));
        if (age >= 2) _roofRows(c, sr, Rect.fromLTRB(x - 27, y - 32, x + 27, y - 22), age);
        c.drawPath(sr, _stroke(_roofLines[age], 1.2));
        if (age == 3) {
          for (final ax in [-18.0, 16.0]) {
            c.drawOval(Rect.fromCenter(center: Offset(x + ax, y + 2), width: 7, height: 11),
                _p(const Color(0xFFB5523B)));
            c.drawRect(Rect.fromLTWH(x + ax - 1.5, y - 6, 3, 3), _p(const Color(0xFF8E3A2A)));
          }
        }
        c.drawRect(Rect.fromLTWH(x - 25, y - 23, 50, 2), _p(col));
        break;
      case BuildKind.tent:
        if (age == 3) {
          _shadow(c, x + 6, y + 22, 74, 20);
          _stoneWall(c, Rect.fromLTWH(x - 28, y - 12, 56, 30));
          _foundation(c, x, y + 17, 62);
          final br = Path()
            ..moveTo(x - 33, y - 10)
            ..lineTo(x - 22, y - 30)
            ..lineTo(x + 22, y - 30)
            ..lineTo(x + 33, y - 10)
            ..close();
          c.drawPath(br, _p(_roofCols[3]));
          _roofRows(c, br, Rect.fromLTRB(x - 33, y - 30, x + 33, y - 10), 3);
          c.drawPath(br, _stroke(_roofLines[3], 1.4));
          c.drawRRect(
              RRect.fromRectAndCorners(Rect.fromLTWH(x - 7, y + 2, 14, 16),
                  topLeft: const Radius.circular(7), topRight: const Radius.circular(7)),
              _p(const Color(0xFF2B1D10)));
          c.drawArc(Rect.fromLTWH(x - 8, y + 1, 16, 16), pi, pi, false, _stroke(copper, 1.6));
          for (final bx in [-20.0, 20.0]) {
            c.drawRect(Rect.fromLTWH(x + bx - 4, y - 8, 8, 13), _p(col));
            c.drawLine(Offset(x + bx - 4, y - 8), Offset(x + bx + 4, y - 8), _stroke(copper, 1.5));
          }
          for (var i = 0; i < 3; i++) {
            c.drawLine(Offset(x + 33 + i * 4, y + 18), Offset(x + 29 + i * 4, y - 8),
                _stroke(const Color(0xFF6D4C2F), 1.5));
            c.drawLine(Offset(x + 29 + i * 4, y - 8), Offset(x + 28 + i * 4, y - 13),
                _stroke(copper, 2));
          }
          _flag(c, x, y - 30, col, 20);
          break;
        }
        _shadow(c, x + 5, y + 20, 70, 20);
        final tent = Path()
          ..moveTo(x - 30, y + 18)
          ..lineTo(x, y - 30)
          ..lineTo(x + 30, y + 18)
          ..close();
        c.drawPath(tent, _p(const Color(0xFFCDB48A)));
        final side = Path()
          ..moveTo(x, y - 30)
          ..lineTo(x + 30, y + 18)
          ..lineTo(x + 8, y + 18)
          ..close();
        c.drawPath(side, _p(const Color(0xFFAE9466)));
        final st = _stroke(const Color(0xFF8A7148), 1);
        for (var i = 1; i < 4; i++) {
          c.drawLine(Offset(x - 30 + i * 7.5, y + 18 - i * 12), Offset(x + 30 - i * 7.5, y + 18 - i * 12), st);
        }
        final door = Path()
          ..moveTo(x - 8, y + 18)
          ..lineTo(x, y - 2)
          ..lineTo(x + 8, y + 18)
          ..close();
        c.drawPath(door, _p(const Color(0xFF3B2A1A)));
        final pole = _stroke(const Color(0xFF4E3620), 2.2);
        c.drawLine(Offset(x - 5, y - 38), Offset(x + 4, y - 24), pole);
        c.drawLine(Offset(x + 5, y - 38), Offset(x - 4, y - 24), pole);
        c.drawRect(Rect.fromLTWH(x - 30, y + 14, 60, 3), _p(col));
        // spear rack
        for (var i = 0; i < 3; i++) {
          c.drawLine(Offset(x + 30 + i * 4, y + 18), Offset(x + 26 + i * 4, y - 8),
              _stroke(const Color(0xFF6D4C2F), 1.5));
          c.drawLine(Offset(x + 26 + i * 4, y - 8), Offset(x + 25 + i * 4, y - 13),
              _stroke(const Color(0xFFB0B0B0), 2));
        }
        _flag(c, x - 2, y - 30, col, 18);
        if (age == 2) {
          final st2 = _stroke(const Color(0xFF7A5634), 2.4);
          for (var i = 0; i < 9; i++) {
            final px = x - 34 + i * 8.5;
            if (px > x - 10 && px < x + 10) continue;
            c.drawLine(Offset(px, y + 26), Offset(px, y + 16), st2);
            c.drawLine(Offset(px - 1.2, y + 16), Offset(px, y + 13), st2);
          }
          c.drawLine(Offset(x - 35, y + 21), Offset(x + 35, y + 21),
              _stroke(const Color(0xFF5D4027), 1.2));
        }
        break;
      case BuildKind.farm:
        final rect = Rect.fromCenter(center: Offset(x, y), width: 50, height: 50);
        c.drawRect(rect, _p(const Color(0xFF7A5634)));
        final grow = (amount / 600).clamp(0.0, 1.0);
        for (var i = 0; i < 6; i++) {
          final ry = rect.top + 5 + i * 8;
          c.drawLine(Offset(rect.left + 3, ry), Offset(rect.right - 3, ry),
              _stroke(const Color(0xFF5E3F22), 2));
          for (var j = 0; j < 7; j++) {
            final px = rect.left + 5 + j * 6.5;
            final h = 2 + 5 * grow;
            c.drawLine(Offset(px, ry), Offset(px + sin(t * 2 + j + i) * 0.8, ry - h),
                _stroke(grow > 0.5 ? const Color(0xFFD4B13A) : const Color(0xFF7FB04A), 1.4));
          }
        }
        c.drawRect(rect, _stroke(const Color(0xFF8B6A3E), 2));
        c.drawRect(Rect.fromLTWH(rect.left, rect.bottom - 2, 50, 2), _p(col));
        break;
      case BuildKind.workshop:
      case BuildKind.university:
      case BuildKind.smith:
        _shadow(c, x + 5, y + 18, 60, 18);
        if (age == 3) {
          _stoneWall(c, Rect.fromLTWH(x - 22, y - 10, 44, 26));
        } else {
          c.drawRect(Rect.fromLTWH(x - 22, y - 10, 44, 26), _p(const Color(0xFF7A6A5A)));
          for (var i = 0; i < 3; i++) {
            c.drawLine(Offset(x - 22, y - 2 + i * 8), Offset(x + 22, y - 2 + i * 8),
                _stroke(const Color(0xFF5E5045), 1));
          }
        }
        final sroof = Path()
          ..moveTo(x - 27, y - 8)
          ..lineTo(x - 10, y - 26)
          ..lineTo(x + 27, y - 26)
          ..lineTo(x + 27, y - 8)
          ..close();
        c.drawPath(sroof, _p(age == 3 ? _roofCols[3] : const Color(0xFF6D4C2F)));
        if (age == 3) {
          _roofRows(c, sroof, Rect.fromLTRB(x - 27, y - 26, x + 27, y - 8), 3);
          c.drawRect(Rect.fromLTWH(x + 2, y + 2, 14, 3), _p(copper));
        }
        c.drawRect(Rect.fromLTWH(x + 10, y - 40, 9, 20), _p(const Color(0xFF8A8A8A)));
        for (var i = 0; i < 3; i++) {
          final ph = (t * 0.45 + i * 0.33) % 1.0;
          c.drawCircle(Offset(x + 14 + ph * 8, y - 44 - ph * 40), 3 + ph * 7,
              _p(Color.fromARGB(((1 - ph) * 90).round(), 90, 90, 90)));
        }
        final glow = (sin(t * 6) + 1) / 2;
        c.drawRect(Rect.fromLTWH(x - 16, y + 2, 12, 12),
            _p(Color.fromARGB(255, 230, (90 + glow * 80).round(), 30)));
        c.drawRect(Rect.fromLTWH(x + 2, y + 6, 14, 4), _p(const Color(0xFF3A3A3A)));
        c.drawRect(Rect.fromLTWH(x + 6, y + 10, 6, 6), _p(const Color(0xFF3A3A3A)));
        c.drawRect(Rect.fromLTWH(x - 22, y + 14, 44, 2), _p(col));
        break;
      case BuildKind.palisade:
        _shadow(c, x + 3, y + 12, 28, 8);
        for (var i = 0; i < 4; i++) {
          final px = x - 9 + i * 6;
          final h = 22.0 + ((i * 7 + x.toInt()) % 5);
          c.drawRect(Rect.fromLTWH(px - 3, y + 10 - h, 6, h), _p(const Color(0xFF8B6A3E)));
          final tip = Path()
            ..moveTo(px - 3, y + 10 - h)
            ..lineTo(px, y + 4 - h)
            ..lineTo(px + 3, y + 10 - h)
            ..close();
          c.drawPath(tip, _p(const Color(0xFFA67C4E)));
          c.drawLine(Offset(px + 2.2, y + 10 - h), Offset(px + 2.2, y + 10),
              _stroke(const Color(0xFF5D4027), 1));
        }
        c.drawLine(Offset(x - 12, y - 2), Offset(x + 12, y - 2), _stroke(const Color(0xFF5D4027), 1.6));
        c.drawRect(Rect.fromLTWH(x - 12, y + 8, 24, 2), _p(col));
        break;
      case BuildKind.wall:
        _shadow(c, x + 4, y + 12, 30, 9);
        _stoneWall(c, Rect.fromLTWH(x - 12, y - 16, 24, 28));
        for (var i = 0; i < 3; i++) {
          c.drawRect(Rect.fromLTWH(x - 12 + i * 9, y - 22, 6, 7), _p(const Color(0xFFBDB5A3)));
          c.drawRect(Rect.fromLTWH(x - 12 + i * 9, y - 22, 6, 7), _stroke(const Color(0xFF6E685B), 1));
        }
        c.drawRect(Rect.fromLTWH(x - 12, y + 9, 24, 2), _p(col));
        break;
      case BuildKind.dock:
        final wp = g.dockWater(x, y);
        final dir = wp == null ? 0.0 : atan2(wp.y - y, wp.x - x);
        // suya uzanan iskele
        c.save();
        c.translate(x, y);
        c.rotate(dir);
        for (var i = 0; i < 4; i++) {
          c.drawLine(Offset(16 + i * 10.0, -11), Offset(16 + i * 10.0, 13), _stroke(const Color(0xFF4E3420), 3));
        }
        c.drawRect(const Rect.fromLTWH(4, -9, 46, 18), _p(const Color(0xFFA07A4E)));
        for (var i = 0; i < 7; i++) {
          c.drawLine(Offset(6 + i * 6.5, -9), Offset(6 + i * 6.5, 9), _stroke(const Color(0xFF7A5A36), 1));
        }
        c.restore();
        _shadow(c, x + 4, y + 14, 46, 14);
        if (age >= 2) _foundation(c, x - 4, y + 10, 34);
        c.drawRect(Rect.fromLTWH(x - 18, y - 10, 28, 20), _p(age >= 3 ? const Color(0xFF9E8E78) : const Color(0xFF8D6E4A)));
        final dr = Path()
          ..moveTo(x - 22, y - 8)
          ..lineTo(x - 4, y - 24)
          ..lineTo(x + 14, y - 8)
          ..close();
        c.drawPath(dr, _p(age == 1 ? const Color(0xFF8D6E4A) : _roofCols[age]));
        c.drawPath(dr, _stroke(_roofLines[age], 1.2));
        c.drawRect(Rect.fromLTWH(x - 8, y - 2, 7, 12), _p(const Color(0xFF2B1D10)));
        // halat ve fıçı
        c.drawCircle(Offset(x + 14, y + 8), 4.5, _p(const Color(0xFF8B5A2B)));
        c.drawCircle(Offset(x + 14, y + 8), 2.5, _stroke(const Color(0xFFD7B98E), 1));
        c.drawRect(Rect.fromLTWH(x - 20, y - 9, 34, 2), _p(col));
        break;
      case BuildKind.archery:
        _shadow(c, x + 5, y + 20, 70, 18);
        // açık atış alanı: çit, iki hedef tahtası, küçük sundurma
        final fence = _stroke(const Color(0xFF6D4C2F), 2.2);
        c.drawLine(Offset(x - 30, y + 14), Offset(x + 30, y + 14), fence);
        c.drawLine(Offset(x - 30, y + 8), Offset(x + 30, y + 8), fence);
        for (var i = 0; i < 5; i++) {
          c.drawLine(Offset(x - 30 + i * 15, y + 4), Offset(x - 30 + i * 15, y + 17), fence);
        }
        if (age >= 2) _foundation(c, x - 12, y + 3, 34);
        c.drawRect(Rect.fromLTWH(x - 28, y - 16, 32, 20), _p(age >= 3 ? const Color(0xFF9E8E78) : const Color(0xFF8D6E4A)));
        final ar = Path()
          ..moveTo(x - 32, y - 14)
          ..lineTo(x - 12, y - 30)
          ..lineTo(x + 8, y - 14)
          ..close();
        c.drawPath(ar, _p(age == 1 ? const Color(0xFFB08A4A) : _roofCols[age]));
        c.drawPath(ar, _stroke(_roofLines[age], 1.2));
        c.drawRect(Rect.fromLTWH(x - 16, y - 6, 8, 10), _p(const Color(0xFF2B1D10)));
        for (final o in [const Offset(16, -10), const Offset(26, 2)]) {
          final tc = Offset(x + o.dx, y + o.dy);
          c.drawLine(tc + const Offset(-4, 8), tc + const Offset(-1, 0), _stroke(const Color(0xFF5D4027), 2));
          c.drawLine(tc + const Offset(4, 8), tc + const Offset(1, 0), _stroke(const Color(0xFF5D4027), 2));
          c.drawCircle(tc, 7, _p(const Color(0xFFF5F0E1)));
          c.drawCircle(tc, 5, _p(const Color(0xFFD32F2F)));
          c.drawCircle(tc, 3, _p(const Color(0xFFF5F0E1)));
          c.drawCircle(tc, 1.4, _p(const Color(0xFFD32F2F)));
        }
        // saplanmış ok
        c.drawLine(Offset(x + 13, y - 12), Offset(x + 5, y - 16), _stroke(const Color(0xFF4E342E), 1.2));
        c.drawRect(Rect.fromLTWH(x - 30, y - 15, 36, 2), _p(col));
        break;
      case BuildKind.stable:
        _shadow(c, x + 5, y + 20, 74, 20);
        if (age >= 2) _foundation(c, x, y + 15, 60);
        final wallCol = age >= 3 ? const Color(0xFFA1887F) : const Color(0xFF8D6E4A);
        c.drawRect(Rect.fromLTWH(x - 28, y - 12, 56, 26), _p(wallCol));
        for (var i = 0; i < 6; i++) {
          c.drawLine(Offset(x - 28, y - 8 + i * 4.0), Offset(x + 28, y - 8 + i * 4.0),
              _stroke(const Color(0x33000000), 0.8));
        }
        final br = Path()
          ..moveTo(x - 33, y - 10)
          ..lineTo(x - 18, y - 32)
          ..lineTo(x + 18, y - 32)
          ..lineTo(x + 33, y - 10)
          ..close();
        c.drawPath(br, _p(age == 1 ? const Color(0xFFA0522D) : _roofCols[age]));
        if (age >= 2) _roofRows(c, br, Rect.fromLTRB(x - 33, y - 32, x + 33, y - 10), age);
        c.drawPath(br, _stroke(_roofLines[age], 1.2));
        // iki ahır kapısı ve at başı
        for (final dx in [-14.0, 6.0]) {
          final d = Rect.fromLTWH(x + dx, y - 2, 10, 16);
          c.drawRect(d, _p(const Color(0xFF3E2A18)));
          c.drawLine(d.topLeft, d.bottomRight, _stroke(const Color(0xFF6D4C2F), 1.2));
          c.drawLine(d.topRight, d.bottomLeft, _stroke(const Color(0xFF6D4C2F), 1.2));
        }
        final hh = Offset(x + 11, y + 1);
        c.drawOval(Rect.fromCenter(center: hh, width: 6, height: 9), _p(const Color(0xFF6D4C41)));
        c.drawOval(Rect.fromCenter(center: hh + const Offset(1, 4), width: 4.5, height: 4), _p(const Color(0xFF4E342E)));
        // saman balyası
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 26, y + 6, 13, 9), const Radius.circular(2)),
            _p(const Color(0xFFE0C068)));
        c.drawLine(Offset(x + 29, y + 6), Offset(x + 29, y + 15), _stroke(const Color(0xFFB89A40), 1));
        c.drawLine(Offset(x + 35, y + 6), Offset(x + 35, y + 15), _stroke(const Color(0xFFB89A40), 1));
        c.drawRect(Rect.fromLTWH(x - 30, y - 11, 60, 2), _p(col));
        break;
      case BuildKind.lumber:
        _shadow(c, x + 4, y + 16, 54, 16);
        // sundurma + kütük yığını + balta
        for (final px in [-20.0, 20.0]) {
          c.drawLine(Offset(x + px, y + 10), Offset(x + px, y - 16), _stroke(const Color(0xFF5D4027), 2.4));
        }
        final lr = Path()
          ..moveTo(x - 26, y - 14)
          ..lineTo(x - 16, y - 26)
          ..lineTo(x + 16, y - 26)
          ..lineTo(x + 26, y - 14)
          ..close();
        c.drawPath(lr, _p(age == 1 ? const Color(0xFF8D6E4A) : _roofCols[age]));
        c.drawPath(lr, _stroke(_roofLines[age], 1.2));
        for (var row = 0; row < 3; row++) {
          for (var i = 0; i < 4 - row; i++) {
            final o = Offset(x - 15 + i * 9 + row * 4.5, y + 8 - row * 7.5);
            c.drawCircle(o, 4.4, _p(const Color(0xFF8B5A2B)));
            c.drawCircle(o, 2.6, _p(const Color(0xFFD7B98E)));
            c.drawCircle(o, 0.9, _p(const Color(0xFF8B5A2B)));
          }
        }
        c.drawLine(Offset(x + 18, y + 12), Offset(x + 25, y - 2), _stroke(const Color(0xFF6D4C2F), 2));
        c.drawPath(
            Path()
              ..moveTo(x + 23, y - 3)
              ..lineTo(x + 30, y - 4)
              ..lineTo(x + 27, y + 3)
              ..close(),
            _p(const Color(0xFFB0BEC5)));
        c.drawRect(Rect.fromLTWH(x - 24, y - 15, 48, 2), _p(col));
        break;
      case BuildKind.mine:
        _shadow(c, x + 4, y + 16, 54, 16);
        // maden girişi (kaya) + vagon + kazma
        final rock = Path()
          ..moveTo(x - 26, y + 10)
          ..lineTo(x - 22, y - 12)
          ..lineTo(x - 6, y - 22)
          ..lineTo(x + 10, y - 18)
          ..lineTo(x + 20, y - 4)
          ..lineTo(x + 18, y + 10)
          ..close();
        c.drawPath(rock, _p(const Color(0xFF8A8F96)));
        c.drawPath(rock, _stroke(const Color(0xFF5F646B), 1.4));
        final mouth = Path()
          ..moveTo(x - 14, y + 10)
          ..lineTo(x - 14, y - 4)
          ..quadraticBezierTo(x - 5, y - 13, x + 4, y - 4)
          ..lineTo(x + 4, y + 10)
          ..close();
        c.drawPath(mouth, _p(const Color(0xFF1E1A16)));
        c.drawLine(Offset(x - 15, y + 10), Offset(x - 15, y - 5), _stroke(const Color(0xFF6D4C2F), 2.4));
        c.drawLine(Offset(x + 5, y + 10), Offset(x + 5, y - 5), _stroke(const Color(0xFF6D4C2F), 2.4));
        c.drawLine(Offset(x - 17, y - 5), Offset(x + 7, y - 5), _stroke(const Color(0xFF6D4C2F), 2.6));
        // vagon
        final cart = Rect.fromLTWH(x + 10, y + 2, 17, 9);
        c.drawRect(cart, _p(const Color(0xFF6D4C2F)));
        c.drawCircle(Offset(x + 13, y + 12), 2.5, _p(const Color(0xFF37474F)));
        c.drawCircle(Offset(x + 24, y + 12), 2.5, _p(const Color(0xFF37474F)));
        c.drawCircle(Offset(x + 15, y + 1), 3, _p(const Color(0xFFFFD54F)));
        c.drawCircle(Offset(x + 21, y + 0), 3, _p(const Color(0xFFCFD8DC)));
        c.drawCircle(Offset(x + 18, y - 2), 2.6, _p(const Color(0xFFFFC107)));
        c.drawRect(Rect.fromLTWH(x - 24, y - 21, 20, 2), _p(col));
        break;
      case BuildKind.mill:
        _shadow(c, x + 4, y + 18, 58, 18);
        if (age >= 2) _foundation(c, x, y + 14, 34);
        // yel değirmeni: gövde + dönen kanatlar
        final body = Path()
          ..moveTo(x - 14, y + 14)
          ..lineTo(x - 9, y - 22)
          ..lineTo(x + 9, y - 22)
          ..lineTo(x + 14, y + 14)
          ..close();
        c.drawPath(body, _p(age >= 3 ? const Color(0xFFD7CCC8) : const Color(0xFFBCA27A)));
        c.drawPath(body, _stroke(const Color(0xFF6D4C2F), 1.2));
        final cap = Path()
          ..moveTo(x - 12, y - 21)
          ..lineTo(x, y - 33)
          ..lineTo(x + 12, y - 21)
          ..close();
        c.drawPath(cap, _p(age == 1 ? const Color(0xFF8D6E4A) : _roofCols[age]));
        c.drawRect(Rect.fromLTWH(x - 4, y + 2, 8, 12), _p(const Color(0xFF3E2A18)));
        final hub = Offset(x, y - 16);
        final rot = t * 1.4 + x * 0.01;
        for (var i = 0; i < 4; i++) {
          final a = rot + i * pi / 2;
          final tip = hub + Offset(cos(a) * 26, sin(a) * 26);
          c.drawLine(hub, tip, _stroke(const Color(0xFF5D4027), 2));
          final nx = -sin(a), ny = cos(a);
          final sail = Path()
            ..moveTo(hub.dx + cos(a) * 8, hub.dy + sin(a) * 8)
            ..lineTo(tip.dx, tip.dy)
            ..lineTo(tip.dx + nx * 7, tip.dy + ny * 7)
            ..lineTo(hub.dx + cos(a) * 8 + nx * 7, hub.dy + sin(a) * 8 + ny * 7)
            ..close();
          c.drawPath(sail, _p(const Color(0xDDF5F0E1)));
          c.drawPath(sail, _stroke(const Color(0xFF8D6E4A), 0.8));
        }
        c.drawCircle(hub, 3, _p(const Color(0xFF4E342E)));
        // un çuvalları
        c.drawOval(Rect.fromLTWH(x + 14, y + 4, 9, 11), _p(const Color(0xFFE8DCC0)));
        c.drawOval(Rect.fromLTWH(x - 24, y + 6, 9, 10), _p(const Color(0xFFE8DCC0)));
        c.drawRect(Rect.fromLTWH(x - 12, y - 6, 24, 2), _p(col));
        break;
      case BuildKind.wonder:
        _shadow(c, x + 10, y + 46, 150, 40);
        final steps = [
          [118.0, 18.0, const Color(0xFFCDBF9C)],
          [96.0, 18.0, const Color(0xFFD6C9A6)],
          [74.0, 18.0, const Color(0xFFDDD1B0)],
          [52.0, 16.0, const Color(0xFFE5DABB)],
        ];
        var by = y + 44;
        for (final st in steps) {
          final w = st[0] as double, h = st[1] as double;
          final rr = Rect.fromLTWH(x - w / 2, by - h, w, h);
          c.drawRect(rr, _p(st[2] as Color));
          c.drawRect(Rect.fromLTWH(rr.left, rr.top, w, 3), _p(const Color(0x33FFFFFF)));
          c.drawRect(Rect.fromLTWH(rr.left, rr.bottom - 3, w, 3), _p(const Color(0x22000000)));
          for (var xx = rr.left + 8; xx < rr.right - 4; xx += 10) {
            c.drawLine(Offset(xx, rr.top + 4), Offset(xx, rr.bottom - 3), _stroke(const Color(0x22000000), 0.8));
          }
          c.drawRect(rr, _stroke(const Color(0xFF8E8268), 1.2));
          by -= h;
        }
        // merdiven
        c.drawRect(Rect.fromLTWH(x - 9, by, 18, y + 44 - by), _p(const Color(0xFFBFB08A)));
        for (var yy = by + 3; yy < y + 44; yy += 4) {
          c.drawLine(Offset(x - 9, yy), Offset(x + 9, yy), _stroke(const Color(0xFF9C8E6B), 1));
        }
        // tepe tapınağı
        c.drawRect(Rect.fromLTWH(x - 18, by - 22, 36, 22), _p(const Color(0xFFEDE3C6)));
        for (var i = 0; i < 4; i++) {
          c.drawRect(Rect.fromLTWH(x - 16 + i * 10, by - 22, 4, 22), _p(const Color(0xFFFFF8E6)));
        }
        final roofW = Path()
          ..moveTo(x - 22, by - 22)
          ..lineTo(x, by - 38)
          ..lineTo(x + 22, by - 22)
          ..close();
        c.drawPath(roofW, _p(const Color(0xFFE0B04A)));
        c.drawPath(roofW, _stroke(const Color(0xFF9C7A22), 1.2));
        final gl = (sin(t * 2.5) + 1) / 2;
        c.drawCircle(Offset(x, by - 44), 9 + gl * 4, _p(Color.fromARGB((60 + gl * 60).round(), 255, 230, 140)));
        c.drawCircle(Offset(x, by - 44), 5, _p(const Color(0xFFFFD54F)));
        for (final fx in [-56.0, 56.0]) {
          _flag(c, x + fx, y + 44, col, 34);
        }
        c.drawRect(Rect.fromLTWH(x - 59, y + 42, 118, 3), _p(col));
        break;
      case BuildKind.gate:
        final stoneGate = amount >= 1;
        var open = 0.0;
        for (final e in g.ents.values) {
          if (e is Unit && e.team == team && !e.dead) {
            final dd = (e.x - x).abs() + (e.y - y).abs();
            if (dd < 60) {
              open = 1;
              break;
            }
          }
        }
        _shadow(c, x + 4, y + 12, 32, 9);
        for (final px in [-12.0, 12.0]) {
          if (stoneGate) {
            _stoneWall(c, Rect.fromLTWH(x + px - 5, y - 26, 10, 38));
            c.drawRect(Rect.fromLTWH(x + px - 6, y - 31, 12, 6), _p(const Color(0xFFBDB5A3)));
            c.drawRect(Rect.fromLTWH(x + px - 6, y - 31, 12, 6), _stroke(const Color(0xFF6E685B), 1));
          } else {
            c.drawRect(Rect.fromLTWH(x + px - 4, y - 30, 8, 42), _p(const Color(0xFF7A5634)));
            c.drawRect(Rect.fromLTWH(x + px - 4, y - 30, 8, 42), _stroke(const Color(0xFF4E3620), 1.2));
          }
        }
        c.drawRect(Rect.fromLTWH(x - 14, y - 24, 28, 5),
            _p(stoneGate ? const Color(0xFFA8A090) : const Color(0xFF6D4C2F)));
        c.drawRect(Rect.fromLTWH(x - 7, y - 19, 14, 31), _p(const Color(0xFF2B1D10)));
        final dw = 7 * (1 - open * 0.8);
        final door = stoneGate ? const Color(0xFF7A5634) : const Color(0xFF9C7448);
        c.drawRect(Rect.fromLTWH(x - 7, y - 19, dw, 31), _p(door));
        c.drawRect(Rect.fromLTWH(x + 7 - dw, y - 19, dw, 31), _p(door));
        if (open < 0.5) {
          c.drawLine(Offset(x, y - 19), Offset(x, y + 12), _stroke(const Color(0xFF3B2A1A), 1));
          c.drawLine(Offset(x - 7, y - 8), Offset(x + 7, y - 8), _stroke(const Color(0xFF5E5E5E), 1.6));
          c.drawLine(Offset(x - 7, y + 4), Offset(x + 7, y + 4), _stroke(const Color(0xFF5E5E5E), 1.6));
        }
        _flag(c, x + 12, y - 31, col, 10);
        c.drawRect(Rect.fromLTWH(x - 14, y + 10, 28, 2), _p(col));
        break;
      case BuildKind.castle:
        _shadow(c, x + 8, y + 36, 110, 30);
        _stoneWall(c, Rect.fromLTWH(x - 38, y - 22, 76, 56));
        _foundation(c, x, y + 32, 84);
        for (final tx in [-40.0, 40.0]) {
          _stoneWall(c, Rect.fromLTWH(x + tx - 11, y - 44, 22, 78));
          for (var i = 0; i < 3; i++) {
            c.drawRect(Rect.fromLTWH(x + tx - 11 + i * 8, y - 51, 6, 8), _p(const Color(0xFFBDB5A3)));
            c.drawRect(Rect.fromLTWH(x + tx - 11 + i * 8, y - 51, 6, 8), _stroke(const Color(0xFF6E685B), 1));
          }
          final tr = Path()
            ..moveTo(x + tx - 13, y - 51)
            ..lineTo(x + tx, y - 70)
            ..lineTo(x + tx + 13, y - 51)
            ..close();
          c.drawPath(tr, _p(_roofCols[3]));
          _roofRows(c, tr, Rect.fromLTRB(x + tx - 13, y - 70, x + tx + 13, y - 51), 3);
          _flag(c, x + tx, y - 70, col, 14);
          _window(c, x + tx, y - 24, lit);
        }
        _stoneWall(c, Rect.fromLTWH(x - 16, y - 52, 32, 40));
        for (var i = 0; i < 4; i++) {
          c.drawRect(Rect.fromLTWH(x - 16 + i * 8.5, y - 59, 6, 8), _p(const Color(0xFFBDB5A3)));
          c.drawRect(Rect.fromLTWH(x - 16 + i * 8.5, y - 59, 6, 8), _stroke(const Color(0xFF6E685B), 1));
        }
        for (var i = 0; i < 7; i++) {
          c.drawRect(Rect.fromLTWH(x - 38 + i * 11, y - 29, 7, 8), _p(const Color(0xFFBDB5A3)));
          c.drawRect(Rect.fromLTWH(x - 38 + i * 11, y - 29, 7, 8), _stroke(const Color(0xFF6E685B), 1));
        }
        c.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTWH(x - 10, y + 10, 20, 24),
                topLeft: const Radius.circular(10), topRight: const Radius.circular(10)),
            _p(const Color(0xFF2B1D10)));
        for (var i = 0; i < 4; i++) {
          c.drawLine(Offset(x - 8 + i * 5.3, y + 12), Offset(x - 8 + i * 5.3, y + 34),
              _stroke(const Color(0xFF5E5045), 1.2));
        }
        c.drawRect(Rect.fromLTWH(x - 9, y - 40, 18, 22), _p(col));
        c.drawCircle(Offset(x, y - 29), 5, _p(copper));
        _flag(c, x + 2, y - 59, col, 22);
        c.drawRect(Rect.fromLTWH(x - 38, y + 32, 76, 2), _p(col));
        break;
      case BuildKind.market:
        _shadow(c, x + 5, y + 20, 74, 20);
        if (age >= 2) _foundation(c, x, y + 16, 60);
        final post = _stroke(const Color(0xFF6D4C2F), 2.6);
        for (final px in [-26.0, 26.0]) {
          c.drawLine(Offset(x + px, y + 16), Offset(x + px, y - 18), post);
        }
        c.drawRect(Rect.fromLTWH(x - 24, y + 2, 48, 12), _p(const Color(0xFF8B6A3E)));
        c.drawRect(Rect.fromLTWH(x - 24, y + 2, 48, 12), _stroke(const Color(0xFF5D4027), 1.2));
        for (final o in const [Offset(-18, -3), Offset(-6, -4), Offset(6, -3), Offset(17, -4)]) {
          c.drawOval(Rect.fromCenter(center: Offset(x + o.dx, y + 2 + o.dy), width: 9, height: 7),
              _p(o.dx < 0 ? const Color(0xFFD84C3A) : const Color(0xFFE8C14A)));
        }
        c.drawOval(Rect.fromCenter(center: Offset(x + 30, y + 10), width: 8, height: 12),
            _p(const Color(0xFFB5523B)));
        final aw = Path()
          ..moveTo(x - 32, y - 14)
          ..lineTo(x - 24, y - 30)
          ..lineTo(x + 24, y - 30)
          ..lineTo(x + 32, y - 14)
          ..close();
        c.save();
        c.clipPath(aw);
        for (var i = 0; i < 9; i++) {
          c.drawRect(Rect.fromLTWH(x - 34 + i * 8, y - 32, 4, 20),
              _p(i.isEven ? col : const Color(0xFFF3EBD8)));
          c.drawRect(Rect.fromLTWH(x - 30 + i * 8, y - 32, 4, 20),
              _p(i.isEven ? const Color(0xFFF3EBD8) : col));
        }
        c.restore();
        c.drawPath(aw, _stroke(const Color(0xFF5D4027), 1.2));
        for (var i = 0; i < 8; i++) {
          c.drawArc(Rect.fromLTWH(x - 32 + i * 8, y - 18, 8, 8), 0, pi, true,
              _p(i.isEven ? col : const Color(0xFFF3EBD8)));
        }
        if (age == 3) c.drawCircle(Offset(x, y - 32), 2.5, _p(copper));
        break;
      case BuildKind.temple:
        _shadow(c, x + 5, y + 22, 76, 22);
        final glowA = ((sin(t * 2) + 1) / 2 * 40 + 20).round();
        c.drawCircle(Offset(x, y - 6), 40, _p(Color.fromARGB(glowA, 255, 240, 180)));
        c.drawRect(Rect.fromLTWH(x - 30, y + 12, 60, 8), _p(const Color(0xFFB8AE98)));
        c.drawRect(Rect.fromLTWH(x - 26, y + 6, 52, 7), _p(const Color(0xFFCFC6B0)));
        c.drawRect(Rect.fromLTWH(x - 22, y - 16, 44, 22), _p(const Color(0xFFE6DFCC)));
        for (var i = 0; i < 4; i++) {
          c.drawRect(Rect.fromLTWH(x - 20 + i * 12.5, y - 16, 4, 22), _p(const Color(0xFFF5F0E2)));
        }
        c.drawRRect(
            RRect.fromRectAndCorners(Rect.fromLTWH(x - 5, y - 6, 10, 12),
                topLeft: const Radius.circular(5), topRight: const Radius.circular(5)),
            _p(const Color(0xFF5D4A30)));
        c.drawArc(Rect.fromCenter(center: Offset(x, y - 16), width: 40, height: 34), pi, pi,
            true, _p(age == 3 ? const Color(0xFFE0B04A) : const Color(0xFFD9CDAA)));
        if (age == 3) {
          c.drawArc(Rect.fromCenter(center: Offset(x, y - 16), width: 40, height: 34), pi, pi,
              false, _stroke(copper, 1.5));
        }
        c.drawArc(Rect.fromCenter(center: Offset(x - 5, y - 20), width: 16, height: 14), pi,
            pi * 0.6, true, _p(const Color(0x55FFFFFF)));
        c.drawCircle(Offset(x, y - 36), 3.5, _p(const Color(0xFFFFD54F)));
        c.drawRect(Rect.fromLTWH(x - 30, y + 18, 60, 2), _p(col));
        break;
      case BuildKind.tower:
        if (age == 3) {
          _shadow(c, x + 6, y + 18, 46, 14);
          _stoneWall(c, Rect.fromLTWH(x - 13, y - 34, 26, 52));
          _foundation(c, x, y + 16, 32);
          for (var i = 0; i < 4; i++) {
            c.drawRect(Rect.fromLTWH(x - 16 + i * 9, y - 44, 6, 8), _p(const Color(0xFFBDB5A3)));
            c.drawRect(Rect.fromLTWH(x - 16 + i * 9, y - 44, 6, 8), _stroke(const Color(0xFF6E685B), 1));
          }
          c.drawRect(Rect.fromLTWH(x - 16, y - 37, 32, 4), _p(const Color(0xFFA8A090)));
          c.drawRect(Rect.fromLTWH(x - 2, y - 26, 4, 9), _p(const Color(0xFF2B1D10)));
          c.drawRect(Rect.fromLTWH(x - 13, y - 33, 26, 2), _p(col));
          _flag(c, x + 10, y - 44, col, 16);
          break;
        }
        _shadow(c, x + 6, y + 18, 44, 14);
        final post = _stroke(const Color(0xFF6D4C2F), 3);
        c.drawLine(Offset(x - 14, y + 16), Offset(x - 10, y - 30), post);
        c.drawLine(Offset(x + 14, y + 16), Offset(x + 10, y - 30), post);
        final cross = _stroke(const Color(0xFF8B6A3E), 1.5);
        c.drawLine(Offset(x - 13, y + 8), Offset(x + 11, y - 18), cross);
        c.drawLine(Offset(x + 13, y + 8), Offset(x - 11, y - 18), cross);
        for (var i = 0; i < 5; i++) {
          c.drawLine(Offset(x - 2, y + 14 - i * 9), Offset(x + 3, y + 14 - i * 9),
              _stroke(const Color(0xFFA67C4E), 1.5));
        }
        c.drawRect(Rect.fromLTWH(x - 17, y - 36, 34, 8), _p(const Color(0xFF8D6E4A)));
        c.drawRect(Rect.fromLTWH(x - 17, y - 30, 34, 2), _p(col));
        final roof = Path()
          ..moveTo(x - 20, y - 36)
          ..lineTo(x, y - 54)
          ..lineTo(x + 20, y - 36)
          ..close();
        c.drawPath(roof, _p(_roofCols[age]));
        c.drawPath(roof, _stroke(_roofLines[age], 1.2));
        break;
    }
  }

  // ---------------------------------------------------------------- birimler

  static const List<Color> _skins = [
    Color(0xFFE0B48A),
    Color(0xFFC68E5E),
    Color(0xFF9C6A44),
    Color(0xFFEFC9A0),
  ];
  static const List<Color> _hairs = [
    Color(0xFF3B2416),
    Color(0xFF1E1410),
    Color(0xFF6B4423),
    Color(0xFF8A5A2B),
  ];

  /// Gemilerin baktığı yön (kare no, aynalı mı) ve son konumu
  static final Map<int, List<double>> _shipDir = {};

  bool _shipSprite(Canvas c, Unit u, double bobY) {
    final name = u.kind == UnitKind.warShip ? 'warship' : 'fishship';
    final im = Sprites.unitImg[name];
    final inf = unitSpriteInfo[name];
    if (im == null || inf == null) return false;
    if (_shipDir.length > 400) _shipDir.clear();
    final st = _shipDir.putIfAbsent(u.id, () => [u.x, u.y, 0, u.face < 0 ? 1 : 0]);
    final dx = u.x - st[0], dy = u.y - st[1];
    if (dx * dx + dy * dy > 4) {
      // birkaç adımda bir yön güncellenir: titreme olmaz
      final deg = atan2(dy, dx.abs()) * 180 / pi;
      st[2] = deg > 67 ? 2 : (deg > 22 ? 1 : (deg > -22 ? 0 : (deg > -67 ? 3 : 4)));
      st[3] = dx < 0 ? 1 : 0;
      st[0] = u.x;
      st[1] = u.y;
    }
    const ppu = Sprites.unitPpu;
    final w = inf[0], h = inf[1];
    final src = Rect.fromLTWH(st[2] * w, 0, w, h);
    final dst = Rect.fromLTWH(u.x - inf[2] / ppu, u.y + bobY - inf[3] / ppu, w / ppu, h / ppu);
    c.save();
    if (st[3] > 0) {
      c.translate(u.x, 0);
      c.scale(-1, 1);
      c.translate(-u.x, 0);
    }
    final pnt = Paint()..filterQuality = FilterQuality.medium;
    if (u.hitT > 0) pnt.colorFilter = const ColorFilter.mode(Color(0x55FF3B30), BlendMode.srcATop);
    c.drawImageRect(im, src, dst, pnt);
    final mk = Sprites.unitMask[name];
    if (mk != null) {
      c.drawImageRect(
          mk,
          src,
          dst,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ColorFilter.mode(teamColor(u.team), BlendMode.modulate));
    }
    c.restore();
    return true;
  }

  void _drawShip(Canvas c, Unit u) {
    final x = u.x, y = u.y;
    final col = teamColor(u.team);
    final war = u.kind == UnitKind.warShip;
    final bobY = sin(t * 2.2 + u.id) * 1.2;
    if (sel.contains(u.id)) {
      c.drawOval(Rect.fromCenter(center: Offset(x, y + 6), width: war ? 52 : 42, height: 18),
          _stroke(const Color(0xFFFFEB3B), 2));
    }
    // dalga izi
    if (u.moving) {
      for (var i = 0; i < 3; i++) {
        final ph = (t * 1.6 + i / 3) % 1.0;
        c.drawArc(
            Rect.fromCenter(center: Offset(x - u.face * (14 + ph * 22), y + 6), width: 10 + ph * 18, height: 5 + ph * 6),
            -pi / 2,
            pi,
            false,
            _stroke(Color.fromARGB(((1 - ph) * 170).round(), 235, 248, 255), 1.4));
      }
    }
    if (_shipSprite(c, u, bobY)) {
      if (u.hp < u.maxHp) _bar(c, x, y - (war ? 50 : 38), 26, u.hp / u.maxHp, const Color(0xFF66BB6A));
      return;
    }
    c.drawOval(Rect.fromCenter(center: Offset(x, y + 7), width: war ? 46 : 36, height: 10), _p(const Color(0x40102030)));
    c.save();
    c.translate(x, y + bobY);
    c.scale(u.face, 1);
    final L = war ? 24.0 : 18.0;
    final hull = Path()
      ..moveTo(-L, -2)
      ..lineTo(L + 6, -4)
      ..quadraticBezierTo(L, 6, L - 6, 7)
      ..lineTo(-L + 4, 7)
      ..quadraticBezierTo(-L - 2, 4, -L, -2)
      ..close();
    c.drawPath(hull, _p(const Color(0xFF6D4C2F)));
    c.drawLine(Offset(-L, -1), Offset(L + 5, -3), _stroke(const Color(0xFF9C7448), 2));
    c.drawLine(Offset(-L + 3, 3), Offset(L - 4, 2), _stroke(const Color(0xFF4E3420), 1));
    if (war) {
      // kalkanlar ve kürekler
      for (var i = 0; i < 4; i++) {
        c.drawCircle(Offset(-14 + i * 9.0, 0), 3, _p(col));
        c.drawCircle(Offset(-14 + i * 9.0, 0), 1.2, _p(const Color(0xFFE0E0E0)));
      }
      final row = u.moving ? sin(t * 8) * 3 : 0.0;
      for (var i = 0; i < 4; i++) {
        c.drawLine(Offset(-13 + i * 9.0, 4), Offset(-15 + i * 9.0 + row, 12), _stroke(const Color(0xFF8D6E4A), 1.3));
      }
    } else {
      // ağ ve balık sepeti
      c.drawRect(Rect.fromLTWH(-12, -6, 8, 5), _p(const Color(0xFFA67C4E)));
      if (u.cargo > 0) c.drawOval(Rect.fromLTWH(-11, -8, 6, 3), _p(const Color(0xFF7FA7C2)));
      c.drawLine(const Offset(10, -3), const Offset(20, -14), _stroke(const Color(0xFF5D4027), 1.2));
      c.drawLine(const Offset(20, -14), const Offset(24, 2), _stroke(const Color(0x88FFFFFF), 0.8));
    }
    // direk ve yelken
    final mastH = war ? 38.0 : 30.0;
    c.drawLine(const Offset(0, 0), Offset(0, -mastH), _stroke(const Color(0xFF4E3420), 2.2));
    final wind = sin(t * 1.3 + u.id) * 1.5;
    final sail = Path()
      ..moveTo(1, -mastH + 3)
      ..quadraticBezierTo(14 + wind, -mastH * 0.6, 1, -6)
      ..close();
    c.drawPath(sail, _p(const Color(0xFFF2E8D0)));
    final band = Path()
      ..moveTo(1, -mastH * 0.62)
      ..quadraticBezierTo(10 + wind, -mastH * 0.45, 1, -mastH * 0.3)
      ..close();
    c.drawPath(band, _p(col));
    c.drawPath(sail, _stroke(const Color(0xFF8D7A5A), 0.8));
    if (war) {
      final s2 = Path()
        ..moveTo(-12, -mastH * 0.7)
        ..quadraticBezierTo(-4 + wind, -mastH * 0.45, -12, -8)
        ..close();
      c.drawLine(const Offset(-12, 0), Offset(-12, -mastH * 0.72), _stroke(const Color(0xFF4E3420), 1.8));
      c.drawPath(s2, _p(const Color(0xFFF2E8D0)));
      c.drawPath(s2, _stroke(const Color(0xFF8D7A5A), 0.8));
    }
    // bayrak
    c.drawPath(
        Path()
          ..moveTo(0, -mastH)
          ..lineTo(-9, -mastH + 3 + wind * 0.5)
          ..lineTo(0, -mastH + 6)
          ..close(),
        _p(col));
    c.restore();
    final s = unitStats[u.kind]!;
    if (u.hp < u.maxHp) _bar(c, x, y - (war ? 46 : 38), 26, u.hp / u.maxHp, const Color(0xFF66BB6A));
    s.name;
  }

  /// Kutsal emanet: ışıldayan altın sandık
  void _relicIcon(Canvas c, Offset o, double k) {
    final gl = 0.6 + sin(t * 3) * 0.25;
    c.drawCircle(
        o,
        22 * k,
        Paint()
          ..shader = ui.Gradient.radial(o, 22 * k,
              [Color.fromARGB((gl * 150).round(), 255, 224, 110), const Color(0x00FFE06E)]));
    final r = Rect.fromCenter(center: o + Offset(0, 2 * k), width: 17 * k, height: 9 * k);
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(1.5 * k)), _p(const Color(0xFFC8921E)));
    final lid = Path()
      ..moveTo(r.left, r.top)
      ..quadraticBezierTo(o.dx, r.top - 9 * k, r.right, r.top)
      ..close();
    c.drawPath(lid, _p(const Color(0xFFFFD54F)));
    c.drawPath(lid, _stroke(const Color(0xFF7A5510), 0.9));
    c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(1.5 * k)), _stroke(const Color(0xFF7A5510), 0.9));
    c.drawRect(Rect.fromCenter(center: r.topCenter + Offset(0, 1.5 * k), width: 3.4 * k, height: 4.4 * k),
        _p(const Color(0xFFB71C1C)));
  }

  /// 3D modelden çekilmiş birim karesi (bekleme, yürüme, saldırı) ve takım rengi.
  /// Birimlerin görünüşü: 0 yüzü bize, 1 sırtı dönük (yukarı gidiyor)
  static final Map<int, List<double>> _unitView = {};

  int _unitRow(Unit u) {
    if (_unitView.length > 900) _unitView.clear();
    final v = _unitView.putIfAbsent(u.id, () => [u.x, u.y, 0]);
    if (u.working && !u.moving) {
      final e = g.ents[u.targetId];
      if (e != null) v[2] = e.y < u.y - 8 ? 1 : 0;
      v[0] = u.x;
      v[1] = u.y;
      return v[2].toInt();
    }
    final dx = u.x - v[0], dy = u.y - v[1];
    if (dx * dx + dy * dy > 6) {
      if (dy < -dx.abs() * 0.35) {
        v[2] = 1;
      } else if (dy > -dx.abs() * 0.15) {
        v[2] = 0;
      }
      v[0] = u.x;
      v[1] = u.y;
    }
    return v[2].toInt();
  }

  bool _drawUnitSprite(Canvas c, Unit u) {
    var name = Sprites.unitNames[u.kind];
    if (name == null) return false;
    // köylülerin yarısı kadın
    if (u.kind == UnitKind.villager && u.id.isOdd && Sprites.unitImg.containsKey('villager2')) {
      name = 'villager2';
    }
    final im = Sprites.unitImg[name];
    final inf = unitSpriteInfo[name];
    if (im == null || inf == null) return false;
    final x = u.x, y = u.y;
    final human = inf.length > 5;
    final ppu = human ? Sprites.humanPpu : Sprites.unitPpu;
    final big = isSiege(u.kind) || isCavalry(u.kind) || u.kind == UnitKind.tradeCart;
    if (sel.contains(u.id)) {
      final pulse = 1 + sin(t * 6) * 0.08;
      final w = big ? 40.0 : 28.0;
      c.drawOval(Rect.fromCenter(center: Offset(x, y + 3), width: w * pulse, height: w * 0.42 * pulse),
          _p(const Color(0x33FFEB3B)));
      c.drawOval(Rect.fromCenter(center: Offset(x, y + 3), width: w, height: w * 0.42),
          _stroke(const Color(0xFFFFEB3B), 2));
    }
    var fr = 0;
    var row = 0;
    if (human) {
      row = _unitRow(u);
      if (u.moving) {
        fr = 1 + ((u.walk / (big ? 7.0 : 4.2)).floor() % 8);
      } else if (u.working) {
        final rate = u.kind == UnitKind.villager ? 1.15 : 1.0;
        fr = 9 + (((t * rate + u.id * 0.37) % 1.0) * 5).floor().clamp(0, 4);
      }
    } else if (u.moving) {
      fr = 1 + ((u.walk / (big ? 9.0 : 6.0)).floor() % 4);
    } else if (u.working) {
      final rate = u.kind == UnitKind.villager ? 1.6 : 1.2;
      fr = 5 + (((t * rate + u.id * 0.37) % 1.0) * 3).floor().clamp(0, 2);
    }
    final w = inf[0], h = inf[1];
    final src = Rect.fromLTWH(fr * w, row * h, w, h);
    final dst = Rect.fromLTWH(x - inf[2] / ppu, y - inf[3] / ppu, w / ppu, h / ppu);
    c.save();
    if (u.face < 0) {
      c.translate(x, 0);
      c.scale(-1, 1);
      c.translate(-x, 0);
    }
    final pnt = Paint()..filterQuality = FilterQuality.medium;
    if (u.hitT > 0) {
      pnt.colorFilter = const ColorFilter.mode(Color(0x55FF3B30), BlendMode.srcATop);
    }
    c.drawImageRect(im, src, dst, pnt);
    final mk = Sprites.unitMask[name];
    if (mk != null) {
      c.drawImageRect(mk, src, dst,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ColorFilter.mode(teamColor(u.team), BlendMode.modulate));
    }
    // yük: sırtta küçük bohça
    if (u.cargo > 0 && u.kind == UnitKind.villager) {
      final cc = u.cargoType == ResType.food
          ? const Color(0xFFC62828)
          : (u.cargoType == ResType.wood
              ? const Color(0xFF8D6E63)
              : (u.cargoType == ResType.gold ? const Color(0xFFFFC928) : const Color(0xFF9E9E9E)));
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 9, y - 16, 6, 8), const Radius.circular(2)), _p(cc));
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 9, y - 16, 6, 8), const Radius.circular(2)),
          _stroke(const Color(0x88000000), 0.8));
    }
    c.restore();
    final top = human ? y - (big ? 36.0 : 25.0) : y - inf[3] / ppu * 0.92;
    _hitSparks(c, u, y - 8);
    if (u.hp < u.maxHp && !isAnimal(u.kind)) {
      _bar(c, x, top - 6, big ? 30 : 22, u.hp / u.maxHp, const Color(0xFF66BB6A));
    } else if (u.hp < u.maxHp && u.kind != UnitKind.sheep) {
      _bar(c, x, top - 6, 18, u.hp / u.maxHp, const Color(0xFF66BB6A));
    }
    _healMark(c, u, top - 10);
    if (u.relic) _relicIcon(c, Offset(x + 8, y - 20), 0.75);
    if (u.kind == UnitKind.priest && u.faith < 1 && u.team == Team.player) {
      // inanç dolma çubuğu
      _bar(c, x, top - 12, 20, u.faith, const Color(0xFFFFD54F));
    }
    if (u.name != null) {
      _text(c, u.name!, 10, Offset(x, top - 14), bold: true);
    }
    return true;
  }

  void _drawUnit(Canvas c, Unit u) {
    if (isNaval(u.kind)) {
      _drawShip(c, u);
      return;
    }
    if (_drawUnitSprite(c, u)) return;
    if (u.kind == UnitKind.trebuchet ||
        u.kind == UnitKind.deer ||
        u.kind == UnitKind.wolf ||
        u.kind == UnitKind.sheep ||
        u.kind == UnitKind.scout ||
        u.kind == UnitKind.horseman ||
        u.kind == UnitKind.ram) {
      _drawSpecial(c, u);
      return;
    }
    final x = u.x, y = u.y;
    final col = teamColor(u.team);
    final female = u.kind == UnitKind.villager && u.id.isOdd;
    final skin = _skins[u.id % _skins.length];
    final hair = _hairs[(u.id ~/ 3) % _hairs.length];

    if (sel.contains(u.id)) {
      final pulse = 1 + sin(t * 6) * 0.08;
      c.drawOval(
          Rect.fromCenter(center: Offset(x, y + 10), width: 30 * pulse, height: 13 * pulse),
          _p(const Color(0x33FFEB3B)));
      c.drawOval(Rect.fromCenter(center: Offset(x, y + 10), width: 28, height: 12),
          _stroke(const Color(0xFFFFEB3B), 2));
    }
    _shadow(c, x, y + 10, 20, 7);
    if (u.moving) {
      final ph0 = (u.walk * 0.05) % 1.0;
      c.drawCircle(Offset(x - u.face * (4 + ph0 * 8), y + 9 - ph0 * 3), 2 + ph0 * 3,
          _p(Color.fromARGB(((1 - ph0) * 70).round(), 190, 170, 130)));
    }

    c.save();
    c.translate(x, y);
    c.scale(u.face, 1);

    final ph = u.walk * 0.22;
    final legA = u.moving ? sin(ph) * 4 : 0.0;
    final bob = u.moving ? (cos(ph * 2).abs() * -1.2) : 0.0;
    final leg = _stroke(const Color(0xFF4A3424), 2.6);
    c.drawLine(Offset(-2, 3 + bob), Offset(-2 + legA, 10), leg);
    c.drawLine(Offset(2, 3 + bob), Offset(2 - legA, 10), leg);

    // cargo on back
    if (u.cargo > 0) {
      final cc = u.cargoType == ResType.food
          ? const Color(0xFFC62828)
          : (u.cargoType == ResType.wood
              ? const Color(0xFF8D6E63)
              : (u.cargoType == ResType.gold ? const Color(0xFFFFC928) : const Color(0xFF9E9E9E)));
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-10, -7 + bob, 6, 9), const Radius.circular(2)),
          _p(cc));
    }

    // body
    final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(-5.5, -7 + bob, 11, 11), const Radius.circular(3.5));
    final priest = u.kind == UnitKind.priest;
    final uage = (g.fac[u.team]?.age ?? 1).clamp(1, 4);
    final metal = uage >= 4 ? const Color(0xFFA9B4BF) : copper;
    final armor = g.hasTech(u.team, Tech.armor);
    final bronze = g.hasTech(u.team, Tech.bronzeTip);
    final soldier = u.kind == UnitKind.spearman ||
        u.kind == UnitKind.archer ||
        u.kind == UnitKind.guard;
    final tunic = u.kind == UnitKind.villager
        ? (female ? const Color(0xFFB08968) : const Color(0xFF9C7A54))
        : (priest
            ? const Color(0xFFECE6D6)
            : (u.kind == UnitKind.guard ? const Color(0xFF8A8A8A) : const Color(0xFF6D5A44)));
    if (priest) {
      final robe = Path()
        ..moveTo(-5.5, -4 + bob)
        ..lineTo(-7, 10)
        ..lineTo(7, 10)
        ..lineTo(5.5, -4 + bob)
        ..close();
      c.drawPath(robe, _p(const Color(0xFFDCD4C0)));
      c.drawPath(robe, _stroke(const Color(0x99201510), 0.8));
      c.drawLine(Offset(1.5, -6 + bob), Offset(1.5, 9), _stroke(col, 2.2));
    }
    c.drawRRect(body.inflate(0.8), _p(const Color(0x99201510)));
    c.drawRRect(body, _p(tunic));
    if (!priest) c.drawRect(Rect.fromLTWH(-5.5, -2 + bob, 11, 2.5), _p(col));
    if (u.kind != UnitKind.villager && !priest) {
      c.drawRect(Rect.fromLTWH(-5.5, -7 + bob, 11, 3), _p(col));
    }
    if (soldier && armor) {
      final vest = RRect.fromRectAndRadius(
          Rect.fromLTWH(-5, -6.5 + bob, 10, 8), const Radius.circular(2.5));
      c.drawRRect(vest, _p(uage >= 3 ? const Color(0xFFB87333) : const Color(0xFF7B5132)));
      c.drawLine(Offset(0, -6 + bob), Offset(0, 1 + bob),
          _stroke(const Color(0x88FFFFFF), 0.7));
      c.drawCircle(Offset(-5, -6 + bob), 2.4, _p(const Color(0xFF5E3C22)));
      c.drawCircle(Offset(5, -6 + bob), 2.4, _p(const Color(0xFF5E3C22)));
      c.drawRect(Rect.fromLTWH(-5.5, -1 + bob, 11, 2), _p(col));
    }

    // head
    final hy = -11.5 + bob;
    if (female) {
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-5, hy - 4, 8, 12), const Radius.circular(4)),
          _p(hair));
    }
    c.drawCircle(Offset(0, hy), 5.1, _p(const Color(0x99201510)));
    c.drawCircle(Offset(0, hy), 4.4, _p(skin));
    c.drawArc(Rect.fromCircle(center: Offset(0, hy - 0.6), radius: 4.7), pi, pi, true,
        _p(hair));
    c.drawCircle(Offset(2.2, hy + 0.2), 0.7, _p(const Color(0xFF1A1A1A)));
    if (!female && (u.kind != UnitKind.villager || u.id % 4 == 0)) {
      c.drawArc(Rect.fromCircle(center: Offset(0.5, hy + 1.5), radius: 3.6), 0.1, pi - 0.2,
          true, _p(hair));
    }
    if (u.kind == UnitKind.guard) {
      c.drawArc(Rect.fromCircle(center: Offset(0, hy - 0.5), radius: 5.4), pi * 0.9, pi * 1.2,
          true, _p(const Color(0xFFB0B0B0)));
      c.drawLine(Offset(2.5, hy - 3), Offset(2.5, hy + 3), _stroke(const Color(0xFF8E8E8E), 1.4));
      final plume = Path()
        ..moveTo(-3, hy - 5)
        ..quadraticBezierTo(-1, hy - 12, 5, hy - 7)
        ..close();
      c.drawPath(plume, _p(col));
    }
    if (u.kind == UnitKind.spearman) {
      final hc = uage >= 3
          ? metal
          : (uage == 2 ? const Color(0xFF6D4C2F) : const Color(0xFF8D6E4A));
      c.drawArc(Rect.fromCircle(center: Offset(0, hy - 1), radius: 5), pi, pi, true, _p(hc));
      if (uage >= 2) {
        c.drawLine(Offset(-5, hy - 0.8), Offset(5, hy - 0.8), _stroke(const Color(0xFF3B2A1A), 1));
      }
      if (uage >= 3) {
        final crest = Path()
          ..moveTo(-4, hy - 5)
          ..quadraticBezierTo(0, hy - 10, 4, hy - 5)
          ..close();
        c.drawPath(crest, _p(col));
        c.drawLine(Offset(3, hy - 1), Offset(3, hy + 3), _stroke(hc, 1.6));
      }
    }
    if (u.kind == UnitKind.archer && uage >= 2) {
      c.drawArc(Rect.fromCircle(center: Offset(0, hy - 0.8), radius: 5), pi * 0.95, pi * 1.1,
          true, _p(uage >= 3 ? metal : const Color(0xFF5E7A3A)));
      if (uage >= 3) {
        c.drawLine(Offset(-4, hy - 4), Offset(-7, hy - 8), _stroke(col, 1.4));
      }
    }
    if (priest) {
      c.drawArc(Rect.fromCircle(center: Offset(-0.5, hy - 0.5), radius: 5.6), pi * 0.55,
          pi * 1.3, false, _stroke(const Color(0xFFDCD4C0), 2.4));
    }

    // arm + tool
    final swing = u.working ? sin(t * (u.kind == UnitKind.villager ? 9 : 7)) : 0.0;
    final shoulder = Offset(2.5, -5 + bob);
    if (u.kind == UnitKind.villager) {
      _toolCol = uage >= 3 ? metal : const Color(0xFF9E9E9E);
      final a = -0.4 + swing * 1.0;
      final hand = shoulder + Offset(cos(a) * 7, sin(a) * 7 + 3);
      c.drawLine(shoulder, hand, _stroke(skin, 2.2));
      if (u.working || u.cargo > 0) {
        if (u.state == UState.build) {
          _hammer(c, hand, a);
        } else if (u.cargoType == ResType.wood) {
          _axe(c, hand, a);
        } else if (u.cargoType == ResType.stone || u.cargoType == ResType.gold) {
          _pick(c, hand, a);
        } else {
          c.drawOval(Rect.fromCenter(center: hand + const Offset(1, 2), width: 7, height: 5),
              _p(const Color(0xFFB98A4E)));
        }
      }
    } else if (priest) {
      final lift = u.working ? 3.0 : 0.0;
      final hand = shoulder + Offset(5, 1 - lift);
      c.drawLine(shoulder, hand, _stroke(skin, 2.2));
      c.drawLine(hand + const Offset(0, 12), hand + const Offset(0, -12),
          _stroke(const Color(0xFF8B6A3E), 1.8));
      final glow = 0.6 + 0.4 * sin(t * 4 + u.id);
      final top = hand + const Offset(0, -13);
      c.drawCircle(top, 4.5 + (u.working ? 3 : 0),
          _p(Color.fromARGB((glow * 90).round(), 170, 255, 170)));
      c.drawCircle(top, 2.2, _p(const Color(0xFFFFF59D)));
    } else if (u.kind == UnitKind.guard) {
      final sw = u.working ? sin(t * 8) : -0.4;
      final hand = shoulder + const Offset(4, 1);
      c.drawLine(shoulder, hand, _stroke(skin, 2.4));
      final tip = hand + Offset(cos(-1.2 + sw) * 13, sin(-1.2 + sw) * 13);
      c.drawLine(hand, tip, _stroke(const Color(0xFFDADADA), 2.4));
      c.drawLine(hand + const Offset(-2, 1), hand + const Offset(2, -1),
          _stroke(metal, 2));
      final sh = RRect.fromRectAndRadius(
          Rect.fromLTWH(-9, -9 + bob, 8, 15), const Radius.circular(2));
      c.drawRRect(sh, _p(col));
      c.drawRRect(sh, _stroke(metal, 1.6));
      c.drawLine(Offset(-5, -8 + bob), Offset(-5, 5 + bob), _stroke(metal, 1));
    } else if (u.kind == UnitKind.spearman) {
      final thrust = u.working ? max(0.0, swing) * 5 : 0.0;
      final hand = shoulder + Offset(4 + thrust, 2);
      c.drawLine(shoulder, hand, _stroke(skin, 2.2));
      c.drawLine(hand + const Offset(-10, 4), hand + const Offset(14, -6),
          _stroke(const Color(0xFF6D4C2F), 1.8));
      final tip = Path()
        ..moveTo(hand.dx + 14, hand.dy - 9)
        ..lineTo(hand.dx + 20, hand.dy - 8.5)
        ..lineTo(hand.dx + 15, hand.dy - 4)
        ..close();
      c.drawPath(tip, _p(bronze ? metal : const Color(0xFFBDBDBD)));
      final sh = Rect.fromCenter(
          center: Offset(-4, -2 + bob), width: uage >= 2 ? 8 : 7, height: uage >= 2 ? 13 : 11);
      c.drawOval(sh, _p(col));
      if (uage >= 2) {
        c.drawCircle(sh.center, 1.6, _p(uage >= 3 ? metal : const Color(0xFF8D6E4A)));
      }
      c.drawOval(sh, _stroke(uage >= 3 ? metal : const Color(0xFF5D4027), uage >= 3 ? 1.6 : 1));
    } else {
      final hand = shoulder + const Offset(6, 0);
      c.drawLine(shoulder, hand, _stroke(skin, 2.2));
      c.drawArc(Rect.fromCenter(center: hand + const Offset(-1, 0), width: 10, height: 18),
          -pi / 2, pi, false, _stroke(const Color(0xFF6D4C2F), 1.8));
      final draw = u.working ? (swing + 1) * 1.5 : 0.0;
      c.drawLine(hand + const Offset(-1, -9), hand + Offset(-1 - draw, 0),
          _stroke(const Color(0xFFE0E0E0), 0.6));
      c.drawLine(hand + Offset(-1 - draw, 0), hand + const Offset(-1, 9),
          _stroke(const Color(0xFFE0E0E0), 0.6));
      c.drawRect(Rect.fromLTWH(-7, -9 + bob, 3, 9), _p(const Color(0xFF6D4C2F)));
      for (var i = 0; i < 3; i++) {
        c.drawLine(Offset(-6.5 + i * 0.8, -9 + bob), Offset(-7 + i * 1.2, -12 + bob),
            _stroke(bronze ? copper : const Color(0xFFE0E0E0), 1));
      }
    }

    c.restore();

    if (u.working && u.kind == UnitKind.villager && u.state == UState.gather) {
      final ph = (t * 1.6 + u.id * 0.37) % 1.0;
      final wood = u.cargoType == ResType.wood;
      final food = u.cargoType == ResType.food;
      if (!food) {
        final col = wood
            ? const Color(0xFFC9A070)
            : (u.cargoType == ResType.gold ? const Color(0xFFFFE082) : const Color(0xFFDDDDDD));
        for (var i = 0; i < 3; i++) {
          final a = -pi / 2 + (i - 1) * 0.6 + u.face * 0.4;
          final d = ph * 14;
          final o = Offset(x + u.face * 10 + cos(a) * d, y - 6 + sin(a) * d + ph * ph * 10);
          final al = ((1 - ph) * 230).round();
          c.drawRect(Rect.fromCenter(center: o, width: wood ? 2.6 : 1.8, height: wood ? 1.6 : 1.8),
              _p(col.withAlpha(al)));
        }
      }
    }
    _hitSparks(c, u, y - 3);
    if (u.hp < u.maxHp) {
      _bar(c, x, y - 24, 22, u.hp / u.maxHp, const Color(0xFF66BB6A));
    }
    _healMark(c, u, y - 28);
    if (u.name != null) {
      _text(c, u.name!, 10, Offset(x, y - 30), bold: true);
    }
  }

  void _beast(Canvas c, Unit u, Color body, Color dark, bool deer,
      double bob, double legA) {
    final leg = _stroke(dark, 2.2);
    c.drawLine(Offset(-7, 2 + bob), Offset(-7 + legA, 10), leg);
    c.drawLine(Offset(-4, 2 + bob), Offset(-4 - legA, 10), leg);
    c.drawLine(Offset(6, 2 + bob), Offset(6 - legA, 10), leg);
    c.drawLine(Offset(9, 2 + bob), Offset(9 + legA, 10), leg);
    c.drawOval(Rect.fromCenter(center: Offset(0, -1 + bob), width: 24, height: 11),
        _p(body));
    // neck + head
    c.drawLine(Offset(9, -3 + bob), Offset(13, -9 + bob), _stroke(body, 5));
    c.drawOval(Rect.fromCenter(center: Offset(15, -10 + bob), width: 9, height: 6),
        _p(body));
    c.drawCircle(Offset(16, -11 + bob), 0.9, _p(const Color(0xFF111111)));
    if (deer) {
      c.drawOval(Rect.fromCenter(center: Offset(-1, 0 + bob), width: 14, height: 5),
          _p(const Color(0x33FFFFFF)));
      final ant = _stroke(const Color(0xFFE6D3A8), 1.3);
      c.drawLine(Offset(13, -13 + bob), Offset(11, -20 + bob), ant);
      c.drawLine(Offset(12, -17 + bob), Offset(9, -19 + bob), ant);
      c.drawLine(Offset(15, -13 + bob), Offset(16, -20 + bob), ant);
      c.drawLine(Offset(15.5, -17 + bob), Offset(18.5, -19 + bob), ant);
      c.drawCircle(Offset(-12, -3 + bob), 2, _p(const Color(0xFFF2EBDD)));
    } else {
      final ear = Path()
        ..moveTo(13, -12 + bob)
        ..lineTo(14, -17 + bob)
        ..lineTo(16, -12 + bob)
        ..close();
      c.drawPath(ear, _p(dark));
      c.drawLine(Offset(-11, -3 + bob), Offset(-17, 2 + sin(t * 6 + u.id) * 2),
          _stroke(body, 3.5));
      if (u.working) {
        c.drawLine(Offset(17, -9 + bob), Offset(20, -9 + bob),
            _stroke(const Color(0xFFFFFFFF), 1));
      }
    }
  }

  void _drawSpecial(Canvas c, Unit u) {
    final x = u.x, y = u.y;
    final col = teamColor(u.team);
    final selected = sel.contains(u.id);
    if (selected) {
      c.drawOval(Rect.fromCenter(center: Offset(x, y + 10), width: 36, height: 13),
          _stroke(const Color(0xFFFFEB3B), 2));
    }
    _shadow(c, x, y + 10, u.kind == UnitKind.ram ? 40 : 30, 8);
    final ph = u.walk * (u.kind == UnitKind.horseman ? 0.16 : 0.25);
    final legA = u.moving ? sin(ph) * 4 : 0.0;
    final bob = u.moving ? -cos(ph * 2).abs() * 1.2 : 0.0;
    c.save();
    c.translate(x, y);
    c.scale(u.face, 1);
    switch (u.kind) {
      case UnitKind.deer:
        _beast(c, u, const Color(0xFFA66B3C), const Color(0xFF6B4423), true, bob, legA);
        break;
      case UnitKind.wolf:
        _beast(c, u, const Color(0xFF7D7D7D), const Color(0xFF4A4A4A), false, bob, legA);
        break;
      case UnitKind.horseman:
        _beast(c, u, const Color(0xFF6B4A2E), const Color(0xFF3B2716), false, bob, legA);
        c.drawRect(Rect.fromLTWH(-6, -7 + bob, 12, 4), _p(col));
        final skin = _skins[u.id % _skins.length];
        c.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(-4, -17 + bob, 9, 11), const Radius.circular(3)),
            _p(const Color(0xFF6D5A44)));
        c.drawRect(Rect.fromLTWH(-4, -12 + bob, 9, 2.5), _p(col));
        c.drawCircle(Offset(0.5, -21 + bob), 4, _p(skin));
        final hArmor = g.hasTech(u.team, Tech.armor);
        final hBronze = g.hasTech(u.team, Tech.bronzeTip);
        if (hArmor) {
          c.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTWH(-4, -16 + bob, 9, 7), const Radius.circular(2)),
              _p(const Color(0xFFB87333)));
        }
        c.drawArc(Rect.fromCircle(center: Offset(0.5, -22 + bob), radius: 4.6), pi, pi, true,
            _p(copper));
        final crest = Path()
          ..moveTo(-3.5, -26 + bob)
          ..quadraticBezierTo(0.5, -31 + bob, 4.5, -26 + bob)
          ..close();
        c.drawPath(crest, _p(col));
        c.drawRect(Rect.fromLTWH(-7, -4 + bob, 12, 5), _p(col));
        final sw = u.working ? sin(t * 8) * 0.8 : 0.0;
        final hand = Offset(4, -14 + bob);
        final tip = hand + Offset(cos(-0.9 + sw) * 12, sin(-0.9 + sw) * 12);
        c.drawLine(hand, tip, _stroke(hBronze ? copper : const Color(0xFFCFCFCF), 2));
        break;
      case UnitKind.sheep:
        final leg = _stroke(const Color(0xFF3A3A3A), 2);
        c.drawLine(Offset(-5, 3 + bob), Offset(-5 + legA, 9), leg);
        c.drawLine(Offset(5, 3 + bob), Offset(5 - legA, 9), leg);
        for (final o in const [
          Offset(-6, -1), Offset(0, -3), Offset(6, -1), Offset(-3, 2), Offset(3, 2)
        ]) {
          c.drawCircle(o + Offset(0, bob), 5.5, _p(const Color(0xFFEDEAE2)));
        }
        c.drawOval(Rect.fromCenter(center: Offset(0, -1 + bob), width: 20, height: 12),
            _stroke(const Color(0x66000000), 0.8));
        c.drawOval(Rect.fromCenter(center: Offset(11, -3 + bob), width: 7, height: 6),
            _p(const Color(0xFF3A3A3A)));
        c.drawCircle(Offset(12.5, -4 + bob), 0.8, _p(Colors.white));
        c.drawRect(Rect.fromLTWH(-3, -8 + bob, 6, 2), _p(col));
        break;
      case UnitKind.scout:
        _beast(c, u, const Color(0xFFB08A5A), const Color(0xFF6B4A2E), false, bob, legA);
        final sk = _skins[u.id % _skins.length];
        final cloak = Path()
          ..moveTo(-3, -16 + bob)
          ..lineTo(-10, -6 + bob + (u.moving ? sin(t * 9) * 1.5 : 0))
          ..lineTo(-2, -7 + bob)
          ..close();
        c.drawPath(cloak, _p(col));
        c.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(-4, -17 + bob, 8, 10), const Radius.circular(3)),
            _p(const Color(0xFF9C7A54)));
        c.drawCircle(Offset(0.5, -21 + bob), 4, _p(sk));
        c.drawArc(Rect.fromCircle(center: Offset(0.5, -21.5 + bob), radius: 4.3), pi, pi,
            true, _p(const Color(0xFF3B2416)));
        c.drawLine(Offset(4, -14 + bob), Offset(13, -22 + bob),
            _stroke(const Color(0xFF6D4C2F), 1.6));
        c.drawRect(Rect.fromLTWH(-7, -4 + bob, 12, 4), _p(col));
        break;
      case UnitKind.trebuchet:
        final wood = const Color(0xFF7A5634), dark = const Color(0xFF4E3620);
        // tekerlekler ve kasa
        for (final wx in [-12.0, 12.0]) {
          c.drawCircle(Offset(wx, 6), 5, _p(dark));
        }
        c.drawRect(const Rect.fromLTWH(-17, -2, 34, 6), _p(wood));
        c.drawRect(const Rect.fromLTWH(-17, -2, 34, 6), _stroke(dark, 1));
        // A çatı
        c.drawLine(const Offset(-10, 0), const Offset(0, -26), _stroke(wood, 3));
        c.drawLine(const Offset(10, 0), const Offset(0, -26), _stroke(wood, 3));
        // kol: atış anında savrulur
        final cd = u.cooldown;
        final swing = cd > 6.2 ? (7 - cd) / 0.8 : (cd < 1 ? 0.0 : 0.0);
        final ang = -2.4 + swing.clamp(0.0, 1.0) * 2.0 + (u.working && cd <= 1 ? sin(t * 2) * 0.05 : 0);
        final piv = const Offset(0, -26);
        final armEnd = piv + Offset(cos(ang) * 26, sin(ang) * 26);
        final cw = piv - Offset(cos(ang) * 9, sin(ang) * 9);
        c.drawLine(cw, armEnd, _stroke(const Color(0xFF8B6A3E), 3));
        c.drawRect(Rect.fromCenter(center: cw + const Offset(0, 4), width: 9, height: 8), _p(const Color(0xFF5E5E5E)));
        c.drawLine(armEnd, armEnd + const Offset(0, 7), _stroke(const Color(0xFFCFC6B0), 1));
        if (swing <= 0.05) c.drawCircle(armEnd + const Offset(0, 8), 2.8, _p(const Color(0xFF8A8A8A)));
        c.drawRect(const Rect.fromLTWH(-17, 2, 34, 2), _p(col));
        break;
      case UnitKind.ram:
        final roll = u.walk * 0.15;
        c.drawRect(Rect.fromLTWH(-17, -16, 34, 18), _p(const Color(0xFF8B6A3E)));
        final roof = Path()
          ..moveTo(-19, -14)
          ..lineTo(0, -26)
          ..lineTo(19, -14)
          ..close();
        c.drawPath(roof, _p(const Color(0xFF6D4C2F)));
        c.drawRect(Rect.fromLTWH(-19, -15, 38, 2.5), _p(col));
        final push = u.working ? max(0.0, sin(t * 2.2)) * 6 : 0.0;
        c.drawRect(Rect.fromLTWH(-14 + push, -9, 34, 6), _p(const Color(0xFF5D4027)));
        c.drawRect(Rect.fromLTWH(18 + push, -10, 5, 8), _p(const Color(0xFF8A8A8A)));
        for (final wx in [-11.0, 11.0]) {
          c.drawCircle(Offset(wx, 4), 5.5, _p(const Color(0xFF4E3620)));
          c.drawLine(Offset(wx, 4), Offset(wx + cos(roll) * 5, 4 + sin(roll) * 5),
              _stroke(const Color(0xFF8B6A3E), 1.4));
        }
        break;
      default:
        break;
    }
    c.restore();
    _hitSparks(c, u, y - 4);
    if (u.hp < u.maxHp) {
      _bar(c, x, y - 30, 26, u.hp / u.maxHp, const Color(0xFF66BB6A));
    }
    _healMark(c, u, y - 34);
  }

  void _hitSparks(Canvas c, Entity e, double cy) {
    if (e.hitT <= 0) return;
    final k = 1 - (e.hitT / 0.2).clamp(0.0, 1.0);
    final al = ((1 - k) * 255).round();
    final p = _p(Color.fromARGB(al, 255, 120, 60));
    for (var i = 0; i < 5; i++) {
      final a = i / 5 * 2 * pi + e.id;
      final d = 4 + k * 10;
      c.drawCircle(Offset(e.x + cos(a) * d, cy + sin(a) * d), 1.6 * (1 - k) + 0.6, p);
    }
    c.drawCircle(Offset(e.x, cy), 9 * (1 - k) + 2,
        _p(Color.fromARGB((al * 0.35).round(), 255, 60, 60)));
  }

  void _healMark(Canvas c, Entity e, double top) {
    if (e.healT <= 0) return;
    final k = (e.healT / 0.7).clamp(0.0, 1.0);
    final o = Offset(e.x + 9, top - (1 - k) * 8);
    final p = _stroke(Color.fromARGB((k * 255).round(), 105, 240, 120), 2.4);
    c.drawLine(o - const Offset(4, 0), o + const Offset(4, 0), p);
    c.drawLine(o - const Offset(0, 4), o + const Offset(0, 4), p);
  }

  void _axe(Canvas c, Offset hand, double a) {
    final dir = Offset(cos(a - 1.2), sin(a - 1.2));
    final end = hand + dir * 9;
    c.drawLine(hand, end, _stroke(const Color(0xFF6D4C2F), 1.8));
    c.drawCircle(end, 2.6, _p(_toolCol));
  }

  Color _toolCol = const Color(0xFF9E9E9E);

  void _pick(Canvas c, Offset hand, double a) {
    final dir = Offset(cos(a - 1.2), sin(a - 1.2));
    final end = hand + dir * 9;
    c.drawLine(hand, end, _stroke(const Color(0xFF6D4C2F), 1.8));
    final n = Offset(-dir.dy, dir.dx);
    c.drawLine(end - n * 4, end + n * 4, _stroke(_toolCol, 1.8));
  }

  void _hammer(Canvas c, Offset hand, double a) {
    final dir = Offset(cos(a - 1.2), sin(a - 1.2));
    final end = hand + dir * 7;
    c.drawLine(hand, end, _stroke(const Color(0xFF6D4C2F), 1.6));
    c.drawRect(Rect.fromCenter(center: end, width: 4.5, height: 4.5),
        _p(const Color(0xFF8A8A8A)));
  }

  void _drawArrow(Canvas c, Proj p) {
    if (p.total >= 0.8) {
      final k = (1 - p.life / p.total).clamp(0.0, 1.0);
      final x = p.x1 + (p.x2 - p.x1) * k;
      final y = p.y1 + (p.y2 - p.y1) * k - sin(k * pi) * 90;
      c.drawCircle(Offset(x + 3, p.y1 + (p.y2 - p.y1) * k + 4), 3, _p(const Color(0x33000000)));
      c.drawCircle(Offset(x, y), 4.5, _p(const Color(0xFF7E7E7E)));
      c.drawCircle(Offset(x - 1.5, y - 1.5), 1.8, _p(const Color(0xFFB0B0B0)));
      return;
    }
    final k = (1 - p.life / p.total).clamp(0.0, 1.0);
    final x = p.x1 + (p.x2 - p.x1) * k;
    final y = p.y1 + (p.y2 - p.y1) * k - sin(k * pi) * 18;
    final dx = p.x2 - p.x1, dy = p.y2 - p.y1;
    final d = sqrt(dx * dx + dy * dy);
    if (d < 1) return;
    final ux = dx / d, uy = dy / d;
    c.drawLine(Offset(x - ux * 9, y - uy * 9), Offset(x, y),
        _stroke(const Color(0xFF5D4027), 1.6));
    c.drawCircle(Offset(x, y), 1.4, _p(const Color(0xFFBDBDBD)));
  }

  @override
  bool shouldRepaint(covariant WorldPainter oldDelegate) => true;
}

class MiniPainter extends CustomPainter {
  final Game g;
  final double camX, camY, vw, vh, side;
  MiniPainter(this.g, this.camX, this.camY, this.vw, this.vh, this.side);

  @override
  void paint(Canvas canvas, Size size) {
    final k = side / worldW;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF4C6B38));
    {
      const n = Game.gridN;
      final cs = wallSeg * k;
      final wp = Paint()..color = const Color(0xFF3A7FA8);
      for (var yy = 0; yy < n; yy++) {
        for (var xx = 0; xx < n; xx++) {
          if (g.water[yy * n + xx] == 1) {
            canvas.drawRect(Rect.fromLTWH(xx * cs, yy * cs, cs + 0.3, cs + 0.3), wp);
          }
        }
      }
    }
    for (final e in g.ents.values) {
      if (e.dead) continue;
      if (!g.known(e.x, e.y)) continue;
      if (e is Unit && e.team != Team.player && !g.seen(e.x, e.y)) continue;
      final o = Offset(e.x * k, e.y * k);
      if (e is Relic) {
        canvas.drawCircle(o, 3, Paint()..color = const Color(0xFF5D4000));
        canvas.drawCircle(o, 2.2, Paint()..color = const Color(0xFFFFF176));
      } else if (e is ResNode) {
        final col = e.type == ResType.wood
            ? const Color(0xFF2E5E2E)
            : (e.type == ResType.food
                ? const Color(0xFFE57373)
                : (e.type == ResType.gold ? const Color(0xFFFFD54F) : const Color(0xFFBDBDBD)));
        canvas.drawRect(Rect.fromCenter(center: o, width: 1.6, height: 1.6),
            Paint()..color = col);
      } else if (e is Building) {
        final sz = isWall(e.kind) ? 2.0 : (e.kind == BuildKind.castle ? 7.0 : 5.0);
        canvas.drawRect(
            Rect.fromCenter(center: o, width: sz, height: sz),
            Paint()
              ..color = e.team == Team.player
                  ? const Color(0xFF64B5F6)
                  : Color.lerp(teamColor(e.team), Colors.white, 0.15)!);
      } else if (e is Unit) {
        canvas.drawCircle(
            o,
            1.8,
            Paint()
              ..color = e.team == Team.player
                  ? const Color(0xFF90CAF9)
                  : (e.team == Team.nature
                      ? const Color(0xFFC9A26B)
                      : Color.lerp(teamColor(e.team), Colors.white, 0.35)!));
      }
    }
    final cs = fogCell * k;
    final dark = Paint()..color = const Color(0xFF0D0F0A);
    final dim = Paint()..color = const Color(0x66000000);
    for (var cy = 0; cy < fogN; cy++) {
      for (var cx = 0; cx < fogN; cx++) {
        final i = cy * fogN + cx;
        if (g.visible[i]) continue;
        canvas.drawRect(Rect.fromLTWH(cx * cs, cy * cs, cs + 0.3, cs + 0.3),
            g.explored[i] ? dim : dark);
      }
    }
    canvas.drawRect(
        Rect.fromLTWH(camX * k, camY * k, vw * k, vh * k),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant MiniPainter oldDelegate) => true;
}
