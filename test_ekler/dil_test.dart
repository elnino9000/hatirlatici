import 'package:flutter_test/flutter_test.dart';
import 'package:hatirlatici/main.dart';

String _f(DateTime? d) => d == null
    ? '-'
    : '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _sonuc(List<Girdi> gs) {
  return gs.map((g) {
    String tur;
    if (g.niyet == 1 || (g.zaman == null && g.niyet == 0)) {
      tur = 'NOT';
    } else if (g.zaman == null) {
      tur = 'SAAT-SOR';
    } else {
      tur = 'ALARM';
    }
    final k = katBul(g.ham);
    final t = tutarBul(g.ham);
    return '$tur[${_f(g.zaman)}] "${g.baslik}"'
        '${k != null ? ' kat=${k.ad}' : ''}${t != null ? ' tutar=${tlYaz(t)}' : ''}';
  }).join('  ;;  ');
}

void main() {
  // Perşembe 19 Kasım 2026, 17:00
  final now = DateTime(2026, 11, 19, 17, 0);

  // [cümle, beklenen (boşsa sadece yazdırılır)]
  final cases = <List<String>>[
    // ---- NOT niyeti
    ['ekmek al not ekle', 'NOT[-] "Ekmek al" kat=Alışveriş'],
    ['not ekle ekmek al', 'NOT[-] "Ekmek al" kat=Alışveriş'],
    ['toptancıya borç var not yaz', ''],
    ["Ahmet'e 3200 lira borç kayıt et", ''],
    ["yarın 9'da bankaya git not al", ''],
    ['not al yarın toptancı gelecek', ''],
    ['defterime yaz süt ve ekmek', ''],
    ['kaydet kasa sayımı yapılacak', ''],
    ['bunu not düş fatura ödenecek', ''],
    ['panjurcuyu ara not et', ''],
    ['yarın sabah toptancıyı ara diye not al', ''],
    ['not olarak kaydet 5 bin lira kira öde', ''],
    ['kayıt et elektrik faturası 1.250 TL', ''],
    ['listeye ekle bebek bezi', ''],
    // ---- HATIRLATMA
    ["saat 5'e bunu hatırlat", ''],
    ["yarın saat 9'da bankaya git alarm kur", 'ALARM[11-20 09:00] "Bankaya git"'],
    ['yarın saat 10 a alarm ayarla toptancıyı ara', 'ALARM[11-20 10:00] "Toptancıyı ara" kat=Arama'],
    ['Çerezci 13.00019 TL', 'NOT[-] "Çerezci 13.019 TL" kat=Gider tutar=13.019 ₺'],
    ['Çerezci 13000 19 TL', ''],
    ['Konfetici 23.256 TL', ''],
    ['yarın eve ekmek al', ''],
    ['yarın eve ekmek al hatırlat', ''],
    ["akşam 8'de ilaç içmemi hatırlat", ''],
    ["bana yarın sabah 7'de uyar", ''],
    ["cuma günü saat 14.30'da randevu hatırlat", ''],
    ['20 dakika sonra çamaşırı çıkar hatırlat', ''],
    ['yarın akşam altıda annemi ara alarm kur', ''],
    ['haftaya salı sabah dokuzda toplantı', ''],
    ['öğleden sonra üçte kargo gelecek hatırlatır mısın', ''],
    ['bir saat sonra ocağı kapat diye alarm koy', ''],
    ['saat 21.15 e alarm kur', 'ALARM[11-19 21:15] "Alarm"'],
    ['yarına alarm kur ekmek al', 'ALARM[11-20 09:00] "Ekmek al" kat=Alışveriş'],
    ["gece 12'de ilaç hatırlat", ''],
    ["ayın 25'inde kira ödemesini hatırlat", ''],
    ['pazartesi 8 buçukta servise git', ''],
    ['sabah yedi buçukta uyandır', ''],
    ["hatırlat yarın 9'da panjurcuyu ara", ''],
    ["alarm kur yarın 6'da", ''],
    ['5 dakika sonra alarm kur', ''],
    ['saat beşe alarm kur', ''],
    ['saat on yediye hatırlat toptancı', ''],
    ['yarın öğlen on ikide yemek hatırlat', ''],
    ['pazar günü saat 10 da kahvaltı hazırla hatırlat', ''],
    ["iki gün sonra saat 4'te doktor", 'ALARM[11-21 16:00] "Doktor" kat=Sağlık'],
    ["bu akşam 9'a toptancı hatırlat", ''],
    ['yarın saat dokuz buçuğa alarm kur', 'ALARM[11-20 09:30] "Alarm"'],
    ["bugün 19.30'da maç hatırlat", ''],
    ['21:30 da alarm kur', 'ALARM[11-19 21:30] "Alarm"'],
    ['akşam sekizde alarm kur', ''],
    ['sabah altıda kalkmam için alarm kur', ''],
    ['yarın saat 3 e alarm ayarla', 'ALARM[11-20 15:00] "Alarm"'],
    ['bir saat sonraya alarm kur', 'ALARM[11-19 18:00] "Alarm"'],
    ['yarım saat sonra beni uyar', ''],
    ["perşembe günü 11'de toplantı var hatırlat", ''],
    ["15 Aralık'ta sigorta yenile hatırlat", ''],
    ['hatırlat', ''],
    ['alarm kur', ''],
    ["yarından sonra saat 2'de toplantı hatırlat", 'ALARM[11-21 14:00] "Toplantı" kat=Randevu'],
    ['saat on ikiye çeyrek var alarm kur', ''],
    ['dokuza on kala alarm kur', ''],
    ['öğlene doğru alarm kur', ''],
    ['akşama alarm kur toptancı', ''],
    ['yarın sabah beşte kalkmam lazım alarm kur', ''],
    ['saat 4 gibi hatırlat', ''],
    ['kırk beş dakika sonra hatırlat', ''],
    ['cumaya hatırlat toptancıyı ara', ''],
    ['haftaya cuma saat 3 te ödeme hatırlat', ''],
    ['saat 2 ye alarm kur', ''],
    ['yarın not ekle toptancı gelecek', ''],
    ['sabah 9 da alarm kur', ''],
    ['bu akşam kasa açılışı hatırlat', ''],
    ['çarşamba günü hatırlat doktor randevusu', ''],
    ['alarm ayarla', ''],
    ['bunu hatırlat', ''],
    ['bir saat sonra beni uyandır', ''],
    // ---- çok işli
    ["yarın 9'da bankaya git ve akşam 6'da markete uğra", ''],
    ['süt ve ekmek al', 'NOT[-] "Süt ve ekmek al" kat=Alışveriş'],
    ["yarın sabah 8'de annemi ara, akşam 7'de ilaç al", ''],
    ['ekmek al bir de süt al', ''],
    // ---- "diye" ile bağlı cümle ve "küsur" (ses tanıma virgül koyabilir)
    ['Hava soğuk, ceketini giy diye yarın 21.00 küsüre hatırlatıcı ayarla',
      'ALARM[11-20 21:00] "Hava soğuk ceketini giy"'],
    ['Hava soğuk ceketini giy diye yarın 21.00 küsüre hatırlatıcı ayarla',
      'ALARM[11-20 21:00] "Hava soğuk ceketini giy"'],
    ['Hava soğuk ceketini giy diye yarın 21.00 küsure hatırlatıcı ayarla',
      'ALARM[11-20 21:00] "Hava soğuk ceketini giy"'],
    ['yarın dokuz küsüre ilaç içmemi hatırlat', ''],
    ["süt al, yarın 9'da bankaya git", ''],
    // ---- sade not (saat yok)
    ['toptancı Ahmet 3200 lira borç', 'NOT[-] "Toptancı Ahmet 3200 lira borç" kat=Gider tutar=3.200 ₺'],
    ['beş bin lira kira öde', ''],
    ['iki yüz elli lira fatura', ''],
    ['arabayı servise götür', ''],
    ['yarın toptancı mal getirecek', ''],
    // ---- denetimde bulunan hatalar
    ['2 saat 30 dakika sonra ütüyü kapat', 'ALARM[11-19 19:30] "Ütüyü kapat"'],
    ['bir saat on beş dakika sonra fırını kapat', 'ALARM[11-19 18:15] "Fırını kapat"'],
    ['1,5 saat sonra çamaşırı çıkar', 'ALARM[11-19 18:30] "Çamaşırı çıkar"'],
    ['1.5 saat sonra çamaşırı çıkar', 'ALARM[11-19 18:30] "Çamaşırı çıkar"'],
    ['bir buçuk saat sonra çamaşırı çıkar', 'ALARM[11-19 18:30] "Çamaşırı çıkar"'],
    ['120 dakika sonra fırını kapat', 'ALARM[11-19 19:00] "Fırını kapat"'],
    ['doksan dakika sonra fırını kapat', 'ALARM[11-19 18:30] "Fırını kapat"'],
    ['yarın bir doktora git', 'ALARM[11-20 09:00] "Bir doktora git" kat=Sağlık'],
    ['yarın iki ekmek al', 'ALARM[11-20 09:00] "İki ekmek al" kat=Alışveriş'],
    ['yarın bira al', 'ALARM[11-20 09:00] "Bira al"'],
    ['yarın biri gelecek hatırlat', 'ALARM[11-20 09:00] "Biri gelecek"'],
    ["yarın 3'te kargo gelecek hatırlat", 'ALARM[11-20 15:00] "Kargo gelecek" kat=Kargo'],
    ['gelecek cuma toplantı hatırlat', 'ALARM[11-20 09:00] "Toplantı" kat=Randevu'],
    ['gelecek ay sigorta yenile hatırlat', 'ALARM[12-19 09:00] "Sigorta yenile" kat=Araç'],
    ["4 Ocak 2027 saat 15'te maliye hatırlat", 'ALARM[01-04 15:00] "Maliye"'],
    ["14 Haziran 2027'de saat 4'te Rüzgar'ın diş randevusu", 'ALARM[06-14 16:00] "Rüzgar\'ın diş randevusu" kat=Sağlık'],
    ['yarın 9 toplantı', 'ALARM[11-20 09:00] "Toplantı" kat=Randevu'],
    ['yarın 10 bankaya git', 'ALARM[11-20 10:00] "Bankaya git"'],
    ['akşam 8 ilaç al hatırlat', 'ALARM[11-19 20:00] "İlaç al" kat=Sağlık'],
    ["akşam 12'de kapıyı kilitle hatırlat", 'ALARM[11-20 00:00] "Kapıyı kilitle"'],
    ["yarın gece 12'de ilaç hatırlat", 'ALARM[11-21 00:00] "İlaç" kat=Sağlık'],
    ['gece yarısı ilaç hatırlat', 'ALARM[11-20 00:00] "İlaç" kat=Sağlık'],
    ['bire on var toplantı hatırlat', 'ALARM[11-20 12:50] "Toplantı" kat=Randevu'],
    ["yarın 9'da 5kg un al hatırlat", 'ALARM[11-20 09:00] "5kg un al"'],
    ["yarın 9'da çadırı kur", 'ALARM[11-20 09:00] "Çadırı kur"'],
    ["yarın 9'da çantayı arabaya koy hatırlat", 'ALARM[11-20 09:00] "Çantayı arabaya koy" kat=Araç'],
    ['fatura 1.250,50 TL', 'NOT[-] "Fatura 1.250,50 TL" kat=Gider tutar=1.250,50 ₺'],
    ["haftaya salı 9'da bankaya git ve 11'de markete uğra",
      'ALARM[11-24 09:00] "Bankaya git"  ;;  ALARM[11-24 11:00] "Markete uğra" kat=Alışveriş'],
    ["20 Aralık 9'da bankaya git ve 11'de markete uğra",
      'ALARM[12-20 09:00] "Bankaya git"  ;;  ALARM[12-20 11:00] "Markete uğra" kat=Alışveriş'],
    ['bir ay sonra sigorta yenile hatırlat', 'ALARM[12-19 09:00] "Sigorta yenile" kat=Araç'],
  ];

  test('dil çözümleme', () {
    int hata = 0;
    for (final c in cases) {
      final gs = girdiCoz(c[0], now);
      final r = _sonuc(gs);
      final bek = c[1];
      final ok = bek.isEmpty || r == bek;
      if (!ok) hata++;
      // ignore: avoid_print
      print('${bek.isEmpty ? 'INFO' : (ok ? 'OK  ' : 'FAIL')} | ${c[0]}  =>  $r'
          '${(!ok) ? '   (beklenen: $bek)' : ''}');
    }
    // ignore: avoid_print
    print('TOPLAM_HATA=$hata');
    expect(hata, 0);
  });

  test('konu işareti', () {
    const bek = {
      "Rüzgar'ın diş randevusu": '🦷',
      '2027 rüzgarın diş randevusu': '🦷',
      '2027 maliye': '🧾',
      'Eve ekmek al': '🍞',
      'Ekmeği unutma': '🍞',
      'İlacını iç': '💊',
      'Annemi ara': '📞',
      'Arabanın sigortasını yenile': '🛡️',
      'Araç muayenesi': '🚗',
      'Elektrik faturasını öde': '💡',
      'Kirayı yatır': '🏠',
      'Kiraz al': '🍎',
      'Bira al': '🍺',
      "Ahmet'e 3200 lira": '💰',
      'Çay demle': '🍵',
      'Eşimin doğum günü': '🎂',
      'Kargoyu teslim al': '📦',
      'Uçak bileti': '✈️',
      'Kitabı geri ver': '📚',
      'Toplantıya git': '👥',
      'Cenazeye git': '🕊️',
      'Yüksel\'in tekel masrafı ve elden alınan parayı': '🍷',
      // emin değilse işaret yok
      'Deniz gelecek': '',
      'Altına bak': '',
      'Yüz kişi gelecek': '',
      'Şunu hallet': '',
      'Gülden konuşacak': '',
      'Pasta al 🎉': '',
    };
    bek.forEach((a, b) => expect(emojiBul(a), b, reason: a));
    expect(emojili('Ekmek al'), 'Ekmek al 🍞');
    expect(parseTr("5 Mart 2028'de vize", now).when, DateTime(2028, 3, 5, 9));
    expect(parseTr('5 Mart 2020 vize', now).when, null);
  });

  test('ay sonu ve bozuk girdi', () {
    final p = parseTr('bir ay sonra kira', DateTime(2026, 12, 30, 12, 0));
    expect(p.when, DateTime(2027, 1, 30, 9, 0));
    // adet ya da sözcük saat sanılmamalı: saat yoksa not olur
    for (final c in ['yarın iki ekmek al', 'yarın bira al', 'yarın bir doktora git']) {
      expect(girdiCoz(c, now).first.saatVar, false, reason: c);
    }
    const sayilar = {
      'deneme 120.000 18 TL': 'deneme 120.018 TL',
      'deneme 120000 18 TL': 'deneme 120.018 TL',
      'deneme 120 bin 18 TL': 'deneme 120.018 TL',
      'deneme 120.00018 TL': 'deneme 120.018 TL',
      'deneme 120.000 18': 'deneme 120.018',
      '3.000 200 50 lira borç': '3.250 lira borç',
      '2 milyon 500 bin TL': '2.500.000 TL',
      'Ahmet 5000 200 TL Mehmet 7.000 30 TL': 'Ahmet 5.200 TL Mehmet 7.030 TL',
      // dokunulmaması gerekenler
      'deneme 120.018 TL': 'deneme 120.018 TL',
      '5 bin lira kira': '5 bin lira kira',
      '1000 5 kilo un': '1000 5 kilo un',
      'masa 5 200 TL': 'masa 5 200 TL',
      '1250 50 TL': '1250 50 TL',
      '0532 100 20 30': '0532 100 20 30',
      "yarın saat 9 30'da": "yarın saat 9 30'da",
      'fatura 1.250,50 TL': 'fatura 1.250,50 TL',
    };
    sayilar.forEach((a, b) => expect(sayiDuzelt(a), b, reason: a));
    expect(girdiCoz(' , ', now).length, 1);
    expect(notTemizle('Not defteri al'), 'Not defteri al');
  });
}
