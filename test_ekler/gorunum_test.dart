import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hatirlatici/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('gorunum', (t) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final d = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    await t.runAsync(() async {
      Future<void> yukle(String ad, List<String> f) async {
        final l = FontLoader(ad);
        for (final x in f) {
          l.addFont(File(x).readAsBytes().then((b) => ByteData.view(b.buffer)));
        }
        await l.load();
      }
      await yukle('Roboto', ['$d/Roboto-Regular.ttf', '$d/Roboto-Bold.ttf']);
      await yukle('MaterialIcons', ['$d/MaterialIcons-Regular.otf']);
      final e = File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
      if (e.existsSync()) await yukle('Emoji', [e.path]);
    });
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    int ms(Duration x) => DateTime.now().add(x).millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      'kurulum_gosterildi': true,
      'hatirlaticilar_v1': jsonEncode([
        {'id': 1, 'title': 'Çay demle', 'whenMs': ms(const Duration(hours: 21))},
        {'id': 2, 'title': 'Maliye', 'whenMs': ms(const Duration(days: 5))},
        {'id': 3, 'title': "Rüzgar'ın diş randevusu", 'whenMs': ms(const Duration(days: 160)), 'early': true},
        {'id': 4, 'title': 'Arabanın sigortasını yenile ve muayene randevusu al, evrakları hazırla', 'whenMs': ms(const Duration(days: 9))},
      ]),
      'notlar_v1': jsonEncode([
        {'id': 5, 'text': "Yüksel'in masrafı ve elden alınan parayı yaz", 'createdMs': ms(Duration.zero)},
        {'id': 6, 'text': 'Süt ve ekmek al', 'createdMs': ms(Duration.zero), 'pin': true},
        {'id': 7, 'text': 'Deneme 120.018 TL', 'createdMs': ms(const Duration(days: -3))},
        {'id': 8, 'text': 'Şunu hallet', 'createdMs': ms(Duration.zero)},
      ]),
    });
    final k = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: k,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
            brightness: Brightness.dark,
            fontFamily: 'Roboto',
            fontFamilyFallback: const ['Emoji']),
        home: const AnaSayfa(),
      ),
    ));
    Future<void> cek(String ad) async {
      for (int i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
      await t.runAsync(() async {
        final im = await (k.currentContext!.findRenderObject() as RenderRepaintBoundary)
            .toImage(pixelRatio: 1.6);
        final b = base64Encode((await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        for (int i = 0; i < b.length; i += 900) {
          // ignore: avoid_print
          print('RESIM_$ad:${b.substring(i, i + 900 > b.length ? b.length : i + 900)}');
        }
      });
    }
    await cek('hat');
    await t.tap(find.textContaining('Notlar'));
    await cek('not');
    await t.pumpWidget(const SizedBox());
  });
}
