import 'dart:math';
import 'dart:typed_data';

enum Team { player, enemy, nature, enemy2, enemy3 }

/// Bot takımları (en fazla 3 bot)
const List<Team> botTeams = [Team.enemy, Team.enemy2, Team.enemy3];
bool isBot(Team t) => t == Team.enemy || t == Team.enemy2 || t == Team.enemy3;

String teamName(Team t) {
  switch (t) {
    case Team.player:
      return 'Senin kabilen';
    case Team.enemy:
      return 'Kırmızı kabile';
    case Team.enemy2:
      return 'Mor kabile';
    case Team.enemy3:
      return 'Sarı kabile';
    case Team.nature:
      return 'Doğa';
  }
}

/// Bir botun beyni: her bot kendi kararlarını ve saldırı durumunu tutar.
class BotState {
  double timer = 0;
  int wave = 6;
  int pal = 0, stone = 0;
  final Set<int> army = {};
  bool attacking = false, launched = false;
  double launchAt = 0;
  int launchN = 0;
  double stageX = 0, stageY = 0;
  int targetId = -1;
  double tradeT = 0, calm = 0;
  int attacks = 0, retreats = 0;
  Offset2? dockSpot;
  bool dockChecked = false;
}

enum ResType { food, wood, stone, gold }

enum UnitKind {
  villager,
  spearman,
  archer,
  horseman,
  ram,
  deer,
  wolf,
  priest,
  scout,
  sheep,
  guard,
  trebuchet,
  fishShip,
  warShip,
  swordsman,
  skirmisher,
  mangonel,
  tradeCart,
  horseArcher,
  longbow,
  rockGuard,
  raider,
  hammerer
}

bool isAnimal(UnitKind k) =>
    k == UnitKind.deer || k == UnitKind.wolf || k == UnitKind.sheep;
bool isSoldier(UnitKind k) =>
    k != UnitKind.villager && k != UnitKind.priest && k != UnitKind.fishShip && k != UnitKind.tradeCart && !isAnimal(k);
/// Gemiler sadece suda gider
bool isNaval(UnitKind k) => k == UnitKind.fishShip || k == UnitKind.warShip;

bool isCavalry(UnitKind k) =>
    k == UnitKind.horseman || k == UnitKind.scout || k == UnitKind.horseArcher;
bool isRanged(UnitKind k) =>
    k == UnitKind.archer ||
    k == UnitKind.skirmisher ||
    k == UnitKind.horseArcher ||
    k == UnitKind.longbow;
bool isSiege(UnitKind k) =>
    k == UnitKind.ram || k == UnitKind.trebuchet || k == UnitKind.mangonel;
/// Sadece binalara saldırabilen kuşatma araçları
bool onlyBuildings(UnitKind k) => k == UnitKind.ram || k == UnitKind.trebuchet;

/// Her medeniyetin Kale'de yetişen özel birimi
const Map<Civ, UnitKind> uniqueUnit = {
  Civ.steppe: UnitKind.horseArcher,
  Civ.forest: UnitKind.longbow,
  Civ.mountain: UnitKind.rockGuard,
  Civ.river: UnitKind.raider,
  Civ.smith: UnitKind.hammerer,
};
bool isUnique(UnitKind k) => uniqueUnit.containsValue(k);

enum BuildKind {
  hearth,
  hut,
  storage,
  tent,
  farm,
  tower,
  smith,
  temple,
  market,
  palisade,
  wall,
  castle,
  gate,
  wonder,
  archery,
  stable,
  lumber,
  mine,
  mill,
  dock,
  workshop,
  university
}

/// Bu bina hangi kaynağı kabul eder (toplayıcılar buraya bırakır)?
bool acceptsRes(BuildKind k, ResType r) {
  switch (k) {
    case BuildKind.hearth:
    case BuildKind.storage:
      return true;
    case BuildKind.lumber:
      return r == ResType.wood;
    case BuildKind.mine:
      return r == ResType.gold || r == ResType.stone;
    case BuildKind.mill:
    case BuildKind.dock:
      return r == ResType.food;
    default:
      return false;
  }
}

/// Bu binada hangi birimler yetişir?
List<UnitKind> trainsAt(BuildKind k) {
  switch (k) {
    case BuildKind.hearth:
      return const [UnitKind.villager];
    case BuildKind.tent:
      return const [UnitKind.swordsman, UnitKind.spearman];
    case BuildKind.archery:
      return const [UnitKind.archer, UnitKind.skirmisher];
    case BuildKind.stable:
      return const [UnitKind.scout, UnitKind.horseman];
    case BuildKind.castle:
      return const [
        UnitKind.horseArcher,
        UnitKind.longbow,
        UnitKind.rockGuard,
        UnitKind.raider,
        UnitKind.hammerer,
        UnitKind.guard,
        UnitKind.trebuchet
      ];
    case BuildKind.workshop:
      return const [UnitKind.ram, UnitKind.mangonel];
    case BuildKind.market:
      return const [UnitKind.tradeCart];
    case BuildKind.temple:
      return const [UnitKind.priest];
    case BuildKind.dock:
      return const [UnitKind.fishShip, UnitKind.warShip];
    default:
      return const [];
  }
}

/// Birimin yetiştiği bina
BuildKind trainBuilding(UnitKind u) {
  for (final k in BuildKind.values) {
    if (trainsAt(k).contains(u)) return k;
  }
  return BuildKind.tent;
}

bool isWall(BuildKind k) =>
    k == BuildKind.palisade || k == BuildKind.wall || k == BuildKind.gate;
const double wallSeg = 24;

enum Tech {
  axe,
  basket,
  pick,
  armor,
  bronzeTip,
  loom,
  wheelbarrow,
  ironSword,
  chainMail,
  longSword,
  champion,
  pike,
  halberd,
  crossbow,
  heavyCrossbow,
  eliteSkirmisher,
  lightCavalry,
  knight,
  eliteUnique,
  conscription,
  masonry,
  guardTower,
  ballistics,
  siegeEng,
  scaffold,
  sanctity,
  fervor,
  illumination,
  horseCollar,
  heavyPlow,
  caravan
}

/// Önce araştırılması gereken geliştirme
const Map<Tech, Tech> techReq = {
  Tech.champion: Tech.longSword,
  Tech.halberd: Tech.pike,
  Tech.heavyCrossbow: Tech.crossbow,
  Tech.heavyPlow: Tech.horseCollar,
};

/// Birim yükseltmesi: hangi birim, can çarpanı, ek saldırı, yeni adı
class LineUp {
  final UnitKind unit;
  final double hp, atk;
  final String name;
  const LineUp(this.unit, this.hp, this.atk, this.name);
}

const Map<Tech, LineUp> lineUps = {
  Tech.longSword: LineUp(UnitKind.swordsman, 1.2, 3, 'Uzun Kılıçlı'),
  Tech.champion: LineUp(UnitKind.swordsman, 1.25, 4, 'Şampiyon'),
  Tech.pike: LineUp(UnitKind.spearman, 1.2, 2, 'Kargılı'),
  Tech.halberd: LineUp(UnitKind.spearman, 1.2, 3, 'Teberli'),
  Tech.crossbow: LineUp(UnitKind.archer, 1.2, 2, 'Arbaletli'),
  Tech.heavyCrossbow: LineUp(UnitKind.archer, 1.25, 2, 'Ağır Arbaletli'),
  Tech.eliteSkirmisher: LineUp(UnitKind.skirmisher, 1.25, 2, 'Usta Ciritçi'),
  Tech.lightCavalry: LineUp(UnitKind.scout, 1.35, 4, 'Hafif Süvari'),
  Tech.knight: LineUp(UnitKind.horseman, 1.3, 4, 'Şövalye'),
};

class TechInfo {
  final String name, desc;
  final int food, wood, gold, minAge;
  final double time;
  final BuildKind at;
  const TechInfo(this.name, this.desc, this.food, this.wood, this.gold,
      this.minAge, this.time,
      [this.at = BuildKind.smith]);
}

const Map<Tech, TechInfo> techInfo = {
  Tech.axe: TechInfo('Keskin Balta', 'Odun +%25', 100, 50, 0, 2, 25),
  Tech.basket: TechInfo('Büyük Sepet', 'Yiyecek +%25', 100, 75, 0, 2, 25),
  Tech.pick: TechInfo('Sağlam Kazma', 'Taş ve altın +%25', 100, 100, 0, 2, 25),
  Tech.armor: TechInfo('Deri Zırh', 'Asker canı +%25', 150, 0, 50, 2, 30),
  Tech.bronzeTip:
      TechInfo('Bakır Uç', 'Asker saldırısı +2', 100, 0, 100, 3, 35),
  Tech.loom: TechInfo(
      'Dokuma', 'Köylü canı +15', 0, 0, 50, 1, 20, BuildKind.hearth),
  Tech.ironSword: TechInfo('Demir Kılıç', 'Asker saldırısı +3', 200, 0, 250, 4, 40),
  Tech.chainMail: TechInfo('Zincir Zırh', 'Asker canı +%20', 200, 0, 200, 4, 40),
  Tech.longSword: TechInfo('Uzun Kılıçlı', 'Kılıçlı: can +%20, saldırı +3',
      200, 0, 65, 3, 30, BuildKind.tent),
  Tech.champion: TechInfo('Şampiyon', 'Kılıçlı: can +%25, saldırı +4', 450, 0,
      250, 4, 45, BuildKind.tent),
  Tech.pike: TechInfo('Kargılı', 'Mızraklı: can +%20, saldırı +2', 200, 0, 90,
      3, 30, BuildKind.tent),
  Tech.halberd: TechInfo('Teberli', 'Mızraklı: can +%20, saldırı +3', 300, 0,
      300, 4, 45, BuildKind.tent),
  Tech.crossbow: TechInfo('Arbaletli', 'Okçu: can +%20, saldırı +2', 125, 0, 75,
      3, 30, BuildKind.archery),
  Tech.heavyCrossbow: TechInfo('Ağır Arbaletli',
      'Okçu: can +%25, saldırı +2', 350, 0, 300, 4, 45, BuildKind.archery),
  Tech.eliteSkirmisher: TechInfo('Usta Ciritçi',
      'Ciritçi: can +%25, saldırı +2', 200, 130, 0, 3, 35, BuildKind.archery),
  Tech.lightCavalry: TechInfo('Hafif Süvari',
      'Keşif Atlısı: can +%35, saldırı +4', 150, 0, 50, 3, 30, BuildKind.stable),
  Tech.knight: TechInfo('Şövalye', 'Atlı: can +%30, saldırı +4', 300, 0, 300, 4,
      45, BuildKind.stable),
  Tech.eliteUnique: TechInfo('Seçkin Birlik',
      'Özel birimin: can +%25, saldırı +3', 500, 0, 350, 4, 45, BuildKind.castle),
  Tech.conscription: TechInfo('Seferberlik', 'Askerler %33 hızlı yetişir', 150, 0,
      150, 4, 40, BuildKind.castle),
  Tech.masonry: TechInfo('Duvarcılık', 'Bina ve duvar canı +%20', 150, 175, 0, 3,
      35, BuildKind.university),
  Tech.guardTower: TechInfo('Muhafız Kulesi', 'Kule canı +%40, hasarı +%60', 100,
      250, 0, 3, 35, BuildKind.university),
  Tech.ballistics: TechInfo('Balistik', 'Okçu, kule ve gemi menzili +20, saldırı +1',
      200, 0, 175, 3, 45, BuildKind.university),
  Tech.scaffold: TechInfo('İskele', 'Köylüler %25 hızlı inşa eder', 150, 200, 0, 3,
      35, BuildKind.university),
  Tech.siegeEng: TechInfo('Kuşatma Ustaları',
      'Kuşatma hasarı +%25, taş atar ve mancınık menzili +25', 300, 300, 0, 4, 45,
      BuildKind.university),
  Tech.sanctity: TechInfo('Kutsiyet', 'Din Adamı canı +%50', 0, 0, 120, 3, 30,
      BuildKind.temple),
  Tech.fervor: TechInfo('Şevk', 'Din Adamı hızı +%20', 0, 0, 140, 3, 30,
      BuildKind.temple),
  Tech.illumination: TechInfo('Aydınlanma', 'İkna gücü 2 kat hızlı dolar', 0, 0, 120,
      4, 35, BuildKind.temple),
  Tech.horseCollar: TechInfo('Boyunduruk', 'Yeni tarlalarda +150 yiyecek', 75, 75, 0,
      2, 25, BuildKind.mill),
  Tech.heavyPlow: TechInfo('Ağır Saban', 'Yeni tarlalarda +200 yiyecek', 125, 125, 0,
      3, 35, BuildKind.mill),
  Tech.caravan: TechInfo('Kervan', 'Ticaret Arabası %40 hızlı', 200, 0, 200, 3, 35,
      BuildKind.market),
  Tech.wheelbarrow: TechInfo('El Arabası', 'Köylü yükü +%33, hızı +%10', 175,
      50, 0, 2, 30, BuildKind.hearth),
};

enum Difficulty { kolay, orta, zor }

enum Civ { steppe, forest, mountain, river, smith }

class CivInfo {
  final String name, emoji, bonus;
  const CivInfo(this.name, this.emoji, this.bonus);
}

const Map<Civ, CivInfo> civInfo = {
  Civ.steppe: CivInfo('Bozkır Atlıları', '🐎',
      'Atlı birlik canı +%25, hızı +%10 · ★ Atlı Okçu'),
  Civ.forest: CivInfo('Orman Okçuları', '🏹',
      'Odun toplama +%20, okçu menzili uzun · ★ Uzun Yaycı'),
  Civ.mountain: CivInfo('Dağ Ustaları', '⛰️',
      'Taş ve altın +%20, binalar +%25 sağlam · ★ Kaya Muhafızı'),
  Civ.river: CivInfo('Nehir Balıkçıları', '🐟',
      'Yiyecek +%15, balık +%35, köylü hızı +%10 · ★ Nehir Akıncısı'),
  Civ.smith: CivInfo('Demir Ocağı', '⚒️',
      'Askerler +1 saldırı, +%10 can · ★ Çekiç Ustası'),
};

enum MapType { lakes, river, forest, plains, sea, desert, winter, highlands }

const Map<MapType, List<String>> mapTypeInfo = {
  MapType.lakes: ['Göller', '🏞️', 'İki yanda simetrik göller, balık bol'],
  MapType.river: ['Nehir', '🌊', 'Haritayı ortadan bölen nehir, 3 sığ geçit'],
  MapType.forest: ['Orman', '🌲', 'Sık orman, dar açıklıklar, bol odun'],
  MapType.plains: ['Açık Ova', '🌾', 'Az ağaç, bol av ve meyve, hızlı savaş'],
  MapType.sea: ['İç Deniz', '⛵', 'Ortada büyük deniz: liman kur, gemilerle savaş'],
  MapType.desert: ['Çöl', '🏜️', 'Kum ve vahalar, az odun, bol altın ve taş'],
  MapType.winter: ['Kış', '❄️', 'Karlı topraklar, çam ormanları, donmuş göller yok'],
  MapType.highlands: ['Dağlık', '⛰️', 'Geçilmez kayalıklar ve dar geçitler'],
};

/// Zemin teması: 0 yeşil, 1 çöl, 2 kar
int mapTheme(MapType m) => m == MapType.desert ? 1 : (m == MapType.winter ? 2 : 0);

enum MapSize { small, medium, large }

const List<List<Object>> speedInfo = [
  ['Yavaş', '🐢', 0.75],
  ['Normal', '🚶', 1.0],
  ['Hızlı', '🏃', 1.5],
  ['Çok Hızlı', '⚡', 2.0],
];

const Map<MapSize, List<Object>> mapSizeInfo = {
  MapSize.small: ['Küçük', 2000.0],
  MapSize.medium: ['Orta', 2600.0],
  MapSize.large: ['Büyük', 3400.0],
};

const List<String> diffNames = ['Kolay', 'Orta', 'Zor'];

class BotCfg {
  final double gatherMul, trainMul, think, age2, age3, firstAttack;
  final int vills, villsPerAge, wave, waveGrow, food, wood;
  const BotCfg(this.gatherMul, this.trainMul, this.think, this.age2,
      this.age3, this.firstAttack, this.vills, this.villsPerAge, this.wave,
      this.waveGrow, this.food, this.wood);
}

const Map<Difficulty, BotCfg> botCfgs = {
  Difficulty.kolay:
      BotCfg(0.6, 1.5, 2.0, 540, 1200, 660, 9, 2, 3, 2, 150, 120),
  Difficulty.orta:
      BotCfg(0.8, 1.2, 1.5, 380, 850, 450, 12, 3, 4, 2, 200, 150),
  Difficulty.zor:
      BotCfg(1.0, 1.0, 1.0, 240, 600, 280, 18, 4, 6, 3, 220, 170),
};

class Decal {
  final double x, y;
  final int kind; // 0 ceset, 1 enkaz
  final int team;
  final double size;
  double life;
  final double total;
  Decal(this.x, this.y, this.kind, this.team, this.size, this.life)
      : total = life;
}

class FloatText {
  final double x, y;
  final String text;
  final int color;
  double life;
  FloatText(this.x, this.y, this.text, this.color) : life = 1.4;
}

const double fogCell = 50;
const int fogN = 72; // 72 * 50 >= en büyük harita

enum UState {
  idle,
  move,
  gather,
  returning,
  build,
  attack,
  attackMove,
  garrison,
  relic,
  trade
}

const double relicWin = 300;
const List<String> stanceNames = ['Saldırgan', 'Savunmacı', 'Yerinde Dur', 'Pasif'];
const List<String> formationNames = ['Serbest', 'Sıkı', 'Dağınık'];

/// Dünya boyutu harita büyüklüğüne göre değişir.
double worldW = 2600;
double worldH = 2600;
const double cargoCap = 12;
const double templeRange = 170;
const double homeX = 450;
double get homeY => worldH - 450;

const List<String> ageNames = [
  '',
  'Av ve Toplayıcılık Çağı',
  'Tarım Çağı',
  'Bakır Çağı',
  'Demir Çağı',
];
const int maxAge = 4;
const List<int> ageFood = [0, 0, 200, 400, 700];
const List<int> ageWood = [0, 0, 100, 250, 300];
const List<int> ageStone = [0, 0, 0, 100, 200];
const List<int> ageGold = [0, 0, 0, 100, 400];
const double wonderWin = 300;
const int popMax = 100;

class UnitStats {
  final String name;
  final double hp, speed, attack, range, cooldown, trainTime, radius;
  final int food, wood, minAge, gold;
  const UnitStats(this.name, this.hp, this.speed, this.attack, this.range,
      this.cooldown, this.trainTime, this.radius, this.food, this.wood,
      this.minAge,
      [this.gold = 0]);
}

const Map<UnitKind, UnitStats> unitStats = {
  UnitKind.villager: UnitStats('İnsan', 45, 70, 3, 20, 1.2, 9, 11, 50, 0, 1),
  UnitKind.spearman:
      UnitStats('Mızraklı', 75, 78, 9, 22, 1.0, 12, 12, 40, 25, 1),
  UnitKind.archer: UnitStats('Okçu', 50, 76, 7, 150, 1.4, 12, 11, 35, 25, 2, 20),
  UnitKind.horseman:
      UnitStats('Atlı', 110, 120, 8, 22, 1.1, 16, 14, 60, 0, 3, 40),
  UnitKind.ram: UnitStats('Koçbaşı', 200, 40, 28, 22, 3.0, 22, 16, 0, 120, 3, 30),
  UnitKind.deer: UnitStats('Geyik', 25, 60, 0, 0, 1, 0, 11, 0, 0, 1),
  UnitKind.scout:
      UnitStats('Keşif Atlısı', 75, 145, 4, 20, 1.5, 10, 13, 80, 0, 1),
  UnitKind.sheep: UnitStats('Koyun', 20, 38, 0, 0, 1, 0, 10, 0, 0, 1),
  UnitKind.trebuchet:
      UnitStats('Mancınık', 180, 32, 140, 380, 7, 30, 18, 0, 300, 4, 200),
  UnitKind.guard:
      UnitStats('Muhafız', 170, 72, 13, 22, 1.2, 18, 13, 70, 0, 3, 60),
  UnitKind.priest:
      UnitStats('Din Adamı', 45, 66, 0, 0, 1.0, 14, 11, 60, 0, 2, 40),
  UnitKind.wolf: UnitStats('Kurt', 40, 88, 4, 18, 1.2, 0, 11, 0, 0, 1),
  UnitKind.fishShip: UnitStats('Balıkçı Gemisi', 70, 92, 0, 0, 1, 14, 16, 0, 75, 1),
  UnitKind.warShip: UnitStats('Savaş Gemisi', 150, 86, 8, 150, 1.6, 18, 17, 0, 90, 2, 35),
  UnitKind.swordsman:
      UnitStats('Kılıçlı', 90, 76, 10, 22, 1.0, 13, 12, 55, 0, 1, 20),
  UnitKind.skirmisher:
      UnitStats('Ciritçi', 55, 78, 4, 140, 1.6, 11, 11, 25, 35, 2),
  UnitKind.mangonel:
      UnitStats('Taş Atar', 120, 42, 45, 200, 4.5, 26, 16, 0, 160, 3, 100),
  UnitKind.tradeCart:
      UnitStats('Ticaret Arabası', 90, 80, 0, 0, 1, 16, 15, 0, 90, 2, 40),
  UnitKind.horseArcher:
      UnitStats('Atlı Okçu', 100, 118, 10, 135, 1.3, 18, 14, 0, 50, 3, 60),
  UnitKind.longbow:
      UnitStats('Uzun Yaycı', 65, 76, 12, 215, 1.5, 15, 11, 0, 40, 3, 45),
  UnitKind.rockGuard:
      UnitStats('Kaya Muhafızı', 230, 62, 12, 22, 1.3, 19, 13, 80, 0, 3, 50),
  UnitKind.raider:
      UnitStats('Nehir Akıncısı', 95, 108, 11, 22, 0.9, 12, 12, 60, 0, 3, 30),
  UnitKind.hammerer:
      UnitStats('Çekiç Ustası', 140, 72, 20, 22, 1.7, 17, 13, 65, 0, 3, 55),
};

class BuildStats {
  final String name;
  final double size, hp, buildTime;
  final int wood, stone, minAge, pop;
  const BuildStats(this.name, this.size, this.hp, this.buildTime, this.wood,
      this.stone, this.minAge, this.pop);
}

const Map<BuildKind, BuildStats> buildStats = {
  BuildKind.hearth: BuildStats('Ocak', 70, 700, 30, 0, 0, 1, 5),
  BuildKind.hut: BuildStats('Kulübe', 40, 160, 14, 30, 0, 1, 5),
  BuildKind.storage: BuildStats('Depo', 44, 220, 16, 40, 0, 1, 0),
  BuildKind.tent: BuildStats('Kışla', 54, 350, 25, 120, 0, 1, 0),
  BuildKind.farm: BuildStats('Tarla', 50, 120, 12, 60, 0, 2, 0),
  BuildKind.tower: BuildStats('Gözcü Kulesi', 40, 450, 30, 80, 80, 3, 0),
  BuildKind.smith: BuildStats('Demirci', 48, 300, 22, 100, 0, 2, 0),
  BuildKind.temple: BuildStats('İbadethane', 56, 500, 35, 120, 60, 2, 0),
  BuildKind.market: BuildStats('Pazar', 56, 400, 30, 150, 0, 2, 0),
  BuildKind.palisade: BuildStats('Çit Duvar', 24, 220, 3, 3, 0, 1, 0),
  BuildKind.wall: BuildStats('Taş Duvar', 24, 900, 6, 0, 6, 2, 0),
  BuildKind.castle: BuildStats('Kale', 84, 3000, 70, 150, 450, 3, 10),
  BuildKind.gate: BuildStats('Kapı', 24, 1000, 6, 0, 0, 1, 0),
  BuildKind.wonder: BuildStats('Anıt', 110, 5000, 120, 1000, 1000, 4, 0),
  BuildKind.archery: BuildStats('Okçu Alanı', 54, 350, 25, 150, 0, 2, 0),
  BuildKind.stable: BuildStats('Ahır', 56, 350, 25, 150, 0, 2, 0),
  BuildKind.lumber: BuildStats('Kereste Kampı', 42, 220, 14, 50, 0, 1, 0),
  BuildKind.mine: BuildStats('Maden Kampı', 42, 220, 14, 50, 0, 1, 0),
  BuildKind.mill: BuildStats('Değirmen', 46, 260, 16, 60, 0, 1, 0),
  BuildKind.dock: BuildStats('Liman', 50, 600, 25, 120, 0, 1, 0),
  BuildKind.workshop: BuildStats('Kuşatma Atölyesi', 56, 400, 30, 200, 0, 3, 0),
  BuildKind.university: BuildStats('Üniversite', 58, 450, 35, 200, 0, 3, 0),
};

class Entity {
  final int id;
  final Team team;
  double x, y, hp, maxHp, radius;
  double hitT = 0;
  double healT = 0;
  /// Son vuran takım (öldürme istatistiği için)
  Team? lastHit;
  Entity(this.id, this.team, this.x, this.y, this.hp, this.radius)
      : maxHp = hp;
  bool get dead => hp <= 0;
}

