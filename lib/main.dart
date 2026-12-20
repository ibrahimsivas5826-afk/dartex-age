import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'game.dart';
import 'painters.dart';
import 'setup.dart';
import 'sound.dart';

const int buildNo = int.fromEnvironment('BUILD', defaultValue: 0);
const String apkUrl =
    'https://github.com/ibrahimsivas5826-afk/dartex-age/releases/latest/download/dartex-age.apk';

Future<File> saveFile() async {
  final dir = await getApplicationDocumentsDirectory();
  return File('${dir.path}/dartex_age_kayit.json');
}

Future<int?> latestBuild() async {
  try {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    final req = await client.getUrl(Uri.parse(
        'https://api.github.com/repos/ibrahimsivas5826-afk/dartex-age/releases/tags/son-surum'));
    req.headers.set('Accept', 'application/vnd.github+json');
    req.headers.set('User-Agent', 'dartex-age');
    final res = await req.close().timeout(const Duration(seconds: 8));
    final body = await res.transform(utf8.decoder).join();
    client.close();
    if (res.statusCode != 200) return null;
    final j = jsonDecode(body) as Map<String, dynamic>;
    final m = RegExp(r'surum:(\d+)').firstMatch('${j['body'] ?? ''}');
    return m == null ? null : int.parse(m.group(1)!);
  } catch (_) {
    return null;
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Sfx.init();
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
      home: const IntroPage(),
    );
  }
}

// ===================================================================== menü

class MenuPage extends StatefulWidget {
  const MenuPage({super.key});

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  bool _hasSave = false;
  int? _remote;

  @override
  void initState() {
    super.initState();
    _checkSave();
    latestBuild().then((v) {
      if (mounted) setState(() => _remote = v);
    });
  }

  Future<void> _checkSave() async {
    try {
      final f = await saveFile();
      final ok = await f.exists();
      if (mounted) setState(() => _hasSave = ok);
    } catch (_) {}
  }

