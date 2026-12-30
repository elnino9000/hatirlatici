import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hatirlatici/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _eklenti = MethodChannel('plugin.csdcorp.com/speech_to_text');
const _kanal = MethodChannel('hatirlatici/ses');
final List<MethodCall> cagrilar = [];

int get _no =>
    (cagrilar.lastWhere((c) => c.method == 'dinle').arguments as Map)['no'] as int;

Future<void> _gonder(WidgetTester t, String ad, dynamic v, {int? no}) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      _kanal.name,
      const StandardMethodCodec()
          .encodeMethodCall(MethodCall(ad, {'no': no ?? _no, 'veri': v})),
      (_) {});
  await t.pump();
}

Future<void> _soyle(WidgetTester t, List<String> adaylar, {bool son = false}) =>
    _gonder(t, son ? 'kesin' : 'taslak', adaylar);

String? sonuc;

Future<void> _ac(WidgetTester t) async {
  sonuc = null;
  cagrilar.clear();
  t.binding.defaultBinaryMessenger.setMockMethodCallHandler(_kanal, (c) async {
    cagrilar.add(c);
    if (c.method == 'motorlar') {
      return [
        {'id': 'g/g', 'ad': 'Google'},
        {'id': 't/t', 'ad': 'Hizmet'},
      ];
    }
    return true;
  });
  t.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(_eklenti, (c) async => true);
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (c) => TextButton(
        onPressed: () async {
          sonuc = await showModalBottomSheet<String>(
              context: c,
              isScrollControlled: true,
              builder: (_) => const SesPenceresi());
        },
        child: const Text('ac'),
      ),
    ),
  ));
  await t.tap(find.text('ac'));
  for (int i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  if (cagrilar.any((c) => c.method == 'dinle')) await _gonder(t, 'basladi', null);
}

Future<void> _bitsin(WidgetTester t) async {
  for (int i = 0; i < 12; i++) {
    await t.pump(const Duration(seconds: 1));
  }
}