class Unit extends Entity {
  final UnitKind kind;
  UState state = UState.idle;
  int targetId = -1;
  double destX = 0, destY = 0;
  bool hasDest = false;
  ResType cargoType = ResType.food;
  double cargo = 0;
  double cooldown = 0;
  double scan = 0;
  String? name;
  double face = 1;
  double walk = 0;
  bool moving = false;
  bool working = false;
  double flee = 0;
  double homeX = 0, homeY = 0;
  /// Kendiliğinden düşman gördü (emir değil): çok uzaklaşırsa yerine döner.
  bool autoT = false;
  double chkX = 0, chkY = 0, chkT = 0, stuckT = 0;
  double sfxT = 0;
  int blockedBy = -1;
  double blockT = 0;
  bool hasWp = false;
  double wpX = 0, wpY = 0;
  List<Offset2> path = const [];
  int pathI = 0;
  double pathCd = 0;
  /// Duruş: 0 saldırgan, 1 savunmacı, 2 yerinde dur, 3 pasif
  int stance = 0;
  bool patrol = false;
  double patX = 0, patY = 0;
  /// Sıkı düzende yürürken hız sınırı (0 = yok)
  double cap = 0;
  /// Din Adamı: emanet taşıyor mu, inancı ve ikna süresi
  bool relic = false;
  double faith = 1, convT = 0;
  /// Ticaret: kendi Pazar'ı ve hedef Pazar
  int tradeA = -1, tradeB = -1;
  Unit(int id, Team team, this.kind, double x, double y, double hp,
      double radius)
      : super(id, team, x, y, hp, radius);
}

class Job {
  final UnitKind? unit;
  final bool ageUp;
  final Tech? tech;
  double left;
  final double total;
  Job(this.unit, this.ageUp, double t, {this.tech})
      : left = t,
        total = t;
}

class Building extends Entity {
  final BuildKind kind;
  bool built;
  double progress = 0;
  double amount = 0;
  double cooldown = 0;
  final List<Job> queue = [];
  final List<Unit> garrison = [];
  bool demolished = false;
  bool alarm = false;
  /// Kilitli kapı: kendi birimlerini de geçirmez.
  bool locked = false;
  int relics = 0;
  bool hasRally = false;
  double rallyX = 0, rallyY = 0;
  int rallyTarget = -1;
  Building(int id, Team team, this.kind, double x, double y, double hp,
      double radius, this.built)
      : super(id, team, x, y, hp, radius);
}

/// Kutsal emanet: Din Adamı alıp İbadethane'ye götürür, altın kazandırır.
class Relic extends Entity {
  Relic(int id, double x, double y) : super(id, Team.nature, x, y, 1, 11);
}

class ResNode extends Entity {
  final ResType type;
  double amount;
  final double maxAmount;
  bool carcass = false;
  ResNode(int id, double x, double y, this.type, this.amount, double radius)
      : maxAmount = amount,
        super(id, Team.nature, x, y, 1, radius);
  @override
  bool get dead => amount <= 0;
}

class Faction {
  double food, wood, stone;
  double gold = 0;
  int age = 1;
  int pop = 0;
  int popCap = 0;
  double gatherMul = 1;
  Civ civ = Civ.steppe;
  double trainMul = 1;
  final Set<Tech> techs = {};
  double gathered = 0;
  int trained = 0, kills = 0, razed = 0;
  final List<double> price = [100, 100, 100];
  /// Biten tarla odun varsa kendiliğinden yeniden ekilir
  bool autoFarm = true;
  Faction(this.food, this.wood, this.stone);

  Map<String, dynamic> toJson() => {
        'f': food,
        'w': wood,
        's': stone,
        'g': gold,
        'a': age,
        'gm': gatherMul,
        'tm': trainMul,
        'te': techs.map((t) => t.index).toList(),
        'ga': gathered,
        'tr': trained,
        'ki': kills,
        'ra': razed,
        'pr': price,
        'cv': civ.index,
        'af': autoFarm,
      };

  static Faction fromJson(Map<String, dynamic> j) {
    final f = Faction(_n(j['f']), _n(j['w']), _n(j['s']));
    f.gold = _n(j['g']);
    f.age = j['a'] as int;
    f.gatherMul = _n(j['gm']);
    f.trainMul = _n(j['tm']);
    for (final t in (j['te'] as List)) {
      f.techs.add(Tech.values[t as int]);
    }
    f.gathered = _n(j['ga']);
    f.trained = j['tr'] as int;
    f.kills = j['ki'] as int;
    f.razed = j['ra'] as int;
    final cv = j['cv'];
    if (cv is int) f.civ = Civ.values[cv];
    f.autoFarm = (j['af'] as bool?) ?? true;
    final pr = j['pr'];
    if (pr is List) {
      for (var i = 0; i < 3 && i < pr.length; i++) {
        f.price[i] = _n(pr[i]);
      }
    }
    return f;
  }
}

double _n(Object? v) => (v as num).toDouble();

const double dayLength = 300;

class Offset2 {
  final double x, y;
  const Offset2(this.x, this.y);
}

class SoundEv {
  final String name;
  final double x, y;
  const SoundEv(this.name, this.x, this.y);
}

const List<String> resNames = ['Yiyecek', 'Odun', 'Taş', 'Altın'];

class Beam {
  final int from, to;
  double life;
  /// İkna ışını (altın rengi); değilse iyileştirme (yeşil)
  final bool conv;
  Beam(this.from, this.to, [this.conv = false]) : life = 0.5;
}

const double priestRange = 140;

class Proj {
  final double x1, y1, x2, y2;
  double life;
  final double total;
  Proj(this.x1, this.y1, this.x2, this.y2, this.life) : total = life;
}

class OrderMark {
  final double x, y, r;
  final int color;
  double life = 0.8;
  OrderMark(this.x, this.y, this.r, this.color);
}

class Game {
  final Random rng;
  int _nextId = 1;
  final Map<int, Entity> ents = {};
  final Map<Team, Faction> fac = {};
  final List<Proj> projs = [];
  final List<Beam> beams = [];
  /// Bütün emanetleri elinde tutan takımın geri sayımı
  final Map<Team, double> relicT = {};
  /// Toplu yürüyüş düzeni: 0 serbest, 1 sıkı (aynı hızda), 2 dağınık
  int formation = 0;
  final List<Unit> _converted = [];
  double time = 0;
  Team? winner;
  String message = '';
  double messageTimer = 0;
  /// Bot sayısı ve bot ittifakı (birlikte sana karşı / herkes herkese)
  int botCount = 1;
  bool botsAllied = true;
  final Map<Team, BotState> _bots = {};
  BotState _bs = BotState();
  Team _me = Team.enemy;
  Team _foe = Team.player;
  /// Köylerin başlangıç yerleri (0: oyuncu, sonra botlar)
  final List<Offset2> bases = [];
  List<Team> get bots => botTeams.take(botCount).toList();
  bool allied(Team a, Team b) => a == b || (botsAllied && isBot(a) && isBot(b));
  bool hostile(Team a, Team b) =>
      a != Team.nature && b != Team.nature && !allied(a, b);
  int get botAttacks => _bots.values.fold(0, (a, b) => a + b.attacks);
  int get botRetreats => _bots.values.fold(0, (a, b) => a + b.retreats);
  double get _botTimer => _bs.timer;
  set _botTimer(double v) => _bs.timer = v;
  int get _botWave => _bs.wave;
  set _botWave(int v) => _bs.wave = v;
  int get _botPal => _bs.pal;
  set _botPal(int v) => _bs.pal = v;
  int get _botStone => _bs.stone;
  set _botStone(int v) => _bs.stone = v;
  Set<int> get _botArmy => _bs.army;
  bool get _botAttacking => _bs.attacking;
  set _botAttacking(bool v) => _bs.attacking = v;
  bool get _botLaunched => _bs.launched;
  set _botLaunched(bool v) => _bs.launched = v;
  double get _botLaunchAt => _bs.launchAt;
  set _botLaunchAt(double v) => _bs.launchAt = v;
  int get _botLaunchN => _bs.launchN;
  set _botLaunchN(int v) => _bs.launchN = v;
  double get _botStageX => _bs.stageX;
  set _botStageX(double v) => _bs.stageX = v;
  double get _botStageY => _bs.stageY;
  set _botStageY(double v) => _bs.stageY = v;
  int get _botTargetId => _bs.targetId;
  set _botTargetId(int v) => _bs.targetId = v;
  double get _botTradeT => _bs.tradeT;
  set _botTradeT(double v) => _bs.tradeT = v;
  double get _botCalm => _bs.calm;
  set _botCalm(double v) => _bs.calm = v;
  final Difficulty diff;
  final MapType mapType;
  /// Oyun hızı çarpanı (oyun kurarken seçilir).
  double gameSpeed = 1;
  final BotCfg cfg;
  final List<FloatText> floats = [];
  /// Oyuncunun son emirlerinin yerdeki işareti
  final List<OrderMark> marks = [];
  final List<Decal> decals = [];
  final Uint8List water = Uint8List(gridN * gridN);
  final Map<Team, double> wonderT = {};

  bool isWater(double x, double y) {
    final cx = (x / wallSeg).floor(), cy = (y / wallSeg).floor();
    if (cx < 0 || cy < 0 || cx >= gridN || cy >= gridN) return false;
    return water[cy * gridN + cx] == 1;
  }

  /// Su ya da kayalık (kara birimleri geçemez)
  bool isSolid(double x, double y) {
    final cx = (x / wallSeg).floor(), cy = (y / wallSeg).floor();
    if (cx < 0 || cy < 0 || cx >= gridN || cy >= gridN) return false;
    return water[cy * gridN + cx] != 0;
  }

  bool nearSolid(double x, double y, double pad) {
    for (final o in [
      [0.0, 0.0], [pad, 0.0], [-pad, 0.0], [0.0, pad], [0.0, -pad],
      [pad, pad], [-pad, -pad], [pad, -pad], [-pad, pad],
    ]) {
      if (isSolid(x + o[0], y + o[1])) return true;
    }
    return false;
  }

  bool nearWater(double x, double y, double pad) {
    for (final o in [
      [0.0, 0.0], [pad, 0.0], [-pad, 0.0], [0.0, pad], [0.0, -pad],
      [pad, pad], [-pad, -pad], [pad, -pad], [-pad, pad],
    ]) {
      if (isWater(x + o[0], y + o[1])) return true;
    }
    return false;
  }
  final List<bool> explored = List<bool>.filled(fogN * fogN, false);
  final List<bool> visible = List<bool>.filled(fogN * fogN, false);
  double _fogTimer = 0;

  Game(int seed, this.diff,
      {Civ civ = Civ.steppe,
      Civ rivalCiv = Civ.forest,
      this.mapType = MapType.lakes,
      MapSize size = MapSize.medium,
      int bots = 1,
      bool allied = true,
      List<Civ>? botCivs})
      : rng = Random(seed),
        cfg = botCfgs[diff]! {
    worldW = mapSizeInfo[size]![1] as double;
    worldH = worldW;
    botCount = bots.clamp(1, 3);
    botsAllied = allied;
    _civs = [civ, rivalCiv];
    if (botCivs != null) _civs = [civ, ...botCivs];
    while (_civs.length < botCount + 1) {
      _civs.add(Civ.values[rng.nextInt(Civ.values.length)]);
    }
    for (final t in this.bots) {
      _bots[t] = BotState()..wave = cfg.wave;
    }
    _setup();
    _updateFog();
  }

  Game._empty(int seed, this.diff, this.mapType)
      : rng = Random(seed),
        cfg = botCfgs[diff]!;

  List<Civ> _civs = const [Civ.steppe, Civ.forest];

  Civ civOf(Team t) => fac[t]?.civ ?? Civ.steppe;

  void _applyCivHp(Unit u) {
    final c = civOf(u.team);
    var m = 1.0;
    if (c == Civ.steppe &&
        isCavalry(u.kind)) {
      m = 1.25;
    }
    if (c == Civ.smith && isSoldier(u.kind)) m = 1.1;
    u.hp *= m;
    u.maxHp *= m;
  }

  /// Birim yükseltmelerinden gelen can çarpanı
  double _techHp(Tech k, UnitKind u) {
    final l = lineUps[k];
    if (l != null) return l.unit == u ? l.hp : 1;
    if (k == Tech.eliteUnique && isUnique(u)) return 1.25;
    if (k == Tech.sanctity && u == UnitKind.priest) return 1.5;
    return 1;
  }

  double _techBuildHp(Tech k, BuildKind b) {
    if (k == Tech.masonry && b != BuildKind.farm) return 1.2;
    if (k == Tech.guardTower && b == BuildKind.tower) return 1.4;
    return 1;
  }

  /// Birimin yükseltmelere göre güncel adı (Okçu → Arbaletli)
  String unitName(Team t, UnitKind k) {
    var n = unitStats[k]!.name;
    final ts = fac[t]?.techs;
    if (ts == null) return n;
    for (final e in lineUps.entries) {
      if (e.value.unit == k && ts.contains(e.key)) n = e.value.name;
    }
    if (isUnique(k) && ts.contains(Tech.eliteUnique)) n = 'Seçkin $n';
    return n;
  }

  /// Bu takımın bu binada yetiştirebileceği birimler
  List<UnitKind> trainList(Team t, BuildKind k) => trainsAt(k)
      .where((u) => !isUnique(u) || uniqueUnit[civOf(t)] == u)
      .toList();

  int score(Team t) {
    final f = fac[t];
    if (f == null) return 0;
    var r = 0;
    for (final e in ents.values) {
      if (e is Building && e.team == t) r += e.relics;
    }
    return (f.gathered * 0.1 + f.kills * 20 + f.razed * 40 + f.age * 100 +
            f.techs.length * 25 + f.pop * 5 + r * 50)
        .round();
  }

  int relicsOf(Team t) {
    var r = 0;
    for (final e in ents.values) {
      if (e is Building && !e.dead && e.team == t) r += e.relics;
    }
    return r;
  }

  void _applyCivBuilding(Building b) {
    if (civOf(b.team) == Civ.mountain && b.kind != BuildKind.farm) {
      b.maxHp *= 1.25;
      b.hp *= 1.25;
    }
  }

  double civGather(Team t, ResType r, bool fish) {
    final c = civOf(t);
    if (c == Civ.forest && r == ResType.wood) return 1.2;
    if (c == Civ.mountain && (r == ResType.stone || r == ResType.gold)) return 1.2;
    if (c == Civ.river && r == ResType.food) return fish ? 1.35 : 1.15;
    return 1;
  }

  double civSpeed(Unit u) {
    final c = civOf(u.team);
    if (c == Civ.steppe &&
        isCavalry(u.kind)) {
      return 1.1;
    }
    if (c == Civ.river && u.kind == UnitKind.villager) return 1.1;
    if (u.kind == UnitKind.priest && hasTech(u.team, Tech.fervor)) return 1.2;
    if (u.kind == UnitKind.tradeCart && hasTech(u.team, Tech.caravan)) return 1.4;
    return 1;
  }

  /// 0 = gündüz, 1 = gecenin en karanlık anı
  double get night {
    final ph = (time % dayLength) / dayLength;
    return max(0.0, -sin(2 * pi * ph));
  }

  bool get isNight => night > 0.15;

  // ------------------------------------------------------------ kayıt

  static Map<String, dynamic> _unitJson(Unit e) => {
        't': 'u',
        'id': e.id,
        'tm': e.team.index,
        'k': e.kind.index,
        'x': e.x,
        'y': e.y,
        'hp': e.hp,
        'mh': e.maxHp,
        'st': e.state.index,
        'tg': e.targetId,
        'dx': e.destX,
        'dy': e.destY,
        'hd': e.hasDest,
        'ct': e.cargoType.index,
        'cg': e.cargo,
        'n': e.name,
        'hx': e.homeX,
        'hy': e.homeY,
        'fc': e.face,
        ..._extra(e),
      };

  static Map<String, dynamic> _extra(Unit e) => {
        if (e.stance != 0) 'sn': e.stance,
        if (e.relic) 'rl': true,
        if (e.faith < 1) 'fa': e.faith,
        if (e.patrol) 'pt': [e.patX, e.patY],
        if (e.tradeA >= 0) 'ta': [e.tradeA, e.tradeB],
      };

  static void _readExtra(Unit u, Map<String, dynamic> m) {
    u.stance = (m['sn'] as int?) ?? 0;
    u.relic = (m['rl'] as bool?) ?? false;
    final fa = m['fa'];
    if (fa is num) u.faith = fa.toDouble();
    final pt = m['pt'];
    if (pt is List) {
      u.patrol = true;
      u.patX = _n(pt[0]);
      u.patY = _n(pt[1]);
    }
    final ta = m['ta'];
    if (ta is List) {
      u.tradeA = ta[0] as int;
      u.tradeB = ta[1] as int;
    }
  }

  static Unit _unitFromJson(Map<String, dynamic> m) {
    final k = UnitKind.values[m['k'] as int];
    final u = Unit(m['id'] as int, Team.values[m['tm'] as int], k, _n(m['x']),
        _n(m['y']), _n(m['mh']), unitStats[k]!.radius);
    u.hp = _n(m['hp']);
    u.state = UState.values[m['st'] as int];
    u.targetId = m['tg'] as int;
    u.destX = _n(m['dx']);
    u.destY = _n(m['dy']);
    u.hasDest = m['hd'] as bool;
    u.cargoType = ResType.values[m['ct'] as int];
    u.cargo = _n(m['cg']);
    u.name = m['n'] as String?;
    u.homeX = _n(m['hx']);
    u.homeY = _n(m['hy']);
    u.face = _n(m['fc']);
    _readExtra(u, m);
    return u;
  }

  Map<String, dynamic> toJson() {
    final list = <Map<String, dynamic>>[];
    for (final e in ents.values) {
      if (e.dead) continue;
      if (e is Unit) {
        list.add({
          't': 'u',
          'id': e.id,
          'tm': e.team.index,
          'k': e.kind.index,
          'x': e.x,
          'y': e.y,
          'hp': e.hp,
          'mh': e.maxHp,
          'st': e.state.index,
          'tg': e.targetId,
          'dx': e.destX,
          'dy': e.destY,
          'hd': e.hasDest,
          'ct': e.cargoType.index,
          'cg': e.cargo,
          'n': e.name,
          'hx': e.homeX,
          'hy': e.homeY,
          'fc': e.face,
          ..._extra(e),
        });
      } else if (e is Relic) {
        list.add({'t': 'k', 'id': e.id, 'x': e.x, 'y': e.y});
      } else if (e is Building) {
        list.add({
          't': 'b',
          'id': e.id,
          'tm': e.team.index,
          'k': e.kind.index,
          'x': e.x,
          'y': e.y,
          'hp': e.hp,
          'mh': e.maxHp,
          'bu': e.built,
          'pr': e.progress,
          'am': e.amount,
          'rl': e.hasRally,
          'rx': e.rallyX,
          'ry': e.rallyY,
          'rt': e.rallyTarget,
          'al': e.alarm,
          'lk': e.locked,
          'rq': e.relics,
          'gr': [for (final u in e.garrison) _unitJson(u)],
          'q': [
            for (final j in e.queue)
              {
                'u': j.unit?.index ?? -1,
                'a': j.ageUp,
                'te': j.tech?.index ?? -1,
                'l': j.left,
                'to': j.total,
              }
          ],
        });
      } else if (e is ResNode) {
        list.add({
          't': 'r',
          'id': e.id,
          'x': e.x,
          'y': e.y,
          'ty': e.type.index,
          'am': e.amount,
          'ma': e.maxAmount,
          'ca': e.carcass,
          'ra': e.radius,
        });
      }
    }
    final ex = StringBuffer();
    for (final b in explored) {
      ex.write(b ? '1' : '0');
    }
    return {
      'v': 1,
      'diff': diff.index,
      'ws': worldW,
      'mt': mapType.index,
      'gs': gameSpeed,
      'time': time,
      'next': _nextId,
      'pf': fac[Team.player]!.toJson(),
      'ex': ex.toString(),
      'wa': String.fromCharCodes(water.map((v) => 48 + v)),
      'bc': botCount,
      'ba': botsAllied,
      'bots': [
        for (final t in bots)
          {
            't': t.index,
            'f': fac[t]!.toJson(),
            'w': _bots[t]?.wave ?? cfg.wave,
            'p': _bots[t]?.pal ?? 0,
            's': _bots[t]?.stone ?? 0,
          }
      ],
      'fo': formation,
      'rt': {for (final e in relicT.entries) '${e.key.index}': e.value},
      'wt': {for (final e in wonderT.entries) '${e.key.index}': e.value},
      'e': list,
    };
  }

  static Game fromJson(Map<String, dynamic> j) {
    final ws = j['ws'];
    worldW = ws is num ? ws.toDouble() : 2600;
    worldH = worldW;
    final mt = j['mt'];
    final g = Game._empty(DateTime.now().millisecondsSinceEpoch & 0xffff,
        Difficulty.values[j['diff'] as int],
        mt is int ? MapType.values[mt] : MapType.lakes);
    final gs = j['gs'];
    if (gs is num) g.gameSpeed = gs.toDouble();
    g.time = _n(j['time']);
    g._nextId = j['next'] as int;
    g.fac[Team.player] = Faction.fromJson(j['pf'] as Map<String, dynamic>);
    final bl = j['bots'];
    if (bl is List) {
      g.botCount = (j['bc'] as int?) ?? bl.length;
      g.botsAllied = (j['ba'] as bool?) ?? true;
      for (final b in bl) {
        final m = b as Map<String, dynamic>;
        final t = Team.values[m['t'] as int];
        g.fac[t] = Faction.fromJson(m['f'] as Map<String, dynamic>);
        g._bots[t] = BotState()
          ..wave = (m['w'] as int?) ?? g.cfg.wave
          ..pal = (m['p'] as int?) ?? 0
          ..stone = (m['s'] as int?) ?? 0;
      }
    } else {
      // eski kayıt: tek bot
      g.fac[Team.enemy] = Faction.fromJson(j['ef'] as Map<String, dynamic>);
      g._bots[Team.enemy] = BotState()..wave = (j['wave'] as int?) ?? g.cfg.wave;
    }
    final wa = j['wa'];
    if (wa is String) {
      final on = sqrt(wa.length).round();
      for (var i = 0; i < wa.length; i++) {
        final v = wa.codeUnitAt(i) - 48;
        if (v <= 0) continue;
        final x = i % on, y = i ~/ on;
        if (x < gridN && y < gridN) g.water[y * gridN + x] = v;
      }
    }
    final wt = j['wt'];
    if (wt is Map) {
      for (final e in wt.entries) {
        g.wonderT[Team.values[int.parse(e.key as String)]] = _n(e.value);
      }
    }
    g.formation = (j['fo'] as int?) ?? 0;
    final rt = j['rt'];
    if (rt is Map) {
      for (final e in rt.entries) {
        g.relicT[Team.values[int.parse(e.key as String)]] = _n(e.value);
      }
    }
    final ex = j['ex'] as String;
    final eon = sqrt(ex.length).round();
    for (var i = 0; i < ex.length; i++) {
      final x = i % eon, y = i ~/ eon;
      if (x < fogN && y < fogN) g.explored[y * fogN + x] = ex[i] == '1';
    }
    for (final raw in (j['e'] as List)) {
      final m = raw as Map<String, dynamic>;
      final id = m['id'] as int;
      switch (m['t']) {
        case 'u':
          final k = UnitKind.values[m['k'] as int];
          final u = Unit(id, Team.values[m['tm'] as int], k, _n(m['x']),
              _n(m['y']), _n(m['mh']), unitStats[k]!.radius);
          u.hp = _n(m['hp']);
          u.state = UState.values[m['st'] as int];
          u.targetId = m['tg'] as int;
          u.destX = _n(m['dx']);
          u.destY = _n(m['dy']);
          u.hasDest = m['hd'] as bool;
          u.cargoType = ResType.values[m['ct'] as int];
          u.cargo = _n(m['cg']);
          u.name = m['n'] as String?;
          u.homeX = _n(m['hx']);
          u.homeY = _n(m['hy']);
          u.face = _n(m['fc']);
          _readExtra(u, m);
          g.ents[id] = u;
          break;
        case 'k':
          g.ents[id] = Relic(id, _n(m['x']), _n(m['y']));
          break;
        case 'b':
          final k = BuildKind.values[m['k'] as int];
          final b = Building(id, Team.values[m['tm'] as int], k, _n(m['x']),
              _n(m['y']), _n(m['mh']), buildStats[k]!.size / 2, m['bu'] as bool);
          b.hp = _n(m['hp']);
          b.progress = _n(m['pr']);
          b.amount = _n(m['am']);
          b.hasRally = m['rl'] as bool;
          b.rallyX = _n(m['rx']);
          b.rallyY = _n(m['ry']);
          b.rallyTarget = m['rt'] as int;
          b.alarm = (m['al'] as bool?) ?? false;
          b.locked = (m['lk'] as bool?) ?? false;
          b.relics = (m['rq'] as int?) ?? 0;
          final gr = m['gr'];
          if (gr is List) {
            for (final gu in gr) {
              b.garrison.add(_unitFromJson(gu as Map<String, dynamic>));
            }
          }
          for (final qr in (m['q'] as List)) {
            final q = qr as Map<String, dynamic>;
            final ui = q['u'] as int;
            final ti = q['te'] as int;
            final job = Job(ui < 0 ? null : UnitKind.values[ui], q['a'] as bool,
                _n(q['to']),
                tech: ti < 0 ? null : Tech.values[ti]);
            job.left = _n(q['l']);
            b.queue.add(job);
          }
          g.ents[id] = b;
          break;
        case 'r':
          final n = ResNode(id, _n(m['x']), _n(m['y']),
              ResType.values[m['ty'] as int], _n(m['ma']), _n(m['ra']));
          n.amount = _n(m['am']);
          n.carcass = m['ca'] as bool;
          g.ents[id] = n;
          break;
      }
    }
    g._updateFog();
    return g;
  }

