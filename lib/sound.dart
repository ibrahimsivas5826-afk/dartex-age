import 'package:audioplayers/audioplayers.dart';

/// Oyun sesleri ve müzik.
class Sfx {
  static bool on = true;
  static final Map<String, AudioPool> _pools = {};
  static final Map<String, double> _last = {};
  static AudioPlayer? _music;
  static bool _ready = false;

  static const List<String> names = [
    'chop',
    'mine',
    'hammer',
    'hit',
    'ram',
    'arrow',
    'ready',
    'tech',
    'coin',
    'click',
    'age',
    'bell',
    'horn',
    'collapse',
    'win',
    'lose',
  ];

  static const Map<String, double> _vol = {
    'chop': 0.45,
    'mine': 0.4,
    'hammer': 0.45,
    'hit': 0.4,
    'ram': 0.6,
    'arrow': 0.35,
    'ready': 0.55,
    'tech': 0.6,
    'coin': 0.6,
    'click': 0.4,
    'age': 0.8,
    'bell': 0.7,
    'horn': 0.75,
    'collapse': 0.7,
    'win': 0.8,
    'lose': 0.8,
  };

  static Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      await AudioPlayer.global.setAudioContext(AudioContext(
        android: const AudioContextAndroid(
          audioFocus: AndroidAudioFocus.none,
          usageType: AndroidUsageType.game,
          contentType: AndroidContentType.sonification,
        ),
      ));
    } catch (_) {}
    for (final n in names) {
      try {
        _pools[n] = await AudioPool.create(
          source: AssetSource('sounds/$n.wav'),
          maxPlayers: 3,
        );
      } catch (_) {}
    }
  }

  static void play(String n) {
    if (!on) return;
    final now = DateTime.now().millisecondsSinceEpoch / 1000.0;
    const fast = {'chop', 'mine', 'hammer', 'hit', 'arrow'};
    final gap = fast.contains(n) ? 0.13 : 0.5;
    if (now - (_last[n] ?? 0) < gap) return;
    _last[n] = now;
    final p = _pools[n];
    if (p == null) return;
    p.start(volume: _vol[n] ?? 0.6).catchError((_) => () async {});
  }

  static Future<void> startMusic() async {
    if (!on) return;
    try {
      _music ??= AudioPlayer();
      await _music!.setReleaseMode(ReleaseMode.loop);
      await _music!.play(AssetSource('sounds/music.ogg'), volume: 0.3);
    } catch (_) {}
  }

  static Future<void> stopMusic() async {
    try {
      await _music?.stop();
    } catch (_) {}
  }

  static Future<void> toggle() async {
    on = !on;
    if (on) {
      await startMusic();
    } else {
      await stopMusic();
    }
  }
}
