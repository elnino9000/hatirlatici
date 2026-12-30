import 'package:flutter_test/flutter_test.dart';
import 'package:hatirlatici/main.dart';

/// Tarih x saat x iş x komut kalıplarını çarpıp binlerce cümle dener.
class Gun {
  final String soz;
  final DateTime Function(DateTime bugun) gun;
  final bool haftaGunu; // saati geçtiyse haftaya kayar
  Gun(this.soz, this.gun, [this.haftaGunu = false]);
}

DateTime ek(DateTime d, int k) => DateTime(d.year, d.month, d.day + k);

void main() {
  final gunler = <Gun>[
    Gun('yarın', (b) => ek(b, 1)),
    Gun('Yarın', (b) => ek(b, 1)),
    Gun('öbür gün', (b) => ek(b, 2)),
    Gun('yarından sonraki gün', (b) => ek(b, 2)),
    Gun('iki gün sonra', (b) => ek(b, 2)),
    Gun('3 gün sonra', (b) => ek(b, 3)),
    Gun('1 hafta sonra', (b) => ek(b, 7)),
    Gun('haftaya bugün', (b) => ek(b, 7)),
    for (final g in const {'pazartesi': 1, 'salı': 2, 'çarşamba': 3, 'perşembe': 4, 'cuma': 5, 'cumartesi': 6, 'pazar': 7}.entries) ...[
      Gun('bu ${g.key}', (b) => ek(b, (g.value - b.weekday + 7) % 7), true),
      Gun('${g.key} günü', (b) => ek(b, (g.value - b.weekday + 7) % 7), true),
      Gun('haftaya ${g.key}', (b) => ek(b, 7 - b.weekday + g.value)),
      Gun('gelecek hafta ${g.key}', (b) => ek(b, 7 - b.weekday + g.value)),
      Gun('2 hafta sonra ${g.key}', (b) => ek(b, 14 - b.weekday + g.value)),
    ],
    Gun('8 Mart', (b) => DateTime(2027, 3, 8)),
    Gun("8 Mart'ta", (b) => DateTime(2027, 3, 8)),
    Gun('sekiz martta', (b) => DateTime(2027, 3, 8)),
    Gun('8 Mart 2027', (b) => DateTime(2027, 3, 8)),
    Gun('8 Mart Pazartesi günü', (b) => DateTime(2027, 3, 8)),
    Gun('08.03.2027', (b) => DateTime(2027, 3, 8)),
    Gun('8/3/2027', (b) => DateTime(2027, 3, 8)),
    Gun("ayın 31'inde", (b) => DateTime(b.year, b.month, 31)),
    Gun('gelecek ayın 5\'inde', (b) => DateTime(b.year, b.month + 1, 5)),
  ];
  const saatler = <String, List<int>>{
    'saat 13.00te': [13, 0], "saat 13.00'te": [13, 0], "13.00'te": [13, 0], '13.00te': [13, 0],
    '13:00': [13, 0], '13.00': [13, 0], 'saat 13': [13, 0], 'saat 13 te': [13, 0], "13'te": [13, 0], '13te': [13, 0],
    'öğleyin 13.00': [13, 0], "Öğleyin 13.00'te": [13, 0], "öğlen 1'de": [13, 0], 'öğlen birde': [13, 0],
    'saat on üçte': [13, 0], 'on üçte': [13, 0], "öğleden sonra 3'te": [15, 0], 'öğleden sonra üçte': [15, 0],
    '20.50de': [20, 50], "20.50'de": [20, 50], '20:50 de': [20, 50], "saat 20 50'de": [20, 50], '20 50 de': [20, 50],
    'saat yirmi ellide': [20, 50], 'yirmi ellide': [20, 50],
    "akşam 8'de": [20, 0], 'akşam sekizde': [20, 0], 'akşam 8': [20, 0], 'akşam 8 buçukta': [20, 30], 'akşam sekiz buçukta': [20, 30],
    "akşam 8.30'da": [20, 30], 'akşam sekiz otuzda': [20, 30], 'akşam saat 8 de': [20, 0], "akşam üzeri 6'da": [18, 0],
    "sabah 9'da": [9, 0], 'sabah dokuzda': [9, 0], 'sabah 9 buçukta': [9, 30], "sabah 9'u çeyrek geçe": [9, 15],
    "sabah 9'a çeyrek kala": [8, 45], "akşam 7'ye 10 var": [18, 50], "akşam 7'ye 10 dakika kala": [18, 50], "sabah 9'u 20 geçe": [9, 20],
    'sabah 9 gibi': [9, 0], '13.00 gibi': [13, 0], '13.00 civarında': [13, 0], "gece 11'de": [23, 0], 'saat 17.45': [17, 45],
    "13.00'e": [13, 0], '13.00 için': [13, 0],
  };
  const isler = [
    'maliyeye gidilecek', 'ekmek al', 'onuru ara', 'toplantı var', '2 ekmek al', 'ilaç iç',
    'doktor randevusu', "Ahmet'e 500 lira ver", 'kasayı say', 'bir doktora git',
  ];
  const komutlar = [
    '', 'yaz', 'yaz.', 'not al', 'not et', 'hatırlat', 'alarm kur', 'bana hatırlat', 'hatırlatma kur', 'hatırlatıcı ekle',
    'kaydet', 'ekle', 'haber ver', 'diye hatırlat', 'diye not al', 'hatırlatır mısın', 'unutma', 'unutmayayım',
    'takvime ekle', 'not olarak ekle', 'bunu hatırlat', 'alarm ayarla',
  ];
  final simdiler = [
    DateTime(2026, 12, 30, 23, 34), DateTime(2027, 1, 4, 8, 10), DateTime(2027, 1, 1, 14, 5), DateTime(2027, 1, 3, 11, 0),
  ];

  String f(DateTime? d) => d == null ? '-' : d.toString().substring(0, 16);
  final hatalar = <String, List<String>>{};
  var say = 0;
  void dene(String c, DateTime now, DateTime bek, String is_, String grup) {
    say++;
    final gs = girdiCoz(c, now);
    final g = gs.first;
    final alarm = gs.length == 1 && g.zaman != null && g.saatVar && g.niyet != 1;
    final baslik = trBuyuk(is_);
    if (alarm && g.zaman == bek && g.baslik == baslik) return;
    hatalar.putIfAbsent(grup, () => []).add(
        '[${f(now)}] $c => ${gs.length}x ${alarm ? 'ALARM' : 'NOT'} ${f(g.zaman)} "${g.baslik}" (beklenen ${f(bek)} "$baslik")');
  }

  test('binlerce cümle', () {
    var n = 0;
    for (final now in simdiler) {
      final bugun = DateTime(now.year, now.month, now.day);
      for (final g in gunler) {
        for (final s in saatler.entries) {
          final gun = g.gun(bugun);
          var bek = DateTime(gun.year, gun.month, gun.day, s.value[0], s.value[1]);
          if (!bek.isAfter(now)) {
            if (!g.haftaGunu) continue;
            bek = DateTime(gun.year, gun.month, gun.day + 7, s.value[0], s.value[1]);
          }
          // iş ve komutlar sırayla döner; her gün-saat çifti 5 dizilişle denenir
          final is_ = isler[n % isler.length];
          final k = komutlar[(n ~/ 3) % komutlar.length];
          n++;
          final kk = k.isEmpty ? '' : ' $k';
          dene('${g.soz} ${s.key} $is_$kk', now, bek, is_, 'G:${g.soz} S:${s.key}');
          dene('${g.soz}, ${s.key} $is_$kk', now, bek, is_, 'virgül G:${g.soz} S:${s.key}');
          final is2 = isler[(n * 7) % isler.length];
          dene('${trBuyuk(is2)}, ${g.soz} ${s.key}$kk', now, bek, is2, 'sonda G:${g.soz} S:${s.key}');
          if (const ['hatırlat', 'not al', 'alarm kur', 'bana hatırlat'].contains(k)) {
            dene('$k ${g.soz} ${s.key} $is_', now, bek, is_, 'başta G:${g.soz} S:${s.key} K:$k');
          }
        }
      }
      for (final s in saatler.entries) {
        for (final is_ in isler) {
          for (final k in komutlar) {
            final bek = DateTime(2027, 3, 8, s.value[0], s.value[1]);
            final kk = k.isEmpty ? '' : ' $k';
            dene('8 Mart ${s.key} $is_$kk', now, bek, is_, 'I:$is_ K:$k');
            var b = DateTime(bugun.year, bugun.month, bugun.day, s.value[0], s.value[1]);
            if (!b.isAfter(now)) b = ek(b, 1).add(Duration(hours: b.hour, minutes: b.minute));
            dene('${s.key} $is_$kk', now, b, is_, 'yalnız saat S:${s.key} I:$is_');
          }
        }
      }
    }
    // ignore: avoid_print
    print('SINAV toplam=$say hata=${hatalar.values.fold<int>(0, (a, b) => a + b.length)} grup=${hatalar.length}');
    var i = 0;
    final kaynak = <String>{};
    for (final h in hatalar.entries) {
      final kisa = h.key.replaceAll(RegExp(r'^\S*\s?G:.* S:'), 'S:');
      if (!kaynak.add(kisa) || i++ > 70) continue;
      // ignore: avoid_print
      print('SINAV ${h.value.length}x ${h.value.first}');
    }
    expect(hatalar.length, 0);
  });

  test('not mu hatırlatma mı', () {
    final now = DateTime(2026, 12, 30, 23, 34);
    // cümle -> N: not, S: hatırlatma ama saat sorulur, A: alarm
    const c = {
      'ekmek al': 'N Ekmek al', 'yarın ekmek al': 'N Yarın ekmek al', 'süt yumurta yaz': 'N Süt yumurta',
      'ekmek al not al': 'N Ekmek al', 'Yarın maliyeye gidilecek yaz': 'N Yarın maliyeye gidilecek',
      'cuma günü onuru ara not et': 'N Cuma günü onuru ara', 'yarın ekmek almayı hatırlat': 'S Ekmek almayı',
      'dün saat 3\'te 500 lira verdim': 'N Dün saat 3\'te 500 lira verdim',
      "saat 13.00'te Ahmet geldi not al": "N Saat 13.00'te Ahmet geldi",
      'kahve 13.50 lira': 'N Kahve 13.50 lira', '1.50 kilo kıyma al': 'N 1.50 kilo kıyma al',
      "Ahmet'e yaz": "N Ahmet'e yaz", 'masrafı yaz': 'N Masrafı yaz', 'rapor yaz': 'N Rapor yaz',
      'yaz tatili planı': 'N Yaz tatili planı', '3 ekmek 2 süt al': 'N 3 ekmek 2 süt al',
      'Hava soğuk. Ceketini giy.': 'N Hava soğuk. Ceketini giy',
      'bu akşam 9\'da maç': 'S Maç', 'Kasa 120.018 TL': 'N Kasa 120.018 TL',
      'yarın 13.00\'te 13.50 liralık ödeme yap': 'A 13.50 liralık ödeme yap',
      'hafta sonu saat 14.00\'te balığa git': 'A Balığa git', 'yarın sabah 7\'de uyandır': 'A ',
      "ekmek al. Yarın 13.00'te hatırlat.": 'A Ekmek al', "yarın 13.00'te ekmek ve süt al": 'A Ekmek ve süt al',
      '2 saat sonra fırını kapat yaz': 'A Fırını kapat',
    };
    final h = <String>[];
    c.forEach((k, v) {
      final gs = girdiCoz(k, now);
      final g = gs.first;
      final tur = g.niyet == 1 || (g.niyet == 0 && (g.zaman == null || !g.saatVar))
          ? 'N' : (g.zaman == null || !g.saatVar ? 'S' : 'A');
      final m = tur == 'N' ? trBuyuk(notTemizle(g.ham)) : g.baslik;
      if (gs.length != 1 || '$tur $m' != v) h.add('$k => ${gs.length}x $tur $m ${f(g.zaman)} (beklenen $v)');
    });
    // ignore: avoid_print
    h.forEach((e) => print('NIYET $e'));
    expect(h.length, 0);
  });

  test('birden çok iş ve saat', () {
    final now = DateTime(2026, 12, 30, 23, 34);
    const c = {
      'yarın 16.00 da ve 18.00 de ilaç iç': '2026-12-31 16:00 İlaç iç | 2026-12-31 18:00 İlaç iç',
      "yarın 9'da ilaç iç ve 20.00'de": '2026-12-31 09:00 İlaç iç | 2026-12-31 20:00 İlaç iç',
      "yarın 13.00'te maliyeye git, cuma 20.50'de onuru ara": '2026-12-31 13:00 Maliyeye git | 2027-01-01 20:50 Onuru ara',
      "Yarın saat 10'da bankaya git. Öğleden sonra 3'te kargoyu al.": '2026-12-31 10:00 Bankaya git | 2026-12-31 15:00 Kargoyu al',
      "yarın 9'da bankaya git ayrıca ekmek al": '2026-12-31 09:00 Bankaya git | - Ekmek al',
    };
    final h = <String>[];
    c.forEach((k, v) {
      final x = girdiCoz(k, now).map((g) => '${f(g.zaman)} ${g.baslik}').join(' | ');
      if (x != v) h.add('$k => $x (beklenen $v)');
    });
    // ignore: avoid_print
    h.forEach((e) => print('NIYET $e'));
    expect(h.length, 0);
  });

  test('günlük konuşma', () {
    final now = DateTime(2026, 12, 30, 23, 34); // çarşamba
    const c = {
      'Yarın saat 13.00\'te maliyeye gidilecek yaz.': 'A 2026-12-31 13:00 Maliyeye gidilecek',
      'yarın Öğleyin 13.00 ekmek al': 'A 2026-12-31 13:00 Ekmek al',
      'bu cuma 20.50de onuru ara': 'A 2027-01-01 20:50 Onuru ara',
      'Bana yarın sabah saat 10\'da eczaneye uğramamı hatırlat': 'A 2026-12-31 10:00 Eczaneye uğramamı',
      'Cuma günü akşam saat yedide yemeğe gideceğiz hatırlatır mısın': 'A 2027-01-01 19:00 Yemeğe gideceğiz',
      'Pazartesi sabahı 8.30 için alarm kur': 'A 2027-01-04 08:30 Alarm',
      'Saat 14.00\'te kargocu gelecek not et': 'A 2026-12-31 14:00 Kargocu gelecek',
      'Cumartesi akşamı saat 9\'da konser var': 'A 2027-01-02 21:00 Konser var',
      'ayın 5\'inde saat 10.00\'da kirayı yatır': 'A 2027-01-05 10:00 Kirayı yatır',
      'ayın on beşinde saat 11\'de taksit öde': 'A 2027-01-15 11:00 Taksit öde',
      '15 Ocak saat 14:30 diş hekimi': 'A 2027-01-15 14:30 Diş hekimi',
      'on beş ocakta saat on dört otuzda diş hekimi': 'A 2027-01-15 14:30 Diş hekimi',
      '15.01.2027 saat 14.30 diş hekimi': 'A 2027-01-15 14:30 Diş hekimi',
      'haftaya çarşamba öğleden sonra 4\'te veli toplantısı': 'A 2027-01-06 16:00 Veli toplantısı',
      'önümüzdeki perşembe 11.00\'de noter': 'A 2026-12-31 11:00 Noter',
      'yarın gece 2\'de uçak var': 'A 2026-12-31 02:00 Uçak var',
      'yarım saat sonra çayı kapat': 'A 2026-12-31 00:04 Çayı kapat',
      'yarım saat sonra çayı kapatmayı unutma': 'A 2026-12-31 00:04 Çayı kapatmayı',
      '45 dakika sonra beni ara de': 'A 2026-12-31 00:19 Ara de',
      'bir buçuk saat sonra fırına bak hatırlat': 'A 2026-12-31 01:04 Fırına bak',
      'yarın 9 ile 10 arası doktor': 'A 2026-12-31 09:00 Doktor',
      'toplantı yarın 15.30\'da': 'A 2026-12-31 15:30 Toplantı',
      'toplantı yarın 15.30\'a alındı': 'A 2026-12-31 15:30 Toplantı alındı',
      'yarın akşama 7\'ye masa ayırt': 'A 2026-12-31 19:00 Masa ayırt',
      'saat 7 buçukta kalk': 'A 2026-12-31 07:30 Kalk',
      'yarın saat 7\'de beni uyandır': 'A 2026-12-31 07:00 ',
      'alarm kur 6.45': 'A 2026-12-31 06:45 Alarm',
      'sabah 6\'ya alarm': 'A 2026-12-31 06:00 Alarm',
      'yarın sabah altı buçuğa alarm kurar mısın': 'A 2026-12-31 06:30 Alarm',
      'pazar 12.00 kahvaltı': 'A 2027-01-03 12:00 Kahvaltı',
      'yarın 12\'de yemek': 'A 2026-12-31 12:00 Yemek',
      'yarın öğlen yarımda buluşma': 'A 2026-12-31 12:30 Buluşma',
      'hatırlat yarın akşam 8 çöpü çıkar': 'A 2026-12-31 20:00 Çöpü çıkar',
      'yarın saat 3\'te Ali ile buluşacağım': 'A 2026-12-31 15:00 Ali ile buluşacağım',
      'cumaya saat 10\'a randevu yaz': 'A 2027-01-01 10:00 Randevu',
      'yılbaşı gecesi saat 11\'de babamı ara': 'A 2026-12-31 23:00 Babamı ara',
      'hafta sonu ablamı ara hatırlat': 'S Ablamı ara',
      'cuma günü faturayı öde hatırlat': 'S Faturayı öde',
      'bana ekmek almayı hatırlat': 'S Ekmek almayı',
      'cuma günü faturayı öde': 'N Cuma günü faturayı öde',
      'Ali\'nin borcu 1500 lira kaldı': 'N Ali\'nin borcu 1500 lira kaldı',
      'bugün 3 kasa bira geldi': 'N Bugün 3 kasa bira geldi',
      'saat 5\'te 2 koli su teslim alındı': 'N Saat 5\'te 2 koli su teslim alındı',
      'plaka 20 ABC 45': 'N Plaka 20 ABC 45',
      'wifi şifresi 12345678': 'N Wifi şifresi 12345678',
      'Ayşe\'nin numarası 0532 111 22 33': 'N Ayşe\'nin numarası 0532 111 22 33',
      '2 kilo domates 3 kilo patates 1 karpuz': 'N 2 kilo domates 3 kilo patates 1 karpuz',
      'pazardan elma al': 'N Pazardan elma al',
      'saat al': 'N Saat al', 'yeni kol saati bak': 'N Yeni kol saati bak',
      'on kişilik masa': 'N On kişilik masa',
      'dolar 45.20 oldu': 'N Dolar 45.20 oldu',
      'mart ayında tatil planı yap': 'N Mart ayında tatil planı yap',
      'ocak temizlenecek': 'N Ocak temizlenecek',
      'pazar arabası al': 'N Pazar arabası al',
      'kapı numarası 12': 'N Kapı numarası 12',
      'ikinci kat temizlenecek': 'N İkinci kat temizlenecek',
      'altı tane sandalye lazım': 'N Altı tane sandalye lazım',
      'sabah kahvaltısı için peynir': 'N Sabah kahvaltısı için peynir',
      'gece lambası al': 'N Gece lambası al',
      'akşam yemeği malzemesi al': 'N Akşam yemeği malzemesi al',
      'yarın akşam yemeği saat 8\'de': 'A 2026-12-31 20:00 Akşam yemeği',
      'yarın akşam arabayı yıka hatırlat': 'A 2026-12-31 19:00 Arabayı yıka',
      'yarın 9-10 arası doktor': 'A 2026-12-31 09:00 Doktor',
      'yarın saat 14.00 ile 15.00 arasında kargo gelecek': 'A 2026-12-31 14:00 Kargo gelecek',
      'öbür gün öğleden sonra saat 2 buçukta avukatla görüşme ekle': 'A 2027-01-01 14:30 Avukatla görüşme',
      '3 Ocak pazar günü saat 19.00 maç': 'A 2027-01-03 19:00 Maç',
      'pasaport randevusu 20 Ocak 09.15': 'A 2027-01-20 09:15 Pasaport randevusu',
      'yarın 9.05\'te otobüs kalkıyor': 'A 2026-12-31 09:05 Otobüs kalkıyor',
      'perşembe 14\'te sunum': 'A 2026-12-31 14:00 Sunum',
      'önümüzdeki hafta cuma saat 16.00\'da teslimat': 'A 2027-01-08 16:00 Teslimat',
      'iki saat sonra ilacımı içeceğim': 'A 2026-12-31 01:34 İlacımı içeceğim',
      'kasayı dün teslim ettim': 'N Kasayı dün teslim ettim',
      'yarın sabah namazına kalk 6.30': 'A 2026-12-31 06:30 Sabah namazına kalk',
      'akşam 9\'a kadar ödemeyi gönder': 'A 2026-12-31 21:00 Ödemeyi gönder',
    };
    final h = <String>[];
    c.forEach((k, v) {
      final gs = girdiCoz(k, now);
      final g = gs.first;
      final tur = g.niyet == 1 || (g.niyet == 0 && (g.zaman == null || !g.saatVar))
          ? 'N' : (g.zaman == null || !g.saatVar ? 'S' : 'A');
      final m = tur == 'N' ? trBuyuk(notTemizle(g.ham)) : g.baslik;
      final son = tur == 'A' ? 'A ${f(g.zaman)} $m' : '$tur $m';
      if (gs.length != 1 || son != v) h.add('$k => ${gs.length}x $son (beklenen $v)');
    });
    // ignore: avoid_print
    h.forEach((e) => print('NIYET $e'));
    expect(h.length, 0);
  });
}
