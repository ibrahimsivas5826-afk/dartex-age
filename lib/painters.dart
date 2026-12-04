import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'game.dart';

const Color playerCol = Color(0xFF3F7FD6);
const Color enemyCol = Color(0xFFD64545);

Color teamColor(Team t) => t == Team.player ? playerCol : enemyCol;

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

  WorldPainter(this.g, this.camX, this.camY, this.zoom, this.sel, this.ghost,
      this.ghostKind, this.ghostOk, this.box, this.fogImg);

  static ui.Image? _groundImg;
  static const double _gScale = 0.25;

  static ui.Image _bakeGround() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(_gScale);
    final r = Random(11);
    c.drawRect(const Rect.fromLTWH(0, 0, worldW, worldH),
        Paint()..color = const Color(0xFF6A8E48));
    const tones = [
      Color(0x30FFF3B0),
      Color(0x302E5A1E),
      Color(0x28A8C868),
      Color(0x1E1E3A12),
      Color(0x22C9B370),
    ];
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
    final dirt = Paint()
      ..color = const Color(0x55957249)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 26
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    for (final h in const [
      Offset(homeX, homeY),
      Offset(worldW - homeX, worldH - homeY),
    ]) {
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
    final edge = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(worldW / 2, worldH / 2),
        worldW * 0.75,
        const [Color(0x00000000), Color(0x00000000), Color(0x55000000)],
        const [0, 0.75, 1],
      );
    c.drawRect(const Rect.fromLTWH(0, 0, worldW, worldH), edge);
    final pic = rec.endRecording();
    final img = pic.toImageSync(
        (worldW * _gScale).round(), (worldH * _gScale).round());
    pic.dispose();
    return img;
  }

  static final Map<String, TextPainter> _tp = {};
  static final List<_Deco> _decos = _makeDecos();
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
    c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        _p(const Color(0x40000000)));
  }

  void _bar(Canvas c, double cx, double cy, double w, double frac, Color col) {
    final r = Rect.fromLTWH(cx - w / 2, cy, w, 4);
    c.drawRect(r.inflate(1), _p(const Color(0xAA000000)));
    c.drawRect(Rect.fromLTWH(r.left, r.top, w * frac.clamp(0.0, 1.0), 4),
        _p(col));
  }

  // ---------------------------------------------------------------- ana çizim

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _p(const Color(0xFF111111)));
    canvas.save();
    canvas.scale(zoom);
    canvas.translate(-camX, -camY);

    final vw = size.width / zoom, vh = size.height / zoom;
    final view = Rect.fromLTWH(camX - 100, camY - 100, vw + 200, vh + 200);

    _ground(canvas, view);

    final res = <ResNode>[];
    final blds = <Building>[];
    final units = <Unit>[];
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
      }
    }

    final farms = blds.where((b) => b.kind == BuildKind.farm).toList();
    for (final b in farms) {
      _drawBuilding(canvas, b);
    }
    for (final r in res) {
      if (r.type == ResType.stone || r.type == ResType.gold) {
        _drawStone(canvas, r);
      }
    }

    final draw = <Entity>[
      ...res.where((r) => r.type == ResType.wood || r.type == ResType.food),
      ...blds.where((b) => b.kind != BuildKind.farm),
      ...units,
    ];
    draw.sort((a, b) => a.y.compareTo(b.y));
    for (final e in draw) {
      if (e is ResNode) {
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
    }

    for (final b in g.beams) {
      final a = g.ents[b.from], z = g.ents[b.to];
      if (a == null || z == null) continue;
      if (!g.seen(a.x, a.y) && !g.seen(z.x, z.y)) continue;
      final k = (b.life / 0.5).clamp(0.0, 1.0);
      final p0 = Offset(a.x + 6, a.y - 22), p1 = Offset(z.x, z.y - 6);
      canvas.drawLine(p0, p1, _stroke(Color.fromARGB((k * 90).round(), 120, 255, 140), 6));
      canvas.drawLine(p0, p1, _stroke(Color.fromARGB((k * 230).round(), 220, 255, 220), 1.8));
      canvas.drawCircle(p1, 6 * k + 2, _p(Color.fromARGB((k * 120).round(), 140, 255, 160)));
    }
    for (final p in g.projs) {
      _drawArrow(canvas, p);
    }

    _celebrate(canvas, view);
    _night(canvas, view);
    _fog(canvas, view);

    for (final f in g.floats) {
      final k = f.life / 1.4;
      final a = (k.clamp(0.0, 1.0) * 255).round();
      _text(canvas, f.text, 13, Offset(f.x, f.y - (1 - k) * 34),
          color: Color(f.color).withAlpha(a), bold: true);
    }

    if (ghost != null && ghostKind != null) {
      final s = buildStats[ghostKind!]!;
      final rect =
          Rect.fromCenter(center: ghost!, width: s.size, height: s.size);
      canvas.drawRect(
          rect, _p(ghostOk ? const Color(0x5544FF44) : const Color(0x66FF4444)));
      canvas.drawRect(
          rect,
          _stroke(ghostOk ? const Color(0xFF44FF44) : const Color(0xFFFF4444),
              2));
      canvas.saveLayer(rect.inflate(40), _p(const Color(0x99FFFFFF)));
      _buildingArt(canvas, ghostKind!, ghost!.dx, ghost!.dy, Team.player, 600);
      canvas.restore();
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

  void _ground(Canvas c, Rect view) {
    _groundImg ??= _bakeGround();
    final gi = _groundImg!;
    c.drawImageRect(
        gi,
        Rect.fromLTWH(0, 0, gi.width.toDouble(), gi.height.toDouble()),
        const Rect.fromLTWH(0, 0, worldW, worldH),
        Paint()..filterQuality = FilterQuality.low);
    for (final d in _decos) {
      if (!view.inflate(150).contains(Offset(d.x, d.y))) continue;
      switch (d.kind) {
        case 0:
        case 1:
          break;
        case 2:
          final sw = sin(t * 1.5 + d.x * 0.05) * 1.2;
          final p = _stroke(const Color(0x88476B2E), 1.4);
          final p2 = _stroke(const Color(0x669CC46A), 1.0);
          c.drawLine(Offset(d.x, d.y), Offset(d.x - 2 + sw, d.y - d.s), p);
          c.drawLine(Offset(d.x, d.y), Offset(d.x + 2 + sw, d.y - d.s * 0.8), p2);
          c.drawLine(Offset(d.x, d.y), Offset(d.x + sw, d.y - d.s * 1.1), p);
          break;
        case 3:
          c.drawCircle(Offset(d.x, d.y), 1.8,
              _p(d.y.toInt() % 3 == 0
                  ? const Color(0xFFF5E663)
                  : const Color(0xFFF2F2F2)));
          break;
        default:
          c.drawCircle(Offset(d.x, d.y), 1.6, _p(const Color(0x667A7A6A)));
      }
    }
    c.drawRect(const Rect.fromLTWH(0, 0, worldW, worldH),
        _stroke(const Color(0xFF3B2A14), 8));
  }

  void _celebrate(Canvas c, Rect view) {
    if (g.ageFx > 0) {
      final k = 1 - g.ageFx / 3.0;
      for (final e in g.ents.values) {
        if (e is! Building || e.team != Team.player || e.dead || !e.built) continue;
        if (!view.inflate(120).contains(Offset(e.x, e.y))) continue;
        for (var r = 0; r < 2; r++) {
          final kk = ((k * 2 + r * 0.5) % 1.0);
          c.drawCircle(Offset(e.x, e.y), 20 + kk * 70,
              _stroke(Color.fromARGB(((1 - kk) * 200).round(), 255, 215, 90), 3));
        }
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

  void _night(Canvas c, Rect view) {
    final n = g.night;
    if (n <= 0.01) return;
    c.drawRect(view.inflate(200),
        _p(Color.fromARGB((n * 150).round(), 8, 14, 44)));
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

  void _drawUnit(Canvas c, Unit u) {
    if (u.kind == UnitKind.deer ||
        u.kind == UnitKind.wolf ||
        u.kind == UnitKind.horseman ||
        u.kind == UnitKind.ram) {
      _drawSpecial(c, u);
      return;
    }
    final x = u.x, y = u.y;
    final col = teamColor(u.team);
    final female = u.name == 'Havva' || (u.name == null && u.kind == UnitKind.villager && u.id.isOdd);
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
    final uage = (g.fac[u.team]?.age ?? 1).clamp(1, 3);
    final armor = g.hasTech(u.team, Tech.armor);
    final bronze = g.hasTech(u.team, Tech.bronzeTip);
    final soldier = u.kind == UnitKind.spearman || u.kind == UnitKind.archer;
    final tunic = u.kind == UnitKind.villager
        ? (female ? const Color(0xFFB08968) : const Color(0xFF9C7A54))
        : (priest ? const Color(0xFFECE6D6) : const Color(0xFF6D5A44));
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
      c.drawRRect(vest, _p(uage == 3 ? const Color(0xFFB87333) : const Color(0xFF7B5132)));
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
    if (!female && (u.name == 'Adem' || u.kind != UnitKind.villager || u.id % 4 == 0)) {
      c.drawArc(Rect.fromCircle(center: Offset(0.5, hy + 1.5), radius: 3.6), 0.1, pi - 0.2,
          true, _p(hair));
    }
    if (u.kind == UnitKind.spearman) {
      final hc = uage == 3
          ? copper
          : (uage == 2 ? const Color(0xFF6D4C2F) : const Color(0xFF8D6E4A));
      c.drawArc(Rect.fromCircle(center: Offset(0, hy - 1), radius: 5), pi, pi, true, _p(hc));
      if (uage >= 2) {
        c.drawLine(Offset(-5, hy - 0.8), Offset(5, hy - 0.8), _stroke(const Color(0xFF3B2A1A), 1));
      }
      if (uage == 3) {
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
          true, _p(uage == 3 ? copper : const Color(0xFF5E7A3A)));
      if (uage == 3) {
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
      _toolCol = uage == 3 ? copper : const Color(0xFF9E9E9E);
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
      c.drawPath(tip, _p(bronze ? copper : const Color(0xFFBDBDBD)));
      final sh = Rect.fromCenter(
          center: Offset(-4, -2 + bob), width: uage >= 2 ? 8 : 7, height: uage >= 2 ? 13 : 11);
      c.drawOval(sh, _p(col));
      if (uage >= 2) {
        c.drawCircle(sh.center, 1.6, _p(uage == 3 ? copper : const Color(0xFF8D6E4A)));
      }
      c.drawOval(sh, _stroke(uage == 3 ? copper : const Color(0xFF5D4027), uage == 3 ? 1.6 : 1));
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
        // saddle cloth
        c.drawRect(Rect.fromLTWH(-7, -4 + bob, 12, 5), _p(col));
        final sw = u.working ? sin(t * 8) * 0.8 : 0.0;
        final hand = Offset(4, -14 + bob);
        final tip = hand + Offset(cos(-0.9 + sw) * 12, sin(-0.9 + sw) * 12);
        c.drawLine(hand, tip, _stroke(hBronze ? copper : const Color(0xFFCFCFCF), 2));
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
    for (final e in g.ents.values) {
      if (e.dead) continue;
      if (!g.known(e.x, e.y)) continue;
      if (e is Unit && e.team != Team.player && !g.seen(e.x, e.y)) continue;
      final o = Offset(e.x * k, e.y * k);
      if (e is ResNode) {
        final col = e.type == ResType.wood
            ? const Color(0xFF2E5E2E)
            : (e.type == ResType.food
                ? const Color(0xFFE57373)
                : (e.type == ResType.gold ? const Color(0xFFFFD54F) : const Color(0xFFBDBDBD)));
        canvas.drawRect(Rect.fromCenter(center: o, width: 1.6, height: 1.6),
            Paint()..color = col);
      } else if (e is Building) {
        canvas.drawRect(
            Rect.fromCenter(center: o, width: 5, height: 5),
            Paint()
              ..color = e.team == Team.player
                  ? const Color(0xFF64B5F6)
                  : const Color(0xFFFF5252));
      } else if (e is Unit) {
        canvas.drawCircle(
            o,
            1.8,
            Paint()
              ..color = e.team == Team.player
                  ? const Color(0xFF90CAF9)
                  : (e.team == Team.nature
                      ? const Color(0xFFC9A26B)
                      : const Color(0xFFFF8A80)));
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
