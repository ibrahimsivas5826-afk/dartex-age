import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Oyun içinden güncelleme: Android tarafı (android_extra/Updater.kt) APK'yı
/// indirir ve eskisinin üstüne kurar. Tarayıcı açılmaz.
class Updater extends ChangeNotifier {
  Updater._() {
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'update') {
        final a = c.arguments as Map;
        state = '${a['state']}';
        pct = (a['pct'] as int?) ?? 0;
        msg = '${a['msg'] ?? ''}'.trim();
        if (state == 'ready') _screen = true;
        notifyListeners();
      }
    });
  }
  static final Updater i = Updater._();
  static const _ch = MethodChannel('dartex/native');

  /// '', perm, downloading, installing, ready (indi, kurulmadı), failed
  String state = '';
  int pct = 0;
  String msg = '';
  bool _screen = false;
  String _url = '';
  int _version = 0;

  bool get busy => state == 'downloading' || state == 'installing';

  void _set(String s) {
    state = s;
    notifyListeners();
  }

  Future<void> start(String url, int version) async {
    if (busy) return;
    _url = url;
    _version = version;
    if (state == 'failed') {
      // ikinci deneme tarayıcıdan
      _set('');
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      return;
    }
    try {
      if (await _ch.invokeMethod<bool>('updAllowed') != true) {
        _set('perm');
        await _ch.invokeMethod<void>('updAsk');
        return;
      }
      pct = 0;
      msg = '';
      _set('downloading');
      await _ch.invokeMethod<void>('updStart', {'url': url, 'version': version, 'screen': _screen});
    } catch (_) {
      _set('failed');
    }
  }

  /// İzin ekranından dönünce kendisi devam eder.
  Future<void> resumed() async {
    if (state == 'installing') {
      // kurulum bitince oyun kapanır; hâlâ açıksa kurulum tamamlanmamıştır
      await Future<void>.delayed(const Duration(seconds: 8));
      if (state == 'installing') {
        _screen = true;
        await _ch.invokeMethod<void>('updRelease');
        _set('ready');
      }
      return;
    }
    if (state != 'perm') return;
    try {
      if (await _ch.invokeMethod<bool>('updAllowed') == true) {
        _set('');
        await start(_url, _version);
      }
    } catch (_) {}
  }

  String get text {
    final why = msg.isEmpty ? '' : '\n($msg)';
    switch (state) {
      case 'perm':
        return 'Bir kerelik izin gerekiyor: açılan ekranda izni aç, sonra geri dön';
      case 'downloading':
        return 'İndiriliyor: %$pct';
      case 'installing':
        return 'Kuruluyor. Oyun kapanırsa yeniden aç.';
      case 'ready':
        return 'İndi ama henüz kurulmadı. "Kur"a bas, açılan ekranda onayla.$why';
      case 'failed':
        return 'Olmadı. Tekrar dokunursan tarayıcıdan iner.$why';
      default:
        return 'Oyunun içinden iner ve kurulur, kayıtlı oyunun durur';
    }
  }
}

class UpdateBanner extends StatelessWidget {
  final String url, name;
  final int version;
  const UpdateBanner({super.key, required this.url, required this.version, required this.name});

  @override
  Widget build(BuildContext context) {
    final u = Updater.i;
    return ListenableBuilder(
      listenable: u,
      builder: (context, _) => Container(
        width: 430,
        margin: const EdgeInsets.only(top: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: const Color(0xFF2E7D32), borderRadius: BorderRadius.circular(10)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  const Icon(Icons.system_update, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Yeni sürüm var: $name',
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text(u.text, style: const TextStyle(fontSize: 12, color: Colors.white)),
                      ],
                    ),
                  ),
                  if (!u.busy)
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.white, foregroundColor: const Color(0xFF1B5E20)),
                      onPressed: () => u.start(url, version),
                      child: Text(u.state == 'ready' ? 'Kur' : 'Güncelle'),
                    ),
                ],
              ),
            ),
            if (u.busy)
              LinearProgressIndicator(
                value: u.state == 'downloading' && u.pct > 0 ? u.pct / 100 : null,
                color: Colors.white,
                backgroundColor: Colors.black26,
              ),
          ],
        ),
      ),
    );
  }
}