  bool seen(double x, double y) {
    final cx = (x / fogCell).floor().clamp(0, fogN - 1);
    final cy = (y / fogCell).floor().clamp(0, fogN - 1);
    return visible[cy * fogN + cx];
  }

  bool known(double x, double y) {
    final cx = (x / fogCell).floor().clamp(0, fogN - 1);
    final cy = (y / fogCell).floor().clamp(0, fogN - 1);
    return explored[cy * fogN + cx];
  }

  int fogVersion = 0;
  final List<SoundEv> sfx = [];
  final List<Unit> _toGarrison = [];
  double _horn = 0;
  double _gateHint = 0;

  void sound(String n, [double x = -1, double y = -1]) {
    if (sfx.length < 40) sfx.add(SoundEv(n, x, y));
  }
  double ageFx = 0;
  double techFx = 0;
  String bigText = '';

  void _updateFog() {
    fogVersion++;
    for (var i = 0; i < visible.length; i++) {
      visible[i] = false;
    }
    for (final e in ents.values) {
      if (e.dead || e.team != Team.player) continue;
      double r;
      if (e is Unit) {
        r = 170;
      } else if (e is Building) {
        if (!e.built) {
          r = 90;
        } else if (e.kind == BuildKind.tower) {
          r = 320;
        } else if (e.kind == BuildKind.castle) {
          r = 380;
        } else if (isWall(e.kind)) {
          r = 80;
        } else {
          r = 230;
        }
      } else {
        continue;
      }
      final c0 = ((e.x - r) / fogCell).floor().clamp(0, fogN - 1);
      final c1 = ((e.x + r) / fogCell).floor().clamp(0, fogN - 1);
      final r0 = ((e.y - r) / fogCell).floor().clamp(0, fogN - 1);
      final r1 = ((e.y + r) / fogCell).floor().clamp(0, fogN - 1);
      for (var cy = r0; cy <= r1; cy++) {
        for (var cx = c0; cx <= c1; cx++) {
          final mx = (cx + 0.5) * fogCell, my = (cy + 0.5) * fogCell;
          if (_d(mx, my, e.x, e.y) <= r) {
            visible[cy * fogN + cx] = true;
            explored[cy * fogN + cx] = true;
          }
        }
      }
    }
  }

  Faction get me => fac[Team.player]!;

  void say(String m) {
    message = m;
    messageTimer = 2.6;
  }

  // ------------------------------------------------------------ kurulum

  /// Oyuncu sol altta; botlar sağ üst, sol üst, sağ alt köşelerde.
  void _makeBases() {
    bases
      ..clear()
      ..add(Offset2(homeX, homeY));
    final corners = [
      Offset2(worldW - homeX, worldH - homeY),
      Offset2(homeX, worldH - homeY),
      Offset2(worldW - homeX, homeY),
    ];
    for (var i = 0; i < botCount; i++) {
      bases.add(corners[i]);
    }
  }

  void _setup() {
    _makeBases();
    fac[Team.player] = Faction(200, 150, 0);
    fac[Team.player]!.civ = _civs[0];
    final all = [Team.player, ...bots];
    for (var i = 1; i < all.length; i++) {
      final t = all[i];
      fac[t] = Faction(cfg.food.toDouble(), cfg.wood.toDouble(), 0)
        ..gatherMul = cfg.gatherMul
        ..trainMul = cfg.trainMul
        ..civ = _civs[i];
    }
    for (var i = 0; i < all.length; i++) {
      final t = all[i];
      final bx = bases[i].x, by = bases[i].y;
      // kaynak ve birim yönü: haritanın ortasına doğru
      final sx = bx < worldW / 2 ? 1.0 : -1.0, sy = by > worldH / 2 ? 1.0 : -1.0;
      addBuilding(t, BuildKind.hearth, bx, by, built: true);
      for (var k = 0; k < 3; k++) {
        addUnit(t, UnitKind.villager, bx - 45 + k * 45, by + sy * 75);
      }
      addUnit(t, UnitKind.scout, bx + sx * 80, by - sy * 70);
      for (var k = 0; k < 4; k++) {
        final sh = addUnit(t, UnitKind.sheep, bx + sx * (150 + (k % 2) * 22), by - sy * (120 - (k ~/ 2) * 22));
        sh.scan = rng.nextDouble() * 4;
      }
    }
    _makeTerrain();
    for (var i = 0; i < bases.length; i++) {
      _baseClusters(i);
    }
    _spawnAnimals();
    final area = worldW * worldH / (2600 * 2600);
    int sc(double v) => max(2, (v * area).round());
    final woodN = switch (mapType) {
      MapType.forest => sc(46),
      MapType.plains => sc(10),
      MapType.desert => sc(9),
      MapType.winter => sc(30),
      _ => sc(22),
    };
    for (var i = 0; i < woodN; i++) {
      final p = _randomFarPoint();
      final big = mapType == MapType.forest || mapType == MapType.winter;
      _cluster(ResType.wood, p.x, p.y, (big ? 14 : 8) + rng.nextInt(7), big ? 150 : 100);
    }
    final rich = mapType == MapType.desert || mapType == MapType.highlands;
    for (var i = 0; i < sc(rich ? 10 : 6); i++) {
      final p = _randomFarPoint();
      _cluster(ResType.stone, p.x, p.y, 4 + rng.nextInt(3), 60);
    }
    for (var i = 0; i < sc(mapType == MapType.plains ? 13 : (mapType == MapType.desert ? 5 : 7)); i++) {
      final p = _randomFarPoint();
      _cluster(ResType.food, p.x, p.y, 5 + rng.nextInt(3), 70);
    }
    for (var i = 0; i < sc(rich ? 10 : 6); i++) {
      final p = _randomFarPoint();
      _cluster(ResType.gold, p.x, p.y, 3 + rng.nextInt(3), 50);
    }
    _placeRelics(worldW < 2300 ? 3 : (worldW < 3000 ? 4 : 5));
  }

  void _placeRelics(int n) {
    final put = <Relic>[];
    for (var tries = 0; tries < 400 && put.length < n; tries++) {
      final p = _randomFarPoint();
      final gap = tries < 250 ? 420.0 : 200.0;
      if (_nearBase(p.x, p.y, tries < 250 ? 620 : 430)) continue;
      if (p.x < 80 || p.y < 80 || p.x > worldW - 80 || p.y > worldH - 80) continue;
      if (_resBlocked(p.x, p.y) || nearSolid(p.x, p.y, 40)) continue;
      if (put.any((r) => _d(r.x, r.y, p.x, p.y) < gap)) continue;
      final r = Relic(_nextId++, p.x, p.y);
      ents[r.id] = r;
      put.add(r);
    }
  }

  void _makeTerrain() {
    switch (mapType) {
      case MapType.lakes:
        _makeLakes(2, 80);
        break;
      case MapType.river:
        _makeRiver();
        break;
      case MapType.sea:
        _makeSea();
        break;
      case MapType.desert:
        _makeLakes(3, 45); // vahalar
        break;
      case MapType.highlands:
        _makeCliffs();
        break;
      default:
        break;
    }
  }

  bool _nearBase(double x, double y, double r) {
    for (final b in bases) {
      if (_d(x, y, b.x, b.y) < r) return true;
    }
    return false;
  }

  void _blob(double cx, double cy, double r, int v) {
    final c0 = ((cx - r) / wallSeg).floor(), c1 = ((cx + r) / wallSeg).floor();
    final r0 = ((cy - r) / wallSeg).floor(), r1 = ((cy + r) / wallSeg).floor();
    for (var gy = r0; gy <= r1; gy++) {
      for (var gx = c0; gx <= c1; gx++) {
        if (gx < 1 || gy < 1 || gx >= gridN - 1 || gy >= gridN - 1) continue;
        if (gx * wallSeg >= worldW || gy * wallSeg >= worldH) continue;
        final px = gx * wallSeg + wallSeg / 2, py = gy * wallSeg + wallSeg / 2;
        if (_d(px, py, cx, cy) <= r) water[gy * gridN + gx] = v;
      }
    }
  }

  /// Ortada büyük, kıvrımlı kenarlı bir iç deniz
  void _makeSea() {
    final cx = worldW / 2, cy = worldH / 2;
    final r = worldW * 0.2;
    _blob(cx, cy, r, 1);
    for (var k = 0; k < 10; k++) {
      final a = k / 10 * 2 * pi + rng.nextDouble() * 0.4;
      final d = r * (0.75 + rng.nextDouble() * 0.25);
      _blob(cx + cos(a) * d, cy + sin(a) * d, r * (0.3 + rng.nextDouble() * 0.15), 1);
    }
    _placeFish((26 * worldW / 2600).round());
  }