void main() {
  final now = DateTime(2026, 11, 19, 17, 0);
  setUp(() =>
      SharedPreferences.setMockInitialValues({'ses_yontemi_v2': 'mikrofon'}));

  test('cümleye uyan aday seçilir, düzeltme iki kezde öğrenilir', () {
    final s = KonusmaSozlugu.metinlerden(['Konfetici Nuri 500 lira'], {});
    expect(s.sec(['konfeti cinüri ara', 'Konfetici Nuri ara'], now),
        'Konfetici Nuri ara');
    expect(s.sec(['yarın saat dokuz da bankaya git', 'yarın saat 9 da bankaya git'], now),
        'yarın saat dokuz da bankaya git');
    expect(s.ogren('Panjurlu ara', 'Panjurcu ara'), true);
    expect(s.uygula('Panjurlu gelecek'), 'Panjurlu gelecek');
    s.ogren('panjurlu ara', 'panjurcu ara');
    expect(s.uygula('Panjurlu gelecek'), 'Panjurcu gelecek');
    s.ogren('panjurcu perde', 'panjurlu perde');
    expect(s.uygula('Panjurlu perde'), 'Panjurlu perde');
  });

  testWidgets('Bitti: ham taslak değil düzeltilmiş metin kaydedilir', (t) async {
    await _ac(t);
    final l = cagrilar.lastWhere((c) => c.method == 'dinle').arguments as Map;
    // ignore: avoid_print
    print('LISTEN $l');
    expect(l['motor'], 'g/g');
    await _soyle(t, ['yarın topla cıyı ara']);
    await t.tap(find.text('Bitti'));
    await t.pump();
    expect(sonuc, null);
    await _soyle(t, ['Yarın toplacıyı ara', 'Yarın toptancıyı ara'], son: true);
    await _bitsin(t);
    expect(sonuc, 'Yarın toptancıyı ara');
  });

  testWidgets('Bitti: kesin sonuç gelmezse taslak kaybolmaz', (t) async {
    await _ac(t);
    await _soyle(t, ['ekmek al']);
    await t.tap(find.text('Bitti'));
    await _bitsin(t);
    expect(sonuc, 'ekmek al');
  });

  testWidgets('iki parça konuşma tekrarsız birleşir, seçenek seçilir', (t) async {
    await _ac(t);
    await _soyle(t, ['ekmek al']);
    await _soyle(t, ['ekmek al'], son: true);
    await t.pump(const Duration(milliseconds: 400));
    await _gonder(t, 'basladi', null);
    await _soyle(t, ['süt'], son: false);
    await _soyle(t, ['süt getir', 'süt götür'], son: true);
    await t.tap(find.text('süt götür'));
    await t.pump();
    await t.tap(find.text('Bitti'));
    await _bitsin(t);
    expect(sonuc, 'ekmek al süt götür');
  });

  testWidgets('sayı düzgün yazılır, susunca hızla kendiliğinden kaydeder', (t) async {
    await _ac(t);
    await _soyle(t, ['deneme 120.000 18 TL']);
    expect(find.text('deneme 120.018 TL'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(cagrilar.where((c) => c.method == 'dur'), isNotEmpty);
    await _soyle(t, ['deneme 120.000 18 TL', 'deneme 120018 TL'], son: true);
    for (int i = 0; i < 9; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    expect(sonuc, 'deneme 120.018 TL');
    await _bitsin(t);
  });

  testWidgets('klavye mikrofonu: seçiliyse gelir, sayı düzelir', (t) async {
    SharedPreferences.setMockInitialValues({'ses_yontemi_v2': 'klavye'});
    await _ac(t);
    expect(cagrilar.where((c) => c.method == 'dinle'), isEmpty);
    await t.enterText(find.byType(TextField), 'Deneme 120.000 18 TL');
    await t.pump();
    expect(find.text('Kaydedilecek: Deneme 120.018 TL'), findsOneWidget);
    await _bitsin(t);
    expect(sonuc, null); // yazarken kendiliğinden kapanmaz
    await t.tap(find.text('Kaydet'));
    await _bitsin(t);
    expect(sonuc, 'Deneme 120.018 TL');
  });

  testWidgets('klavyeden uygulama mikrofonuna geçilir ve hatırlanır', (t) async {
    SharedPreferences.setMockInitialValues({'ses_yontemi_v2': 'klavye'});
    await _ac(t);
    await t.tap(find.text('Uygulamanın mikrofonunu kullan'));
    for (int i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(cagrilar.where((c) => c.method == 'dinle'), isNotEmpty);
    await _gonder(t, 'basladi', null);
    await _soyle(t, ['ekmek al'], son: true);
    await t.tap(find.text('Bitti'));
    await _bitsin(t);
    expect(sonuc, 'ekmek al');
    final p = await SharedPreferences.getInstance();
    expect(p.getString('ses_yontemi_v2'), 'mikrofon');
  });

  testWidgets('ilk açılışta tek dokunuşla dinler, klavye açılmaz', (t) async {
    SharedPreferences.setMockInitialValues({});
    await _ac(t);
    expect(cagrilar.where((c) => c.method == 'dinle').length, 1);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Dinliyorum… konuş'), findsOneWidget);
    await _soyle(t, ['Yarın 9\'da bankaya git.'], son: true);
    await _bitsin(t);
    expect(sonuc, 'Yarın 9\'da bankaya git');
  });

  testWidgets('motor çalışmazsa sıradakine geçer, elle değişir', (t) async {
    await _ac(t);
    await _gonder(t, 'hata', 'motor_5');
    await t.pump(const Duration(milliseconds: 300));
    expect((cagrilar.last.arguments as Map)['motor'], 't/t');
    await t.tap(find.textContaining('Ses motoru: Hizmet'));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect((cagrilar.last.arguments as Map)['motor'], '');
    await _soyle(t, ['süt al'], son: true);
    await _bitsin(t);
    expect(sonuc, 'süt al');
  });

  testWidgets('motor kesin sonuç vermezse taslak kaydedilir', (t) async {
    await _ac(t);
    await _soyle(t, ['süt al']);
    await _bitsin(t);
    expect(sonuc, 'süt al');
  });

  testWidgets('yazıya dokununca düzeltilir', (t) async {
    await _ac(t);
    await _soyle(t, ['eymek al'], son: true);
    await t.tap(find.text('eymek al'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'ekmek al');
    await t.tap(find.text('Kaydet'));
    await _bitsin(t);
    expect(sonuc, 'ekmek al');
    final p = await SharedPreferences.getInstance();
    expect(p.getString('konusma_duzeltme_v1'), contains('eymek'));
  });
}
