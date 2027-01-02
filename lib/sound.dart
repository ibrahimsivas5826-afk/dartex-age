import 'package:flutter/services.dart';

/// Oyun sesleri ve müzik. Sesleri Android tarafı çalar (android_extra/Sounds.kt).
class Sfx {
  static bool on = true;
  static const _ch = MethodChannel('dartex/native');
  static final Map<String, double> _last = {};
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
    await _call('sndInit', {'names': names});
  }

  static Future<void> _call(String m, Map<String, Object> a) async {
    try {
      await _ch.invokeMethod<void>(m, a);
    } catch (_) {}
  }

  static void play(String n) {
    if (!on) return;
    final now = DateTime.now().millisecondsSinceEpoch / 1000.0;
    const fast = {'chop', 'mine', 'hammer', 'hit', 'arrow'};
    final gap = fast.contains(n) ? 0.13 : 0.5;
    if (now - (_last[n] ?? 0) < gap) return;
    _last[n] = now;
    _call('sndPlay', {'name': n, 'vol': _vol[n] ?? 0.6});
  }

  static Future<void> startMusic() async {
    if (!on) return;
    await _call('sndMusic', {'on': true});
  }

  static Future<void> stopMusic() => _call('sndMusic', {'on': false});

  static Future<void> toggle() async {
    on = !on;
    if (on) {
      await startMusic();
    } else {
      await stopMusic();
    }
  }
}
