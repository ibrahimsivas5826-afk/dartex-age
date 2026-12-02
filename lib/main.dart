import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const IlkNesilApp());
}

class IlkNesilApp extends StatelessWidget {
  const IlkNesilApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'İlk Nesil',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF8D6E3F),
      ),
      home: const MenuPage(),
    );
  }
}

// ===================================================================== menü

class MenuPage extends StatelessWidget {
  const MenuPage({super.key});

  void _help(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nasıl Oynanır?'),
        content: const SingleChildScrollView(
          child: Text(
            'AMAÇ: Karşı kabilenin Ocağını yık.\n\n'
            '• Haritayı parmağınla kaydır, iki parmakla yakınlaştır.\n'
            '• Bir insana veya binaya dokun: seçilir.\n'
            '• Soldaki "seç kutusu" düğmesini açarsan, sürükleyerek birden çok birim seçersin.\n'
            '• Seçili insanla ağaca, çalıya veya taşa dokun: toplamaya başlar.\n'
            '• Boş yere dokun: seçili birimler oraya yürür.\n'
            '• Düşmana dokun: seçili birimler saldırır.\n'
            '• Ocak\'a dokun: yeni insan üret veya çağ atla.\n'
            '• İnsan seçiliyken alttan Kulübe, Depo, Savaş Çadırı kur. '
            'Yeri seçmek için haritayı kaydır, ortadaki işaret binanın yeri olur, sonra "İnşa Et"e bas.\n'
            '• Savaş Çadırı\'nda Mızraklı ve Okçu üretilir.\n'
            '• Nüfus dolunca Kulübe yap.\n\n'
            'Hikâye: Her şey Adem ve Havva ile başladı. Önce yiyecek ve odun topla, '
            'kabileni büyüt, çağ atla ve karşı kabilenin saldırılarına hazır ol.',
            style: TextStyle(fontSize: 15, height: 1.4),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3B2A14), Color(0xFF1B2A12)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 44)),
                  const Text(
                    'İLK NESİL',
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                      color: Color(0xFFF2D49B),
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "Adem ve Havva'dan başlayan insanlık hikâyesi",
                    style: TextStyle(fontSize: 15, color: Color(0xFFD8C9A8)),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const GamePage(),
                      ),
                    ),
                    child: const Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                      child: Text('Oyuna Başla', style: TextStyle(fontSize: 18)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => _help(context),
                    child: const Text('Nasıl Oynanır?'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===================================================================== oyun

class GamePage extends StatefulWidget {
  const GamePage({super.key});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage>
    with SingleTickerProviderStateMixin {
  late Game game;
  late Ticker _ticker;
  Duration _last = Duration.zero;
  double camX = 0, camY = 0, zoom = 0.9;
  double _startZoom = 0.9;
  Size view = Size.zero;
  bool _centered = false;
  final Set<int> sel = {};
  bool selectMode = false;
  BuildKind? placing;
  int speed = 1;
  bool paused = false;
  Offset? boxA, boxB;

  @override
  void initState() {
    super.initState();
    game = Game(DateTime.now().millisecondsSinceEpoch & 0xffff);
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Faction get me => game.me;

  void _tick(Duration t) {
    var dt = (t - _last).inMicroseconds / 1e6;
    _last = t;
    if (dt > 0.1) dt = 0.1;
    if (dt < 0) dt = 0;
    if (!paused) {
      for (var i = 0; i < speed; i++) {
        game.update(dt);
      }
    }
    sel.removeWhere((id) {
      final e = game.ents[id];
      return e == null || e.dead;
    });
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ kamera

  Offset _toWorld(Offset s) => Offset(s.dx / zoom + camX, s.dy / zoom + camY);

  void _clampCam() {
    final vw = view.width / zoom, vh = view.height / zoom;
    if (vw >= worldW) {
      camX = (worldW - vw) / 2;
    } else {
      camX = camX.clamp(0.0, worldW - vw).toDouble();
    }
    if (vh >= worldH) {
      camY = (worldH - vh) / 2;
    } else {
      camY = camY.clamp(0.0, worldH - vh).toDouble();
    }
  }

  void _centerOn(double x, double y) {
    camX = x - view.width / zoom / 2;
    camY = y - view.height / zoom / 2;
    _clampCam();
  }

  void _centerOnHome() {
    final h = game.findBuilding(Team.player, BuildKind.hearth);
    if (h != null) {
      _centerOn(h.x, h.y);
    } else {
      _centerOn(homeX, homeY);
    }
  }

  // ------------------------------------------------------------ seçim

  List<Unit> _selUnits() {
    final r = <Unit>[];
    for (final id in sel) {
      final e = game.ents[id];
      if (e is Unit && !e.dead && e.team == Team.player) r.add(e);
    }
    return r;
  }

  Building? _selBuilding() {
    for (final id in sel) {
      final e = game.ents[id];
      if (e is Building && !e.dead && e.team == Team.player) return e;
    }
    return null;
  }

  Entity? _hit(Offset wp) {
    Entity? best;
    var bs = 1e9;
    for (final e in game.ents.values) {
      if (e.dead) continue;
      final pad = e is Unit ? 14.0 : 8.0;
      double d;
      if (e is Building) {
        d = max((wp.dx - e.x).abs(), (wp.dy - e.y).abs()) - e.radius;
      } else {
        final dx = wp.dx - e.x, dy = wp.dy - e.y;
        d = sqrt(dx * dx + dy * dy) - e.radius;
      }
      if (d < pad) {
        final score = d - (e is Unit ? 10 : 0);
        if (score < bs) {
          bs = score;
          best = e;
        }
      }
    }
    return best;
  }

  void _moveGroup(List<Unit> us, Offset wp) {
    final n = us.length;
    final cols = max(1, sqrt(n).ceil());
    for (var i = 0; i < n; i++) {
      final ox = ((i % cols) - (cols - 1) / 2) * 26;
      final oy = ((i ~/ cols) - ((n - 1) ~/ cols) / 2) * 26;
      game.orderMove(us[i], wp.dx + ox, wp.dy + oy);
    }
  }

  void _onTap(Offset sp) {
    if (game.winner != null || placing != null) return;
    final wp = _toWorld(sp);
    final hit = _hit(wp);
    final units = _selUnits();
    final villagers =
        units.where((u) => u.kind == UnitKind.villager).toList();

    if (hit != null && hit.team == Team.player) {
      if (hit is Building && villagers.isNotEmpty) {
        if (!hit.built) {
          for (final u in villagers) {
            game.orderBuild(u, hit);
          }
          return;
        }
        if (hit.kind == BuildKind.farm) {
          for (final u in villagers) {
            game.orderGather(u, hit);
          }
          return;
        }
      }
      sel
        ..clear()
        ..add(hit.id);
      return;
    }

    if (units.isEmpty) {
      sel.clear();
      return;
    }

    if (hit != null && hit.team == Team.enemy) {
      for (final u in units) {
        game.orderAttack(u, hit);
      }
      return;
    }

    if (hit is ResNode && game.resTypeOf(hit) != null) {
      final others = <Unit>[];
      for (final u in units) {
        if (u.kind == UnitKind.villager) {
          game.orderGather(u, hit);
        } else {
          others.add(u);
        }
      }
      if (others.isNotEmpty) _moveGroup(others, wp);
      return;
    }

    _moveGroup(units, wp);
  }

  void _finishBox() {
    if (boxA == null || boxB == null) return;
    final a = _toWorld(boxA!), b = _toWorld(boxB!);
    final r = Rect.fromPoints(a, b);
    if (r.width < 8 && r.height < 8) return;
    final ids = <int>[];
    for (final e in game.ents.values) {
      if (e is Unit && !e.dead && e.team == Team.player) {
        if (r.contains(Offset(e.x, e.y))) ids.add(e.id);
      }
    }
    if (ids.isNotEmpty) {
      sel
        ..clear()
        ..addAll(ids);
    }
  }

  // ------------------------------------------------------------ dokunuşlar

  void _onScaleStart(ScaleStartDetails d) {
    _startZoom = zoom;
    if (selectMode && placing == null) {
      boxA = d.localFocalPoint;
      boxB = d.localFocalPoint;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount >= 2) {
      boxA = null;
      boxB = null;
      zoom = (_startZoom * d.scale).clamp(0.45, 1.8).toDouble();
      camX -= d.focalPointDelta.dx / zoom;
      camY -= d.focalPointDelta.dy / zoom;
    } else if (boxA != null) {
      boxB = d.localFocalPoint;
    } else {
      camX -= d.focalPointDelta.dx / zoom;
      camY -= d.focalPointDelta.dy / zoom;
    }
    _clampCam();
    setState(() {});
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (boxA != null && boxB != null) _finishBox();
    boxA = null;
    boxB = null;
    setState(() {});
  }

  // ------------------------------------------------------------ eylemler

  void _toast(String m) {
    game.say(m);
  }

  void _restart() {
    setState(() {
      game = Game(DateTime.now().millisecondsSinceEpoch & 0xffff);
      sel.clear();
      placing = null;
      paused = false;
      speed = 1;
      _centered = false;
    });
  }

  void _selectIdleVillager() {
    for (final e in game.ents.values) {
      if (e is Unit &&
          !e.dead &&
          e.team == Team.player &&
          e.kind == UnitKind.villager &&
          e.state == UState.idle) {
        sel
          ..clear()
          ..add(e.id);
        _centerOn(e.x, e.y);
        return;
      }
    }
    _toast('Boşta insan yok');
  }

  void _selectArmy() {
    final ids = <int>[];
    for (final e in game.ents.values) {
      if (e is Unit &&
          !e.dead &&
          e.team == Team.player &&
          e.kind != UnitKind.villager) {
        ids.add(e.id);
      }
    }
    if (ids.isEmpty) {
      _toast('Henüz askerin yok');
      return;
    }
    sel
      ..clear()
      ..addAll(ids);
  }

  void _startPlacing(BuildKind k) {
    final err = game.costError(Team.player, k);
    if (err != null) {
      _toast(err);
      return;
    }
    setState(() => placing = k);
  }

  Offset get _screenCenterWorld =>
      _toWorld(Offset(view.width / 2, view.height / 2));

  void _confirmPlace() {
    final k = placing;
    if (k == null) return;
    final c = _screenCenterWorld;
    final villagers =
        _selUnits().where((u) => u.kind == UnitKind.villager).toList();
    if (villagers.isEmpty) {
      _toast('Önce bir insan seç');
      return;
    }
    final err = game.place(Team.player, k, c.dx, c.dy, villagers);
    if (err != null) {
      _toast(err);
      return;
    }
    setState(() => placing = null);
  }

  // ------------------------------------------------------------ arayüz

  String _costStr({int food = 0, int wood = 0, int stone = 0}) {
    final p = <String>[];
    if (food > 0) p.add('$food🍖');
    if (wood > 0) p.add('$wood🪵');
    if (stone > 0) p.add('$stone🪨');
    return p.join(' ');
  }

  Widget _act(String title, String sub, bool ok, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: ok ? const Color(0xFF5A4326) : const Color(0xFF3A3A3A),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 98,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: ok ? Colors.white : Colors.white54,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: ok ? const Color(0xFFF2D49B) : Colors.white38,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _roundBtn(Widget icon, VoidCallback onTap, {bool active = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? const Color(0xFFB8862B) : const Color(0xB3000000),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 36, height: 36, child: Center(child: icon)),
        ),
      ),
    );
  }

  Widget _topBar() {
    final f = me;
    final secs = game.time.floor();
    final mm = (secs ~/ 60).toString().padLeft(2, '0');
    final ss = (secs % 60).toString().padLeft(2, '0');
    Widget chip(String s) => Padding(
          padding: const EdgeInsets.only(right: 14),
          child: Text(s,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
        );
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          chip('🍖 ${f.food.floor()}'),
          chip('🪵 ${f.wood.floor()}'),
          chip('🪨 ${f.stone.floor()}'),
          chip('👥 ${f.pop}/${f.popCap}'),
          Expanded(
            child: Text(
              ageNames[f.age],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Color(0xFFF2D49B)),
            ),
          ),
          Text('$mm:$ss',
              style: const TextStyle(fontSize: 13, color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _panelBody() {
    final b = _selBuilding();
    final us = _selUnits();
    final f = me;

    if (placing != null) {
      final k = placing!;
      final c = _screenCenterWorld;
      final err = game.canPlace(Team.player, k, c.dx, c.dy);
      return Row(
        children: [
          Expanded(
            child: Text(
              err == null
                  ? '${buildStats[k]!.name}: haritayı kaydırıp ortadaki işareti yerine getir.'
                  : '${buildStats[k]!.name}: $err',
              style: TextStyle(
                  fontSize: 13,
                  color: err == null ? Colors.white : const Color(0xFFFF8A80)),
            ),
          ),
          _act('İnşa Et', _costStr(wood: buildStats[k]!.wood, stone: buildStats[k]!.stone),
              err == null, _confirmPlace),
          _act('İptal', '', true, () => setState(() => placing = null)),
        ],
      );
    }

    if (b != null) {
      final s = buildStats[b.kind]!;
      final head = Text(
        '${s.name}  ❤ ${b.hp.floor()}/${b.maxHp.floor()}'
        '${b.built ? '' : '  İnşaat %${(b.progress * 100).floor()}'}',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      );
      final acts = <Widget>[];
      if (b.built && b.kind == BuildKind.hearth) {
        final us0 = unitStats[UnitKind.villager]!;
        acts.add(_act('İnsan', _costStr(food: us0.food),
            f.food >= us0.food, () {
          final e = game.train(Team.player, b, UnitKind.villager);
          if (e != null) _toast(e);
        }));
        if (f.age < 3) {
          final n = f.age + 1;
          acts.add(_act('Çağ Atla', _costStr(food: ageFood[n], wood: ageWood[n], stone: ageStone[n]),
              f.food >= ageFood[n] && f.wood >= ageWood[n] && f.stone >= ageStone[n], () {
            final e = game.ageUp(Team.player, b);
            if (e != null) {
              _toast(e);
            } else {
              _toast('${ageNames[n]} için araştırma başladı');
            }
          }));
        }
      } else if (b.built && b.kind == BuildKind.tent) {
        for (final k in [UnitKind.spearman, UnitKind.archer]) {
          final st = unitStats[k]!;
          final ageOk = f.age >= st.minAge;
          acts.add(_act(st.name, ageOk ? _costStr(food: st.food, wood: st.wood) : 'Çağ ${st.minAge}',
              ageOk && f.food >= st.food && f.wood >= st.wood, () {
            final e = game.train(Team.player, b, k);
            if (e != null) _toast(e);
          }));
        }
      }
      var info = '';
      if (b.queue.isNotEmpty) {
        final j = b.queue.first;
        info = 'Üretimde: ${j.ageUp ? 'Çağ atlama' : unitStats[j.unit!]!.name} '
            '(${j.left.ceil()} sn)  Kuyruk: ${b.queue.length}';
      } else if (b.kind == BuildKind.hut) {
        info = '+5 nüfus';
      } else if (b.kind == BuildKind.storage) {
        info = 'Toplananlar buraya bırakılır';
      } else if (b.kind == BuildKind.farm) {
        info = 'Kalan yiyecek: ${b.amount.floor()}';
      } else if (b.kind == BuildKind.tower) {
        info = 'Yakındaki düşmanlara ok atar';
      }
      return Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                head,
                if (info.isNotEmpty)
                  Text(info,
                      style: const TextStyle(fontSize: 12, color: Colors.white70)),
              ],
            ),
          ),
          ...acts,
        ],
      );
    }

    if (us.isNotEmpty) {
      var nv = 0, ns = 0, na = 0;
      for (final u in us) {
        if (u.kind == UnitKind.villager) {
          nv++;
        } else if (u.kind == UnitKind.spearman) {
          ns++;
        } else {
          na++;
        }
      }
      final parts = <String>[];
      if (nv > 0) parts.add('$nv İnsan');
      if (ns > 0) parts.add('$ns Mızraklı');
      if (na > 0) parts.add('$na Okçu');
      String? name;
      if (us.length == 1) name = us.first.name;
      final title =
          '${name != null ? '$name  ' : ''}${parts.join(', ')}';
      final acts = <Widget>[];
      if (nv > 0) {
        for (final k in [
          BuildKind.hut,
          BuildKind.storage,
          BuildKind.tent,
          BuildKind.farm,
          BuildKind.tower,
        ]) {
          final s = buildStats[k]!;
          final ageOk = f.age >= s.minAge;
          final afford = f.wood >= s.wood && f.stone >= s.stone;
          acts.add(_act(
              s.name,
              ageOk ? _costStr(wood: s.wood, stone: s.stone) : 'Çağ ${s.minAge}',
              ageOk && afford,
              () => _startPlacing(k)));
        }
      }
      acts.add(_act('Bırak', '', true, () => setState(sel.clear)));
      return Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(title,
                maxLines: 3,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: acts),
            ),
          ),
        ],
      );
    }

    return const Text(
      'Bir insana veya Ocak\'a dokun. Boş yere dokunmak seçimi bırakır.',
      style: TextStyle(fontSize: 12, color: Colors.white60),
    );
  }

  Widget _minimap() {
    const size = 112.0;
    void jump(Offset p) {
      final wx = p.dx / size * worldW;
      final wy = p.dy / size * worldH;
      setState(() => _centerOn(wx, wy));
    }

    return GestureDetector(
      onTapDown: (d) => jump(d.localPosition),
      onPanUpdate: (d) => jump(d.localPosition),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white54),
          borderRadius: BorderRadius.circular(6),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: CustomPaint(
            painter: MiniPainter(game, camX, camY, view.width / zoom,
                view.height / zoom, size),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (ctx, c) {
          view = Size(c.maxWidth, c.maxHeight);
          if (!_centered) {
            _centerOnHome();
            _centered = true;
          }
          _clampCam();
          Offset? ghost;
          var ghostOk = false;
          if (placing != null) {
            ghost = _screenCenterWorld;
            ghostOk =
                game.canPlace(Team.player, placing!, ghost.dx, ghost.dy) == null;
          }
          Rect? box;
          if (boxA != null && boxB != null) box = Rect.fromPoints(boxA!, boxB!);
          final won = game.winner == Team.player;
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _onTap(d.localPosition),
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: _onScaleUpdate,
                  onScaleEnd: _onScaleEnd,
                  child: CustomPaint(
                    painter: WorldPainter(game, camX, camY, zoom, Set<int>.of(sel),
                        ghost, placing, ghostOk, box),
                    size: Size.infinite,
                  ),
                ),
              ),
              Positioned.fill(
                child: SafeArea(
                  child: Stack(
                    children: [
                      Positioned(left: 4, right: 4, top: 4, child: _topBar()),
                      Positioned(
                        left: 4,
                        top: 42,
                        child: Column(
                          children: [
                            _roundBtn(
                              const Icon(Icons.highlight_alt, size: 20),
                              () => setState(() => selectMode = !selectMode),
                              active: selectMode,
                            ),
                            _roundBtn(
                              Text('${speed}x',
                                  style: const TextStyle(
                                      fontSize: 13, fontWeight: FontWeight.bold)),
                              () => setState(() => speed = speed == 1 ? 2 : 1),
                              active: speed == 2,
                            ),
                            _roundBtn(
                              Icon(paused ? Icons.play_arrow : Icons.pause, size: 20),
                              () => setState(() => paused = !paused),
                              active: paused,
                            ),
                            _roundBtn(const Icon(Icons.person_search, size: 20),
                                _selectIdleVillager),
                            _roundBtn(
                                const Icon(Icons.shield, size: 20), _selectArmy),
                            _roundBtn(const Icon(Icons.home, size: 20), () {
                              setState(_centerOnHome);
                            }),
                          ],
                        ),
                      ),
                      Positioned(right: 4, top: 42, child: _minimap()),
                      Positioned(
                        left: 48,
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(minHeight: 52),
                          decoration: BoxDecoration(
                            color: const Color(0xB3000000),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: _panelBody(),
                        ),
                      ),
                      if (game.messageTimer > 0)
                        Positioned(
                          top: 42,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xD9000000),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(game.message,
                                  style: const TextStyle(fontSize: 14)),
                            ),
                          ),
                        ),
                      if (placing != null)
                        const Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: Icon(Icons.add, color: Colors.white70, size: 28),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (game.winner != null)
                Positioned.fill(
                  child: Container(
                    color: const Color(0xB3000000),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            won ? 'ZAFER!' : 'YENİLGİ',
                            style: TextStyle(
                              fontSize: 42,
                              fontWeight: FontWeight.w900,
                              color: won
                                  ? const Color(0xFFF2D49B)
                                  : const Color(0xFFFF8A80),
                            ),
                          ),
                          Text(
                            won
                                ? 'Karşı kabilenin Ocağı yıkıldı.'
                                : 'Ocağın yıkıldı.',
                            style: const TextStyle(fontSize: 16),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FilledButton(
                                onPressed: _restart,
                                child: const Text('Yeniden Başla'),
                              ),
                              const SizedBox(width: 10),
                              OutlinedButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('Menü'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ===================================================================== çizim

class WorldPainter extends CustomPainter {
  final Game g;
  final double camX, camY, zoom;
  final Set<int> sel;
  final Offset? ghost;
  final BuildKind? ghostKind;
  final bool ghostOk;
  final Rect? box;

  WorldPainter(this.g, this.camX, this.camY, this.zoom, this.sel, this.ghost,
      this.ghostKind, this.ghostOk, this.box);

  static final Map<String, TextPainter> _tp = {};
  static final List<Offset> _patches = _makePatches();

  static List<Offset> _makePatches() {
    final r = Random(3);
    return List<Offset>.generate(
        160, (_) => Offset(r.nextDouble() * worldW, r.nextDouble() * worldH));
  }

  static const Color _playerCol = Color(0xFF3F7FD6);
  static const Color _enemyCol = Color(0xFFD64545);

  void _text(Canvas c, String s, double size, Offset center,
      {Color color = Colors.white, FontWeight w = FontWeight.normal}) {
    final key = '$s|$size|${color.hashCode}|${w == FontWeight.bold}';
    var tp = _tp[key];
    if (tp == null) {
      tp = TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(fontSize: size, color: color, fontWeight: w)),
        textDirection: TextDirection.ltr,
      )..layout();
      if (_tp.length > 400) _tp.clear();
      _tp[key] = tp;
    }
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _bar(Canvas c, double cx, double cy, double w, double frac, Color col) {
    final r = Rect.fromLTWH(cx - w / 2, cy, w, 4);
    c.drawRect(r, Paint()..color = const Color(0xAA000000));
    c.drawRect(Rect.fromLTWH(r.left, r.top, w * frac.clamp(0.0, 1.0), 4),
        Paint()..color = col);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1E2616));
    canvas.save();
    canvas.scale(zoom);
    canvas.translate(-camX, -camY);

    final vw = size.width / zoom, vh = size.height / zoom;
    final view = Rect.fromLTWH(camX - 80, camY - 80, vw + 160, vh + 160);

    canvas.drawRect(const Rect.fromLTWH(0, 0, worldW, worldH),
        Paint()..color = const Color(0xFF6E9150));
    final patchPaint = Paint()..color = const Color(0x14000000);
    for (final p in _patches) {
      if (view.contains(p)) canvas.drawCircle(p, 40 + (p.dx % 30), patchPaint);
    }
    final gridPaint = Paint()
      ..color = const Color(0x10000000)
      ..strokeWidth = 1;
    var gx = (camX / 200).floor() * 200.0;
    while (gx < camX + vw) {
      canvas.drawLine(Offset(gx, camY), Offset(gx, camY + vh), gridPaint);
      gx += 200;
    }
    var gy = (camY / 200).floor() * 200.0;
    while (gy < camY + vh) {
      canvas.drawLine(Offset(camX, gy), Offset(camX + vw, gy), gridPaint);
      gy += 200;
    }
    canvas.drawRect(
        const Rect.fromLTWH(0, 0, worldW, worldH),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color(0xFF3B2A14));

    final res = <ResNode>[];
    final blds = <Building>[];
    final units = <Unit>[];
    for (final e in g.ents.values) {
      if (e.dead) continue;
      if (!view.contains(Offset(e.x, e.y))) continue;
      if (e is ResNode) {
        res.add(e);
      } else if (e is Building) {
        blds.add(e);
      } else if (e is Unit) {
        units.add(e);
      }
    }
    for (final r in res) {
      _drawRes(canvas, r);
    }
    blds.sort((a, b) => a.y.compareTo(b.y));
    for (final b in blds) {
      _drawBuilding(canvas, b);
    }
    units.sort((a, b) => a.y.compareTo(b.y));
    for (final u in units) {
      _drawUnit(canvas, u);
    }
    final pp = Paint()
      ..color = const Color(0xFFFFE082)
      ..strokeWidth = 2;
    for (final p in g.projs) {
      canvas.drawLine(Offset(p.x1, p.y1), Offset(p.x2, p.y2), pp);
    }

    if (ghost != null && ghostKind != null) {
      final s = buildStats[ghostKind!]!;
      final rect = Rect.fromCenter(
          center: ghost!, width: s.size, height: s.size);
      canvas.drawRect(
          rect,
          Paint()
            ..color = ghostOk
                ? const Color(0x8844FF44)
                : const Color(0x88FF4444));
      _text(canvas, _buildEmoji(ghostKind!), s.size * 0.6, ghost!);
    }
    canvas.restore();

    if (box != null) {
      canvas.drawRect(box!, Paint()..color = const Color(0x2200FF88));
      canvas.drawRect(
          box!,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFF00FF88));
    }
  }

  static const Map<BuildKind, String> _emojis = {
    BuildKind.hearth: '🔥',
    BuildKind.hut: '🛖',
    BuildKind.storage: '📦',
    BuildKind.tent: '⚔️',
    BuildKind.farm: '🌾',
    BuildKind.tower: '🗼',
  };

  String _buildEmoji(BuildKind k) => _emojis[k] ?? '🏠';

  void _drawRes(Canvas c, ResNode r) {
    final o = Offset(r.x, r.y);
    if (r.type == ResType.wood) {
      c.drawCircle(o, r.radius, Paint()..color = const Color(0x552E6B2E));
      _text(c, '🌲', r.radius * 2.1, o);
    } else if (r.type == ResType.food) {
      c.drawCircle(o, r.radius, Paint()..color = const Color(0xFF3F7A33));
      _text(c, '🍓', r.radius * 1.5, o);
    } else {
      c.drawCircle(o, r.radius, Paint()..color = const Color(0xFF8C8C8C));
      c.drawCircle(o + const Offset(-4, -3), r.radius * 0.55,
          Paint()..color = const Color(0xFFB5B5B5));
    }
  }

  void _drawBuilding(Canvas c, Building b) {
    final s = buildStats[b.kind]!;
    final rect = Rect.fromCenter(
        center: Offset(b.x, b.y), width: s.size, height: s.size);
    final col = b.team == Team.player ? _playerCol : _enemyCol;
    final base = b.kind == BuildKind.farm
        ? const Color(0xFFB9A24A)
        : const Color(0xFF8D6E3F);
    c.drawRect(
        rect, Paint()..color = b.built ? base : base.withAlpha(120));
    c.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = col);
    _text(c, _buildEmoji(b.kind), s.size * 0.62, Offset(b.x, b.y));
    if (!b.built) {
      _bar(c, b.x, b.y + s.size / 2 + 3, s.size, b.progress,
          const Color(0xFFFFD54F));
    } else if (b.hp < b.maxHp) {
      _bar(c, b.x, b.y - s.size / 2 - 7, s.size, b.hp / b.maxHp,
          const Color(0xFF66BB6A));
    }
    if (b.queue.isNotEmpty && b.built) {
      final j = b.queue.first;
      _bar(c, b.x, b.y + s.size / 2 + 3, s.size, 1 - j.left / j.total,
          const Color(0xFF4FC3F7));
    }
    if (sel.contains(b.id)) {
      c.drawRect(
          rect.inflate(5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFFFFEB3B));
    }
  }

  void _drawUnit(Canvas c, Unit u) {
    final o = Offset(u.x, u.y);
    final col = u.team == Team.player ? _playerCol : _enemyCol;
    c.drawCircle(o, u.radius, Paint()..color = col);
    c.drawCircle(
        o,
        u.radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0x88FFFFFF));
    String em;
    if (u.kind == UnitKind.villager) {
      if (u.name == 'Adem') {
        em = '🧔';
      } else if (u.name == 'Havva') {
        em = '👩';
      } else {
        em = u.id % 2 == 0 ? '🧑' : '👩';
      }
    } else if (u.kind == UnitKind.spearman) {
      em = '🗡️';
    } else {
      em = '🏹';
    }
    _text(c, em, u.radius * 1.5, o);
    if (u.cargo > 0) {
      final cc = u.cargoType == ResType.food
          ? const Color(0xFFFF5252)
          : (u.cargoType == ResType.wood
              ? const Color(0xFF8D6E63)
              : const Color(0xFFBDBDBD));
      c.drawCircle(o + Offset(u.radius * 0.8, -u.radius * 0.8), 4, Paint()..color = cc);
    }
    if (u.hp < u.maxHp) {
      _bar(c, u.x, u.y - u.radius - 8, 24, u.hp / u.maxHp,
          const Color(0xFF66BB6A));
    }
    if (u.name != null) {
      _text(c, u.name!, 10, o + Offset(0, -u.radius - 14),
          w: FontWeight.bold);
    }
    if (sel.contains(u.id)) {
      c.drawCircle(
          o,
          u.radius + 4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xFFFFEB3B));
    }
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
      final o = Offset(e.x * k, e.y * k);
      if (e is ResNode) {
        final col = e.type == ResType.wood
            ? const Color(0xFF2E6B2E)
            : (e.type == ResType.food
                ? const Color(0xFFE57373)
                : const Color(0xFFBDBDBD));
        canvas.drawRect(Rect.fromCenter(center: o, width: 1.5, height: 1.5),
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
                  : const Color(0xFFFF8A80));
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
