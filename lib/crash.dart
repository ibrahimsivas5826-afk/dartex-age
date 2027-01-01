import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Oyun son 3 gün içinde hatayla kapandıysa Android'in tuttuğu sebep.
Future<String?> lastCrash() async {
  try {
    final m = await const MethodChannel('dartex/native').invokeMapMethod<String, Object?>('crashInfo');
    if (m == null) return null;
    final t = m['time'];
    if (t is int &&
        DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t)) > const Duration(days: 3)) {
      return null;
    }
    return '${m['text']}';
  } catch (_) {
    return null;
  }
}

/// Ana menüdeki küçük uyarı: sebebi gösterir ve kopyalatır.
class CrashNote extends StatelessWidget {
  final String text;
  const CrashNote({super.key, required this.text});

  @override
  Widget build(BuildContext context) => TextButton.icon(
        icon: const Icon(Icons.warning_amber, size: 18, color: Color(0xFFFFB74D)),
        label: const Text('Oyun son seferde hatayla kapandı · Sebebi göster',
            style: TextStyle(fontSize: 13, color: Color(0xFFFFB74D))),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Hata kaydı'),
            content: SizedBox(
              width: 600,
              child: SingleChildScrollView(
                child: SelectableText(text, style: const TextStyle(fontSize: 11)),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: text));
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Kopyalandı')));
                  Navigator.of(ctx).pop();
                },
                child: const Text('Kopyala'),
              ),
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Kapat')),
            ],
          ),
        ),
      );
}
