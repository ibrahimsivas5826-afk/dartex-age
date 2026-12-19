import 'dart:math';

import 'package:flutter/material.dart';

import 'game.dart';
import 'main.dart';
import 'sound.dart';
import 'sprites.dart';

// ===================================================================== açılış

class IntroPage extends StatefulWidget {
  const IntroPage({super.key});

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _sounded = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    Sprites.load();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200))
      ..addListener(() {
        if (!_sounded && _c.value > 0.52) {
          _sounded = true;
          Sfx.play('age');
        }
        setState(() {});
      })
      ..addStatusListener((st) {
        if (st == AnimationStatus.completed) _go();
      })
      ..forward();
  }

  void _go() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 700),
      pageBuilder: (_, __, ___) => const MenuPage(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _seg(double a, double b) => ((_c.value - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final title = Curves.easeOutBack.transform(_seg(0.5, 0.72));
    final sub = _seg(0.7, 0.86);
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _go,
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: IntroPainter(_c.value))),
            Positioned(
              left: 0,
              right: 0,
              top: MediaQuery.of(context).size.height * 0.1,
              child: Opacity(
                opacity: _seg(0.5, 0.6),
                child: Transform.scale(
                  scale: 0.6 + 0.4 * title,
                  child: Column(
                    children: [
                      Text(
                        'DARTEX AGE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 50,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 8,
                          color: const Color(0xFFFFE6A8),
                          shadows: [
                            const Shadow(blurRadius: 6, color: Colors.black),
                            Shadow(blurRadius: 30, color: const Color(0xFFFF9800).withAlpha((200 * title).round())),
                          ],
                        ),
                      ),
                      Opacity(
                        opacity: sub,
                        child: const Text(
                          'Medeniyetini kur, çağları aş',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.white,
                            letterSpacing: 2,
                            shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 16,
              bottom: 12,
              child: Opacity(
                opacity: 0.6,
                child: TextButton(
                  onPressed: _go,
                  child: const Text('Geç ›', style: TextStyle(color: Colors.white, fontSize: 15)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class IntroPainter extends CustomPainter {
  final double t;
  IntroPainter(this.t);

  static double _s(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  Paint _p(Color c) => Paint()..color = c;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final dawn = Curves.easeInOut.transform(_s(t, 0.0, 0.55));
    Color lerp(Color a, Color b) => Color.lerp(a, b, dawn)!;
    // gökyüzü
    final sky = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lerp(const Color(0xFF05081A), const Color(0xFF25336C)),
          lerp(const Color(0xFF101634), const Color(0xFFD6683E)),
          lerp(const Color(0xFF1A1A30), const Color(0xFFF7C460)),
        ],
        stops: const [0, 0.62, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sky);
    // yıldızlar
    final rng = Random(3);
    for (var i = 0; i < 90; i++) {
      final x = rng.nextDouble() * w, y = rng.nextDouble() * h * 0.6;
      final tw = 0.5 + 0.5 * sin(t * 30 + i);
      final a = ((1 - dawn) * 200 * tw).round();
      if (a <= 0) continue;
      canvas.drawCircle(Offset(x, y), 0.6 + rng.nextDouble() * 1.2, _p(Color.fromARGB(a, 255, 255, 240)));
    }
    // güneş
    final sunY = h * (0.95 - 0.38 * Curves.easeOut.transform(_s(t, 0.05, 0.6)));
    final sunC = Offset(w * 0.5, sunY);
    canvas.drawCircle(
        sunC,
        h * 0.55,
        Paint()
          ..shader = RadialGradient(colors: [
            Color.fromARGB((160 * dawn).round(), 255, 200, 110),
            const Color(0x00FFB050),
          ]).createShader(Rect.fromCircle(center: sunC, radius: h * 0.55)));
    // ışık huzmeleri
    for (var i = 0; i < 12; i++) {
      final a = i / 12 * 2 * pi + t * 0.6;
      final ray = Path()
        ..moveTo(sunC.dx, sunC.dy)
        ..lineTo(sunC.dx + cos(a - 0.05) * w, sunC.dy + sin(a - 0.05) * w)
        ..lineTo(sunC.dx + cos(a + 0.05) * w, sunC.dy + sin(a + 0.05) * w)
        ..close();
      canvas.drawPath(ray, _p(Color.fromARGB((22 * dawn).round(), 255, 230, 160)));
    }
    canvas.drawCircle(sunC, h * 0.09, _p(const Color(0xFFFFE08A)));
    // uzak dağlar
    final far = Path()..moveTo(0, h * 0.72);
    for (var i = 0; i <= 12; i++) {
      final x = w * i / 12;
      final y = h * (0.62 + 0.08 * sin(i * 1.7) + 0.04 * cos(i * 3.1));
      far.lineTo(x, y);
    }
    far
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(far, _p(lerp(const Color(0xFF0E0F22), const Color(0xFF6A4A6E))));
    // kale yükseliyor
    final rise = Curves.easeOutCubic.transform(_s(t, 0.2, 0.62));
    final cs = h * 0.0019;
    canvas.save();
    canvas.translate(w * 0.5, h * 0.88 + (1 - rise) * h * 0.5);
    canvas.scale(cs);
    _castle(canvas, dawn);
    canvas.restore();
    // yakın tepeler
    final near = Path()..moveTo(0, h * 0.86);
    for (var i = 0; i <= 10; i++) {
      near.lineTo(w * i / 10, h * (0.84 + 0.04 * sin(i * 2.3 + 1)));
    }
    near
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(near, _p(lerp(const Color(0xFF0A120A), const Color(0xFF2E4A28))));
    // kuşlar
    final birdsT = _s(t, 0.35, 1.0);
    for (var i = 0; i < 5; i++) {
      final bx = w * (-0.1 + birdsT * 1.2) - i * 26.0;
      final by = h * 0.32 + i * 9 + sin(t * 20 + i) * 3;
      final flap = sin(t * 40 + i * 2) * 4;
      final bp = Paint()
        ..color = const Color(0xCC1A1A1A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawLine(Offset(bx - 7, by - flap), Offset(bx, by), bp);
      canvas.drawLine(Offset(bx, by), Offset(bx + 7, by - flap), bp);
    }
    // sona doğru kararma
    final out = _s(t, 0.9, 1.0);
    if (out > 0) canvas.drawRect(Offset.zero & size, _p(Color.fromARGB((out * 120).round(), 0, 0, 0)));
  }

  void _castle(Canvas c, double light) {
    final stone = Color.lerp(const Color(0xFF2A2A36), const Color(0xFFC4BAA6), light)!;
    final dark = Color.lerp(const Color(0xFF15151E), const Color(0xFF8E8676), light)!;
    final roof = Color.lerp(const Color(0xFF301818), const Color(0xFFB5523B), light)!;
    void block(double x, double y, double w, double h) {
      c.drawRect(Rect.fromLTWH(x, y, w, h), _p(stone));
      c.drawRect(Rect.fromLTWH(x, y, w * 0.2, h), _p(dark.withAlpha(120)));
      for (var yy = y + 12; yy < y + h; yy += 12) {
        c.drawLine(Offset(x, yy), Offset(x + w, yy), Paint()
          ..color = dark
          ..strokeWidth = 1.2);
      }
    }

    void merlons(double x, double y, double w) {
      for (var xx = x; xx < x + w - 4; xx += 14) {
        c.drawRect(Rect.fromLTWH(xx, y - 9, 9, 9), _p(stone));
      }
    }

    block(-150, -80, 300, 80);
    merlons(-150, -80, 300);
    for (final tx in [-150.0, 110.0]) {
      block(tx, -150, 40, 150);
      merlons(tx, -150, 40);
      final r = Path()
        ..moveTo(tx - 4, -158)
        ..lineTo(tx + 20, -195)
        ..lineTo(tx + 44, -158)
        ..close();
      c.drawPath(r, _p(roof));
    }
    block(-45, -200, 90, 200);
    merlons(-45, -200, 90);
    final mr = Path()
      ..moveTo(-52, -208)
      ..lineTo(0, -262)
      ..lineTo(52, -208)
      ..close();
    c.drawPath(mr, _p(roof));
    c.drawLine(const Offset(0, -262), const Offset(0, -300), Paint()
      ..color = const Color(0xFF3B2A1A)
      ..strokeWidth = 3);
    final wave = sin(t * 18) * 4;
    final flag = Path()
      ..moveTo(0, -300)
      ..quadraticBezierTo(18, -302 + wave, 36, -296)
      ..lineTo(36, -282)
      ..quadraticBezierTo(18, -284 + wave, 0, -284)
      ..close();
    c.drawPath(flag, _p(const Color(0xFF3F7FD6)));
    c.drawRRect(
        RRect.fromRectAndCorners(const Rect.fromLTWH(-16, -50, 32, 50),
            topLeft: const Radius.circular(16), topRight: const Radius.circular(16)),
        _p(const Color(0xFF1B120A)));
    c.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-10, -160, 20, 28), const Radius.circular(10)),
        _p(Color.lerp(const Color(0xFF332200), const Color(0xFFFFD27A), light)!));
  }

  @override
  bool shouldRepaint(covariant IntroPainter old) => old.t != t;
}

// ===================================================================== oyun kur

class SetupPage extends StatefulWidget {
  const SetupPage({super.key});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  Civ civ = Civ.steppe;
  Civ? rival; // null = rastgele
  MapType map = MapType.lakes;
  MapSize size = MapSize.medium;
  int speedIx = 1;
  int botN = 1;
  bool allied = true;
  Difficulty diff = Difficulty.orta;

  Widget _section(String title, Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFFF2D49B))),
            const SizedBox(height: 6),
            child,
          ],
        ),
      );

  Widget _card(String emoji, String title, String sub, bool on, VoidCallback tap, {double w = 150}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 8),
      child: Material(
        color: on ? const Color(0xFF6B4E26) : const Color(0x66000000),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            Sfx.play('click');
            tap();
          },
          child: Container(
            width: w,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: on ? const Color(0xFFFFD27A) : const Color(0x33FFFFFF), width: on ? 2 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$emoji  $title',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(sub,
                      maxLines: 3,
                      style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.2)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _start() {
    final rnd = Random();
    final others = Civ.values.where((c) => c != civ).toList();
    final rc = rival ?? others[rnd.nextInt(others.length)];
    final civs = [rc];
    for (var i = 1; i < botN; i++) {
      civs.add(others[rnd.nextInt(others.length)]);
    }
    final g = Game(DateTime.now().millisecondsSinceEpoch & 0xffff, diff,
        civ: civ, rivalCiv: rc, mapType: map, size: size, bots: botN, allied: allied, botCivs: civs);
    g.gameSpeed = speedInfo[speedIx][2] as double;
    g.say(botN == 1
        ? 'Rakibin: ${civInfo[rc]!.name} ${civInfo[rc]!.emoji}'
        : '$botN rakip: ${civs.map((c) => civInfo[c]!.emoji).join(' ')}${allied ? ' (sana karşı birlikte)' : ' (herkes herkese)'}');
    Navigator.of(context).pop(g);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2E1F0E), Color(0xFF14200E)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back)),
                    const Text('OYUN KUR',
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                            color: Color(0xFFF2D49B))),
                    const Spacer(),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF4E8A3A),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
                      onPressed: _start,
                      icon: const Icon(Icons.play_arrow, color: Colors.white),
                      label: const Text('Oyunu Başlat',
                          style: TextStyle(fontSize: 17, color: Colors.white)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _section(
                          'Medeniyetin',
                          Wrap(children: [
                            for (final c in Civ.values)
                              _card(civInfo[c]!.emoji, civInfo[c]!.name, civInfo[c]!.bonus,
                                  civ == c, () => setState(() => civ = c), w: 175),
                          ])),
                      _section(
                          'Rakip medeniyet',
                          Wrap(children: [
                            _card('🎲', 'Rastgele', '', rival == null, () => setState(() => rival = null),
                                w: 120),
                            for (final c in Civ.values)
                              _card(civInfo[c]!.emoji, civInfo[c]!.name, '', rival == c,
                                  () => setState(() => rival = c), w: 150),
                          ])),
                      _section(
                          'Harita türü',
                          Wrap(children: [
                            for (final m in MapType.values)
                              _card(mapTypeInfo[m]![1], mapTypeInfo[m]![0], mapTypeInfo[m]![2],
                                  map == m, () => setState(() => map = m), w: 175),
                          ])),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.start,
                        children: [
                          SizedBox(
                            width: 360,
                            child: _section(
                                'Harita büyüklüğü',
                                Wrap(children: [
                                  for (final z in MapSize.values)
                                    _card('🗺️', mapSizeInfo[z]![0] as String, '', size == z,
                                        () => setState(() => size = z), w: 105),
                                ])),
                          ),
                          SizedBox(
                            width: 360,
                            child: _section(
                                'Zorluk',
                                Wrap(children: [
                                  for (final d in Difficulty.values)
                                    _card(['🙂', '😐', '😠'][d.index], diffNames[d.index], '',
                                        diff == d, () => setState(() => diff = d), w: 105),
                                ])),
                          ),
                          SizedBox(
                            width: 360,
                            child: _section(
                                'Bot sayısı',
                                Wrap(children: [
                                  for (var n = 1; n <= 3; n++)
                                    _card(['🤖', '🤖🤖', '🤖🤖🤖'][n - 1], '$n bot', '', botN == n,
                                        () => setState(() => botN = n), w: 105),
                                ])),
                          ),
                          if (botN > 1)
                            SizedBox(
                              width: 360,
                              child: _section(
                                  'Botlar',
                                  Wrap(children: [
                                    _card('🤝', 'Birlikte', 'Hepsi sana karşı', allied,
                                        () => setState(() => allied = true), w: 160),
                                    _card('⚔️', 'Herkes herkese', 'Birbirleriyle de savaşırlar', !allied,
                                        () => setState(() => allied = false), w: 160),
                                  ])),
                            ),
                          SizedBox(
                            width: 470,
                            child: _section(
                                'Oyun hızı',
                                Wrap(children: [
                                  for (var i = 0; i < speedInfo.length; i++)
                                    _card(speedInfo[i][1] as String, speedInfo[i][0] as String,
                                        '${speedInfo[i][2]}x', speedIx == i,
                                        () => setState(() => speedIx = i), w: 105),
                                ])),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
