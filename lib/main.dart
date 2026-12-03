import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game.dart';
import 'painters.dart';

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
      title: 'Dartex Age',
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
            '• Soldaki "Askerler", "Köylüler" ve "Hepsi" düğmeleri o birimlerin tamamını seçer. Sonra haritada bir yere dokun: hepsi oraya gider. Düşmana dokun: hepsi saldırır. Ağaca veya madene dokun: köylüler toplamaya başlar.\n'
            '• "Kutu seç" düğmesini açarsan parmağını sürükleyerek bir bölgedeki birimleri seçersin.\n'
            '• Seçili insanla ağaca, çalıya, taşa veya sarı parlayan altın damarına dokun: toplamaya başlar.\n'
            '• Altın; Okçu üretmek ve Bakır Çağına geçmek için gerekir.\n'
            '• Boş yere dokun: seçili birimler oraya yürür.\n'
            '• Düşmana dokun: seçili birimler saldırır.\n'
            '• Ocak\'a dokun: yeni insan üret veya çağ atla.\n'
            '• İnsan seçiliyken alttan Kulübe, Depo, Savaş Çadırı kur. '
            'Yeri seçmek için haritayı kaydır, ortadaki işaret binanın yeri olur, sonra "İnşa Et"e bas.\n'
            '• Savaş Çadırı\'nda Mızraklı, Okçu, Atlı ve Koçbaşı üretilir. Mızraklı atlılara karşı çok güçlüdür; Koçbaşı sadece binalara saldırır.\n'
            '• Binan hasar alırsa köylüleri seçip binaya dokun: çekiçle tamir ederler (biraz odun harcar).\n'
            '• İbadethane (Tarım Çağı) yakınındaki yaralı askerleri ve köylüleri iyileştirir.\n'
            '• İbadethane\'de Din Adamı yetiştir: ordunla birlikte gezer, yanındaki yaralılara can verir. Savaşmaz, onu koru!\n'
            '• Geyiklere dokunarak avla: ölen geyik et bırakır, köylüler toplar. Kurtlara dikkat, köylülere saldırırlar!\n'
            '• Demirci\'de toplama hızını, asker canını ve saldırısını artıran geliştirmeler yapılır.\n'
            '• Nüfus dolunca Kulübe yap.\n'
            '• Ocak\'ı veya Savaş Çadırı\'nı seçip haritaya dokun: yeni çıkan birimler bayrağın olduğu yere gider. Ağaca veya madene dokunursan yeni köylüler orada çalışmaya başlar.\n\n'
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
                    'DARTEX AGE',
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
                  const Text('Zorluk seç ve başla:',
                      style: TextStyle(fontSize: 14, color: Color(0xFFD8C9A8))),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final d in Difficulty.values)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: d == Difficulty.kolay
                                  ? const Color(0xFF4E8A3A)
                                  : (d == Difficulty.orta
                                      ? const Color(0xFFB8862B)
                                      : const Color(0xFFB0413E)),
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => GamePage(diff: d),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              child: Text(diffNames[d.index],
                                  style: const TextStyle(
                                      fontSize: 17, color: Colors.white)),
                            ),
                          ),
                        ),
                    ],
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
  final Difficulty diff;
  const GamePage({super.key, required this.diff});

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
    game = Game(DateTime.now().millisecondsSinceEpoch & 0xffff, widget.diff);
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fogImg?.dispose();
    super.dispose();
  }

  Faction get me => game.me;

  ui.Image? _fogImg;
  int _fogVer = -1;
  bool _fogBusy = false;

  void _refreshFog() {
    if (_fogBusy || game.fogVersion == _fogVer) return;
    _fogBusy = true;
    final ver = game.fogVersion;
    final g0 = game;
    final px = Uint8List(fogN * fogN * 4);
    for (var i = 0; i < fogN * fogN; i++) {
      px[i * 4] = 13;
      px[i * 4 + 1] = 15;
      px[i * 4 + 2] = 10;
      px[i * 4 + 3] =
          g0.visible[i] ? 0 : (g0.explored[i] ? 125 : 255);
    }
    ui.decodeImageFromPixels(px, fogN, fogN, ui.PixelFormat.rgba8888, (img) {
      _fogBusy = false;
      if (!mounted || !identical(g0, game)) {
        img.dispose();
        return;
      }
      _fogImg?.dispose();
      _fogImg = img;
      _fogVer = ver;
    });
  }

  void _tick(Duration t) {
    _refreshFog();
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
    final mx = placing != null ? max(0.0, vw / 2 - 30) : 0.0;
    final my = placing != null ? max(0.0, vh / 2 - 30) : 0.0;
    if (vw >= worldW + 2 * mx) {
      camX = (worldW - vw) / 2;
    } else {
      camX = camX.clamp(-mx, worldW - vw + mx).toDouble();
    }
    if (vh >= worldH + 2 * my) {
      camY = (worldH - vh) / 2;
    } else {
      camY = camY.clamp(-my, worldH - vh + my).toDouble();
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
      if (e.team != Team.player && e is Unit && !game.seen(e.x, e.y)) continue;
      if (!game.known(e.x, e.y)) continue;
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
        if (hit.kind != BuildKind.farm && hit.hp < hit.maxHp) {
          for (final u in villagers) {
            game.orderBuild(u, hit);
          }
          _toast('${villagers.length} köylü tamire gidiyor');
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

    final sb = _selBuilding();
    if (units.isEmpty &&
        sb != null &&
        sb.built &&
        (sb.kind == BuildKind.hearth || sb.kind == BuildKind.tent) &&
        (hit == null || hit is ResNode)) {
      sb.hasRally = true;
      sb.rallyX = wp.dx;
      sb.rallyY = wp.dy;
      sb.rallyTarget = hit is ResNode ? hit.id : -1;
      _toast(hit is ResNode
          ? 'Yeni köylüler buradan toplayacak'
          : 'Toplanma noktası belirlendi');
      return;
    }

    if (units.isEmpty) {
      sel.clear();
      return;
    }

    if (hit is Unit && hit.team == Team.nature) {
      for (final u in units) {
        if (u.kind != UnitKind.ram) game.orderAttack(u, hit);
      }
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
      game = Game(DateTime.now().millisecondsSinceEpoch & 0xffff, widget.diff);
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

  void _selectWhere(bool Function(Unit u) test, String what) {
    final ids = <int>[];
    for (final e in game.ents.values) {
      if (e is Unit && !e.dead && e.team == Team.player && test(e)) {
        ids.add(e.id);
      }
    }
    if (ids.isEmpty) {
      _toast('Hiç $what yok');
      return;
    }
    setState(() {
      sel
        ..clear()
        ..addAll(ids);
      placing = null;
    });
    _toast('${ids.length} $what seçildi. Gitmeleri için haritaya dokun');
  }

  void _selectArmy() =>
      _selectWhere((u) => u.kind != UnitKind.villager, 'asker');

  void _selectVillagers() =>
      _selectWhere((u) => u.kind == UnitKind.villager, 'köylü');

  void _selectEveryone() => _selectWhere((u) => true, 'birim');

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

  String _costStr({int food = 0, int wood = 0, int stone = 0, int gold = 0}) {
    final p = <String>[];
    if (gold > 0) p.add('$gold🪙');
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

  Widget _sideBtn(IconData icon, String label, VoidCallback onTap,
      {bool active = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4, right: 4),
      child: Material(
        color: active ? const Color(0xFFB8862B) : const Color(0xB3000000),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: SizedBox(
            width: 58,
            height: 40,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18),
                Text(label,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 10, height: 1.1)),
              ],
            ),
          ),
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
          chip('🪙 ${f.gold.floor()}'),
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
          acts.add(_act('Çağ Atla', _costStr(food: ageFood[n], wood: ageWood[n], stone: ageStone[n], gold: ageGold[n]),
              f.food >= ageFood[n] && f.wood >= ageWood[n] && f.stone >= ageStone[n] && f.gold >= ageGold[n], () {
            final e = game.ageUp(Team.player, b);
            if (e != null) {
              _toast(e);
            } else {
              _toast('${ageNames[n]} için araştırma başladı');
            }
          }));
        }
      } else if (b.built && b.kind == BuildKind.tent) {
        for (final k in [
          UnitKind.spearman,
          UnitKind.archer,
          UnitKind.horseman,
          UnitKind.ram,
        ]) {
          final st = unitStats[k]!;
          final ageOk = f.age >= st.minAge;
          acts.add(_act(st.name, ageOk ? _costStr(food: st.food, wood: st.wood, gold: st.gold) : 'Çağ ${st.minAge}',
              ageOk && f.food >= st.food && f.wood >= st.wood && f.gold >= st.gold, () {
            final e = game.train(Team.player, b, k);
            if (e != null) _toast(e);
          }));
        }
      } else if (b.built && b.kind == BuildKind.temple) {
        final st = unitStats[UnitKind.priest]!;
        acts.add(_act(st.name, _costStr(food: st.food, gold: st.gold),
            f.food >= st.food && f.gold >= st.gold, () {
          final e = game.train(Team.player, b, UnitKind.priest);
          if (e != null) _toast(e);
        }));
      } else if (b.built && b.kind == BuildKind.smith) {
        for (final k in Tech.values) {
          final ti = techInfo[k]!;
          final done = f.techs.contains(k);
          final busy = b.queue.any((j) => j.tech == k);
          final ageOk = f.age >= ti.minAge;
          final afford = f.food >= ti.food && f.wood >= ti.wood && f.gold >= ti.gold;
          acts.add(_act(
              ti.name,
              done
                  ? '✓ ${ti.desc}'
                  : (busy
                      ? 'Araştırılıyor'
                      : (ageOk
                          ? _costStr(food: ti.food, wood: ti.wood, gold: ti.gold)
                          : 'Çağ ${ti.minAge}')),
              !done && !busy && ageOk && afford, () {
            if (done) {
              _toast('${ti.name}: ${ti.desc} (geliştirildi)');
              return;
            }
            final e = game.research(Team.player, b, k);
            _toast(e ?? '${ti.name} araştırılıyor: ${ti.desc}');
          }));
        }
      }
      var info = '';
      if (b.queue.isNotEmpty) {
        final j = b.queue.first;
        final what = j.ageUp
            ? 'Çağ atlama'
            : (j.tech != null ? techInfo[j.tech]!.name : unitStats[j.unit!]!.name);
        info = 'Üretimde: $what '
            '(${j.left.ceil()} sn)  Kuyruk: ${b.queue.length}';
      } else if (b.built &&
          (b.kind == BuildKind.hearth || b.kind == BuildKind.tent)) {
        info = b.hasRally
            ? 'Bayrak: yeni birimler oraya gider. Değiştirmek için haritaya dokun'
            : 'Haritaya dokun: yeni birimlerin gideceği yeri seç';
      } else if (b.kind == BuildKind.hut) {
        info = '+5 nüfus';
      } else if (b.kind == BuildKind.storage) {
        info = 'Toplananlar buraya bırakılır';
      } else if (b.kind == BuildKind.farm) {
        info = 'Kalan yiyecek: ${b.amount.floor()}';
      } else if (b.kind == BuildKind.tower) {
        info = 'Yakındaki düşmanlara ok atar';
      } else if (b.kind == BuildKind.smith) {
        info = 'Geliştirmeler burada araştırılır';
      } else if (b.kind == BuildKind.temple) {
        info = 'Yakındaki birimleri iyileştirir';
      }
      if (b.built && b.hp < b.maxHp && b.queue.isEmpty) {
        info = 'Hasarlı! Köylü seçip binaya dokun: tamir eder';
      }
      return Row(
        children: [
          SizedBox(
            width: 150,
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
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: acts),
            ),
          ),
        ],
      );
    }

    if (us.isNotEmpty) {
      final counts = <UnitKind, int>{};
      for (final u in us) {
        counts[u.kind] = (counts[u.kind] ?? 0) + 1;
      }
      final nv = counts[UnitKind.villager] ?? 0;
      final parts = <String>[];
      for (final k in UnitKind.values) {
        final n = counts[k];
        if (n == null) continue;
        parts.add('$n ${k == UnitKind.villager ? 'İnsan' : unitStats[k]!.name}');
      }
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
          BuildKind.smith,
          BuildKind.temple,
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
                        ghost, placing, ghostOk, box, _fogImg),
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
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(
                              children: [
                                _sideBtn(Icons.shield, 'Askerler', _selectArmy),
                                _sideBtn(Icons.agriculture, 'Köylüler',
                                    _selectVillagers),
                                _sideBtn(Icons.groups, 'Hepsi', _selectEveryone),
                                _sideBtn(Icons.person_search, 'Boştaki',
                                    _selectIdleVillager),
                                _sideBtn(
                                  Icons.highlight_alt,
                                  'Kutu seç',
                                  () => setState(() => selectMode = !selectMode),
                                  active: selectMode,
                                ),
                              ],
                            ),
                            Column(
                              children: [
                                _sideBtn(Icons.speed, 'Hız ${speed}x',
                                    () => setState(() => speed = speed == 1 ? 2 : 1),
                                    active: speed == 2),
                                _sideBtn(paused ? Icons.play_arrow : Icons.pause,
                                    paused ? 'Devam' : 'Durdur',
                                    () => setState(() => paused = !paused),
                                    active: paused),
                                _sideBtn(Icons.home, 'Ocak', () {
                                  setState(_centerOnHome);
                                }),
                                _sideBtn(Icons.close, 'Bırak',
                                    () => setState(sel.clear)),
                              ],
                            ),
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