  /// Dağlık: köyleri ayıran kaya sırtları, aralarında dar geçitler
  void _makeCliffs() {
    final ridges = (5 * worldW / 2600).round() + 2;
    var made = 0, tries = 0;
    while (made < ridges && tries < 400) {
      tries++;
      final x = 300 + rng.nextDouble() * (worldW - 600);
      final y = 300 + rng.nextDouble() * (worldH - 600);
      if (_nearBase(x, y, 520)) continue;
      final a = rng.nextDouble() * pi;
      final len = 260 + rng.nextDouble() * 320;
      final steps = (len / 18).round();
      var ok = true;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps - 0.5;
        if (_nearBase(x + cos(a) * len * t, y + sin(a) * len * t, 420)) ok = false;
      }
      if (!ok) continue;
      for (var i = 0; i <= steps; i++) {
        final t = i / steps - 0.5;
        final wob = sin(i * 0.7 + made) * 14;
        _blob(x + cos(a) * len * t - sin(a) * wob, y + sin(a) * len * t + cos(a) * wob,
            34 + sin(i * 1.3) * 10, 2);
      }
      made++;
    }
  }

  Point<double> _randomFarPoint() {
    var tries = 0;
    while (true) {
      tries++;
      final x = 150 + rng.nextDouble() * (worldW - 300);
      final y = 150 + rng.nextDouble() * (worldH - 300);
      if (_nearBase(x, y, 420)) continue;
      if (tries < 200 && nearSolid(x, y, 70)) continue;
      return Point<double>(x, y);
    }
  }

  void _makeLakes(int count, double size) {
    void blob(double cx, double cy, double r) => _blob(cx, cy, r, 1);

    final lakes = <List<double>>[];
    var tries = 0;
    while (lakes.length < count && tries < 300) {
      tries++;
      final x = 300 + rng.nextDouble() * (worldW - 600);
      final y = 300 + rng.nextDouble() * (worldH - 600);
      final mx = worldW - x, my = worldH - y;
      if (_nearBase(x, y, 650) || _nearBase(worldW - x, worldH - y, 650)) continue;
      if (_d(x, y, mx, my) < 380) continue;
      if (lakes.any((l) => _d(l[0], l[1], x, y) < 500)) continue;
      lakes.add([x, y]);
    }
    for (final l in lakes) {
      final r = size + rng.nextDouble() * size * 0.6;
      final parts = <List<double>>[
        [0, 0, r],
        for (var k = 0; k < 3; k++)
          [
            (rng.nextDouble() - 0.5) * r * 1.6,
            (rng.nextDouble() - 0.5) * r * 1.2,
            r * (0.5 + rng.nextDouble() * 0.4)
          ],
      ];
      for (final pt in parts) {
        blob(l[0] + pt[0], l[1] + pt[1], pt[2]);
        blob(worldW - l[0] - pt[0], worldH - l[1] - pt[1], pt[2]);
      }
    }
    _placeFish(count * 7);
  }

  void _makeRiver() {
    // sol üstten sağ alta, iki köyü ayıran kıvrımlı nehir
    final fords = [0.3, 0.5, 0.7];
    const steps = 400;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      if (fords.any((f) => (t - f).abs() < 0.025)) continue;
      double cx, cy;
      if (botCount > 1) {
        // birden fazla bot: haritayı yatay bölen nehir
        cx = t * worldW;
        cy = worldH / 2 + sin(t * pi * 3) * worldH * 0.06;
      } else {
        final bx = t * worldW, by = t * worldH;
        final off = sin(t * pi * 3) * worldW * 0.05;
        cx = bx + off * 0.7071;
        cy = by - off * 0.7071;
      }
      final r = 46 + sin(t * 17) * 8;
      final c0 = ((cx - r) / wallSeg).floor(), c1 = ((cx + r) / wallSeg).floor();
      final r0 = ((cy - r) / wallSeg).floor(), r1 = ((cy + r) / wallSeg).floor();
      for (var gy = r0; gy <= r1; gy++) {
        for (var gx = c0; gx <= c1; gx++) {
          if (gx < 0 || gy < 0 || gx >= gridN || gy >= gridN) continue;
          if (gx * wallSeg >= worldW || gy * wallSeg >= worldH) continue;
          final px = gx * wallSeg + wallSeg / 2, py = gy * wallSeg + wallSeg / 2;
          if (_d(px, py, cx, cy) <= r) water[gy * gridN + gx] = 1;
        }
      }
    }
    _placeFish((16 * worldW / 2600).round());
  }

  void _placeFish(int count) {
    // balıklar: kıyı suyunda
    final shore = <int>[];
    for (var gy = 1; gy < gridN - 1; gy++) {
      for (var gx = 1; gx < gridN - 1; gx++) {
        final i = gy * gridN + gx;
        if (water[i] != 1) continue;
        if (water[i - 1] == 0 || water[i + 1] == 0 || water[i - gridN] == 0 || water[i + gridN] == 0) {
          shore.add(i);
        }
      }
    }
    shore.shuffle(rng);
    var placed = 0;
    final used = <int>[];
    for (final i in shore) {
      if (placed >= count) break;
      final x = (i % gridN) * wallSeg + wallSeg / 2, y = (i ~/ gridN) * wallSeg + wallSeg / 2;
      if (used.any((u) => _d(x, y, (u % gridN) * wallSeg + 12, (u ~/ gridN) * wallSeg + 12) < 70)) continue;
      used.add(i);
      addRes(ResType.food, x, y, 220);
      placed++;
    }
  }

  void _baseClusters(int i) {
    final b = bases[i];
    final sx = b.x < worldW / 2 ? 1.0 : -1.0, sy = b.y > worldH / 2 ? 1.0 : -1.0;
    double fx(double v) => b.x + (v - homeX) * sx;
    double fy(double v) => b.y + (v - homeY) * sy;
    _cluster(ResType.food, fx(homeX + 190), fy(homeY - 120), 7, 60);
    _cluster(ResType.food, fx(homeX - 200), fy(homeY + 200), 5, 50);
    _cluster(ResType.wood, fx(homeX - 170), fy(homeY - 200), 12, 90);
    _cluster(ResType.wood, fx(homeX + 110), fy(homeY + 250), 10, 80);
    _cluster(ResType.stone, fx(homeX + 250), fy(homeY + 150), 5, 50);
    _cluster(ResType.gold, fx(homeX + 310), fy(homeY - 290), 4, 40);
  }

  void _cluster(ResType t, double cx, double cy, int n, double spread) {
    for (var i = 0; i < n; i++) {
      final a = rng.nextDouble() * 2 * pi;
      final r = rng.nextDouble() * spread;
      final x = (cx + cos(a) * r).clamp(40.0, worldW - 40).toDouble();
      final y = (cy + sin(a) * r).clamp(40.0, worldH - 40).toDouble();
      if (_resBlocked(x, y)) continue;
      final amt = t == ResType.wood
          ? 120.0
          : (t == ResType.food ? 110.0 : (t == ResType.gold ? 200.0 : 250.0));
      addRes(t, x, y, amt);
    }
  }

  bool _resBlocked(double x, double y) {
    if (nearSolid(x, y, 22)) return true;
    for (final e in ents.values) {
      if (e is Building || e is ResNode) {
        final pad = e is Building ? 36.0 : 16.0;
        if (_d(x, y, e.x, e.y) < e.radius + pad) return true;
      }
    }
    return false;
  }

  void _spawnAnimals() {
    void herd(UnitKind k, double cx, double cy, int n) {
      for (var i = 0; i < n; i++) {
        final x = (cx + (rng.nextDouble() - 0.5) * 70).clamp(40.0, worldW - 40).toDouble();
        final y = (cy + (rng.nextDouble() - 0.5) * 70).clamp(40.0, worldH - 40).toDouble();
        final u = addUnit(Team.nature, k, x, y);
        u.homeX = cx;
        u.homeY = cy;
        u.scan = rng.nextDouble() * 4;
      }
    }

    for (final b in bases) {
      final sx = b.x < worldW / 2 ? 1.0 : -1.0, sy = b.y > worldH / 2 ? 1.0 : -1.0;
      herd(UnitKind.deer, b.x + sx * 380, b.y - sy * 260, 3);
    }
    final herds = (8 * worldW * worldH / (2600 * 2600) * (mapType == MapType.plains ? 1.6 : 1)).round();
    for (var i = 0; i < herds; i++) {
      final p = _randomFarPoint();
      herd(UnitKind.deer, p.x, p.y, 3 + rng.nextInt(2));
    }
    var wolves = 0;
    var tries = 0;
    while (wolves < 6 && tries < 200) {
      tries++;
      final p = _randomFarPoint();
      if (_nearBase(p.x, p.y, 750)) continue;
      herd(UnitKind.wolf, p.x, p.y, 2);
      wolves++;
    }
  }

  bool hasTech(Team t, Tech k) => fac[t]?.techs.contains(k) ?? false;

  // ------------------------------------------------------------ yaratma

  Unit addUnit(Team team, UnitKind kind, double x, double y, {String? name}) {
    final s = unitStats[kind]!;
    final hero = name != null;
    final u = Unit(_nextId++, team, kind, x, y, hero ? s.hp * 1.5 : s.hp,
        s.radius);
    u.name = name;
    if (kind == UnitKind.villager && hasTech(team, Tech.loom)) {
      u.hp += 15;
      u.maxHp += 15;
    }
    if (isSoldier(kind) && hasTech(team, Tech.chainMail)) {
      u.hp *= 1.2;
      u.maxHp *= 1.2;
    }
    if (isSoldier(kind) && hasTech(team, Tech.armor)) {
      u.hp *= 1.25;
      u.maxHp *= 1.25;
    }
    u.homeX = x;
    u.homeY = y;
    if (fac.isNotEmpty && team != Team.nature) {
      _applyCivHp(u);
      for (final k in fac[team]?.techs ?? const <Tech>{}) {
        final m = _techHp(k, kind);
        u.hp *= m;
        u.maxHp *= m;
      }
    }
    ents[u.id] = u;
    return u;
  }

  Building addBuilding(Team team, BuildKind kind, double x, double y,
      {bool built = false}) {
    final s = buildStats[kind]!;
    final b = Building(_nextId++, team, kind, x, y, s.hp, s.size / 2, built);
    if (!built) b.hp = max(1.0, s.hp * 0.1);
    if (built) b.progress = 1;
    if (fac.isNotEmpty) {
      _applyCivBuilding(b);
      for (final k in fac[team]?.techs ?? const <Tech>{}) {
        final m = _techBuildHp(k, kind);
        b.hp *= m;
        b.maxHp *= m;
      }
    }
    ents[b.id] = b;
    return b;
  }

  ResNode addRes(ResType t, double x, double y, double amount) {
    final r = t == ResType.wood ? 14.0 : (t == ResType.food ? 12.0 : 14.0);
    final n = ResNode(_nextId++, x, y, t, amount, r);
    ents[n.id] = n;
    return n;
  }

  Building? findBuilding(Team t, BuildKind k) {
    for (final e in ents.values) {
      if (e is Building && e.team == t && e.kind == k && !e.dead) return e;
    }
    return null;
  }

  // ------------------------------------------------------------ yardımcılar

  double _d(double ax, double ay, double bx, double by) {
    final dx = ax - bx, dy = ay - by;
    return sqrt(dx * dx + dy * dy);
  }

  double _dist(Entity a, Entity b) => _d(a.x, a.y, b.x, b.y);

  ResType? resTypeOf(Entity e) {
    if (e is ResNode) return e.amount > 0 ? e.type : null;
    if (e is Building &&
        e.kind == BuildKind.farm &&
        e.built &&
        e.amount > 0) {
      return ResType.food;
    }
    return null;
  }

  double _amountOf(Entity e) {
    if (e is ResNode) return e.amount;
    if (e is Building) return e.amount;
    return 0;
  }

  void _take(Entity e, double a) {
    if (e is ResNode) {
      e.amount -= a;
      if (e.amount < 0) e.amount = 0;
    } else if (e is Building) {
      e.amount -= a;
      if (e.amount <= 0) {
        final f = fac[e.team];
        final cost = buildStats[BuildKind.farm]!.wood;
        if (f != null && f.autoFarm && f.wood >= cost) {
          f.wood -= cost;
          e.amount = farmFood(e.team);
        } else {
          e.amount = 0;
          e.hp = 0;
        }
      }
    }
  }

  double farmFood(Team t) =>
      600.0 +
      (hasTech(t, Tech.horseCollar) ? 150 : 0) +
      (hasTech(t, Tech.heavyPlow) ? 200 : 0);

  Entity? _nearestResourceAt(
      Team team, ResType t, double x, double y, double maxD) {
    Entity? best;
    var bd = maxD;
    for (final e in ents.values) {
      if (e.dead) continue;
      if (e is ResNode) {
        if (e.type != t) continue;
      } else if (e is Building) {
        if (e.kind != BuildKind.farm ||
            !e.built ||
            e.team != team ||
            t != ResType.food ||
            e.amount <= 0) {
          continue;
        }
      } else {
        continue;
      }
      final d = _d(x, y, e.x, e.y);
      if (d < bd) {
        bd = d;
        best = e;
      }
    }
    return best;
  }

  Building? _nearestDropoff(Unit u) {
    Building? best;
    var bd = 1e9;
    for (final e in ents.values) {
      if (e is Building &&
          !e.dead &&
          e.built &&
          e.team == u.team &&
          acceptsRes(e.kind, u.cargoType) &&
          (!isNaval(u.kind) || e.kind == BuildKind.dock)) {
        final d = _dist(u, e);
        if (d < bd) {
          bd = d;
          best = e;
        }
      }
    }
    return best;
  }

  Entity? _nearestEnemy(Unit u, double range) {
    Entity? best;
    var bd = range;
    for (final e in ents.values) {
      if (e.dead || allied(e.team, u.team)) continue;
      if (e is! Unit && e is! Building) continue;
      if (e.team == Team.nature && !(e is Unit && e.kind == UnitKind.wolf)) {
        continue;
      }
      if (onlyBuildings(u.kind) && e is! Building) continue;
      final d = _dist(u, e) - e.radius + (e is Building ? 30 : 0);
      if (d < bd) {
        bd = d;
        best = e;
      }
    }
    return best;
  }

  ResType _pickResType(Team team) {
    final c = <ResType, int>{
      ResType.food: 0,
      ResType.wood: 0,
      ResType.stone: 0,
      ResType.gold: 0,
    };
    for (final e in ents.values) {
      if (e is Unit &&
          !e.dead &&
          e.team == team &&
          e.kind == UnitKind.villager &&
          (e.state == UState.gather || e.state == UState.returning)) {
        c[e.cargoType] = c[e.cargoType]! + 1;
      }
    }
    if (c[ResType.food]! <= c[ResType.wood]!) return ResType.food;
    if (c[ResType.gold]! < 2 && c[ResType.wood]! >= 3) return ResType.gold;
    if (c[ResType.stone]! < 2 && c[ResType.wood]! >= 4) return ResType.stone;
    return ResType.wood;
  }

  // ------------------------------------------------------------ emirler

  void orderMove(Unit u, double x, double y) {
    u.patrol = false;
    u.cap = 0;
    u.autoT = false;
    u.hasWp = false;
    u.path = const [];
    u.state = UState.move;
    u.destX = x;
    u.destY = y;
    if (u.kind == UnitKind.sheep) {
      u.homeX = x;
      u.homeY = y;
    }
    u.hasDest = false;
    u.targetId = -1;
  }

  void orderAttackMove(Unit u, double x, double y) {
    u.patrol = false;
    u.cap = 0;
    u.autoT = false;
    u.hasWp = false;
    u.path = const [];
    if (u.kind == UnitKind.priest) {
      orderMove(u, x + (rng.nextDouble() - 0.5) * 60, y + 80);
      return;
    }
    u.state = UState.attackMove;
    u.destX = x;
    u.destY = y;
    u.hasDest = true;
    u.targetId = -1;
  }

  void orderAttack(Unit u, Entity t) {
    u.patrol = false;
    u.cap = 0;
    u.hasWp = false;
    u.path = const [];
    if (u.kind == UnitKind.priest) {
      if (t is! Unit || !canConvert(t) || !hostile(t.team, u.team)) return;
      if (u.relic) return;
      u.convT = 0;
    }
    if (u.kind == UnitKind.tradeCart) return;
    u.state = UState.attack;
    u.targetId = t.id;
    u.hasDest = false;
    u.autoT = false;
  }

  /// İkna edilebilir mi? (kuşatma araçları, gemiler ve hayvanlar edilemez)
  bool canConvert(Unit t) =>
      !isAnimal(t.kind) &&
      !isSiege(t.kind) &&
      !isNaval(t.kind) &&
      t.kind != UnitKind.tradeCart;

  void orderPatrol(Unit u, double x, double y) {
    final sx = u.x, sy = u.y;
    orderAttackMove(u, x, y);
    if (u.kind == UnitKind.priest) return;
    u.patrol = true;
    u.patX = sx;
    u.patY = sy;
  }

  /// Din Adamı emaneti almaya ya da taşıdığını İbadethane'ye götürmeye gider.
  String? orderRelic(Unit u, Entity t) {
    if (u.kind != UnitKind.priest) return 'Emaneti sadece Din Adamı taşır';
    if (t is Building && !u.relic) return 'Taşıdığı emanet yok';
    if (t is Relic && u.relic) return 'Zaten bir emanet taşıyor';
    u.patrol = false;
    u.cap = 0;
    u.hasWp = false;
    u.path = const [];
    u.hasDest = false;
    u.autoT = false;
    u.state = UState.relic;
    u.targetId = t.id;
    return null;
  }

  Building? _nearestOwn(Unit u, BuildKind k, {int not = -1}) {
    Building? best;
    var bd = 1e9;
    for (final e in ents.values) {
      if (e is Building && !e.dead && e.built && e.team == u.team && e.kind == k && e.id != not) {
        final d = _dist(u, e);
        if (d < bd) {
          bd = d;
          best = e;
        }
      }
    }
    return best;
  }

  void _relicStep(Unit u, double dt) {
    if (!u.relic) {
      final r = ents[u.targetId];
      if (r is! Relic) {
        u.state = UState.idle;
        return;
      }
      if (_moveToward(u, r.x, r.y, dt, r.radius + u.radius + 4)) {
        ents.remove(r.id);
        u.relic = true;
        u.hasWp = false;
        u.path = const [];
        sound('coin', u.x, u.y);
        final t = _nearestOwn(u, BuildKind.temple);
        if (u.team == Team.player) {
          say(t == null
              ? 'Emanet alındı! Götürmek için İbadethane kur'
              : 'Emanet alındı, İbadethane\'ye götürülüyor');
        }
        if (t == null) {
          u.state = UState.idle;
        } else {
          u.targetId = t.id;
        }
      }
      return;
    }
    var t = ents[u.targetId];
    if (t is! Building || t.dead || t.team != u.team || t.kind != BuildKind.temple) {
      t = _nearestOwn(u, BuildKind.temple);
      if (t == null) {
        u.state = UState.idle;
        return;
      }
      u.targetId = t.id;
    }
    if (_moveToward(u, t!.x, t.y, dt, t.radius + u.radius + 4)) {
      u.relic = false;
      (t as Building).relics++;
      u.state = UState.idle;
      if (u.team == Team.player) {
        sound('tech');
        say('Emanet yerleştirildi: sürekli altın kazandıracak');
      }
    }
  }

  void _dropRelics(double x, double y, int n) {
    for (var i = 0; i < n; i++) {
      final a = i * 2.4;
      final r = Relic(_nextId++, (x + cos(a) * 14 * i).clamp(20.0, worldW - 20).toDouble(),
          (y + sin(a) * 14 * i).clamp(20.0, worldH - 20).toDouble());
      ents[r.id] = r;
    }
  }

  /// Ticaret Arabası: kendi Pazar'ı ile hedef Pazar arasında gidip gelir.
  String? orderTrade(Unit u, [Building? to]) {
    if (u.kind != UnitKind.tradeCart) return null;
    var a = _nearestOwn(u, BuildKind.market);
    if (a == null) return 'Önce Pazar kur';
    var b = to;
    if (b == null) {
      var bd = 0.0;
      for (final e in ents.values) {
        if (e is Building && !e.dead && e.built && e.kind == BuildKind.market &&
            e.team == u.team && e.id != a.id) {
          final d = _dist(a, e);
          if (d > bd) {
            bd = d;
            b = e;
          }
        }
      }
    }
    if (b != null && b.id == a.id) {
      // kendi Pazar'ına dokunuldu: ticaret buradan en uzaktaki öbür Pazar'a
      final c = _nearestOwn(u, BuildKind.market, not: b.id);
      if (c == null) b = null;
      if (c != null) a = c;
    }
    if (b == null) {
      return 'Ticaret için ikinci bir Pazar gerek: uzağa bir Pazar daha kur ya da karşı kabilenin Pazar\'ına dokun';
    }
    u.patrol = false;
    u.cap = 0;
    u.hasWp = false;
    u.path = const [];
    u.tradeA = a.id;
    u.tradeB = b.id;
    u.cargo = 0;
    u.cargoType = ResType.gold;
    u.targetId = b.id;
    u.state = UState.trade;
    return null;
  }

  double tradeGold(double d) => d * 0.02 * (0.6 + d / 2000);

  void _tradeStep(Unit u, double dt) {
    final m = ents[u.targetId];
    if (m is! Building || m.dead) {
      u.state = UState.idle;
      if (orderTrade(u) != null) u.tradeA = -1;
      return;
    }
    if (!_moveToward(u, m.x, m.y, dt, m.radius + u.radius + 4)) return;
    u.hasWp = false;
    u.path = const [];
    if (m.id == u.tradeB) {
      final a = ents[u.tradeA];
      if (a is! Building || a.dead) {
        u.state = UState.idle;
        orderTrade(u);
        return;
      }
      u.cargo = tradeGold(_dist(a, m));
      u.targetId = a.id;
    } else {
      final f = fac[u.team]!;
      final g = u.cargo;
      f.gold += g;
      f.gathered += g;
      u.cargo = 0;
      u.targetId = u.tradeB;
      if (u.team == Team.player && g >= 1) {
        sound('coin', u.x, u.y);
        floats.add(FloatText(m.x, m.y - 30, '+${g.round()}🪙', 0xFFFFD54F));
      }
    }
  }

  void orderGather(Unit u, Entity r) {
    u.patrol = false;
    u.cap = 0;
    u.hasWp = false;
    u.path = const [];
    final t = resTypeOf(r);
    if (t == null) return;
    if (u.cargoType != t) u.cargo = 0;
    u.cargoType = t;
    u.targetId = r.id;
    u.hasDest = false;
    u.state = UState.gather;
  }

  void orderBuild(Unit u, Building b) {
    u.patrol = false;
    u.cap = 0;
    u.hasWp = false;
    u.path = const [];
    u.targetId = b.id;
    u.hasDest = false;
    u.state = UState.build;
  }

  // ------------------------------------------------------------ oyuncu işlemleri

  String? train(Team t, Building b, UnitKind k) {
    final f = fac[t]!;
    final s = unitStats[k]!;
    if (!b.built || b.dead) return 'Bina henüz hazır değil';
    if (!trainsAt(b.kind).contains(k)) {
      return '${s.name}: ${buildStats[trainBuilding(k)]!.name} binasında yetişir';
    }
    if (isUnique(k) && uniqueUnit[f.civ] != k) return 'Bu birim başka medeniyete özel';
    if (f.age < s.minAge) return '${ageNames[s.minAge]} gerekli';
    if (f.food < s.food) return 'Yeterli yiyecek yok';
    if (f.wood < s.wood) return 'Yeterli odun yok';
    if (f.gold < s.gold) return 'Yeterli altın yok';
    if (f.pop >= f.popCap) return 'Nüfus dolu, Kulübe yap';
    if (b.queue.length >= 5) return 'Kuyruk dolu';
    f.food -= s.food;
    f.wood -= s.wood;
    f.gold -= s.gold;
    f.pop++;
    final fast = isSoldier(k) && f.techs.contains(Tech.conscription) ? 0.75 : 1.0;
    b.queue.add(Job(k, false, s.trainTime * f.trainMul * fast));
    return null;
  }

  String? research(Team t, Building b, Tech k) {
    final f = fac[t]!;
    final ti = techInfo[k]!;
    if (!b.built || b.kind != ti.at) return '${buildStats[ti.at]!.name} gerekli';
    if (f.techs.contains(k)) return 'Zaten geliştirildi';
    final rq = techReq[k];
    if (rq != null && !f.techs.contains(rq)) return 'Önce ${techInfo[rq]!.name} gerekli';
    for (final e in ents.values) {
      if (e is Building && e.team == t && e.queue.any((j) => j.tech == k)) {
        return 'Zaten araştırılıyor';
      }
    }
    if (f.age < ti.minAge) return '${ageNames[ti.minAge]} gerekli';
    if (f.food < ti.food) return 'Yeterli yiyecek yok';
    if (f.wood < ti.wood) return 'Yeterli odun yok';
    if (f.gold < ti.gold) return 'Yeterli altın yok';
    if (b.queue.length >= 3) return 'Kuyruk dolu';
    f.food -= ti.food;
    f.wood -= ti.wood;
    f.gold -= ti.gold;
    b.queue.add(Job(null, false, ti.time * f.trainMul, tech: k));
    return null;
  }

  void orderGarrison(Unit u, Building b) {
    u.patrol = false;
    u.cap = 0;
    u.hasWp = false;
    u.path = const [];
    u.state = UState.garrison;
    u.targetId = b.id;
    u.hasDest = false;
  }

  int alarmOn(Team t) {
    var n = 0;
    final hearths = <Building>[];
    for (final e in ents.values) {
      if (e is Building &&
          !e.dead &&
          e.built &&
          e.team == t &&
          e.kind == BuildKind.hearth) {
        hearths.add(e);
      }
    }
    if (hearths.isEmpty) return 0;
    for (final h in hearths) {
      h.alarm = true;
    }
    for (final e in ents.values) {
      if (e is! Unit || e.dead || e.team != t || e.kind != UnitKind.villager) {
        continue;
      }
      Building? best;
      var bd = 900.0;
      for (final h in hearths) {
        final d = _dist(e, h);
        if (d < bd) {
          bd = d;
          best = h;
        }
      }
      if (best != null) {
        orderGarrison(e, best);
        n++;
      }
    }
    if (n > 0) sound('bell');
    return n;
  }

  int alarmOff(Team t) {
    var n = 0;
    for (final e in ents.values.toList()) {
      if (e is Building && e.team == t && e.kind == BuildKind.hearth) {
        e.alarm = false;
        n += ungarrison(e);
      }
    }
    for (final e in ents.values) {
      if (e is Unit && e.team == t && e.state == UState.garrison) {
        e.state = UState.idle;
        _retarget(e);
      }
    }
    return n;
  }

  int ungarrison(Building b) {
    final n = b.garrison.length;
    for (var i = 0; i < n; i++) {
      final u = b.garrison[i];
      final a = i / max(1, n) * 2 * pi;
      u.x = (b.x + cos(a) * (b.radius + 16)).clamp(8.0, worldW - 8).toDouble();
      u.y = (b.y + sin(a) * (b.radius + 16)).clamp(8.0, worldH - 8).toDouble();
      u.state = UState.idle;
      ents[u.id] = u;
      if (u.kind == UnitKind.villager) _retarget(u);
    }
    b.garrison.clear();
    return n;
  }

  String? trade(Team t, ResType r, bool buy) {
    if (r == ResType.gold) return null;
    final f = fac[t]!;
    var hasMarket = false;
    for (final e in ents.values) {
      if (e is Building &&
          e.team == t &&
          e.built &&
          !e.dead &&
          e.kind == BuildKind.market) {
        hasMarket = true;
        break;
      }
    }
    if (!hasMarket) return 'Pazar gerekli';
    final i = r.index;
    final p = f.price[i].roundToDouble();
    if (buy) {
      if (f.gold < p) return 'Yeterli altın yok ($p gerekli)';
      f.gold -= p;
      _addRes(f, r, 100);
      f.price[i] = min(400, f.price[i] + 6);
    } else {
      if (_getRes(f, r) < 100) return 'Satmak için 100 ${resNames[i]} gerekli';
      _addRes(f, r, -100);
      f.gold += (p * 0.75).roundToDouble();
      f.price[i] = max(25, f.price[i] - 6);
    }
    if (t == Team.player) sound('coin');
    return null;
  }

  double _getRes(Faction f, ResType r) => r == ResType.food
      ? f.food
      : (r == ResType.wood ? f.wood : (r == ResType.stone ? f.stone : f.gold));

  void _addRes(Faction f, ResType r, double a) {
    switch (r) {
      case ResType.food:
        f.food += a;
        break;
      case ResType.wood:
        f.wood += a;
        break;
      case ResType.stone:
        f.stone += a;
        break;
      case ResType.gold:
        f.gold += a;
        break;
    }
  }

  String? ageUp(Team t, Building b) {
    final f = fac[t]!;
    if (!b.built) return 'Ocak henüz hazır değil';
    if (f.age >= maxAge) return 'Zaten son çağdasın';
    for (final j in b.queue) {
      if (j.ageUp) return 'Çağ atlama zaten sürüyor';
    }
    final n = f.age + 1;
    if (f.food < ageFood[n]) return 'Yeterli yiyecek yok';
    if (f.wood < ageWood[n]) return 'Yeterli odun yok';
    if (f.stone < ageStone[n]) return 'Yeterli taş yok';
    if (f.gold < ageGold[n]) return 'Yeterli altın yok';
    f.gold -= ageGold[n];
    f.food -= ageFood[n];
    f.wood -= ageWood[n];
    f.stone -= ageStone[n];
    b.queue.add(Job(null, true, 25 * f.trainMul));
    return null;
  }

  String? spaceError(BuildKind k, double x, double y) {
    final r = buildStats[k]!.size / 2;
    if (x < r + 20 || y < r + 20 || x > worldW - r - 20 || y > worldH - r - 20) {
      return 'Harita dışı';
    }
    if (k == BuildKind.dock) {
      if (isSolid(x, y)) return 'Liman kıyıya kurulur, suyun içine değil';
      if (!nearWater(x, y, r + 14)) return 'Liman su kenarına kurulmalı';
      if (dockWater(x, y) == null) return 'Liman su kenarına kurulmalı';
    } else if (nearSolid(x, y, r * 0.8)) {
      return 'Suya veya kayalığa bina kurulamaz';
    }
    for (final e in ents.values) {
      if (e.dead) continue;
      if (e is Building || e is ResNode) {
        if (e is ResNode && k == BuildKind.dock && isWater(e.x, e.y)) continue;
        if (_d(x, y, e.x, e.y) < r + e.radius + 8) return 'Burası dolu';
      }
    }
    return null;
  }

  /// Limanın önündeki en yakın su noktası (gemiler burada doğar)
  Offset2? dockWater(double x, double y) {
    Offset2? best;
    var bd = 1e9;
    final c0 = ((x - 90) / wallSeg).floor(), c1 = ((x + 90) / wallSeg).floor();
    final r0 = ((y - 90) / wallSeg).floor(), r1 = ((y + 90) / wallSeg).floor();
    for (var gy = r0; gy <= r1; gy++) {
      for (var gx = c0; gx <= c1; gx++) {
        if (gx < 1 || gy < 1 || gx >= gridN - 1 || gy >= gridN - 1) continue;
        if (water[gy * gridN + gx] != 1) continue;
        // gemi sığsın: komşular da su olsun
        var open = 0;
        for (final o in const [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
          if (water[(gy + o[1]) * gridN + gx + o[0]] == 1) open++;
        }
        if (open < 3) continue;
        final px = gx * wallSeg + wallSeg / 2, py = gy * wallSeg + wallSeg / 2;
        final d = _d(px, py, x, y);
        if (d < bd) {
          bd = d;
          best = Offset2(px, py);
        }
      }
    }
    return best;
  }

  ResNode? nearestFish(double x, double y, double maxD) {
    ResNode? best;
    var bd = maxD;
    for (final e in ents.values) {
      if (e is ResNode && !e.dead && e.type == ResType.food && e.amount > 0 && isWater(e.x, e.y)) {
        final d = _d(x, y, e.x, e.y);
        if (d < bd) {
          bd = d;
          best = e;
        }
      }
    }
    return best;
  }

  /// Köye yakın, liman kurulabilecek kıyı noktası
  Offset2? shoreSpot(double hx, double hy, double maxD) {
    Offset2? best;
    var bd = maxD;
    for (var gy = 1; gy < gridN - 1; gy++) {
      for (var gx = 1; gx < gridN - 1; gx++) {
        final i = gy * gridN + gx;
        if (water[i] != 0) continue;
        if (water[i - 1] != 1 && water[i + 1] != 1 && water[i - gridN] != 1 && water[i + gridN] != 1) continue;
        final px = gx * wallSeg + wallSeg / 2, py = gy * wallSeg + wallSeg / 2;
        if (px > worldW - 40 || py > worldH - 40) continue;
        final d = _d(px, py, hx, hy);
        if (d < bd && spaceError(BuildKind.dock, px, py) == null) {
          bd = d;
          best = Offset2(px, py);
        }
      }
    }
    return best;
  }

  String? costError(Team t, BuildKind k) {
    final f = fac[t]!;
    final s = buildStats[k]!;
    if (f.age < s.minAge) return '${ageNames[s.minAge]} gerekli';
    if (f.wood < s.wood) return 'Yeterli odun yok';
    if (f.stone < s.stone) return 'Yeterli taş yok';
    return null;
  }

  String? canPlace(Team t, BuildKind k, double x, double y) {
    return costError(t, k) ?? spaceError(k, x, y);
  }

  /// Duvar çizgisinin parça noktaları (başlangıçtan bitişe).
  double _snap(double v) => (v / wallSeg).floor() * wallSeg + wallSeg / 2;

  List<Offset2> wallPoints(double x0, double y0, double x1, double y1) {
    final ax = _snap(x0), ay = _snap(y0), bx = _snap(x1), by = _snap(y1);
    final steps =
        max(1, (max((bx - ax).abs(), (by - ay).abs()) / wallSeg).round());
    final pts = <Offset2>[];
    for (var i = 0; i <= steps; i++) {
      final k = i / steps;
      final px = _snap(ax + (bx - ax) * k), py = _snap(ay + (by - ay) * k);
      if (pts.isNotEmpty && pts.last.x == px && pts.last.y == py) continue;
      pts.add(Offset2(px, py));
    }
    return pts;
  }

  /// Ağaç ve çalılar duvarı engellemez (duvar onları keser).
  bool wallSpotOk(double x, double y) {
    if (x < 20 || y < 20 || x > worldW - 20 || y > worldH - 20) return false;
    if (isSolid(x, y)) return false;
    for (final e in ents.values) {
      if (e.dead) continue;
      if (e is Building) {
        final lim = isWall(e.kind) ? wallSeg * 0.45 : e.radius + 14;
        if (_d(x, y, e.x, e.y) < lim) return false;
      } else if (e is ResNode &&
          (e.type == ResType.stone || e.type == ResType.gold)) {
        if (_d(x, y, e.x, e.y) < e.radius + 12) return false;
      }
    }
    return true;
  }

  /// Duvar noktası mevcut duvarın üstüne mi düşüyor (zaten kapalı).
  bool wallSpotTaken(double x, double y) {
    for (final e in ents.values) {
      if (e is Building && !e.dead && isWall(e.kind) && _d(x, y, e.x, e.y) < wallSeg * 0.45) {
        return true;
      }
    }
    return false;
  }

  void _clearForWall(double x, double y) {
    for (final e in ents.values) {
      if (e is ResNode &&
          !e.dead &&
          (e.type == ResType.wood || (e.type == ResType.food && !e.carcass)) &&
          _d(x, y, e.x, e.y) < e.radius + 14) {
        e.amount = 0;
      }
    }
  }

  /// Kaç parça kurulabilir, toplam maliyet.
  (int, int, int) wallPlan(
      Team t, BuildKind k, double x0, double y0, double x1, double y1) {
    final s = buildStats[k]!;
    var n = 0;
    for (final p in wallPoints(x0, y0, x1, y1)) {
      if (wallSpotOk(p.x, p.y)) n++;
    }
    return (n, n * s.wood, n * s.stone);
  }

  String? placeWall(Team t, BuildKind k, double x0, double y0, double x1,
      double y1, List<Unit> builders) {
    final ce = costError(t, k);
    if (ce != null) return ce;
    final f = fac[t]!;
    final s = buildStats[k]!;
    Building? first;
    var made = 0;
    for (final p in wallPoints(x0, y0, x1, y1)) {
      if (!wallSpotOk(p.x, p.y)) continue;
      if (f.wood < s.wood || f.stone < s.stone) break;
      _clearForWall(p.x, p.y);
      f.wood -= s.wood;
      f.stone -= s.stone;
      final b = addBuilding(t, k, p.x, p.y, built: false);
      first ??= b;
      made++;
    }
    if (first == null) return 'Buraya duvar kurulamaz';
    for (final u in builders) {
      orderBuild(u, first);
    }
    if (t == Team.player) say('$made parça duvar kuruluyor');
    return null;
  }

  String? demolish(Team t, Building b) {
    if (b.team != t || b.dead) return null;
    if (b.kind == BuildKind.hearth) {
      var n = 0;
      for (final e in ents.values) {
        if (e is Building &&
            e.team == t &&
            e.kind == BuildKind.hearth &&
            !e.dead) {
          n++;
        }
      }
      if (n <= 1) return 'Son Ocak yıkılamaz';
    }
    if (!b.built) {
      final f = fac[t]!;
      final s = buildStats[b.kind]!;
      f.wood += s.wood;
      f.stone += s.stone;
    }
    if (b.garrison.isNotEmpty) ungarrison(b);
    for (final j in b.queue) {
      if (j.unit != null) {
        final st = unitStats[j.unit]!;
        fac[t]!.food += st.food;
        fac[t]!.wood += st.wood;
        fac[t]!.gold += st.gold;
      }
    }
    b.queue.clear();
    b.demolished = true;
    b.hp = 0;
    return null;
  }

  /// Bir duvar parçasını kapıya çevirir. amount: 1 = taş kapı, 0 = ahşap.
  String? toggleGateLock(Team t, Building g) {
    if (g.team != t || g.kind != BuildKind.gate || !g.built) return 'Bu bir kapı değil';
    g.locked = !g.locked;
    _rebuildGrids();
    sound(g.locked ? 'hammer' : 'click', g.x, g.y);
    return null;
  }

  /// Çit duvarı taş duvara çevirir (parça başına 6 taş). all: bağlı tüm çit hattı.
  String? upgradeWall(Team t, Building w, {bool all = false}) {
    if (w.team != t || !w.built || !(w.kind == BuildKind.palisade || (w.kind == BuildKind.gate && w.amount == 0))) {
      return 'Sadece tahta çit taş duvara çevrilir';
    }
    final f = fac[t]!;
    if (f.age < buildStats[BuildKind.wall]!.minAge) return '${ageNames[buildStats[BuildKind.wall]!.minAge]} gerekli';
    final list = <Building>[w];
    if (all) {
      // bağlı çit parçalarını bul (komşu hücreler)
      final seen = <int>{w.id};
      var i = 0;
      while (i < list.length) {
        final c = list[i++];
        for (final e in ents.values) {
          if (e is Building && !e.dead && e.team == t && e.built && !seen.contains(e.id) &&
              (e.kind == BuildKind.palisade || (e.kind == BuildKind.gate && e.amount == 0)) &&
              (e.x - c.x).abs() <= wallSeg + 2 && (e.y - c.y).abs() <= wallSeg + 2) {
            seen.add(e.id);
            list.add(e);
          }
        }
      }
    }
    final cost = list.length * 6;
    if (f.stone < 6) return 'Yeterli taş yok (6 gerekli)';
    var done = 0;
    for (final b in list) {
      if (f.stone < 6) break;
      f.stone -= 6;
      final frac = b.hp / b.maxHp;
      if (b.kind == BuildKind.gate) {
        b.amount = 1;
        b.maxHp = 1100;
      } else {
        ents.remove(b.id);
        final nb = addBuilding(t, BuildKind.wall, b.x, b.y, built: true);
        nb.hp = nb.maxHp * frac;
        continue;
      }
      b.hp = b.maxHp * frac;
      done++;
    }
    cost;
    done;
    _rebuildGrids();
    if (t == Team.player) sound('hammer', w.x, w.y);
    return null;
  }

  /// Bağlı çit hattındaki parça sayısı (düğmede bedeli göstermek için)
  int palisadeLine(Building w) {
    final list = <Building>[w];
    final seen = <int>{w.id};
    var i = 0;
    while (i < list.length) {
      final c = list[i++];
      for (final e in ents.values) {
        if (e is Building && !e.dead && e.team == w.team && e.built && !seen.contains(e.id) &&
            (e.kind == BuildKind.palisade || (e.kind == BuildKind.gate && e.amount == 0)) &&
            (e.x - c.x).abs() <= wallSeg + 2 && (e.y - c.y).abs() <= wallSeg + 2) {
          seen.add(e.id);
          list.add(e);
        }
      }
    }
    return list.length;
  }

  String? makeGate(Team t, Building w) {
    if (!w.built || w.team != t || w.kind == BuildKind.gate || !isWall(w.kind)) {
      return 'Önce duvar parçası seç';
    }
    final f = fac[t]!;
    final stone = w.kind == BuildKind.wall;
    if (stone && f.stone < 20) return 'Yeterli taş yok (20 gerekli)';
    if (!stone && f.wood < 20) return 'Yeterli odun yok (20 gerekli)';
    if (stone) {
      f.stone -= 20;
    } else {
      f.wood -= 20;
    }
    final frac = w.hp / w.maxHp;
    ents.remove(w.id);
    final g = addBuilding(t, BuildKind.gate, w.x, w.y, built: true);
    g.amount = stone ? 1 : 0;
    g.maxHp = stone ? 1100 : 300;
    g.hp = g.maxHp * frac;
    if (t == Team.player) sound('hammer', g.x, g.y);
    return null;
  }

  String? place(Team t, BuildKind k, double x, double y, List<Unit> builders) {
    final err = canPlace(t, k, x, y);
    if (err != null) return err;
    final f = fac[t]!;
    final s = buildStats[k]!;
    f.wood -= s.wood;
    f.stone -= s.stone;
    final b = addBuilding(t, k, x, y, built: false);
    for (final u in builders) {
      orderBuild(u, b);
    }
    return null;
  }

  // ------------------------------------------------------------ ana döngü

  void update(double dt) {
    if (winner != null) return;
    time += dt;
    if (messageTimer > 0) messageTimer -= dt;
    _recount();
    final list = ents.values.toList();
    for (final e in list) {
      if (e.dead) continue;
      if (e is Unit) {
        _updateUnit(e, dt);
      } else if (e is Building) {
        _updateBuilding(e, dt);
      }
    }
    for (final u in _toGarrison) {
      final b = ents[u.targetId];
      if (b is Building && !b.dead && ents.containsKey(u.id)) {
        ents.remove(u.id);
        b.garrison.add(u);
      }
    }
    _toGarrison.clear();
    for (final u in _converted) {
      ents[u.id] = u;
    }
    _converted.clear();
    if (_horn > 0) _horn -= dt;
    if (_gateHint > 0) _gateHint -= dt;
    _separate(dt);
    _wallCollide(dt);
    for (final t in bots) {
      if (findBuilding(t, BuildKind.hearth) == null) continue;
      _me = t;
      _bs = _bots.putIfAbsent(t, () => BotState()..wave = cfg.wave);
      _botUpdate(dt);
    }
    for (final p in projs) {
      p.life -= dt;
    }
    for (final k in marks) {
      k.life -= dt / gameSpeed;
    }
    marks.removeWhere((k) => k.life <= 0);
    for (final ft in floats) {
      ft.life -= dt;
    }
    floats.removeWhere((f) => f.life <= 0);
    for (final d in decals) {
      d.life -= dt;
    }
    decals.removeWhere((d) => d.life <= 0);
    _relicTick(dt);
    // anıt geri sayımı
    for (final t in [Team.player, ...bots]) {
      final w = findBuilding(t, BuildKind.wonder);
      if (w != null && w.built) {
        final before = wonderT[t] ?? 0;
        wonderT[t] = before + dt;
        if (before == 0) {
          sound('horn');
          say(t == Team.player
              ? 'Anıtın tamamlandı! 5 dakika ayakta kalırsa kazanırsın'
              : 'Rakip anıtını tamamladı! 5 dakikada yıkmalısın');
        }
        if (wonderT[t]! >= wonderWin) winner = t;
      } else {
        wonderT.remove(t);
      }
    }
    for (final e in ents.values) {
      if (e.hitT > 0) e.hitT -= dt;
      if (e.healT > 0) e.healT -= dt;
    }
    if (ageFx > 0) ageFx -= dt;
    if (techFx > 0) techFx -= dt;
    _fogTimer -= dt;
    if (_fogTimer <= 0) {
      _fogTimer = 0.2;
      _updateFog();
    }
    projs.removeWhere((p) => p.life <= 0);
    for (final b in beams) {
      b.life -= dt;
    }
    beams.removeWhere((b) => b.life <= 0);
    final deadIds = <int>[];
    final deadDeer = <Unit>[];
    for (final e in ents.values) {
      if (e.dead) {
        deadIds.add(e.id);
        if (e is Unit &&
            (e.kind == UnitKind.deer || e.kind == UnitKind.sheep)) {
          deadDeer.add(e);
        }
        if (e is Building && e.kind != BuildKind.farm && known(e.x, e.y)) {
          sound('collapse', e.x, e.y);
        }
        if (e is Building && e.kind != BuildKind.farm) {
          decals.add(Decal(e.x, e.y, 1, e.team.index, e.radius, isWall(e.kind) ? 15 : 45));
        } else if (e is Unit &&
            e.kind != UnitKind.deer &&
            e.kind != UnitKind.sheep &&
            decals.length < 120) {
          decals.add(Decal(e.x, e.y, 0, e.team.index, isSiege(e.kind) || e.kind == UnitKind.tradeCart ? 2 : 1, 10));
        }
        final hitBy = e.lastHit;
        final other = hitBy != null && hitBy != e.team ? fac[hitBy] : null;
        if (other != null) {
          if (e is Unit) {
            other.kills++;
          } else if (e is Building &&
              e.kind != BuildKind.farm &&
              !e.demolished) {
            other.razed++;
          }
        }
      }
    }
    for (final d in deadDeer) {
      final c = addRes(
          ResType.food, d.x, d.y, d.kind == UnitKind.sheep ? 100 : 140);
      c.carcass = true;
      for (final e in ents.values) {
        if (e is Unit &&
            !e.dead &&
            e.kind == UnitKind.villager &&
            e.targetId == d.id) {
          orderGather(e, c);
        }
      }
    }
    for (final id in deadIds) {
      final e = ents.remove(id);
      if (e is Building) {
        // içeridekiler dışarı çıkar, emanetler yere düşer
        if (e.garrison.isNotEmpty) ungarrison(e);
        if (e.relics > 0) _dropRelics(e.x, e.y, e.relics);
      } else if (e is Unit && e.relic) {
        _dropRelics(e.x, e.y, 1);
      }
    }
    if (findBuilding(Team.player, BuildKind.hearth) == null) {
      winner = Team.enemy;
    } else if (bots.every((t) => findBuilding(t, BuildKind.hearth) == null)) {
      winner = Team.player;
    }
  }

  static int garrisonCap(BuildKind k) =>
      k == BuildKind.castle ? 20 : (k == BuildKind.tower ? 5 : (k == BuildKind.hearth ? 15 : 0));

  void _relicTick(double dt) {
    var total = 0;
    final by = <Team, int>{};
    for (final e in ents.values) {
      if (e is Relic) total++;
      if (e is Unit && e.relic) total++;
      if (e is Building && !e.dead && e.relics > 0) {
        total += e.relics;
        by[e.team] = (by[e.team] ?? 0) + e.relics;
      }
    }
    for (final e in by.entries) {
      final f = fac[e.key];
      if (f != null) {
        f.gold += e.value * 0.5 * dt;
        f.gathered += e.value * 0.5 * dt;
      }
    }
    for (final t in [Team.player, ...bots]) {
      if (total >= 3 && by[t] == total) {
        final before = relicT[t] ?? 0;
        relicT[t] = before + dt;
        if (before == 0) {
          sound('horn');
          say(t == Team.player
              ? 'Bütün emanetler sende! 5 dakika korursan kazanırsın'
              : '${teamName(t)} bütün emanetleri topladı! 5 dakikada İbadethane\'sini yık');
        }
        if (relicT[t]! >= relicWin) winner = t;
      } else {
        relicT.remove(t);
      }
    }
  }

  void _recount() {
    for (final f in fac.values) {
      f.pop = 0;
      f.popCap = 0;
    }
    for (final e in ents.values) {
      if (e.dead) continue;
      final f = fac[e.team];
      if (f == null) continue;
      if (e is Unit) {
        if (!isAnimal(e.kind)) f.pop++;
      } else if (e is Building) {
        f.pop += e.garrison.length;
        if (e.built) f.popCap += buildStats[e.kind]!.pop;
        for (final j in e.queue) {
          if (j.unit != null) f.pop++;
        }
      }
    }
    for (final f in fac.values) {
      if (f.popCap > popMax) f.popCap = popMax;
    }
  }

  Offset2? _goalOf(Unit u) {
    if (u.state == UState.move || u.state == UState.attackMove) {
      return Offset2(u.destX, u.destY);
    }
    if (u.state == UState.returning) {
      Building? best;
      var bd = 1e9;
      for (final e in ents.values) {
        if (e is Building &&
            e.team == u.team &&
            e.built &&
            !e.dead &&
            acceptsRes(e.kind, u.cargoType) &&
            (!isNaval(u.kind) || e.kind == BuildKind.dock)) {
          final d = _dist(u, e);
          if (d < bd) {
            bd = d;
            best = e;
          }
        }
      }
      return best == null ? null : Offset2(best.x, best.y);
    }
    final t = ents[u.targetId];
    if (t == null) return null;
    return Offset2(t.x, t.y);
  }

  // ------------------------------------------------------------ yol bulma

  static const int gridN = 150; // 150 * 24 >= en büyük harita
  final Map<Team, Uint8List> _grid = {};
  Uint8List _navGrid = Uint8List(gridN * gridN);
  double _gridT = 0;
  int _pathBudget = 0;

  bool _blocksFor(Building w, Team t) {
    if (w.dead) return false;
    if (w.kind == BuildKind.castle) {
      return !allied(w.team, t) && (w.built || w.progress >= 0.3);
    }
    if (!isWall(w.kind)) return false;
    final own = allied(w.team, t);
    if (w.kind == BuildKind.gate) {
      return (!own || w.locked) && (w.built || w.progress >= 0.3);
    }
    if (own) return w.built;
    return w.built || w.progress >= 0.3;
  }

  void _rebuildGrids() {
    for (final t in Team.values) {
      final g = Uint8List(gridN * gridN);
      for (final e in ents.values) {
        if (e is! Building || !_blocksFor(e, t)) continue;
        if (e.kind == BuildKind.castle) {
          final c0 = ((e.x - e.radius) / wallSeg).floor();
          final c1 = ((e.x + e.radius) / wallSeg).floor();
          final r0 = ((e.y - e.radius) / wallSeg).floor();
          final r1 = ((e.y + e.radius) / wallSeg).floor();
          for (var cy = r0; cy <= r1; cy++) {
            for (var cx = c0; cx <= c1; cx++) {
              if (cx >= 0 && cy >= 0 && cx < gridN && cy < gridN) g[cy * gridN + cx] = 1;
            }
          }
        } else {
          final cx = (e.x / wallSeg).floor(), cy = (e.y / wallSeg).floor();
          if (cx >= 0 && cy >= 0 && cx < gridN && cy < gridN) g[cy * gridN + cx] = 1;
        }
      }
      for (var i = 0; i < g.length; i++) {
        if (water[i] != 0) g[i] = 1;
      }
      // harita dışındaki hücreler kapalı (yoksa yol haritanın dışından dolanır)
      final lastX = ((worldW - 8) / wallSeg).floor();
      final lastY = ((worldH - 8) / wallSeg).floor();
      for (var cy = 0; cy < gridN; cy++) {
        for (var cx = 0; cx < gridN; cx++) {
          if (cx > lastX || cy > lastY) g[cy * gridN + cx] = 1;
        }
      }
      _grid[t] = g;
    }
    // gemiler için: sadece su açık
    final nv = Uint8List(gridN * gridN);
    final lastX = ((worldW - 8) / wallSeg).floor();
    final lastY = ((worldH - 8) / wallSeg).floor();
    for (var cy = 0; cy < gridN; cy++) {
      for (var cx = 0; cx < gridN; cx++) {
        final i = cy * gridN + cx;
        nv[i] = (water[i] == 1 && cx <= lastX && cy <= lastY) ? 0 : 1;
      }
    }
    _navGrid = nv;
  }

  /// Izgarada A* ile yol bulur. Bulamazsa null.
  List<Offset2>? findPath(Team t, double sx, double sy, double gx, double gy, {bool naval = false}) {
    final g = naval ? _navGrid : _grid[t];
    if (g == null) return null;
    int cl(double v) => (v / wallSeg).floor().clamp(0, gridN - 1);
    final s0 = cl(sy) * gridN + cl(sx);
    final goal = cl(gy) * gridN + cl(gx);
    if (s0 == goal) return [Offset2(gx, gy)];
    final total = gridN * gridN;
    final gScore = Float64List(total)..fillRange(0, total, double.infinity);
    final came = Int32List(total)..fillRange(0, total, -1);
    final closed = Uint8List(total);
    final heap = <int>[];
    final fScore = Float64List(total);
    final gxC = goal % gridN, gyC = goal ~/ gridN;
    double h(int n) {
      final dx = (n % gridN - gxC).abs(), dy = (n ~/ gridN - gyC).abs();
      return (dx + dy) + (1.4142 - 2) * min(dx, dy);
    }

    void push(int n) {
      heap.add(n);
      var i = heap.length - 1;
      while (i > 0) {
        final p = (i - 1) >> 1;
        if (fScore[heap[p]] <= fScore[heap[i]]) break;
        final tmp = heap[p];
        heap[p] = heap[i];
        heap[i] = tmp;
        i = p;
      }
    }

    int pop() {
      final top = heap.first;
      final last = heap.removeLast();
      if (heap.isNotEmpty) {
        heap[0] = last;
        var i = 0;
        while (true) {
          final l = i * 2 + 1, r = l + 1;
          var m = i;
          if (l < heap.length && fScore[heap[l]] < fScore[heap[m]]) m = l;
          if (r < heap.length && fScore[heap[r]] < fScore[heap[m]]) m = r;
          if (m == i) break;
          final tmp = heap[m];
          heap[m] = heap[i];
          heap[i] = tmp;
          i = m;
        }
      }
      return top;
    }

    bool free(int n) => n == goal || n == s0 || g[n] == 0;
    gScore[s0] = 0;
    fScore[s0] = h(s0);
    push(s0);
    var expanded = 0;
    var found = false;
    while (heap.isNotEmpty && expanded < 24000) {
      final cur = pop();
      if (closed[cur] == 1) continue;
      closed[cur] = 1;
      expanded++;
      if (cur == goal) {
        found = true;
        break;
      }
      final cx = cur % gridN, cy = cur ~/ gridN;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          if (dx == 0 && dy == 0) continue;
          final nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= gridN || ny >= gridN) continue;
          final n = ny * gridN + nx;
          if (closed[n] == 1 || !free(n)) continue;
          if (dx != 0 && dy != 0) {
            // köşeden kesme yok
            if (!free(cy * gridN + nx) || !free(ny * gridN + cx)) continue;
          }
          final cost = gScore[cur] + (dx != 0 && dy != 0 ? 1.4142 : 1.0);
          if (cost < gScore[n]) {
            gScore[n] = cost;
            fScore[n] = cost + h(n);
            came[n] = cur;
            push(n);
          }
        }
      }
    }
    if (!found) return null;
    final cells = <int>[];
    var c = goal;
    while (c != -1 && c != s0) {
      cells.add(c);
      c = came[c];
    }
    final rev = cells.reversed.toList();
    // gereksiz ara noktaları at (görüş hattı)
    bool los(double ax, double ay, double bx, double by) {
      final d = _d(ax, ay, bx, by);
      final n = max(1, (d / 8).ceil());
      for (var k = 1; k < n; k++) {
        final px = ax + (bx - ax) * k / n, py = ay + (by - ay) * k / n;
        final cell = cl(py) * gridN + cl(px);
        if (!free(cell)) return false;
        // birimin genişliği: komşu hücrelere de bak
        for (final o in const [[8, 0], [-8, 0], [0, 8], [0, -8]]) {
          final c2 = cl(py + o[1]) * gridN + cl(px + o[0]);
          if (!free(c2)) return false;
        }
      }
      return true;
    }

    final pts = <Offset2>[];
    var ax = sx, ay = sy;
    var k = 0;
    while (k < rev.length) {
      var best = k;
      for (var m = rev.length - 1; m > k; m--) {
        final bx = (rev[m] % gridN) * wallSeg + wallSeg / 2;
        final by = (rev[m] ~/ gridN) * wallSeg + wallSeg / 2;
        if (los(ax, ay, bx, by)) {
          best = m;
          break;
        }
      }
      final bx = (rev[best] % gridN) * wallSeg + wallSeg / 2;
      final by = (rev[best] ~/ gridN) * wallSeg + wallSeg / 2;
      pts.add(Offset2(bx, by));
      ax = bx;
      ay = by;
      k = best + 1;
    }
    if (pts.isNotEmpty) pts[pts.length - 1] = Offset2(gx, gy);
    return pts;
  }

  void _wallCollide(double dt) {
    _gridT -= dt;
    if (_gridT <= 0) {
      _gridT = 0.5;
      _rebuildGrids();
    }
    _pathBudget = 6;
    final walls = <Building>[];
    for (final e in ents.values) {
      if (e is Building && !e.dead && (isWall(e.kind) || e.kind == BuildKind.castle)) {
        walls.add(e);
      }
    }
    for (final e in ents.values) {
      if (e is! Unit || e.dead) continue;
      if (e.pathCd > 0) e.pathCd -= dt;
      _stuckCheck(e, dt);
      var blocked = -1;
      var ownBlock = false;
      var waterBlock = false;
      final ucx = (e.x / wallSeg).floor(), ucy = (e.y / wallSeg).floor();
      final naval = isNaval(e.kind);
      for (var oy = -1; oy <= 1; oy++) {
        for (var ox = -1; ox <= 1; ox++) {
          final gx = ucx + ox, gy = ucy + oy;
          if (gx < 0 || gy < 0 || gx >= gridN || gy >= gridN) continue;
          if (naval ? water[gy * gridN + gx] == 1 : water[gy * gridN + gx] == 0) continue;
          final wx = gx * wallSeg + wallSeg / 2, wy = gy * wallSeg + wallSeg / 2;
          final h = wallSeg / 2 + e.radius - 2;
          final dx = e.x - wx, dy = e.y - wy;
          if (dx.abs() >= h || dy.abs() >= h) continue;
          final px = h - dx.abs(), py = h - dy.abs();
          if (px < py) {
            e.x += dx >= 0 ? px : -px;
          } else {
            e.y += dy >= 0 ? py : -py;
          }
          waterBlock = true;
        }
      }
      final wr = min(e.radius, 10.0);
      for (final w in naval ? const <Building>[] : walls) {
        if (!_blocksFor(w, e.team)) continue;
        final h = w.kind == BuildKind.castle ? w.radius + e.radius - 2 : w.radius + wr - 2;
        final dx = e.x - w.x, dy = e.y - w.y;
        if (dx.abs() >= h || dy.abs() >= h) continue;
        final px = h - dx.abs(), py = h - dy.abs();
        if (px < py) {
          e.x += dx >= 0 ? px : -px;
        } else {
          e.y += dy >= 0 ? py : -py;
        }
        blocked = w.id;
        ownBlock = w.team == e.team;
      }
      if (blocked >= 0 || waterBlock) {
        e.blockedBy = blocked;
        e.blockT += dt;
      } else {
        e.blockT = max(0.0, e.blockT - dt * 2);
        if (e.blockT <= 0) e.blockedBy = -1;
      }
      if ((blocked < 0 && !waterBlock) || e.blockT < 0.25) continue;
      // hedefe zaten varmışsa (ör. kıyıdan balık tutma) yol arama
      if (e.state == UState.gather && e.working) continue;
      if (e.state == UState.idle) continue;
      if (e.kind == UnitKind.wolf || e.kind == UnitKind.deer) continue;
      // yol ara
      if (e.pathCd <= 0 && _pathBudget > 0 && (!e.hasWp || e.blockT > 1.5)) {
        _pathBudget--;
        final goal = _goalOf(e);
        if (goal != null) {
          final path = findPath(e.team, e.x, e.y, goal.x, goal.y, naval: naval);
          if (path != null) {
            e.path = path;
            e.pathI = 0;
            e.hasWp = true;
            e.blockT = 0;
            e.pathCd = 0.8;
            continue;
          }
        }
        e.pathCd = 2.5;
        // yol yok
        if (blocked < 0) continue;
        if (ownBlock) {
          if (e.team == Team.player && _gateHint <= 0) {
            _gateHint = 15;
            say('Birimlerin dışarı çıkamıyor: bir duvar parçasını kapıya çevir');
          }
          continue;
        }
        if (e.team != Team.nature &&
            e.kind != UnitKind.sheep &&
            e.kind != UnitKind.priest &&
            e.state != UState.attack) {
          final w = ents[e.blockedBy];
          if (w != null && !w.dead) {
            final keep = e.state == UState.attackMove;
            e.state = UState.attack;
            e.targetId = w.id;
            e.hasDest = keep || e.hasDest;
            e.blockT = 0;
            e.hasWp = false;
            e.path = const [];
          }
        }
      }
    }
  }


  /// Bir yere takılıp ilerleyemeyen birimi kurtarır: önce yeniden yol arar, olmazsa vazgeçer.
  void _stuckCheck(Unit e, double dt) {
    e.chkT += dt;
    if (e.chkT < 2) return;
    final moved = _d(e.x, e.y, e.chkX, e.chkY);
    e.chkX = e.x;
    e.chkY = e.y;
    e.chkT = 0;
    final active = e.state == UState.move ||
        e.state == UState.attackMove ||
        (e.state == UState.attack && !e.working);
    if (!active || isAnimal(e.kind) || moved > 6) {
      e.stuckT = 0;
      return;
    }
    e.stuckT += 2;
    if (e.stuckT >= 8 && e.stuckT < 24 && e.stuckT % 4 == 0) {
      // kalabalıkta kilitlendi: yana küçük bir adım at ve yolu yenile
      final a = rng.nextDouble() * 2 * pi;
      final nx = e.x + cos(a) * 10, ny = e.y + sin(a) * 10;
      final ok = isNaval(e.kind) ? isWater(nx, ny) : !isSolid(nx, ny);
      if (ok) {
        e.x = nx.clamp(6.0, worldW - 6).toDouble();
        e.y = ny.clamp(6.0, worldH - 6).toDouble();
      }
      e.hasWp = false;
      e.path = const [];
      e.pathCd = 0;
    }
    if (e.stuckT >= 26) {
      e.stuckT = 0;
      e.hasWp = false;
      e.path = const [];
      if (e.state == UState.attack) {
        _afterTarget(e);
        if (e.state == UState.attackMove) {
          e.state = UState.idle;
          e.hasDest = false;
        }
      } else {
        e.state = UState.idle;
        e.hasDest = false;
      }
    } else if (e.stuckT >= 4) {
      e.hasWp = false;
      e.path = const [];
      e.pathCd = 0;
      e.blockT = max(e.blockT, 1.6);
    }
  }

  /// İki nokta arasında su var mı (nehir/göl karşısı)?
  bool waterBetween(double x0, double y0, double x1, double y1) {
    final d = _d(x0, y0, x1, y1);
    final n = max(1, (d / 12).ceil());
    for (var k = 1; k < n; k++) {
      if (isSolid(x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n)) return true;
    }
    return false;
  }

  void _separate(double dt) {
    final us = <Unit>[];
    for (final e in ents.values) {
      if (e is Unit && !e.dead) us.add(e);
    }
    final k = min(1.0, dt * 8);
    for (var i = 0; i < us.length; i++) {
      for (var j = i + 1; j < us.length; j++) {
        final a = us[i], b = us[j];
        final dx = b.x - a.x, dy = b.y - a.y;
        final minD = a.radius + b.radius - 2;
        final d2 = dx * dx + dy * dy;
        if (d2 >= minD * minD) continue;
        final d = sqrt(d2);
        double nx = 1, ny = 0;
        if (d > 0.01) {
          nx = dx / d;
          ny = dy / d;
        }
        // büyük ve yürüyen birimler daha az itilir; bekleyenler yol verir
        final ma = a.radius * a.radius * (a.moving ? 1.6 : 1.0);
        final mb = b.radius * b.radius * (b.moving ? 1.6 : 1.0);
        final push = (minD - d) * k;
        final pa = push * mb / (ma + mb), pb = push * ma / (ma + mb);
        a.x -= nx * pa;
        a.y -= ny * pa;
        b.x += nx * pb;
        b.y += ny * pb;
      }
    }
  }

  // ------------------------------------------------------------ binalar

  void _updateBuilding(Building b, double dt) {
    if (!b.built) return;
    for (final u in b.garrison) {
      if (u.hp < u.maxHp) u.hp = min(u.maxHp, u.hp + 1.5 * dt);
    }
    if (b.kind == BuildKind.temple) {
      b.cooldown -= dt;
      if (b.cooldown <= 0) {
        b.cooldown = 1;
        for (final e in ents.values) {
          if (e is Unit &&
              !e.dead &&
              e.team == b.team &&
              !isSiege(e.kind) &&
              e.hp < e.maxHp &&
              _d(b.x, b.y, e.x, e.y) <= templeRange) {
            e.hp = min(e.maxHp, e.hp + 4);
            e.healT = 0.7;
          }
        }
      }
    }
    if (b.kind == BuildKind.hearth || b.kind == BuildKind.castle) {
      final castle = b.kind == BuildKind.castle;
      b.cooldown = max(0.0, b.cooldown - dt);
      if (b.cooldown <= 0) {
        final targets = <Unit>[];
        for (final e in ents.values) {
          if (e is Unit &&
              !e.dead &&
              !allied(e.team, b.team) &&
              (e.team != Team.nature || e.kind == UnitKind.wolf) &&
              e.kind != UnitKind.sheep &&
              _d(b.x, b.y, e.x, e.y) <= (castle ? 320 : 270)) {
            targets.add(e);
          }
        }
        if (targets.isNotEmpty) {
          targets.sort((a, c) =>
              _d(b.x, b.y, a.x, a.y).compareTo(_d(b.x, b.y, c.x, c.y)));
          final n = castle ? 5 + b.garrison.length ~/ 3 : min(8, 1 + b.garrison.length ~/ 2);
          for (var i = 0; i < n; i++) {
            final tg = targets[i % targets.length];
            tg.hp -= (castle ? 6 : 4) * _pierce(tg.kind);
            tg.lastHit = b.team;
            tg.hitT = 0.2;
            projs.add(Proj(b.x + (i - n / 2) * 5, b.y - 30, tg.x, tg.y, 0.35));
          }
          if (known(b.x, b.y)) sound('arrow', b.x, b.y);
          b.cooldown = 2.0;
        }
      }
    }
    if (b.kind == BuildKind.tower) {
      b.cooldown = max(0.0, b.cooldown - dt);
      if (b.cooldown <= 0) {
        Unit? target;
        final bal = hasTech(b.team, Tech.ballistics);
        var bd = bal ? 250.0 : 230.0;
        for (final e in ents.values) {
          if (e is Unit && !e.dead && !allied(e.team, b.team) && e.kind != UnitKind.sheep &&
              (e.team != Team.nature || e.kind == UnitKind.wolf)) {
            final d = _d(b.x, b.y, e.x, e.y);
            if (d < bd) {
              bd = d;
              target = e;
            }
          }
        }
        if (target != null) {
          final arrows = 1 + b.garrison.length ~/ 2;
          var dm = 11.0 + (bal ? 1 : 0);
          if (hasTech(b.team, Tech.guardTower)) dm *= 1.6;
          target.hp -= dm * arrows * _pierce(target.kind);
          target.lastHit = b.team;
          target.hitT = 0.2;
          for (var i = 0; i < arrows; i++) {
            projs.add(Proj(b.x + (i - (arrows - 1) / 2) * 5, b.y - 30, target.x, target.y, 0.3));
          }
          b.cooldown = 1.4;
        }
      }
    }
    if (b.queue.isNotEmpty) {
      final j = b.queue.first;
      j.left -= dt;
      if (j.left <= 0) {
        b.queue.removeAt(0);
        if (j.ageUp) {
          final f = fac[b.team]!;
          f.age++;
          if (b.team == Team.player) {
            say('${ageNames[f.age]} başladı!');
            ageFx = 3.0;
            bigText = ageNames[f.age].toUpperCase();
            sound('age');
          }
        } else if (j.tech != null) {
          final f = fac[b.team]!;
          f.techs.add(j.tech!);
          for (final e in ents.values) {
            if (e.team != b.team) continue;
            if (e is Unit) {
              final m = _techHp(j.tech!, e.kind);
              e.hp *= m;
              e.maxHp *= m;
            } else if (e is Building) {
              final m = _techBuildHp(j.tech!, e.kind);
              e.hp *= m;
              e.maxHp *= m;
              for (final g in e.garrison) {
                final gm = _techHp(j.tech!, g.kind);
                g.hp *= gm;
                g.maxHp *= gm;
              }
            }
          }
          if (j.tech == Tech.loom) {
            for (final e in ents.values) {
              if (e is Unit && e.team == b.team && e.kind == UnitKind.villager) {
                e.hp += 15;
                e.maxHp += 15;
              }
            }
          }
          if (j.tech == Tech.chainMail) {
            for (final e in ents.values) {
              if (e is Unit && e.team == b.team && isSoldier(e.kind)) {
                e.hp *= 1.2;
                e.maxHp *= 1.2;
              }
            }
          }
          if (j.tech == Tech.armor) {
            for (final e in ents.values) {
              if (e is Unit && e.team == b.team && isSoldier(e.kind)) {
                e.hp *= 1.25;
                e.maxHp *= 1.25;
              }
            }
          }
          if (b.team == Team.player) {
            say('${techInfo[j.tech]!.name} geliştirildi!');
            techFx = 2.0;
            sound('tech');
          }
        } else if (j.unit != null) {
          fac[b.team]!.trained++;
          if (b.team == Team.player) sound('ready', b.x, b.y);
          var sx = b.x + (rng.nextDouble() - 0.5) * 30, sy = b.y + b.radius + 18;
          if (isNaval(j.unit!)) {
            final wp = dockWater(b.x, b.y);
            if (wp != null) {
              sx = wp.x;
              sy = wp.y;
            }
          }
          final u = addUnit(b.team, j.unit!, sx, sy);
          if (u.kind == UnitKind.fishShip && !b.hasRally) {
            final fish = nearestFish(u.x, u.y, 1500);
            if (fish != null) orderGather(u, fish);
          }
          if (u.kind == UnitKind.tradeCart) {
            final e = orderTrade(u);
            if (e != null && u.team == Team.player) say(e);
          }
          final rt = b.hasRally ? ents[b.rallyTarget] : null;
          if (u.state == UState.trade) {
            // araba yola çıktı
          } else if (b.hasRally &&
              u.kind == UnitKind.villager &&
              rt != null &&
              !rt.dead &&
              resTypeOf(rt) != null) {
            orderGather(u, rt);
          } else if (b.hasRally) {
            orderMove(u, b.rallyX + (rng.nextDouble() - 0.5) * 40,
                b.rallyY + (rng.nextDouble() - 0.5) * 40);
          } else if (u.kind == UnitKind.villager) {
            final t = _pickResType(b.team);
            final r = _nearestResourceAt(b.team, t, b.x, b.y, 3000);
            if (r != null) orderGather(u, r);
          }
        }
      }
    }
  }

  // ------------------------------------------------------------ birimler

  /// Toplu hareket: düzen aralığı birim boyuna göre, kapalı yere düşen noktalar en yakın boş yere kayar.
  void groupMove(List<Unit> us, double x, double y, {bool attack = false}) {
    if (us.isEmpty) return;
    final n = us.length;
    var maxR = 0.0;
    for (final u in us) {
      maxR = max(maxR, u.radius);
    }
    final form = us.first.team == Team.player ? formation : 0;
    var gap = max(26.0, maxR * 2 + 4);
    if (form == 2) gap *= 2.1;
    final cols = max(1, form == 1 ? (sqrt(n) * 1.6).ceil() : sqrt(n).ceil());
    var slow = 1e9;
    for (final u in us) {
      slow = min(slow, unitStats[u.kind]!.speed * civSpeed(u));
    }
    // büyük birimler ortaya
    final sorted = [...us]..sort((a, b) => b.radius.compareTo(a.radius));
    final slots = <Offset2>[];
    for (var i = 0; i < n; i++) {
      final ox = ((i % cols) - (cols - 1) / 2) * gap;
      final oy = ((i ~/ cols) - ((n - 1) ~/ cols) / 2) * gap;
      slots.add(Offset2(x + ox, y + oy));
    }
    slots.sort((a, b) => _d(a.x, a.y, x, y).compareTo(_d(b.x, b.y, x, y)));
    for (var i = 0; i < n; i++) {
      final u = sorted[i];
      final naval = isNaval(u.kind);
      var p = slots[i];
      bool bad(double px, double py) {
        if (px < 10 || py < 10 || px > worldW - 10 || py > worldH - 10) return true;
        if (naval) return !isWater(px, py);
        if (isSolid(px, py)) return true;
        final g = _grid[u.team];
        if (g == null) return false;
        final cx = (px / wallSeg).floor(), cy = (py / wallSeg).floor();
        return cx >= 0 && cy >= 0 && cx < gridN && cy < gridN && g[cy * gridN + cx] != 0;
      }
      if (bad(p.x, p.y)) {
        Offset2? best;
        for (var r = 12.0; r <= 160 && best == null; r += 12) {
          for (var k = 0; k < 16; k++) {
            final a = k / 16 * 2 * pi;
            final qx = p.x + cos(a) * r, qy = p.y + sin(a) * r;
            if (!bad(qx, qy)) {
              best = Offset2(qx, qy);
              break;
            }
          }
        }
        if (best != null) p = best;
      }
      if (attack) {
        orderAttackMove(u, p.x, p.y);
      } else {
        orderMove(u, p.x, p.y);
        if (form == 1 && n > 1) u.cap = slow;
      }
    }
  }

  /// Düz çizgi boyunca yol açık mı (duvar, su, kayalık yok)?
  bool lineFree(Team t, double x0, double y0, double x1, double y1, {bool naval = false}) {
    final g = naval ? _navGrid : _grid[t];
    if (g == null) return true;
    final d = _d(x0, y0, x1, y1);
    final n = max(1, (d / 7).ceil());
    final sc = (x0 / wallSeg).floor(), sr = (y0 / wallSeg).floor();
    final ec = (x1 / wallSeg).floor(), er = (y1 / wallSeg).floor();
    for (var k = 1; k < n; k++) {
      final x = x0 + (x1 - x0) * k / n, y = y0 + (y1 - y0) * k / n;
      final cx = (x / wallSeg).floor(), cy = (y / wallSeg).floor();
      if ((cx == sc && cy == sr) || (cx == ec && cy == er)) continue;
      if (cx < 0 || cy < 0 || cx >= gridN || cy >= gridN) return false;
      if (g[cy * gridN + cx] != 0) return false;
    }
    return true;
  }

  bool _moveToward(Unit u, double tx, double ty, double dt, double stop) {
    final naval = isNaval(u.kind);
    if (!u.hasWp && u.pathCd <= 0 && !isAnimal(u.kind) && _pathBudget > 0) {
      // yol kapalıysa takılmayı beklemeden hemen yol bul
      u.pathCd = 0.7;
      if (_d(u.x, u.y, tx, ty) > stop + 30 && !lineFree(u.team, u.x, u.y, tx, ty, naval: naval)) {
        _pathBudget--;
        final path = findPath(u.team, u.x, u.y, tx, ty, naval: naval);
        if (path != null && path.isNotEmpty) {
          u.path = path;
          u.pathI = 0;
          u.hasWp = true;
          u.pathCd = 1.2;
        }
      }
    }
    if (u.hasWp) {
      // görünen sonraki noktaya atla (yolu düzleştir)
      while (u.pathI + 1 < u.path.length) {
        final nx = u.path[u.pathI + 1];
        if (_d(u.x, u.y, nx.x, nx.y) < 160 && lineFree(u.team, u.x, u.y, nx.x, nx.y, naval: naval)) {
          u.pathI++;
        } else {
          break;
        }
      }
      final reach = max(9.0, u.radius * 0.9);
      while (u.pathI < u.path.length) {
        final p = u.path[u.pathI];
        if (_d(u.x, u.y, p.x, p.y) < reach) {
          u.pathI++;
          continue;
        }
        // hedefe zaten yakınsak yolu bırak
        if (_d(u.x, u.y, tx, ty) <= stop + 2) break;
        _stepToward(u, p.x, p.y, dt, 2);
        return false;
      }
      u.hasWp = false;
      u.path = const [];
    }
    return _stepToward(u, tx, ty, dt, stop);
  }

  bool _stepToward(Unit u, double tx, double ty, double dt, double stop) {
    final dx = tx - u.x, dy = ty - u.y;
    final d = sqrt(dx * dx + dy * dy);
    if (d <= stop) return true;
    var s = unitStats[u.kind]!.speed * civSpeed(u);
    if (u.cap > 0 && u.state == UState.move) s = min(s, u.cap);
    s *= dt;
    if (u.kind == UnitKind.villager && hasTech(u.team, Tech.wheelbarrow)) {
      s *= 1.1;
    }
    final mv = min(s, d - stop);
    u.moving = true;
    u.walk += mv;
    if (dx.abs() > 0.5) u.face = dx > 0 ? 1 : -1;
    u.x = (u.x + dx / d * mv).clamp(6.0, worldW - 6).toDouble();
    u.y = (u.y + dy / d * mv).clamp(6.0, worldH - 6).toDouble();
    return d - mv <= stop + 0.5;
  }

  void _updateUnit(Unit u, double dt) {
    u.cooldown = max(0.0, u.cooldown - dt);
    u.moving = false;
    u.working = false;
    if (isAnimal(u.kind)) {
      _animal(u, dt);
      return;
    }
    if (u.kind == UnitKind.priest) {
      if (u.faith < 1) {
        u.faith = min(1.0, u.faith + dt / (hasTech(u.team, Tech.illumination) ? 18 : 36));
      }
      if (u.state != UState.attack) _priestHeal(u);
    }
    switch (u.state) {
      case UState.idle:
        _idle(u, dt);
        break;
      case UState.move:
        if (_moveToward(u, u.destX, u.destY, dt, 4)) u.state = UState.idle;
        break;
      case UState.gather:
        _gather(u, dt);
        break;
      case UState.returning:
        _returning(u, dt);
        break;
      case UState.build:
        _build(u, dt);
        break;
      case UState.attack:
        _attack(u, dt);
        break;
      case UState.attackMove:
        _attackMove(u, dt);
        break;
      case UState.relic:
        _relicStep(u, dt);
        break;
      case UState.trade:
        _tradeStep(u, dt);
        break;
      case UState.garrison:
        final b = ents[u.targetId];
        if (b is! Building || b.dead || !b.built || b.team != u.team) {
          u.state = UState.idle;
          break;
        }
        if (_moveToward(u, b.x, b.y, dt, b.radius + u.radius + 2)) {
          if (b.garrison.length < garrisonCap(b.kind)) {
            _toGarrison.add(u);
          } else {
            u.state = UState.idle;
          }
        }
        break;
    }
  }

  void _animal(Unit u, double dt) {
    if (u.kind == UnitKind.sheep && u.state == UState.move) {
      if (_moveToward(u, u.destX, u.destY, dt, 4)) {
        u.state = UState.idle;
        u.homeX = u.x;
        u.homeY = u.y;
        u.scan = 3 + rng.nextDouble() * 4;
      }
      return;
    }
    if (u.kind == UnitKind.sheep) {
      u.scan -= dt;
      if (u.scan <= 0) {
        u.scan = 4 + rng.nextDouble() * 5;
        final a = rng.nextDouble() * 2 * pi;
        u.destX = (u.homeX + cos(a) * 25).clamp(30.0, worldW - 30).toDouble();
        u.destY = (u.homeY + sin(a) * 25).clamp(30.0, worldH - 30).toDouble();
        u.flee = 1.5;
      }
      if (u.flee > 0) {
        u.flee -= dt;
        _moveToward(u, u.destX, u.destY, dt * 0.3, 2);
      }
      return;
    }
    if (u.kind == UnitKind.deer) {
      if (u.flee > 0) {
        u.flee -= dt;
        _moveToward(u, u.destX, u.destY, dt * 1.15, 4);
        return;
      }
    } else {
      if (u.state == UState.attack) {
        if (_d(u.x, u.y, u.homeX, u.homeY) > 450) {
          u.state = UState.move;
          u.destX = u.homeX;
          u.destY = u.homeY;
          u.targetId = -1;
          return;
        }
        _attack(u, dt);
        return;
      }
      u.scan -= dt;
      if (u.state != UState.move && u.scan <= 0) {
        u.scan = 0.5;
        Unit? best;
        var bd = 150.0;
        for (final e in ents.values) {
          if (e is Unit &&
              !e.dead &&
              e.team != Team.nature &&
              e.kind != UnitKind.ram) {
            final d = _dist(u, e);
            if (d < bd) {
              bd = d;
              best = e;
            }
          }
        }
        if (best != null) {
          u.targetId = best.id;
          u.state = UState.attack;
          return;
        }
      }
    }
    if (u.state == UState.move) {
      if (_moveToward(u, u.destX, u.destY, dt * 0.45, 4)) {
        u.state = UState.idle;
        u.scan = 2 + rng.nextDouble() * 4;
      }
      return;
    }
    u.scan -= dt;
    if (u.scan <= 0) {
      final a = rng.nextDouble() * 2 * pi;
      final r = rng.nextDouble() * 90;
      u.destX = (u.homeX + cos(a) * r).clamp(30.0, worldW - 30).toDouble();
      u.destY = (u.homeY + sin(a) * r).clamp(30.0, worldH - 30).toDouble();
      u.state = UState.move;
    }
  }

  void _priestHeal(Unit u) {
    if (u.cooldown > 0) return;
    Unit? best;
    var worst = 1.0;
    for (final e in ents.values) {
      if (e is! Unit ||
          e.dead ||
          e.team != u.team ||
          isSiege(e.kind) ||
          e.hp >= e.maxHp) {
        continue;
      }
      if (_dist(u, e) > priestRange) continue;
      final frac = e.hp / e.maxHp;
      if (frac < worst) {
        worst = frac;
        best = e;
      }
    }
    if (best == null) {
      u.cooldown = 0.4;
      return;
    }
    best.hp = min(best.maxHp, best.hp + 7);
    best.healT = 0.7;
    beams.add(Beam(u.id, best.id));
    if ((best.x - u.x).abs() > 1) u.face = best.x > u.x ? 1 : -1;
    u.working = true;
    u.cooldown = 1.0;
  }

  void _idle(Unit u, double dt) {
    if (u.kind == UnitKind.villager ||
        u.kind == UnitKind.priest ||
        u.kind == UnitKind.tradeCart ||
        u.kind == UnitKind.fishShip ||
        u.stance == 3) {
      return;
    }
    u.scan -= dt;
    if (u.scan > 0) return;
    u.scan = 0.4;
    final rg = unitRange(u);
    final t = _nearestEnemy(u, u.stance == 2 ? rg + u.radius + 6 : max(180.0, rg + 10));
    if (t != null && (_dist(u, t) - t.radius <= rg + 10 || !waterBetween(u.x, u.y, t.x, t.y))) {
      u.targetId = t.id;
      u.state = UState.attack;
      if (!isAnimal(u.kind)) {
        u.autoT = true;
        u.homeX = u.x;
        u.homeY = u.y;
      }
    }
  }

  void _attackMove(Unit u, double dt) {
    u.scan -= dt;
    if (u.scan <= 0) {
      u.scan = 0.4;
      final t = _nearestEnemy(u, 180);
      if (t != null && (_dist(u, t) - t.radius <= unitStats[u.kind]!.range + 10 || !waterBetween(u.x, u.y, t.x, t.y))) {
        u.targetId = t.id;
        u.state = UState.attack;
        return;
      }
    }
    if (_moveToward(u, u.destX, u.destY, dt, 30)) {
      if (u.patrol) {
        final px = u.destX, py = u.destY;
        u.destX = u.patX;
        u.destY = u.patY;
        u.patX = px;
        u.patY = py;
        u.hasWp = false;
        u.path = const [];
        return;
      }
      u.state = UState.idle;
      u.hasDest = false;
    }
  }

  void _afterTarget(Unit u) {
    u.targetId = -1;
    u.state = u.hasDest ? UState.attackMove : UState.idle;
  }

  double unitRange(Unit u) {
    var r = unitStats[u.kind]!.range;
    if ((u.kind == UnitKind.archer || u.kind == UnitKind.longbow) && civOf(u.team) == Civ.forest) r += 30;
    if ((isRanged(u.kind) || u.kind == UnitKind.warShip) && hasTech(u.team, Tech.ballistics)) r += 20;
    if ((u.kind == UnitKind.mangonel || u.kind == UnitKind.trebuchet) && hasTech(u.team, Tech.siegeEng)) r += 25;
    return r;
  }

  /// Geliştirmelerle birlikte saldırı gücü
  double unitAttack(Team t, UnitKind k) {
    var d = unitStats[k]!.attack;
    final ts = fac[t]?.techs;
    if (ts == null || !isSoldier(k)) return d;
    if (!isSiege(k)) {
      if (ts.contains(Tech.bronzeTip)) d += 2;
      if (ts.contains(Tech.ironSword)) d += 3;
    }
    if (civOf(t) == Civ.smith) d += 1;
    for (final e in lineUps.entries) {
      if (e.value.unit == k && ts.contains(e.key)) d += e.value.atk;
    }
    if (isUnique(k) && ts.contains(Tech.eliteUnique)) d += 3;
    if ((isRanged(k) || k == UnitKind.warShip) && ts.contains(Tech.ballistics)) d += 1;
    if (isSiege(k) && ts.contains(Tech.siegeEng)) d *= 1.25;
    return d;
  }

  /// Birimlerin birbirine üstünlüğü (taş-kağıt-makas)
  static double counterMul(UnitKind a, UnitKind t) {
    if (a == UnitKind.spearman && isCavalry(t)) return 2;
    if (a == UnitKind.skirmisher && isRanged(t)) return 3;
    if ((a == UnitKind.horseman || a == UnitKind.scout) &&
        (isRanged(t) || t == UnitKind.priest || isSiege(t))) {
      return 1.5;
    }
    if ((a == UnitKind.archer || a == UnitKind.longbow || a == UnitKind.horseArcher)) {
      if (t == UnitKind.spearman) return 1.5;
      if (t == UnitKind.swordsman || t == UnitKind.hammerer) return 1.25;
    }
    if (a == UnitKind.swordsman && (t == UnitKind.spearman || t == UnitKind.skirmisher)) return 1.4;
    if (a == UnitKind.raider && (isRanged(t) || t == UnitKind.villager)) return 1.35;
    if (a == UnitKind.hammerer && (t == UnitKind.guard || t == UnitKind.rockGuard || t == UnitKind.horseman)) return 1.5;
    if (!isRanged(a) && !isSiege(a) && isSoldier(a) && isSiege(t)) return 1.5;
    return 1;
  }

  /// Oka karşı zırh
  static double _pierce(UnitKind t) {
    if (t == UnitKind.ram) return 0.3;
    if (t == UnitKind.mangonel || t == UnitKind.trebuchet) return 0.6;
    if (t == UnitKind.rockGuard) return 0.5;
    if (t == UnitKind.skirmisher) return 0.6;
    if (t == UnitKind.guard || t == UnitKind.horseman) return 0.85;
    return 1;
  }

  void _convert(Unit u, Unit t, double dt) {
    final d = _dist(u, t) - t.radius;
    if (d > 150) {
      u.convT = 0;
      _moveToward(u, t.x, t.y, dt, 140);
      return;
    }
    if ((t.x - u.x).abs() > 1) u.face = t.x > u.x ? 1 : -1;
    if (u.faith < 1) return; // inanç dolana kadar bekler
    u.working = true;
    final before = u.convT;
    u.convT += dt;
    if ((before * 2).floor() != (u.convT * 2).floor()) beams.add(Beam(u.id, t.id, true));
    if (u.convT < 4) return;
    if (before.floor() == u.convT.floor()) return;
    if (u.convT < 9 && rng.nextDouble() > 0.28) return;
    // taraf değiştirir: yeni kimlikle yeniden doğar
    u.convT = 0;
    u.faith = 0;
    final n = Unit(_nextId++, u.team, t.kind, t.x, t.y, t.maxHp, t.radius)
      ..hp = t.hp
      ..face = t.face
      ..homeX = t.x
      ..homeY = t.y
      ..relic = t.relic;
    if (t.team == Team.player) {
      say('${unitName(t.team, t.kind)} karşı tarafa geçti!');
      sound('horn');
    } else if (u.team == Team.player) {
      say('${unitName(t.team, t.kind)} artık senin safında!');
      sound('tech');
    }
    t.relic = false;
    ents.remove(t.id);
    t.hp = 0;
    _converted.add(n);
    _afterTarget(u);
  }

  void _attack(Unit u, double dt) {
    final t = ents[u.targetId];
    if (t == null ||
        t.dead ||
        (allied(t.team, u.team) && !(t is Unit && t.kind == UnitKind.sheep)) ||
        (t is! Unit && t is! Building) ||
        (onlyBuildings(u.kind) && t is! Building)) {
      _afterTarget(u);
      return;
    }
    if (u.autoT && _d(u.x, u.y, u.homeX, u.homeY) > (u.stance == 1 ? 170 : 380)) {
      // kovalamayı bırak, bekleme yerine dön
      u.autoT = false;
      orderMove(u, u.homeX, u.homeY);
      return;
    }
    if (u.kind == UnitKind.priest) {
      if (t is! Unit || !canConvert(t)) {
        _afterTarget(u);
      } else {
        _convert(u, t, dt);
      }
      return;
    }
    final s = unitStats[u.kind]!;
    final range = unitRange(u);
    final d = _dist(u, t) - t.radius - u.radius;
    if (u.kind == UnitKind.mangonel && d < 34) {
      // dibindeki düşmana atamaz: yakından savunmasızdır
      if (u.autoT) _afterTarget(u);
      return;
    }
    if (d > range) {
      if (u.autoT && u.stance == 2) {
        _afterTarget(u);
        return;
      }
      _moveToward(u, t.x, t.y, dt, t.radius + u.radius + max(4.0, range - 6));
      return;
    }
    u.working = true;
    if ((t.x - u.x).abs() > 1) u.face = t.x > u.x ? 1 : -1;
    if (u.cooldown <= 0) {
      var dmg = unitAttack(u.team, u.kind);
      if (t is Unit) {
        dmg *= counterMul(u.kind, t.kind);
        if (isRanged(u.kind) || u.kind == UnitKind.warShip) dmg *= _pierce(t.kind);
        if (t.kind == UnitKind.sheep && u.kind == UnitKind.villager) dmg *= 3;
        if (u.kind == UnitKind.wolf &&
            (t.kind == UnitKind.scout || t.kind == UnitKind.horseman)) {
          dmg *= 0.5;
        }
        if (t.kind == UnitKind.deer) {
          final dx = t.x - u.x, dy = t.y - u.y;
          final dd = max(1.0, sqrt(dx * dx + dy * dy));
          t.flee = 1.0;
          if (u.kind == UnitKind.villager) dmg *= 3;
          t.destX = (t.x + dx / dd * 70).clamp(30.0, worldW - 30).toDouble();
          t.destY = (t.y + dy / dd * 70).clamp(30.0, worldH - 30).toDouble();
        }
      }
      if (t is Building) {
        if (u.kind == UnitKind.villager) {
          dmg *= 0.3;
        } else if (isRanged(u.kind)) {
          dmg *= 0.4;
        } else if (u.kind == UnitKind.horseman) {
          dmg *= 0.6;
        } else if (u.kind == UnitKind.rockGuard) {
          dmg *= 1.6;
        } else if (u.kind == UnitKind.swordsman) {
          dmg *= 1.1;
        } else if (!isSiege(u.kind)) {
          dmg *= 0.8;
        }
      }
      t.hp -= dmg;
      t.lastHit = u.team;
      t.hitT = 0.2;
      if (u.kind == UnitKind.mangonel) {
        // alan hasarı: hedefin çevresindeki düşmanlar da etkilenir
        for (final e in ents.values) {
          if (e.id == t.id || e.dead || !hostile(e.team, u.team)) continue;
          if (e is! Unit && e is! Building) continue;
          final dd = _dist(e, t) - e.radius;
          if (dd < 50) {
            e.hp -= dmg * (dd < 26 ? 0.85 : 0.6);
            e.lastHit = u.team;
            e.hitT = 0.2;
          }
        }
        for (var i = 0; i < 3; i++) {
          projs.add(Proj(u.x, u.y - 18, t.x + (i - 1) * 14, t.y - 4 + (i % 2) * 10, 0.85));
        }
        sound('ram', u.x, u.y);
      } else if (u.kind == UnitKind.trebuchet) {
        projs.add(Proj(u.x, u.y - 20, t.x, t.y - 6, 1.1));
        sound('ram', u.x, u.y);
      } else if (s.range > 60) {
        projs.add(Proj(u.x, u.y - 8, t.x, t.y - 4, 0.3));
        sound('arrow', u.x, u.y);
      } else if (!isAnimal(u.kind) || u.kind == UnitKind.wolf) {
        sound(u.kind == UnitKind.ram ? 'ram' : 'hit', u.x, u.y);
      }
      if (t.team == Team.player &&
          u.team != Team.player &&
          !isAnimal(t is Unit ? t.kind : UnitKind.villager) &&
          _horn <= 0) {
        _horn = 20;
        sound('horn');
        say('Saldırı altındasın!');
      }
      u.cooldown = s.cooldown;
    }
  }

  void _gather(Unit u, double dt) {
    final r = ents[u.targetId];
    if (r == null ||
        r.dead ||
        resTypeOf(r) == null ||
        (r is Building && r.team != u.team)) {
      _retarget(u);
      return;
    }
    final t = resTypeOf(r)!;
    if (u.kind == UnitKind.fishShip && !(r is ResNode && isWater(r.x, r.y))) {
      _retarget(u);
      return;
    }
    if (_dist(u, r) > r.radius + u.radius + 6) {
      _moveToward(u, r.x, r.y, dt, r.radius + u.radius + 2);
      return;
    }
    if (u.cargoType != t) {
      u.cargo = 0;
      u.cargoType = t;
    }
    u.working = true;
    if ((r.x - u.x).abs() > 1) u.face = r.x > u.x ? 1 : -1;
    final rate = (t == ResType.stone
            ? 1.0
            : (t == ResType.gold ? 0.9 : (t == ResType.food ? 1.2 : 1.3))) *
        fac[u.team]!.gatherMul *
        _techGather(u.team, t) *
        civGather(u.team, t, r is ResNode && isWater(r.x, r.y));
    final amt = min(_amountOf(r), rate * dt);
    _take(r, amt);
    u.cargo += amt;
    u.sfxT -= dt;
    if (u.sfxT <= 0) {
      u.sfxT = 1.0 + rng.nextDouble() * 0.3;
      if (t == ResType.wood) {
        sound('chop', u.x, u.y);
      } else if (t != ResType.food) {
        sound('mine', u.x, u.y);
      }
    }
    final cap = hasTech(u.team, Tech.wheelbarrow) ? 16.0 : cargoCap;
    if (u.cargo >= cap) u.state = UState.returning;
  }

  double _techGather(Team team, ResType t) {
    if (t == ResType.wood && hasTech(team, Tech.axe)) return 1.25;
    if (t == ResType.food && hasTech(team, Tech.basket)) return 1.25;
    if ((t == ResType.stone || t == ResType.gold) && hasTech(team, Tech.pick)) {
      return 1.25;
    }
    return 1;
  }

  void _retarget(Unit u) {
    final r = u.kind == UnitKind.fishShip
        ? nearestFish(u.x, u.y, 900)
        : _nearestResourceAt(u.team, u.cargoType, u.x, u.y, 450);
    if (r != null) {
      u.targetId = r.id;
      u.state = UState.gather;
    } else if (u.cargo > 0) {
      u.state = UState.returning;
    } else {
      u.targetId = -1;
      u.state = UState.idle;
    }
  }

  void _returning(Unit u, double dt) {
    final d = _nearestDropoff(u);
    if (d == null) {
      u.state = UState.idle;
      return;
    }
    if (_moveToward(u, d.x, d.y, dt, d.radius + u.radius + (isNaval(u.kind) ? 34 : 2))) {
      final f = fac[u.team]!;
      if (u.team == Team.player && u.cargo >= 1) {
        const cols = {
          ResType.food: 0xFFFF8A80,
          ResType.wood: 0xFFD7B98E,
          ResType.stone: 0xFFE0E0E0,
          ResType.gold: 0xFFFFD54F,
        };
        const icons = {
          ResType.food: '🍖',
          ResType.wood: '🪵',
          ResType.stone: '🪨',
          ResType.gold: '🪙',
        };
        final c = cols[u.cargoType]!;
        final ic = icons[u.cargoType]!;
        floats.add(FloatText(d.x, d.y - d.radius, '+${u.cargo.floor()} $ic', c));
      }
      f.gathered += u.cargo;
      if (u.cargoType == ResType.food) {
        f.food += u.cargo;
      } else if (u.cargoType == ResType.wood) {
        f.wood += u.cargo;
      } else if (u.cargoType == ResType.gold) {
        f.gold += u.cargo;
      } else {
        f.stone += u.cargo;
      }
      u.cargo = 0;
      final r = ents[u.targetId];
      if (r != null && !r.dead && resTypeOf(r) != null) {
        u.state = UState.gather;
      } else {
        _retarget(u);
      }
    }
  }

  void _build(Unit u, double dt) {
    final b = ents[u.targetId];
    if (b is! Building || b.dead || b.team != u.team) {
      u.state = UState.idle;
      return;
    }
    if (b.built) {
      if (b.hp < b.maxHp) {
        _repair(u, b, dt);
      } else {
        _afterBuild(u, b);
      }
      return;
    }
    if (_moveToward(u, b.x, b.y, dt, b.radius + u.radius + 4)) {
      u.working = true;
      if ((b.x - u.x).abs() > 1) u.face = b.x > u.x ? 1 : -1;
      u.sfxT -= dt;
      if (u.sfxT <= 0) {
        u.sfxT = 0.9;
        sound('hammer', u.x, u.y);
      }
      final s = buildStats[b.kind]!;
      final sp = dt / s.buildTime * (hasTech(u.team, Tech.scaffold) ? 1.25 : 1);
      b.progress += sp;
      b.hp = min(b.maxHp, b.hp + b.maxHp * 0.9 * sp);
      if (b.progress >= 1) {
        b.progress = 1;
        b.built = true;
        b.hp = b.maxHp;
        if (b.kind == BuildKind.farm) b.amount = farmFood(b.team);
      }
    }
  }

  void _repair(Unit u, Building b, double dt) {
    if (!_moveToward(u, b.x, b.y, dt, b.radius + u.radius + 4)) return;
    u.working = true;
    if ((b.x - u.x).abs() > 1) u.face = b.x > u.x ? 1 : -1;
    final s = buildStats[b.kind]!;
    final gain = min(b.maxHp - b.hp, b.maxHp * dt / (s.buildTime * 2));
    final cost = gain * 0.03;
    final f = fac[u.team]!;
    if (f.wood < cost) {
      if (u.team == Team.player && messageTimer <= 0) say('Tamir için odun yok');
      u.state = UState.idle;
      return;
    }
    f.wood -= cost;
    b.hp += gain;
    if (b.hp >= b.maxHp) {
      b.hp = b.maxHp;
      _afterBuild(u, b);
    }
  }

  void _afterBuild(Unit u, Building b) {
    if (isWall(b.kind) || b.kind == BuildKind.castle) {
      Building? next;
      var bd = 320.0;
      for (final e in ents.values) {
        if (e is Building &&
            !e.dead &&
            !e.built &&
            e.team == u.team &&
            (isWall(e.kind) || e.kind == BuildKind.castle)) {
          final d = _dist(u, e);
          if (d < bd) {
            bd = d;
            next = e;
          }
        }
      }
      if (next != null) {
        orderBuild(u, next);
        return;
      }
    }
    if (b.kind == BuildKind.farm) {
      if (u.cargoType != ResType.food) u.cargo = 0;
      u.cargoType = ResType.food;
      u.targetId = b.id;
      u.state = UState.gather;
      return;
    }
    final r = _nearestResourceAt(u.team, u.cargoType, u.x, u.y, 450);
    if (r != null) {
      u.targetId = r.id;
      u.state = UState.gather;
    } else {
      u.targetId = -1;
      u.state = UState.idle;
    }
  }

  // ------------------------------------------------------------ bot

  // ------------------------------------------------------------ bot zekası

  /// Botun saldırı grubu (asker kimlikleri). Evde kalanlar savunma yapar.

  /// 0 = kolay, 1 = orta, 2 = zor
  int get _smart => diff.index;

  double _power(Unit u) {
    if (u.kind == UnitKind.priest || u.kind == UnitKind.villager) return 0;
    final s = unitStats[u.kind]!;
    return u.hp * (s.attack / s.cooldown + 1);
  }

  void _botUpdate(double dt) {
    _botTimer += dt;
    if (_botTimer < cfg.think) return;
    _botTimer = 0;
    _foe = _pickFoe();
    final f = fac[_me]!;
    Building? hearth;
    final tents = <Building>[]; // asker üreten binalar (kışla, okçu alanı, ahır)
    final pending = <BuildKind, int>{};
    final built = <BuildKind, int>{};
    final damaged = <Building>[];
    final vills = <Unit>[];
    final mil = <Unit>[];
    final navy = <Unit>[];
    for (final e in ents.values) {
      if (e.dead || e.team != _me) continue;
      if (e is Building) {
        final m = e.built ? built : pending;
        m[e.kind] = (m[e.kind] ?? 0) + 1;
        if (e.kind == BuildKind.hearth && e.built) hearth = e;
        if ((e.kind == BuildKind.tent ||
                e.kind == BuildKind.archery ||
                e.kind == BuildKind.stable ||
                e.kind == BuildKind.workshop) &&
            e.built) {
          tents.add(e);
        }
        if (e.built && e.hp < e.maxHp * 0.7 && !isWall(e.kind)) damaged.add(e);
      } else if (e is Unit) {
        if (isAnimal(e.kind)) continue;
        if (e.kind == UnitKind.villager) {
          vills.add(e);
        } else if (isNaval(e.kind)) {
          navy.add(e);
        } else {
          mil.add(e);
        }
      }
    }
    if (hearth == null) return;
    int has(BuildKind k) => (built[k] ?? 0) + (pending[k] ?? 0);
    _botArmy.removeWhere((id) {
      final u = ents[id];
      return u == null || u.dead;
    });

    // ---------------- tehdit ve savunma
    final threats = <Unit>[];
    var threatPow = 0.0;
    for (final e in ents.values) {
      if (e is! Unit || e.dead || !hostile(e.team, _me) || !isSoldier(e.kind)) continue;
      var near = _dist(e, hearth) < 420;
      if (!near && _smart >= 1) {
        for (final v in vills) {
          if (_dist(e, v) < 150) {
            near = true;
            break;
          }
        }
      }
      if (near) {
        threats.add(e);
        threatPow += _power(e);
      }
    }
    final home = mil.where((m) => !_botArmy.contains(m.id)).toList();
    if (threats.isNotEmpty) {
      // evdeki askerler en yakın düşmana saldırır
      for (final m in home) {
        if (m.kind == UnitKind.priest) continue;
        if (m.state == UState.attack) {
          final t = ents[m.targetId];
          if (t is Unit && t.team == _foe) continue;
        }
        Unit? best;
        var bd = 1e9;
        for (final t in threats) {
          if (onlyBuildings(m.kind)) continue;
          final d = _dist(m, t);
          if (d < bd) {
            bd = d;
            best = t;
          }
        }
        if (best != null) orderAttack(m, best);
      }
      // ordu uzaktaysa ve ev zor durumdaysa geri çağır
      var homePow = 0.0;
      for (final m in home) {
        homePow += _power(m);
      }
      if (_smart >= 1 && _botAttacking && threatPow > homePow * 1.5 + 400) {
        _botRecall('Ordusunu köyünü korumaya çağırdı!');
      }
    }
    final alarmAt = _smart == 0 ? 3 : 2;
    if (!hearth.alarm && threats.length >= alarmAt && threatPow > _homePow(home) * 0.8) {
      alarmOn(_me);
    } else if (hearth.alarm && threats.isEmpty) {
      alarmOff(_me);
    }

    // ---------------- ekonomi
    _botRebalance(vills, hearth, f);
    if (threats.isEmpty) _botHunt(vills, hearth, f);
    for (final v in vills) {
      if (v.state == UState.idle && !hearth.alarm) _botAssign(v, hearth);
    }

    final ageTime =
        f.age == 1 ? cfg.age2 : (f.age == 2 ? cfg.age3 : cfg.age3 * 1.7);
    final saving = f.age < maxAge &&
        time > ageTime &&
        !hearth.queue.any((j) => j.ageUp) &&
        vills.length >= cfg.vills ~/ 2;
    if (saving) {
      final e = ageUp(_me, hearth);
      if (e == null) return;
    }
    final needFood = saving ? ageFood[f.age + 1] + 50 : 0;

    final wantVills = cfg.vills + (f.age - 1) * cfg.villsPerAge;
    if (vills.length < wantVills &&
        hearth.queue.length < 2 &&
        f.food >= needFood + 50) {
      train(_me, hearth, UnitKind.villager);
    }

    if (f.age >= 2 && f.wood >= 60) {
      final farms = has(BuildKind.farm);
      final natural =
          _nearestResourceAt(_me, ResType.food, hearth.x, hearth.y, 420);
      final want = natural == null ? vills.length ~/ 3 : vills.length ~/ 6;
      if ((pending[BuildKind.farm] ?? 0) == 0 && farms < want) {
        _botBuild(BuildKind.farm, hearth, vills);
      }
    }

    if ((pending[BuildKind.hut] ?? 0) == 0 &&
        f.pop + 4 >= f.popCap &&
        f.popCap < (_smart == 0 ? 60 : (_smart == 1 ? 75 : popMax)) &&
        vills.isNotEmpty) {
      _botBuild(BuildKind.hut, hearth, vills);
    }

    // uzak kaynaklara depo
    if (_smart >= 1 || f.age >= 2) _botCamps(vills, f, pending);

    // demirci ve geliştirmeler
    if (f.age >= 2 && vills.length >= 8 && has(BuildKind.smith) == 0) {
      _botBuild(BuildKind.smith, hearth, vills);
    }
    if (!saving) _botResearch(hearth, f);

    if (f.age >= 2 && vills.length >= 10 && has(BuildKind.temple) == 0) {
      _botBuild(BuildKind.temple, hearth, vills);
    }
    if (_smart >= 1 && f.age >= 3 && has(BuildKind.market) == 0 && f.wood >= 200) {
      _botBuild(BuildKind.market, hearth, vills);
    }
    if (_smart >= 1 && (built[BuildKind.market] ?? 0) > 0) _botTrade(f, saving);
    if (!saving) _botNaval(f, hearth, vills, navy, has(BuildKind.dock));

    // hasar gören binaları onar (sadece tehlike yokken)
    if (threats.isEmpty && damaged.isNotEmpty) {
      final b = damaged.first;
      var repairing = 0;
      for (final v in vills) {
        if (v.state == UState.build && v.targetId == b.id) repairing++;
      }
      for (final v in vills) {
        if (repairing >= (b.kind == BuildKind.hearth ? 3 : 2)) break;
        if (v.state == UState.gather && v.cargo < 3) {
          orderBuild(v, b);
          repairing++;
        }
      }
    } else if (hearth.hp < hearth.maxHp * 0.6) {
      var repairing = 0;
      for (final v in vills) {
        if (v.state == UState.build && v.targetId == hearth.id) repairing++;
      }
      for (final v in vills) {
        if (repairing >= 3) break;
        if (v.state != UState.build && v.state != UState.garrison) {
          orderBuild(v, hearth);
          repairing++;
        }
      }
    }

    // duvarlar: önce çit halkası, sonra (orta/zor) taş halka; Kale için taş biriktirir
    final wallStone = f.age >= 3 && has(BuildKind.castle) == 0 ? 520 : 100;
    if (!saving && time > cfg.firstAttack * 0.5 && _botPal < 12 && f.wood >= 60) {
      if (_botWallArc(BuildKind.palisade, hearth, 270, _botPal, vills)) {
        _botPal++;
      }
    } else if (diff != Difficulty.kolay && f.age >= 2 && f.stone >= wallStone + 60 && !saving && rng.nextDouble() < 0.3) {
      // çit halkasını taş duvara çevir
      for (final e in ents.values) {
        if (e is Building && !e.dead && e.team == _me && e.built && e.kind == BuildKind.palisade) {
          upgradeWall(_me, e, all: true);
          break;
        }
      }
    } else if (diff != Difficulty.kolay &&
        f.age >= 2 &&
        _botPal >= 12 &&
        _botStone < 12 &&
        f.stone >= wallStone) {
      if (_botWallArc(BuildKind.wall, hearth, 330, _botStone, vills)) {
        _botStone++;
      }
    }

    // gözcü kuleleri: rakip yönüne
    final wantTowers = _smart == 0 ? 0 : (_smart == 1 ? 1 : 2);
    if (f.age >= 3 && has(BuildKind.tower) < wantTowers && f.stone >= 120 && !saving) {
      final ph = hearthOf(_foe);
      final ang = ph == null ? 0.0 : atan2(ph.y - hearth.y, ph.x - hearth.x);
      final off = has(BuildKind.tower) == 0 ? -0.5 : 0.5;
      _botBuildAt(BuildKind.tower, hearth.x + cos(ang + off) * 210,
          hearth.y + sin(ang + off) * 210, vills);
    }

    if (f.age >= 3 && f.stone >= 450 && has(BuildKind.castle) == 0) {
      _botBuild(BuildKind.castle, hearth, vills);
    }
    final castle = findBuilding(_me, BuildKind.castle);
    if (castle != null && castle.built && castle.queue.isEmpty && !saving) {
      var trebs = 0;
      for (final m in mil) {
        if (m.kind == UnitKind.trebuchet) trebs++;
      }
      train(_me, castle,
          f.age >= 4 && trebs < 2 && rng.nextBool()
              ? UnitKind.trebuchet
              : (_smart >= 1 && rng.nextDouble() < 0.7 ? uniqueUnit[f.civ]! : UnitKind.guard));
    }

    // askeri binalar: kışla, sonra okçu alanı (2. çağ) ve ahır (3. çağ)
    if (vills.length >= 6 && time > cfg.firstAttack * 0.5 && !saving) {
      final rich = _smart >= 1 && f.food > 900 && f.wood > 500;
      if (has(BuildKind.tent) < (rich ? 2 : 1) && (pending[BuildKind.tent] ?? 0) == 0) {
        _botBuild(BuildKind.tent, hearth, vills);
      } else if (f.age >= 2 && has(BuildKind.archery) == 0) {
        _botBuild(BuildKind.archery, hearth, vills);
      } else if (f.age >= 3 && has(BuildKind.stable) == 0) {
        _botBuild(BuildKind.stable, hearth, vills);
      } else if (f.age >= 3 && has(BuildKind.workshop) == 0) {
        _botBuild(BuildKind.workshop, hearth, vills);
      } else if (_smart >= 1 && f.age >= 3 && has(BuildKind.university) == 0) {
        _botBuild(BuildKind.university, hearth, vills);
      } else if (_smart == 2 && f.age >= 3 && rich && has(BuildKind.archery) < 2) {
        _botBuild(BuildKind.archery, hearth, vills);
      }
    }

    if (f.age == 1 && vills.length >= cfg.vills - 2 && time > cfg.age2) {
      ageUp(_me, hearth);
    } else if (f.age == 2 && time > cfg.age3) {
      ageUp(_me, hearth);
    } else if (f.age == 3 && time > cfg.age3 * 1.7) {
      ageUp(_me, hearth);
    }
    if (f.age >= 4 &&
        f.wood >= 1000 &&
        f.stone >= 1000 &&
        has(BuildKind.wonder) == 0) {
      _botBuild(BuildKind.wonder, hearth, vills);
    }

    final temple = findBuilding(_me, BuildKind.temple);
    if (temple != null && temple.built && temple.queue.isEmpty) {
      var priests = 0;
      for (final m in mil) {
        if (m.kind == UnitKind.priest) priests++;
      }
      if (priests < 2) train(_me, temple, UnitKind.priest);
    }
    if (_smart >= 1) _botPriests(mil, temple, threats.isEmpty);

    if (!saving) {
      // eksik askeri bina için odun biriktir
      final needArch = f.age >= 2 && has(BuildKind.archery) == 0;
      final needStable = f.age >= 3 && has(BuildKind.stable) == 0;
      final needShop = f.age >= 3 && !needStable && has(BuildKind.workshop) == 0;
      final needUni = _smart >= 1 && f.age >= 3 && !needStable && !needShop && has(BuildKind.university) == 0;
      final reserve = (needShop || needUni) ? 200 : ((needArch || needStable) ? 150 : 0);
      for (final tent in tents) {
        if (f.wood < reserve + 40) break;
        if (tent.queue.length < 2) {
          final k = _botPickUnit(f, tent.kind);
          if (k != null) train(_me, tent, k);
        }
      }
    }

    _botWar(mil, hearth);
  }

  /// Botun hedef aldığı rakip: ittifakta oyuncu; herkes herkese modunda en yakın canlı rakip.
  Team _pickFoe() {
    final my = findBuilding(_me, BuildKind.hearth);
    Team best = Team.player;
    var bd = 1e18;
    for (final t in [Team.player, ...bots]) {
      if (!hostile(t, _me)) continue;
      final h = findBuilding(t, BuildKind.hearth);
      if (h == null) continue;
      final d = my == null ? 0.0 : _d(my.x, my.y, h.x, h.y) * (t == Team.player ? 0.85 : 1.0);
      if (d < bd) {
        bd = d;
        best = t;
      }
    }
    return best;
  }

  /// Bot mesajı: oyuncuyu ilgilendiriyorsa göster
  void _botSay(String m) {
    if (_foe != Team.player && !botsAllied) return;
    say(botCount > 1 ? '${teamName(_me)}: $m' : m);
  }

  /// Bot din adamları: emanet toplar, yakındaki düşman askerlerini ikna eder.
  void _botPriests(List<Unit> mil, Building? temple, bool safe) {
    for (final p in mil) {
      if (p.kind != UnitKind.priest) continue;
      if (p.relic) {
        if (p.state == UState.idle && temple != null) orderRelic(p, temple);
        continue;
      }
      if (p.state == UState.relic || p.state == UState.attack) continue;
      if (p.faith >= 1) {
        Unit? best;
        var bd = 220.0;
        for (final e in ents.values) {
          if (e is Unit && !e.dead && hostile(e.team, _me) && isSoldier(e.kind) && canConvert(e)) {
            final d = _dist(p, e);
            if (d < bd) {
              bd = d;
              best = e;
            }
          }
        }
        if (best != null) {
          orderAttack(p, best);
          continue;
        }
      }
      if (!safe || temple == null || !temple.built || _botArmy.contains(p.id)) continue;
      // son emaneti uzun süre bırakır: oyuncunun itiraz edecek vakti olsun
      var left = 0;
      for (final e in ents.values) {
        if (e is Relic && !mil.any((o) => o.state == UState.relic && o.targetId == e.id)) left++;
      }
      if (left <= 1 && (_smart < 2 || time < 25 * 60)) continue;
      Relic? rl;
      var rd = _smart == 2 ? 2600.0 : 1500.0;
      for (final e in ents.values) {
        if (e is! Relic) continue;
        if (mil.any((o) => o.state == UState.relic && o.targetId == e.id)) continue;
        final d = _dist(p, e);
        if (d < rd) {
          rd = d;
          rl = e;
        }
      }
      if (rl != null) orderRelic(p, rl);
    }
  }

  double _homePow(List<Unit> home) {
    var p = 0.0;
    for (final m in home) {
      p += _power(m);
    }
    return p;
  }

  Building? hearthOf(Team t) {
    for (final e in ents.values) {
      if (e is Building && !e.dead && e.team == t && e.kind == BuildKind.hearth) {
        return e;
      }
    }
    return null;
  }

  /// Oyuncunun ordusuna göre karşı birlik seçer.
  UnitKind? _botPickUnit(Faction f, BuildKind at) {
    final hasArch = findBuilding(_me, BuildKind.archery)?.built ?? false;
    final hasStable = findBuilding(_me, BuildKind.stable)?.built ?? false;
    final hasShop = findBuilding(_me, BuildKind.workshop)?.built ?? false;
    // kuşatma araçları: atölye varsa birkaç tane hazır tutar
    var siege = 0, crowd = 0;
    if (hasShop) {
      for (final e in ents.values) {
        if (e is! Unit || e.dead) continue;
        if (e.team == _me && isSiege(e.kind)) siege++;
        if (e.team == _foe && isSoldier(e.kind) && !isCavalry(e.kind)) crowd++;
      }
    }
    final wantSiege = _smart == 2 ? 4 : (_smart == 1 ? 2 : 1);
    if (at == BuildKind.workshop) {
      if (siege >= wantSiege) return null;
      if (_smart >= 1 && f.gold >= 100 && (crowd >= 6 || rng.nextBool())) return UnitKind.mangonel;
      return f.gold >= 30 ? UnitKind.ram : null;
    }
    final saveGold = _smart >= 1 && hasShop && siege == 0 ? 100 : 0;
    final w = <UnitKind, double>{UnitKind.spearman: 1.0, UnitKind.swordsman: f.age >= 2 ? 0.7 : 0.0};
    if (f.age >= 2 && hasArch) {
      w[UnitKind.archer] = 1.0;
      w[UnitKind.skirmisher] = 0.25;
    }
    if (f.age >= 3 && hasStable) w[UnitKind.horseman] = 1.0;
    if (_smart >= 1) {
      var cav = 0, spear = 0, arch = 0, inf = 0, bld = 0;
      for (final e in ents.values) {
        if (e.dead || e.team != _foe) continue;
        if (e is Unit) {
          if (isRanged(e.kind)) {
            arch++;
          } else if (isCavalry(e.kind)) {
            cav++;
          } else if (e.kind == UnitKind.spearman) {
            spear++;
          } else if (isSoldier(e.kind) && !isSiege(e.kind) && !isNaval(e.kind)) {
            inf++;
          }
        } else if (e is Building &&
            (e.kind == BuildKind.tower || e.kind == BuildKind.castle)) {
          bld++;
        }
      }
      w[UnitKind.spearman] = w[UnitKind.spearman]! + cav * 1.6;
      w[UnitKind.swordsman] = w[UnitKind.swordsman]! + spear * 0.8 + bld * 0.3;
      if (w.containsKey(UnitKind.archer)) {
        w[UnitKind.archer] = w[UnitKind.archer]! + spear * 1.4 + inf * 1.2;
        w[UnitKind.skirmisher] = w[UnitKind.skirmisher]! + arch * 1.1;
      }
      if (w.containsKey(UnitKind.horseman)) {
        w[UnitKind.horseman] = w[UnitKind.horseman]! + arch * 1.2 + spear * 0.2;
      }
    }
    // altın yetmiyorsa altınsız birlik
    w.removeWhere((k, _) => f.gold < unitStats[k]!.gold + 20 + saveGold && unitStats[k]!.gold > 0);
    if (w.isEmpty) return at == BuildKind.tent ? UnitKind.spearman : null;
    // ordunun istenen bileşimine göre birlik seç; bu bina yapamıyorsa bu tur bekler
    final totAll = w.values.fold(0.0, (a, b) => a + b);
    var rr = rng.nextDouble() * totAll;
    UnitKind pick = w.keys.first;
    for (final e in w.entries) {
      rr -= e.value;
      if (rr <= 0) {
        pick = e.key;
        break;
      }
    }
    if (trainsAt(at).contains(pick)) return pick;
    return null;
  }

  /// Ordu: topla, birlikte saldır, kötü giderse geri çekil.
  void _botWar(List<Unit> mil, Building hearth) {
    final fighters = mil
        .where((m) => m.kind != UnitKind.priest)
        .toList();
    final ph = hearthOf(_foe);
    if (ph == null) return;
    if (!_botAttacking) {
      final idle = fighters
          .where((m) => m.state == UState.idle || m.state == UState.attackMove)
          .toList();
      if (idle.length >= _botWave && time > cfg.firstAttack && time > _botCalm) {
        _botAttacking = true;
        _botLaunched = false;
        _botArmy
          ..clear()
          ..addAll(idle.map((m) => m.id));
        for (final m in mil) {
          if (m.kind == UnitKind.priest &&
              m.state != UState.relic &&
              !m.relic &&
              _botArmy.length < idle.length + 2) {
            _botArmy.add(m.id);
          }
        }
        if (_smart == 0) {
          _botLaunchAt = time;
        } else {
          // ortak toplanma noktası: iki köy arasında, kendi tarafımızda
          final k = _smart == 2 ? 0.34 : 0.28;
          _botStageX = hearth.x + (ph.x - hearth.x) * k;
          _botStageY = hearth.y + (ph.y - hearth.y) * k;
          for (final id in _botArmy) {
            final u = ents[id] as Unit;
            orderMove(u, _botStageX + (rng.nextDouble() - 0.5) * 80,
                _botStageY + (rng.nextDouble() - 0.5) * 80);
          }
          _botLaunchAt = time + (_smart == 2 ? 14 : 20);
        }
      }
      return;
    }
    final army = _botArmy.map((id) => ents[id] as Unit).toList();
    final fightN = army.where((u) => u.kind != UnitKind.priest).length;
    if (fightN < 2) {
      _botAttacking = false;
      _botArmy.clear();
      return;
    }
    var cx = 0.0, cy = 0.0;
    for (final u in army) {
      cx += u.x;
      cy += u.y;
    }
    cx /= army.length;
    cy /= army.length;
    if (!_botLaunched) {
      final ready = army.every((u) => u.state != UState.move);
      if (time >= _botLaunchAt || (ready && time >= _botLaunchAt - 8)) {
        _botLaunched = true;
        _botLaunchN = fightN;
        _bs.attacks++;
        final t = _botPickTarget(army, cx, cy);
        _botTargetId = t?.id ?? -1;
        for (final u in army) {
          if (u.state == UState.relic) continue;
          final tx = t?.x ?? ph.x, ty = t?.y ?? ph.y;
          orderAttackMove(u, tx, ty);
        }
        _botSay('Karşı kabile saldırıya geçti! ($fightN asker)');
        _botWave = min(30, _botWave + cfg.waveGrow);
      }
      return;
    }
    // savaş sırasında güç dengesi
    if (_smart >= 1) {
      var ours = 0.0, theirs = 0.0;
      for (final u in army) {
        ours += _power(u);
      }
      for (final e in ents.values) {
        if (e is Unit && !e.dead && hostile(e.team, _me) && isSoldier(e.kind) &&
            _d(e.x, e.y, cx, cy) < 320) {
          theirs += _power(e);
        }
        if (e is Building && !e.dead && hostile(e.team, _me) && e.built &&
            (e.kind == BuildKind.tower || e.kind == BuildKind.castle) &&
            _d(e.x, e.y, cx, cy) < 360) {
          theirs += e.kind == BuildKind.castle ? 9000 : 3000;
        }
      }
      if ((fightN < _botLaunchN * 0.8 && ours < theirs * 0.45) ||
          (fightN < _botLaunchN * 0.45 && ours < theirs * 0.7)) {
        _bs.retreats++;
        _botRecall('Geri çekiliyor!');
        return;
      }
    }
    // takviye: evde bekleyen fazla askerler orduya katılır (savunma için birkaç kişi kalır)
    if (_smart >= 1) {
      final keep = _smart == 2 ? 3 : 4;
      final idleHome = fighters
          .where((m) => !_botArmy.contains(m.id) && m.state == UState.idle)
          .toList();
      if (idleHome.length > keep + 2) {
        final tgt0 = ents[_botTargetId];
        for (final m in idleHome.skip(keep)) {
          _botArmy.add(m.id);
          orderAttackMove(m, tgt0?.x ?? cx, tgt0?.y ?? cy);
        }
      }
    }
    // hedef yıkıldıysa veya herkes boştaysa sıradaki hedef
    final tgt = ents[_botTargetId];
    final allIdle = army.every((u) => u.state == UState.idle || u.kind == UnitKind.priest);
    if (tgt == null || tgt.dead || allIdle) {
      final t = _botPickTarget(army, cx, cy);
      if (t == null) return;
      _botTargetId = t.id;
      for (final u in army) {
        if (u.state == UState.attack) continue;
        orderAttackMove(u, t.x, t.y);
      }
    } else {
      // din adamları ordunun arkasından gelsin
      for (final u in army) {
        if (u.kind == UnitKind.priest && u.state != UState.attack && _d(u.x, u.y, cx, cy) > 120) {
          orderMove(u, cx + (rng.nextDouble() - 0.5) * 40, cy + (rng.nextDouble() - 0.5) * 40);
        }
      }
    }
  }

  void _botRecall(String msg) {
    final h = hearthOf(_me);
    if (h == null) return;
    for (final id in _botArmy) {
      final u = ents[id];
      if (u is Unit && !u.dead) {
        orderMove(u, h.x + (rng.nextDouble() - 0.5) * 120, h.y + (rng.nextDouble() - 0.5) * 120);
      }
    }
    _botArmy.clear();
    _botAttacking = false;
    _botLaunched = false;
    _botCalm = time + 50;
    _botSay(msg);
  }

  /// Saldırı hedefi: anıt > (kuşatma varsa) ana binalar > korunmasız ekonomi binaları > ocak.
  Entity? _botPickTarget(List<Unit> army, double cx, double cy) {
    final wonder = findBuilding(_foe, BuildKind.wonder);
    if (wonder != null) return wonder;
    final siege = army.any((u) => isSiege(u.kind));
    Entity? best;
    var bs = -1e9;
    for (final e in ents.values) {
      if (e.dead || e.team != _foe) continue;
      double score;
      if (e is Building) {
        if (isWall(e.kind)) continue;
        switch (e.kind) {
          case BuildKind.storage:
          case BuildKind.lumber:
          case BuildKind.mine:
          case BuildKind.mill:
          case BuildKind.farm:
          case BuildKind.hut:
          case BuildKind.market:
            score = _smart >= 1 && !siege ? 260 : 60;
            break;
          case BuildKind.hearth:
            score = siege ? 320 : 120;
            break;
          case BuildKind.tent:
          case BuildKind.archery:
          case BuildKind.stable:
          case BuildKind.workshop:
          case BuildKind.university:
          case BuildKind.smith:
          case BuildKind.temple:
            score = 150;
            break;
          case BuildKind.tower:
          case BuildKind.castle:
            score = siege ? 200 : -200;
            break;
          default:
            score = 80;
        }
      } else if (e is Unit && e.kind == UnitKind.villager && _smart == 2 && !siege) {
        score = 230;
      } else {
        continue;
      }
      score -= _d(e.x, e.y, cx, cy) * 0.12;
      if (score > bs) {
        bs = score;
        best = e;
      }
    }
    return best;
  }

  /// Köye yakın geyikleri avla: birkaç toplayıcıyı avcı yap.
  void _botHunt(List<Unit> vills, Building hearth, Faction f) {
    if (f.age > 2 || vills.length < 5) return;
    final want = _smart == 2 ? 4 : (_smart == 1 ? 3 : 2);
    var hunters = 0;
    for (final v in vills) {
      if (v.state == UState.attack) {
        final tg = ents[v.targetId];
        if (tg is Unit && tg.kind == UnitKind.deer) hunters++;
      } else if (v.state == UState.gather || v.state == UState.returning) {
        final tg = ents[v.targetId];
        if (tg is ResNode && tg.carcass) hunters++;
      }
    }
    if (hunters >= want) return;
    Unit? deer;
    var bd = 950.0;
    for (final e in ents.values) {
      if (e is Unit && !e.dead && e.kind == UnitKind.deer) {
        final d = _dist(e, hearth);
        if (d < bd) {
          bd = d;
          deer = e;
        }
      }
    }
    if (deer == null) return;
    // yiyecek toplayan (tarla/meyve) ya da en yakın toplayıcı avcı olsun
    Unit? pick;
    var pd = 1e9;
    for (final v in vills) {
      if (v.state != UState.gather || v.cargo > 4) continue;
      final tg = ents[v.targetId];
      if (tg is ResNode && tg.carcass) continue;
      final d = _dist(v, deer) - (v.cargoType == ResType.food ? 300 : 0);
      if (d < pd) {
        pd = d;
        pick = v;
      }
    }
    if (pick != null) orderAttack(pick, deer);
  }

  /// Toplanan kaynak oranları çağa göre; fazla stok olanın payı düşer.
  Map<ResType, double> _botWants(Faction f) {
    final w = switch (f.age) {
      1 => {ResType.food: 0.6, ResType.wood: 0.4, ResType.gold: 0.0, ResType.stone: 0.0},
      2 => {ResType.food: 0.45, ResType.wood: 0.33, ResType.gold: 0.14, ResType.stone: 0.08},
      3 => {ResType.food: 0.4, ResType.wood: 0.28, ResType.gold: 0.2, ResType.stone: 0.12},
      _ => {ResType.food: 0.34, ResType.wood: 0.28, ResType.gold: 0.2, ResType.stone: 0.18},
    };
    if (f.age >= 3 && f.stone < 450 && findBuilding(_me, BuildKind.castle) == null) {
      w[ResType.stone] = w[ResType.stone]! + 0.08;
    }
    for (final r in ResType.values) {
      if (_getRes(f, r) > 900) w[r] = w[r]! * 0.4;
    }
    if (f.wood < 150) w[ResType.wood] = w[ResType.wood]! + 0.12;
    // yiyecek yığılıp odun bitmişse köylüleri oduna kaydır (yoksa asker çıkmaz)
    if (_smart >= 1 && f.wood < 150 && f.food > (_smart == 2 ? 450 : 900)) {
      w[ResType.food] = w[ResType.food]! * 0.55;
      w[ResType.wood] = w[ResType.wood]! + 0.18;
    }
    return w;
  }

  Map<ResType, int> _botCounts(List<Unit> vills) {
    final c = {for (final r in ResType.values) r: 0};
    for (final v in vills) {
      if (v.state == UState.gather || v.state == UState.returning) {
        c[v.cargoType] = c[v.cargoType]! + 1;
      }
    }
    return c;
  }

  ResType _botNeed(List<Unit> vills, Faction f) {
    final w = _botWants(f);
    final c = _botCounts(vills);
    final n = max(1, vills.length);
    ResType best = ResType.food;
    var bd = -1e9;
    for (final r in ResType.values) {
      final d = w[r]! * n - c[r]!;
      if (d > bd) {
        bd = d;
        best = r;
      }
    }
    return best;
  }

  void _botRebalance(List<Unit> vills, Building hearth, Faction f) {
    if (_smart == 0 || vills.length < 6) return;
    final w = _botWants(f);
    final c = _botCounts(vills);
    final n = vills.length;
    ResType? over, under;
    var od = 1.5, ud = 1.5;
    for (final r in ResType.values) {
      final d = c[r]! - w[r]! * n;
      if (d > od) {
        od = d;
        over = r;
      }
      if (-d > ud) {
        ud = -d;
        under = r;
      }
    }
    if (over == null || under == null) return;
    for (final v in vills) {
      if (v.state == UState.gather && v.cargoType == over && v.cargo < 4) {
        final r = _nearestResourceAt(_me, under, v.x, v.y, 2400);
        if (r != null) orderGather(v, r);
        return;
      }
    }
  }

  void _botCamps(List<Unit> vills, Faction f, Map<BuildKind, int> pending) {
    if ((pending[BuildKind.lumber] ?? 0) + (pending[BuildKind.mine] ?? 0) + (pending[BuildKind.mill] ?? 0) > 0 ||
        f.wood < 60) {
      return;
    }
    var camps = 0;
    for (final e in ents.values) {
      if (e is Building &&
          e.team == _me &&
          !e.dead &&
          (e.kind == BuildKind.lumber || e.kind == BuildKind.mine || e.kind == BuildKind.mill)) {
        camps++;
      }
    }
    if (camps >= (_smart == 0 ? 3 : 7)) return;
    for (final t in [ResType.wood, ResType.gold, ResType.stone, ResType.food]) {
      var n = 0;
      var sx = 0.0, sy = 0.0;
      for (final v in vills) {
        if (v.state != UState.gather && v.state != UState.returning) continue;
        if (v.cargoType != t) continue;
        final r = ents[v.targetId];
        if (r == null) continue;
        final d = _nearestDropoff(v);
        if (d == null || _dist(d, r) > (t == ResType.food ? 200 : 240)) {
          n++;
          sx += r.x;
          sy += r.y;
        }
      }
      if (n >= 3) {
        final k = t == ResType.wood
            ? BuildKind.lumber
            : (t == ResType.food ? BuildKind.mill : BuildKind.mine);
        _botBuildAt(k, sx / n, sy / n, vills, near: 40);
        return;
      }
    }
  }

  void _botResearch(Building hearth, Faction f) {
    final order = <Tech>[
      Tech.loom,
      if (_smart >= 1) Tech.wheelbarrow,
      Tech.axe,
      Tech.basket,
      if (_smart >= 1) Tech.pick,
      if (_smart >= 1) Tech.armor,
      if (_smart >= 1) Tech.bronzeTip,
      if (_smart == 2) Tech.ironSword,
      if (_smart == 2) Tech.chainMail,
      if (_smart >= 1 && f.age >= 3) ...[
        Tech.horseCollar,
        Tech.pike,
        Tech.longSword,
        Tech.crossbow,
        Tech.eliteSkirmisher,
        Tech.ballistics,
        Tech.masonry,
        Tech.knight,
      ],
      if (_smart == 2) ...[
        Tech.heavyPlow,
        Tech.eliteUnique,
        Tech.halberd,
        Tech.champion,
        Tech.heavyCrossbow,
        Tech.guardTower,
        Tech.siegeEng,
        Tech.sanctity,
        Tech.conscription,
      ],
    ];
    final smith = findBuilding(_me, BuildKind.smith);
    for (final k in order) {
      if (f.techs.contains(k)) continue;
      final ti = techInfo[k]!;
      final rq = techReq[k];
      if (rq != null && !f.techs.contains(rq)) continue;
      final b = ti.at == BuildKind.hearth
          ? hearth
          : (ti.at == BuildKind.smith ? smith : findBuilding(_me, ti.at));
      if (b == null || !b.built) continue;
      final trainer = trainsAt(b.kind).isNotEmpty && b.kind != BuildKind.hearth;
      if (b.queue.length > (trainer ? 1 : 0)) continue;
      if (f.age < ti.minAge) continue;
      if (f.food < ti.food + 60 || f.wood < ti.wood + 40 || f.gold < ti.gold) continue;
      if (research(_me, b, k) == null) return;
    }
  }

  void _botTrade(Faction f, bool saving) {
    if (time - _botTradeT < 6) return;
    final needGold = f.gold < 150 && (saving || f.age >= 3);
    if (!needGold) return;
    for (final r in [ResType.wood, ResType.food, ResType.stone]) {
      final limit = r == ResType.stone ? 700 : 650;
      if (_getRes(f, r) > limit) {
        trade(_me, r, false);
        _botTradeT = time;
        return;
      }
    }
  }

  /// Deniz: liman kur, balıkçı ve savaş gemisi yap, gemileri yönet.
  void _botNaval(Faction f, Building hearth, List<Unit> vills, List<Unit> navy, int docks) {
    if (docks == 0) {
      if (vills.length < 8 || f.wood < 170) return;
      if (!_bs.dockChecked) {
        _bs.dockChecked = true;
        _bs.dockSpot = shoreSpot(hearth.x, hearth.y, 1200);
      }
      final sp = _bs.dockSpot;
      if (sp == null) return;
      if (canPlace(_me, BuildKind.dock, sp.x, sp.y) != null) {
        _bs.dockSpot = shoreSpot(hearth.x, hearth.y, 1200);
        return;
      }
      Unit? builder;
      var bd = 1e9;
      for (final v in vills) {
        if (v.state == UState.build || v.state == UState.garrison) continue;
        final d = _d(v.x, v.y, sp.x, sp.y);
        if (d < bd) {
          bd = d;
          builder = v;
        }
      }
      if (builder != null) place(_me, BuildKind.dock, sp.x, sp.y, [builder]);
      return;
    }
    final dock = findBuilding(_me, BuildKind.dock);
    if (dock == null || !dock.built) return;
    var fishN = 0, warN = 0;
    for (final u in navy) {
      if (u.kind == UnitKind.fishShip) {
        fishN++;
        if (u.state == UState.idle) {
          final fish = nearestFish(u.x, u.y, 2500);
          if (fish != null) orderGather(u, fish);
        }
      } else {
        warN++;
      }
    }
    final wantFish = _smart == 0 ? 2 : (_smart == 1 ? 3 : 4);
    final wantWar = f.age < 2 ? 0 : (_smart == 0 ? 1 : (_smart == 1 ? 2 : 4));
    final hasFish = nearestFish(dock.x, dock.y, 2500) != null;
    if (dock.queue.isEmpty) {
      if (hasFish && fishN < wantFish && f.wood >= 115) {
        train(_me, dock, UnitKind.fishShip);
      } else if (warN < wantWar && f.wood >= 130 && f.gold >= 60) {
        train(_me, dock, UnitKind.warShip);
      }
    }
    // savaş gemileri: düşman gemisi, limanı ya da kıyıdaki birimler
    for (final u in navy) {
      if (u.kind != UnitKind.warShip || u.state != UState.idle) continue;
      Entity? best;
      var bs = 1e9;
      for (final e in ents.values) {
        if (e.dead || !hostile(e.team, _me)) continue;
        double sc;
        if (e is Unit && isNaval(e.kind)) {
          sc = _d(u.x, u.y, e.x, e.y);
        } else if (e is Building && e.kind == BuildKind.dock) {
          sc = _d(u.x, u.y, e.x, e.y) + 200;
        } else if (e is Unit && _smart == 2 && nearWater(e.x, e.y, 120)) {
          sc = _d(u.x, u.y, e.x, e.y) + 400;
        } else {
          continue;
        }
        if (sc < bs) {
          bs = sc;
          best = e;
        }
      }
      if (best != null && bs < 2600) orderAttack(u, best);
    }
  }

  bool _botBuildAt(BuildKind k, double x, double y, List<Unit> vills, {double near = 60}) {
    if (costError(_me, k) != null) return false;
    Unit? builder;
    var bd = 1e9;
    for (final v in vills) {
      if (v.state == UState.build || v.state == UState.garrison) continue;
      final d = _d(v.x, v.y, x, y);
      if (d < bd) {
        bd = d;
        builder = v;
      }
    }
    if (builder == null) return false;
    for (var i = 0; i < 24; i++) {
      final a = rng.nextDouble() * 2 * pi;
      final r = near * (0.3 + i / 24 * 1.4);
      final px = (x + cos(a) * r).clamp(60.0, worldW - 60).toDouble();
      final py = (y + sin(a) * r).clamp(60.0, worldH - 60).toDouble();
      if (canPlace(_me, k, px, py) == null) {
        place(_me, k, px, py, [builder]);
        return true;
      }
    }
    return false;
  }

  bool _botWallArc(BuildKind k, Building hearth, double r, int step,
      List<Unit> vills) {
    final builders = <Unit>[];
    for (final v in vills) {
      if (v.state != UState.build && builders.length < 2) builders.add(v);
    }
    if (builders.isEmpty) return false;
    final a0 = step / 12 * 2 * pi, a1 = (step + 1) / 12 * 2 * pi;
    final x0 = hearth.x + cos(a0) * r, y0 = hearth.y + sin(a0) * r;
    final x1 = hearth.x + cos(a1) * r, y1 = hearth.y + sin(a1) * r;
    placeWall(_me, k, x0, y0, x1, y1, builders);
    if (step % 3 == 1) {
      final am = (a0 + a1) / 2;
      final gx = hearth.x + cos(am) * r, gy = hearth.y + sin(am) * r;
      Building? best;
      var bd = 30.0;
      for (final e in ents.values) {
        if (e is Building && e.team == _me && e.kind == k && !e.built) {
          final d = _d(e.x, e.y, gx, gy);
          if (d < bd) {
            bd = d;
            best = e;
          }
        }
      }
      if (best != null) {
        ents.remove(best.id);
        final g = addBuilding(_me, BuildKind.gate, best.x, best.y);
        g.amount = k == BuildKind.wall ? 1 : 0;
        g.maxHp = k == BuildKind.wall ? 1100 : 300;
        g.hp = max(1.0, g.maxHp * 0.1);
        for (final v in builders) {
          if (v.targetId == best.id) orderBuild(v, g);
        }
      }
    }
    return true;
  }

  void _botAssign(Unit v, Building hearth) {
    for (final e in ents.values) {
      if (e is Unit &&
          !e.dead &&
          e.team == _me &&
          e.kind == UnitKind.sheep &&
          _dist(e, hearth) < 500) {
        orderAttack(v, e);
        return;
      }
    }
    final f = fac[_me]!;
    final first = _smart == 0 ? _pickResType(_me) : _botNeed(_botVills(), f);
    // geyik avı: yiyecek lazımsa köye yakın geyiklere 2-4 avcı
    if (first == ResType.food) {
      var hunters = 0;
      for (final e in ents.values) {
        if (e is Unit && !e.dead && e.team == _me && e.kind == UnitKind.villager && e.state == UState.attack) {
          final tg = ents[e.targetId];
          if (tg is Unit && tg.kind == UnitKind.deer) hunters++;
        }
      }
      if (hunters < (_smart == 2 ? 4 : (_smart == 1 ? 3 : 2))) {
        Unit? deer;
        var bd = 900.0;
        for (final e in ents.values) {
          if (e is Unit && !e.dead && e.kind == UnitKind.deer) {
            final d = _dist(e, hearth);
            if (d < bd) {
              bd = d;
              deer = e;
            }
          }
        }
        if (deer != null) {
          orderAttack(v, deer);
          return;
        }
      }
    }
    Entity? r = _nearestResourceAt(_me, first, v.x, v.y, 3000);
    if (r == null) {
      for (final t in ResType.values) {
        r = _nearestResourceAt(_me, t, hearth.x, hearth.y, 3000);
        if (r != null) break;
      }
    }
    if (r != null) orderGather(v, r);
  }

  List<Unit> _botVills() => ents.values
      .whereType<Unit>()
      .where((u) => !u.dead && u.team == _me && u.kind == UnitKind.villager)
      .toList();

  bool _botBuild(BuildKind k, Building hearth, List<Unit> vills) {
    if (costError(_me, k) != null) return false;
    Unit? builder;
    for (final v in vills) {
      if (v.state != UState.build) {
        builder = v;
        break;
      }
    }
    if (builder == null) return false;
    for (var i = 0; i < 48; i++) {
      final a = rng.nextDouble() * 2 * pi;
      // yakın çevre dolduysa dışa doğru genişler
      final r = i < 16 ? 120 + rng.nextDouble() * 100 : 200 + rng.nextDouble() * (i < 32 ? 110 : 260);
      final x = hearth.x + cos(a) * r;
      final y = hearth.y + sin(a) * r;
      if (canPlace(_me, k, x, y) == null) {
        place(_me, k, x, y, [builder]);
        return true;
      }
    }
    return false;
  }
}