  Future<void> _continue() async {
    try {
      final f = await saveFile();
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final g = Game.fromJson(j);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => GamePage(diff: g.diff, loaded: g)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Kayıt açılamadı')));
      }
    }
    _checkSave();
  }

  Future<void> _newGame() async {
    final g = await Navigator.of(context)
        .push<Game>(MaterialPageRoute<Game>(builder: (_) => const SetupPage()));
    if (g == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => GamePage(diff: g.diff, loaded: g)));
    _checkSave();
  }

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
            '• İnsan seçiliyken alttaki sekmelerden bina kur: Ekonomi (Kulübe, Kereste Kampı, Maden Kampı, Değirmen, Tarla...), Askeri (Kışla, Okçu Alanı, Ahır...), Savunma (duvar, kule, kale). '
            'Yeri seçmek için haritayı kaydır, ortadaki işaret binanın yeri olur, sonra "İnşa Et"e bas.\n'
            '• Kışla\'da Mızraklı ve Koçbaşı, Okçu Alanı\'nda Okçu, Ahır\'da Keşif Atlısı ve Atlı yetişir. Mızraklı atlılara karşı çok güçlüdür; Koçbaşı sadece binalara saldırır.\n'
            '• Su kenarına Liman kur: Balıkçı Gemisi denizdeki balıkları toplar, Savaş Gemisi sudan ok atar. Gemi seçip balığa dokun: avlamaya başlar.\n'
            '• Odunu Kereste Kampı\'na, altın ve taşı Maden Kampı\'na, yiyeceği Değirmen\'e bırakırlar (Ocak hepsini alır). Kampları kaynağın yanına kur.\n'
            '• Binan hasar alırsa köylüleri seçip binaya dokun: çekiçle tamir ederler (biraz odun harcar).\n'
            '• İbadethane (Tarım Çağı) yakınındaki yaralı askerleri ve köylüleri iyileştirir.\n'
            '• İbadethane\'de Din Adamı yetiştir: ordunla birlikte gezer, yanındaki yaralılara can verir. Savaşmaz, onu koru!\n'
            '• Geyiklere dokunarak avla: ölen geyik et bırakır, köylüler toplar. Kurtlara dikkat, köylülere saldırırlar!\n'
            '• Demirci\'de toplama hızını, asker canını ve saldırısını artıran geliştirmeler yapılır.\n'
            '• Nüfus dolunca Kulübe yap.\n'
            '• Ocak\'ı veya asker binasını seçip haritaya dokun: yeni çıkan birimler bayrağın olduğu yere gider. Ağaca veya madene dokunursan yeni köylüler orada çalışmaya başlar.\n'
            '• Başlangıçta 3 köylün, 1 Keşif Atlın ve 4 koyunun var. Koyunlara köylüyle dokun: kesilir, köylüler eti toplar. Keşif Atlısı ile haritayı keşfet.\n'
            '• Düşman köyüne saldırınca köylülerin "Alarm" ile Ocak\'a sığınır. İçerideki her 2 köylü Ocak\'ın attığı oka 1 ok ekler. Tehlike geçince "Alarmı Kapat".\n'
            '• Ocak\'ta Dokuma (köylü canı) ve El Arabası (daha çok taşıma, daha hızlı yürüme) geliştir.\n'
            '• Pazar\'da yiyecek, odun ve taşı altınla al ya da altın karşılığı sat. Fiyatlar alıp sattıkça değişir.\n'
            '• Güç dengesi: Mızraklı atlılara, Atlı okçulara, Okçu mızraklılara karşı üstündür.\n'
            '• Duvar: köylü seç, "Çit Duvar" ya da "Taş Duvar"a bas. İşareti başlangıca getirip "Başlangıç", sonra bitişe getirip "İnşa Et". Düşman duvardan geçemez, yıkmak zorunda kalır. Kapı yapana kadar senin birimlerin kendi duvarından geçebilir.\n'
            '• Kapı: bir duvar parçasına dokun, "Kapı Yap"a bas. Kapın olduğunda duvarlar senin birimlerini de durdurur; birimlerin en uygun kapıya yönelip oradan geçer.\n'
            '• Yıkılan duvarın yerine yeniden duvar çekince parçalar boşluğa tam oturur.\n'
            '• Bina yıkmak: binana dokun, "Yık"a iki kez bas. Bitmemiş inşaatın bedeli geri gelir.\n'
            '• Kale (Bakır Çağı): çok sağlam, uzağa 5 ok birden atar, Muhafız yetiştirir. Demir Çağı\'nda binaları çok uzaktan yıkan Mancınık yapar.\n'
            '• Göller: birimler etrafından dolaşır. Köylüyle kıyıdaki balığa dokun, kıyıdan balık tutar.\n'
            '• Demir Çağı: Demirci\'de Demir Kılıç ve Zincir Zırh, askerlerin demir miğfer takar.\n'
            '• Anıt (Demir Çağı, 1000 odun + 1000 taş): bitince 5 dakika ayakta kalırsa oyunu kazanırsın. Rakip de anıt dikebilir, onu yıkmalısın!\n'
            '• Sağ üstteki hoparlöre dokunarak sesi açıp kapatabilirsin.',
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
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB8862B),
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
                    onPressed: _newGame,
                    icon: const Icon(Icons.flag, color: Colors.white),
                    label: const Text('Yeni Oyun Kur',
                        style: TextStyle(fontSize: 19, color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_hasSave)
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF3F7FD6)),
                            onPressed: _continue,
                            icon: const Icon(Icons.play_arrow, color: Colors.white),
                            label: const Text('Devam Et',
                                style: TextStyle(color: Colors.white)),
                          ),
                        ),
                      OutlinedButton(
                        onPressed: () => _help(context),
                        child: const Text('Nasıl Oynanır?'),
                      ),
                    ],
                  ),
                  if (_remote != null && buildNo > 0 && _remote! > buildNo)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Material(
                        color: const Color(0xFF2E7D32),
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => launchUrl(Uri.parse(apkUrl),
                              mode: LaunchMode.externalApplication),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            child: Text('🎉 Yeni sürüm var! İndirmek için dokun',
                                style: TextStyle(fontSize: 15, color: Colors.white)),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(buildNo > 0 ? 'Sürüm $buildNo' : '',
                      style: const TextStyle(fontSize: 11, color: Colors.white38)),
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
  final Game? loaded;
  const GamePage({super.key, required this.diff, this.loaded});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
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
  int _demolishArm = -1;
  Offset? wallStart;
  bool paused = false;
  int _buildTab = 0;
  static const List<List<String>> _buildTabs = [
    ['🌾', 'Ekonomi'],
    ['⚔️', 'Askeri'],
    ['🏰', 'Savunma'],
  ];
  static const List<List<BuildKind>> _buildLists = [
    [
      BuildKind.hut,
      BuildKind.lumber,
      BuildKind.mine,
      BuildKind.mill,
      BuildKind.dock,
      BuildKind.farm,
      BuildKind.market,
      BuildKind.smith,
      BuildKind.wonder,
    ],
    [
      BuildKind.tent,
      BuildKind.archery,
      BuildKind.stable,
      BuildKind.temple,
      BuildKind.castle,
    ],
    [
      BuildKind.palisade,
      BuildKind.wall,
      BuildKind.tower,
      BuildKind.castle,
    ],
  ];
  Offset? boxA, boxB;

  @override
  void initState() {
    super.initState();
    game = widget.loaded ??
        Game(DateTime.now().millisecondsSinceEpoch & 0xffff, widget.diff);
    _ticker = createTicker(_tick)..start();
    Sfx.startMusic();
    WidgetsBinding.instance.addObserver(this);
  }

  double _saveTimer = 0;

  Future<void> _save() async {
    try {
      final f = await saveFile();
      if (game.winner != null) {
        if (await f.exists()) await f.delete();
        return;
      }
      await f.writeAsString(jsonEncode(game.toJson()));
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _save();
      Sfx.stopMusic();
    } else if (state == AppLifecycleState.resumed && game.winner == null) {
      Sfx.startMusic();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Sfx.stopMusic();
    _save();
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
    final px = buildFogPixels(g0);
    ui.decodeImageFromPixels(px, fogN * fogUp, fogN * fogUp, ui.PixelFormat.rgba8888, (img) {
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

  bool _endPlayed = false;

  void _playSounds() {
    if (game.sfx.isEmpty) return;
    final vr = Rect.fromLTWH(camX - 150, camY - 150, view.width / zoom + 300,
        view.height / zoom + 300);
    for (final ev in game.sfx) {
      if (ev.x < 0 || vr.contains(Offset(ev.x, ev.y))) Sfx.play(ev.name);
    }
    game.sfx.clear();
  }

  void _tick(Duration t) {
    _refreshFog();
    _playSounds();
    if (game.winner != null && !_endPlayed) {
      _endPlayed = true;
      Sfx.stopMusic();
      Sfx.play(game.winner == Team.player ? 'win' : 'lose');
    }
    final dts = (t - _last).inMicroseconds / 1e6;
    if (dts > 0 && dts < 1) {
      _saveTimer += dts;
      if (_saveTimer > 30) {
        _saveTimer = 0;
        _save();
      }
    }
    var dt = (t - _last).inMicroseconds / 1e6;
    _last = t;
    if (dt > 0.1) dt = 0.1;
    if (dt < 0) dt = 0;
    if (!paused) {
      final steps = game.gameSpeed.ceil().clamp(1, 4);
      final sdt = dt * game.gameSpeed / steps;
      for (var i = 0; i < steps; i++) {
        game.update(sdt);
      }
    }
    sel.removeWhere((id) {
      final e = game.ents[id];
      return e == null || e.dead;
    });
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ kamera

  Cam3D get _cam3 => Cam3D(camX, camY, zoom, view.width, view.height, view3d);
  Offset _toWorld(Offset s) => _cam3.toWorld(s);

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

  /// 3B görünümde dokunulan nesne: ekranda çizildiği yere göre bulunur.
  Entity? _hitScreen(Offset sp) {
    final cam = _cam3;
    Entity? best;
    var bs = 1e9;
    for (final e in game.ents.values) {
      if (e.dead) continue;
      if (e.team != Team.player && e is Unit && !game.seen(e.x, e.y)) continue;
      if (!game.known(e.x, e.y)) continue;
      final k = cam.scaleAt(e.y);
      final q = cam.toScreen(e.x, e.y);
      // nesnenin gövdesi ayağının biraz yukarısındadır
      final lift = e is Unit ? 14.0 : (e is Building ? e.radius * 0.35 : 10.0);
      final cx = q.dx, cy = q.dy - lift * k;
      double d;
      if (e is Building) {
        d = max((sp.dx - cx).abs(), (sp.dy - cy).abs()) / k - e.radius;
      } else {
        d = sqrt(pow(sp.dx - cx, 2) + pow(sp.dy - cy, 2)) / k - e.radius;
      }
      final pad = e is Unit ? 14.0 : 8.0;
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

  void _moveGroup(List<Unit> us, Offset wp) => game.groupMove(us, wp.dx, wp.dy);

  void _onTap(Offset sp) {
    _demolishArm = -1;
    if (game.winner != null || placing != null) return;
    final wp = _toWorld(sp);
    final hit = view3d ? _hitScreen(sp) : _hit(wp);
    final units = _selUnits();
    final villagers =
        units.where((u) => u.kind == UnitKind.villager).toList();

    if (hit is Unit &&
        hit.kind == UnitKind.sheep &&
        hit.team == Team.player &&
        villagers.isNotEmpty) {
      for (final u in villagers) {
        game.orderAttack(u, hit);
      }
      return;
    }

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
        trainsAt(sb.kind).isNotEmpty &&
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

    if (hit != null && isBot(hit.team)) {
      for (final u in units) {
        game.orderAttack(u, hit);
      }
      return;
    }

    if (hit is ResNode && game.resTypeOf(hit) != null) {
      final others = <Unit>[];
      for (final u in units) {
        if (u.kind == UnitKind.villager ||
            (u.kind == UnitKind.fishShip && game.isWater(hit.x, hit.y))) {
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

  Widget _statsTable() {
    final p = game.fac[Team.player]!;
    // botların toplamı (birden fazla bot varsa)
    final bf = [for (final t in game.bots) game.fac[t]!];
    final e = Faction(0, 0, 0)
      ..gathered = bf.fold(0.0, (a, f) => a + f.gathered)
      ..trained = bf.fold(0, (a, f) => a + f.trained)
      ..kills = bf.fold(0, (a, f) => a + f.kills)
      ..razed = bf.fold(0, (a, f) => a + f.razed)
      ..age = bf.fold(1, (a, f) => max(a, f.age));
    final secs = game.time.floor();
    TableRow row(String a, String b, String c, {bool head = false}) {
      final st = TextStyle(
          fontSize: 14,
          fontWeight: head ? FontWeight.bold : FontWeight.normal,
          color: head ? const Color(0xFFF2D49B) : Colors.white);
      Widget cell(String t) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          child: Text(t, style: st));
      return TableRow(children: [cell(a), cell(b), cell(c)]);
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0x55000000),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        children: [
          row('', 'Sen', game.botCount > 1 ? 'Rakipler' : 'Rakip', head: true),
          row('Toplanan kaynak', '${p.gathered.floor()}', '${e.gathered.floor()}'),
          row('Üretilen birim', '${p.trained}', '${e.trained}'),
          row('Öldürülen düşman', '${p.kills}', '${e.kills}'),
          row('Yıkılan bina', '${p.razed}', '${e.razed}'),
          row('Ulaşılan çağ', ageNames[p.age], ageNames[e.age]),
          row('Süre', '${secs ~/ 60} dk ${secs % 60} sn', ''),
        ],
      ),
    );
  }

  void _restartSound() {
    _endPlayed = false;
    Sfx.startMusic();
  }

  void _restart() {
    _restartSound();
    setState(() {
      final old = game;
      var sz = MapSize.medium;
      for (final e in mapSizeInfo.entries) {
        if (e.value[1] == worldW) sz = e.key;
      }
      game = Game(DateTime.now().millisecondsSinceEpoch & 0xffff, old.diff,
          civ: old.civOf(Team.player),
          botCivs: [for (final t in old.bots) old.civOf(t)],
          mapType: old.mapType,
          size: sz,
          bots: old.botCount,
          allied: old.botsAllied);
      game.gameSpeed = old.gameSpeed;
      sel.clear();
      placing = null;
      paused = false;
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
      _selectWhere((u) => isSoldier(u.kind) || u.kind == UnitKind.priest, 'asker');

  void _selectVillagers() =>
      _selectWhere((u) => u.kind == UnitKind.villager, 'köylü');

  void _selectEveryone() => _selectWhere((u) => !isAnimal(u.kind), 'birim');

  void _toggleAlarm() {
    final h = game.findBuilding(Team.player, BuildKind.hearth);
    if (h == null) return;
    if (h.alarm) {
      final n = game.alarmOff(Team.player);
      _toast('Alarm kapandı: $n köylü işe döndü');
    } else {
      final n = game.alarmOn(Team.player);
      _toast('Alarm! $n köylü Ocak\'a sığınıyor');
    }
    setState(() {});
  }

  void _startPlacing(BuildKind k) {
    final err = game.costError(Team.player, k);
    if (err != null) {
      _toast(err);
      return;
    }
    setState(() {
      placing = k;
      wallStart = null;
    });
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
    if (isWall(k)) {
      if (wallStart == null) {
        setState(() => wallStart = c);
        _toast('Şimdi haritayı kaydırıp duvarın bitişini seç');
        return;
      }
      final e = game.placeWall(Team.player, k, wallStart!.dx, wallStart!.dy,
          c.dx, c.dy, villagers);
      if (e != null) {
        _toast(e);
        return;
      }
      setState(() {
        placing = null;
        wallStart = null;
      });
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
            width: sub.length > 13 ? 128 : 98,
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
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.15,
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

  Widget _techAct(Building b, Tech k) {
    final f = me;
    final ti = techInfo[k]!;
    final done = f.techs.contains(k);
    final busy = b.queue.any((j) => j.tech == k);
    final ageOk = f.age >= ti.minAge;
    final afford = f.food >= ti.food && f.wood >= ti.wood && f.gold >= ti.gold;
    return _act(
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
    });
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
          GestureDetector(
            onTap: () async {
              await Sfx.toggle();
              if (mounted) setState(() {});
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Sfx.on ? Icons.volume_up : Icons.volume_off, size: 18),
            ),
          ),
          Text(game.isNight ? '🌙 ' : '☀️ ', style: const TextStyle(fontSize: 13)),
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

    if (placing != null && isWall(placing!)) {
      final k = placing!;
      final c = _screenCenterWorld;
      final st = buildStats[k]!;
      String msg;
      String cost;
      var ok = true;
      if (wallStart == null) {
        msg = '${st.name}: ortadaki işareti duvarın BAŞLANGICINA getir, "Başlangıç"a bas.';
        cost = 'parça başı ${_costStr(wood: st.wood, stone: st.stone)}';
      } else {
        final plan = game.wallPlan(
            Team.player, k, wallStart!.dx, wallStart!.dy, c.dx, c.dy);
        final ce = game.costError(Team.player, k);
        ok = plan.$1 > 0 && ce == null;
        var gaps = 0;
        for (final pt in game.wallPoints(wallStart!.dx, wallStart!.dy, c.dx, c.dy)) {
          if (!game.wallSpotOk(pt.x, pt.y) && !game.wallSpotTaken(pt.x, pt.y)) gaps++;
        }
        msg = '${st.name}: işareti BİTİŞE getir. ${plan.$1} parça';
        if (gaps > 0) msg += ' ⚠ $gaps boşluk (maden/bina)';
        cost = _costStr(wood: plan.$2, stone: plan.$3);
        if (me.wood < plan.$2 || me.stone < plan.$3) {
          msg += ' (kaynak yetene kadar kurulur)';
        }
      }
      return Row(
        children: [
          Expanded(
            child: Text(msg,
                style: const TextStyle(fontSize: 13, color: Colors.white)),
          ),
          _act(wallStart == null ? 'Başlangıç' : 'İnşa Et', cost, ok, _confirmPlace),
          _act('İptal', '', true, () => setState(() {
                placing = null;
                wallStart = null;
              })),
        ],
      );
    }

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
        if (f.age < maxAge) {
          final n = f.age + 1;
          acts.add(_act('Çağ Atla', _costStr(food: ageFood[n], wood: ageWood[n], stone: ageStone[n], gold: ageGold[n]),
              f.food >= ageFood[n] && f.wood >= ageWood[n] && f.stone >= ageStone[n] && f.gold >= ageGold[n], () {
            final miss = <String>[];
            void chk(String name, int need, double have) {
              if (have < need) miss.add('$name ${need - have.floor()}');
            }

            chk('yiyecek', ageFood[n], f.food);
            chk('odun', ageWood[n], f.wood);
            chk('taş', ageStone[n], f.stone);
            chk('altın', ageGold[n], f.gold);
            if (miss.isNotEmpty) {
              _toast('${ageNames[n]} için eksik: ${miss.join(', ')}');
              return;
            }
            final e = game.ageUp(Team.player, b);
            if (e != null) {
              _toast(e);
            } else {
              _toast('${ageNames[n]} için araştırma başladı');
            }
          }));
        }
        acts.add(_act(b.alarm ? 'Alarmı Kapat' : 'Alarm',
            b.alarm ? '${b.garrison.length} içeride' : 'Köylüler sığınır', true,
            _toggleAlarm));
        for (final k in Tech.values) {
          final ti = techInfo[k]!;
          if (ti.at != BuildKind.hearth) continue;
          acts.add(_techAct(b, k));
        }
      } else if (b.built &&
          (b.kind == BuildKind.tent ||
              b.kind == BuildKind.archery ||
              b.kind == BuildKind.stable ||
              b.kind == BuildKind.dock)) {
        for (final k in trainsAt(b.kind)) {
          final st = unitStats[k]!;
          final ageOk = f.age >= st.minAge;
          acts.add(_act(st.name, ageOk ? _costStr(food: st.food, wood: st.wood, gold: st.gold) : 'Çağ ${st.minAge}',
              ageOk && f.food >= st.food && f.wood >= st.wood && f.gold >= st.gold, () {
            final e = game.train(Team.player, b, k);
            if (e != null) _toast(e);
          }));
        }
      } else if (b.built && isWall(b.kind) && b.kind != BuildKind.gate) {
        final stone = b.kind == BuildKind.wall;
        acts.add(_act('Kapı Yap', stone ? '20🪨' : '20🪵',
            stone ? f.stone >= 20 : f.wood >= 20, () {
          final e = game.makeGate(Team.player, b);
          if (e != null) {
            _toast(e);
          } else {
            sel.clear();
            _toast('Kapı yapıldı: senin birimlerin geçer, düşman geçemez');
          }
        }));
      } else if (b.built && b.kind == BuildKind.palisade && b.team == Team.player) {
        final n = game.palisadeLine(b);
        final ageOk = f.age >= 2;
        acts.add(_act('Taş Duvar Yap', ageOk ? _costStr(stone: 6) : 'Çağ 2', ageOk && f.stone >= 6, () {
          final e = game.upgradeWall(Team.player, b);
          if (e != null) _toast(e);
          setState(sel.clear);
        }));
        if (n > 1) {
          acts.add(_act('Tüm Hattı Taş Yap ($n)', ageOk ? _costStr(stone: 6 * n) : 'Çağ 2', ageOk && f.stone >= 6, () {
            final e = game.upgradeWall(Team.player, b, all: true);
            _toast(e ?? 'Çit hattı taş duvara çevrildi');
            setState(sel.clear);
          }));
        }
      } else if (b.built && b.kind == BuildKind.gate && b.team == Team.player) {
        if (b.amount == 0 && f.age >= 2) {
          acts.add(_act('Taş Kapı Yap', _costStr(stone: 6), f.stone >= 6, () {
            final e = game.upgradeWall(Team.player, b);
            if (e != null) _toast(e);
            setState(() {});
          }));
        }
        acts.add(_act(b.locked ? 'Kilidi Aç' : 'Kilitle', b.locked ? '🔓' : '🔒', true, () {
          game.toggleGateLock(Team.player, b);
          setState(() {});
          _toast(b.locked
              ? 'Kapı kilitlendi: kimse geçemez'
              : 'Kapı açıldı: senin birimlerin geçer');
        }));
      } else if (b.built && b.kind == BuildKind.castle) {
        for (final k in [UnitKind.guard, UnitKind.trebuchet]) {
          final st = unitStats[k]!;
          final ageOk = f.age >= st.minAge;
          acts.add(_act(
              st.name,
              ageOk ? _costStr(food: st.food, wood: st.wood, gold: st.gold) : 'Çağ ${st.minAge}',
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
          if (techInfo[k]!.at != BuildKind.smith) continue;
          acts.add(_techAct(b, k));
        }
      } else if (b.built && b.kind == BuildKind.market) {
        for (final r in [ResType.food, ResType.wood, ResType.stone]) {
          final pr = f.price[r.index].round();
          acts.add(_act('${resNames[r.index]} Al', '100 = $pr🪙', f.gold >= pr, () {
            final e = game.trade(Team.player, r, true);
            if (e != null) _toast(e);
          }));
          final sellP = (pr * 0.75).round();
          acts.add(_act('${resNames[r.index]} Sat', '100 → $sellP🪙', true, () {
            final e = game.trade(Team.player, r, false);
            if (e != null) _toast(e);
          }));
        }
      }
      if (b.team == Team.player) {
        final armed = _demolishArm == b.id;
        acts.add(_act(armed ? 'Emin misin?' : 'Yık',
            armed ? 'Yıkmak için bas' : (b.built ? 'Geri ödeme yok' : 'Bedeli geri gelir'),
            true, () {
          if (!armed) {
            setState(() => _demolishArm = b.id);
            _toast('${s.name} yıkılsın mı? Tekrar bas');
            return;
          }
          _demolishArm = -1;
          final e = game.demolish(Team.player, b);
          if (e != null) {
            _toast(e);
          } else {
            sel.clear();
            _toast('${s.name} yıkıldı');
          }
          setState(() {});
        }));
      }
      var info = '';
      if (b.queue.isNotEmpty) {
        final j = b.queue.first;
        final what = j.ageUp
            ? 'Çağ atlama'
            : (j.tech != null ? techInfo[j.tech]!.name : unitStats[j.unit!]!.name);
        info = 'Üretimde: $what '
            '(${j.left.ceil()} sn)  Kuyruk: ${b.queue.length}';
      } else if (b.built && b.kind == BuildKind.market) {
        info = 'Kaynak al-sat. Fiyatlar her işlemde değişir';
      } else if (b.built && b.kind == BuildKind.gate) {
        info = b.locked
            ? 'Kilitli: kimse geçemez'
            : 'Senin birimlerin geçer, düşman geçemez';
      } else if (b.built && isWall(b.kind)) {
        info = 'Bu parçayı kapıya çevirebilirsin';
      } else if (b.built && b.kind == BuildKind.hearth && b.alarm) {
        info = 'Alarm: ${b.garrison.length} köylü içeride, ${1 + b.garrison.length ~/ 2} ok atılıyor';
      } else if (b.built &&
          trainsAt(b.kind).isNotEmpty) {
        info = b.hasRally
            ? 'Bayrak: yeni birimler oraya gider. Değiştirmek için haritaya dokun'
            : 'Haritaya dokun: yeni birimlerin gideceği yeri seç';
      } else if (b.kind == BuildKind.hut) {
        info = '+5 nüfus';
      } else if (b.kind == BuildKind.storage) {
        info = 'Toplananlar buraya bırakılır';
      } else if (b.kind == BuildKind.lumber) {
        info = 'Odunlar buraya bırakılır. Ormanın yanına kur';
      } else if (b.kind == BuildKind.mine) {
        info = 'Altın ve taş buraya bırakılır. Madenin yanına kur';
      } else if (b.kind == BuildKind.dock) {
        info = 'Gemi yap. Balıkçı gemileri balıkları buraya getirir';
      } else if (b.kind == BuildKind.mill) {
        info = 'Yiyecek (meyve, av, tarla, balık) buraya bırakılır';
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
        // sekmeler: Ekonomi / Askeri / Savunma
        for (var i = 0; i < _buildTabs.length; i++) {
          final on = _buildTab == i;
          acts.add(Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Material(
              color: on ? const Color(0xFFFFB300) : const Color(0xFF3A3326),
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _buildTab = i),
                child: Container(
                  width: 78,
                  height: 58,
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_buildTabs[i][0], style: const TextStyle(fontSize: 18)),
                    Text(_buildTabs[i][1],
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: on ? Colors.black : Colors.white)),
                  ]),
                ),
              ),
            ),
          ));
        }
        acts.add(const SizedBox(width: 8));
        for (final k in _buildLists[_buildTab]) {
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
            ghostOk = isWall(placing!)
                ? game.costError(Team.player, placing!) == null
                : game.canPlace(Team.player, placing!, ghost.dx, ghost.dy) == null;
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
                        ghost, placing, ghostOk, box, _fogImg, wallStart, tilt: view3d),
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
                                _sideBtn(paused ? Icons.play_arrow : Icons.pause,
                                    paused ? 'Devam' : 'Durdur',
                                    () => setState(() => paused = !paused),
                                    active: paused),
                                _sideBtn(Icons.home, 'Ocak', () {
                                  setState(_centerOnHome);
                                }),
                                _sideBtn(Icons.notifications_active, 'Alarm',
                                    _toggleAlarm,
                                    active: game
                                            .findBuilding(
                                                Team.player, BuildKind.hearth)
                                            ?.alarm ??
                                        false),
                                _sideBtn(Icons.view_in_ar, view3d ? '2B' : '3B', () {
                                  setState(() => view3d = !view3d);
                                  _toast(view3d ? '3 boyutlu görünüm açık' : 'Düz (2B) görünüm');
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
                      if (game.wonderT.isNotEmpty)
                        Positioned(
                          top: 40,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final e in game.wonderT.entries)
                                    Container(
                                      margin: const EdgeInsets.only(bottom: 3),
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: e.key == Team.player
                                            ? const Color(0xCC1E4E8C)
                                            : const Color(0xCC8C1E1E),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '${e.key == Team.player ? 'Senin Anıtın' : 'Rakip Anıtı'}: '
                                        '${((wonderWin - e.value) ~/ 60)}:${((wonderWin - e.value) % 60).floor().toString().padLeft(2, '0')} kaldı',
                                        style: const TextStyle(
                                            fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (game.ageFx > 0)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Center(
                              child: Opacity(
                                opacity: (game.ageFx > 2.4
                                        ? (3 - game.ageFx) / 0.6
                                        : min(1.0, game.ageFx / 0.6))
                                    .clamp(0.0, 1.0),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      game.bigText,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 34,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 3,
                                        color: Color(0xFFFFD54F),
                                        shadows: [
                                          Shadow(blurRadius: 12, color: Colors.black),
                                          Shadow(blurRadius: 24, color: Color(0xAAFF8F00)),
                                        ],
                                      ),
                                    ),
                                    const Text(
                                      'Binaların ve askerlerin gelişti!',
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: Colors.white,
                                        shadows: [Shadow(blurRadius: 8, color: Colors.black)],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
                          const SizedBox(height: 10),
                          _statsTable(),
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

