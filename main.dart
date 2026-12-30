import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:alarm/alarm.dart' as alm;
import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// ---------------------------------------------------------------- sabitler

const kChOnce = 'hatirlatici_onceden_v1';
const kPaket = 'com.hatirlatici.hatirlatici';

final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();
final ValueNotifier<int> yenileSinyali = ValueNotifier<int>(0);

const kArka = Color(0xFF0B0C10);
const kYuzey = Color(0xFF15171D);
const kYuzey2 = Color(0xFF1E2129);
const kMor = Color(0xFF7C6CFF);
const kMavi = Color(0xFF5B9DFF);
const kYesil = Color(0xFF3DDC97);
const kSari = Color(0xFFFFB84D);
const kKirmizi = Color(0xFFFF5C6C);
const kGri = Color(0xFF707584);
const kSoluk = Color(0xFFA3A8B8);
const kGradyan = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kMor, Color(0xFF5B8CFF)],
);
const _ayTam = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık'
];
const _gunKisa = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
const _gunTam = [
  'Pazartesi',
  'Salı',
  'Çarşamba',
  'Perşembe',
  'Cuma',
  'Cumartesi',
  'Pazar'
];
const _ayKisa = [
  'Oca',
  'Şub',
  'Mar',
  'Nis',
  'May',
  'Haz',
  'Tem',
  'Ağu',
  'Eyl',
  'Eki',
  'Kas',
  'Ara'
];

// ---------------------------------------------------------------- model

class Hat {
  int id;
  String title;
  int whenMs;
  bool done;
  bool early;
  Hat({
    required this.id,
    required this.title,
    required this.whenMs,
    this.done = false,
    this.early = false,
  });

  DateTime get when => DateTime.fromMillisecondsSinceEpoch(whenMs);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'whenMs': whenMs,
        'done': done,
        'early': early,
      };

  factory Hat.fromJson(Map<String, dynamic> j) => Hat(
        id: (j['id'] as num).toInt(),
        title: j['title'] as String,
        whenMs: (j['whenMs'] as num).toInt(),
        done: (j['done'] as bool?) ?? false,
        early: (j['early'] as bool?) ?? false,
      );
}

/// Kayıtları tek tek çözer: bozuk bir kayıt diğerlerini götürmez.
/// Atlanan bir şey varsa ham metin ayrı bir anahtarda saklanır.
Future<List<T>> listeCoz<T>(SharedPreferences p, String anahtar, String raw,
    T Function(Map<String, dynamic>) coz) async {
  final sonuc = <T>[];
  bool bozuk = false;
  try {
    for (final e in jsonDecode(raw) as List) {
      try {
        sonuc.add(coz(Map<String, dynamic>.from(e as Map)));
      } catch (_) {
        bozuk = true;
      }
    }
  } catch (_) {
    bozuk = true;
  }
  if (bozuk && p.getString('${anahtar}_bozuk') != raw) {
    await p.setString('${anahtar}_bozuk', raw);
  }
  return sonuc;
}

class Store {
  static const _k = 'hatirlaticilar_v1';
  static const _kc = 'sayac_v1';

  static Future<List<Hat>> load() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final raw = p.getString(_k);
    if (raw == null) return [];
    return listeCoz(p, _k, raw, Hat.fromJson);
  }

  static Future<void> save(List<Hat> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode(l.map((e) => e.toJson()).toList()));
  }

  /// Yedekten gelen kayıtların numaraları çakışmasın diye sayacı yükseltir
  static Future<void> sayacEnAz(int n) async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    if ((p.getInt(_kc) ?? 0) < n) await p.setInt(_kc, n);
  }

  static Future<int> nextId() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final n = (p.getInt(_kc) ?? 0) + 1;
    await p.setInt(_kc, n);
    return n;
  }
}

class _NotSonuc {
  final String text;
  final bool pin;
  _NotSonuc(this.text, this.pin);
}

class Not {
  int id;
  String text;
  int createdMs;
  bool done;
  int doneMs;
  bool pin;
  Not({
    required this.id,
    required this.text,
    required this.createdMs,
    this.done = false,
    this.doneMs = 0,
    this.pin = false,
  });

  DateTime get created => DateTime.fromMillisecondsSinceEpoch(createdMs);

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'createdMs': createdMs,
        'done': done,
        'doneMs': doneMs,
        'pin': pin,
        'emoji': emojiBul(text), // widget okur
      };

  factory Not.fromJson(Map<String, dynamic> j) => Not(
        id: (j['id'] as num).toInt(),
        text: j['text'] as String,
        createdMs: (j['createdMs'] as num).toInt(),
        done: (j['done'] as bool?) ?? false,
        doneMs: ((j['doneMs'] as num?) ?? 0).toInt(),
        pin: (j['pin'] as bool?) ?? false,
      );
}

class NotStore {
  static const _k = 'notlar_v1';
  static const _sakla = Duration(days: 7);

  static Future<List<Not>> load() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final raw = p.getString(_k);
    if (raw == null) return [];
    final simdi = DateTime.now().millisecondsSinceEpoch;
    final l = await listeCoz(p, _k, raw, Not.fromJson);
    return l
        .where((n) => !n.done || simdi - n.doneMs < _sakla.inMilliseconds)
        .toList();
  }

  static Future<void> save(List<Not> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode(l.map((e) => e.toJson()).toList()));
    try {
      await const MethodChannel('hatirlatici/hizli').invokeMethod('widgetYenile');
    } catch (_) {}
  }
}

// ---------------------------------------------------------------- yedek

class _Yedek {
  final List<Hat> hat;
  final List<Not> not;
  _Yedek(this.hat, this.not);
}

String yedekMetni(List<Hat> h, List<Not> n) =>
    const JsonEncoder.withIndent(' ').convert({
      'app': 'hatirlatici',
      'v': 1,
      'hatirlaticilar': h.map((e) => e.toJson()).toList(),
      'notlar': n.map((e) => e.toJson()).toList(),
    });

_Yedek? yedekCoz(String metin) {
  try {
    final a = metin.indexOf('{');
    final b = metin.lastIndexOf('}');
    if (a < 0 || b <= a) return null;
    final m = jsonDecode(metin.substring(a, b + 1)) as Map;
    if (m['app'] != 'hatirlatici') return null;
    final h = (m['hatirlaticilar'] as List)
        .map((e) => Hat.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final n = (m['notlar'] as List)
        .map((e) => Not.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return _Yedek(h, n);
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------- yardımcılar

String hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

int gunFarki(DateTime a, DateTime now) =>
    DateTime.utc(a.year, a.month, a.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;

String gunEtiketi(DateTime d, DateTime now) {
  final f = gunFarki(d, now);
  if (f == 0) return 'Bugün';
  if (f == 1) return 'Yarın';
  if (f == -1) return 'Dün';
  if (f > 1 && f < 7) return _gunTam[d.weekday - 1];
  return '${d.day} ${_ayKisa[d.month - 1]} ${_gunKisa[d.weekday - 1]}';
}

String zamanYazisi(DateTime d, DateTime now) =>
    '${gunEtiketi(d, now)} ${hhmm(d)}';

DateTime gunEkle(DateTime d, int k) => DateTime(d.year, d.month, d.day + k);

// ---------------------------------------------------------------- Türkçe cümle çözümleme

class Parsed {
  final String title;
  final DateTime? when;
  final bool saatVar; // false: yalnızca gün söylendi, saat varsayıldı
  final bool kesin; // saat açıkça söylendi ("13.00", "2 saat sonra")
  Parsed(this.title, this.when, [this.saatVar = true, this.kesin = false]);
}

String trLower(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    if (c == 'İ') {
      b.write('i');
    } else if (c == 'I') {
      b.write('ı');
    } else {
      b.write(c.toLowerCase());
    }
  }
  return b.toString();
}

String trBuyuk(String s) {
  if (s.isEmpty) return s;
  final c = s[0];
  String u;
  if (c == 'i') {
    u = 'İ';
  } else if (c == 'ı') {
    u = 'I';
  } else {
    u = c.toUpperCase();
  }
  return u + s.substring(1);
}

const Map<String, int> _birler = {
  'sıfır': 0,
  'bir': 1,
  'iki': 2,
  'üç': 3,
  'dört': 4,
  'dörd': 4,
  'beş': 5,
  'altı': 6,
  'yedi': 7,
  'sekiz': 8,
  'dokuz': 9,
};
const Map<String, int> _onlar = {
  'on': 10,
  'yirmi': 20,
  'otuz': 30,
  'kırk': 40,
  'elli': 50,
  'altmış': 60,
  'yetmiş': 70,
  'seksen': 80,
  'doksan': 90,
};
const List<String> _ekListe = [
  'de', 'da', 'te', 'ta', 'ye', 'ya', 'yi', 'yı', 'yu', 'yü', //
  'e', 'a', 'i', 'ı', 'u', 'ü',
];
const Set<String> _uzunEk = {
  'gibi',
  'civarı',
  'civarında',
  'sularında',
  'suları',
  'sularına',
  'sıralarında',
  'civarına',
  'civarları',
  'için',
  'itibaren'
};
final Set<String> _ekSet = {..._ekListe, ..._uzunEk};
const Set<String> _yerEk = {'de', 'da', 'te', 'ta'};
const List<MapEntry<String, int>> _gunler = [
  MapEntry('pazartesi', 1),
  MapEntry('salı', 2),
  MapEntry('çarşamba', 3),
  MapEntry('perşembe', 4),
  MapEntry('cumartesi', 6),
  MapEntry('cuma', 5),
  MapEntry('pazar', 7),
];
const Set<String> _gunEkleri = {
  '',
  'ya',
  'ye',
  'a',
  'e',
  'yı',
  'yi',
  'ı',
  'i',
  'da',
  'de',
  'dan',
  'den',
  'nın',
  'nin',
  'günü'
};
const List<MapEntry<String, int>> _aylar = [
  MapEntry('ocak', 1),
  MapEntry('şubat', 2),
  MapEntry('mart', 3),
  MapEntry('nisan', 4),
  MapEntry('mayıs', 5),
  MapEntry('haziran', 6),
  MapEntry('temmuz', 7),
  MapEntry('ağustos', 8),
  MapEntry('eylül', 9),
  MapEntry('ekim', 10),
  MapEntry('kasım', 11),
  MapEntry('aralık', 12),
];
const Set<String> _dolgu = {
  'doğru',
  'bunu',
  'şunu',
  'onu',
  'bunları',
  'şunları',
  'onları',
  'mısın',
  'misin',
  'musun',
  'müsün',
  'mısınız',
  'rica',
  'ederim',
  'eder',
  'olsun',
  'çalsın',
  'alarmı',
  'alarmını',
  'bana',
  'bize',
  'beni',
  'lütfen',
  'hatırlat',
  'hatırlatır',
  'hatırlatsana',
  'hatırlatıcı',
  'hatırlatma',
  'hatırla',
  'unutma',
  'diye',
  // "21.00 küsur", "dokuz küsüre", "9 küsurda" -> saatin yaklaşık söylenişi
  'küsur',
  'küsure',
  'küsüre',
  'küsuru',
  'küsurda',
  'küsurlarda',
  'küsurunda',
  'küsüratında',
  'alarm',
  'uyar',
  'uyarı',
};
// Yalnızca alarm kurma komutunda gereksiz olan fiiller ("çadırı kur" kalır)
const Set<String> _komutFiil = {'kur', 'kurar', 'ayarla', 'ayarlar'};
const Set<String> _koyFiil = {'koy', 'koyar'};
const Set<String> _belirtme = {'i', 'ı', 'u', 'ü', 'yi', 'yı', 'yu', 'yü'};
const Set<String> _sayiDegil = {
  'bin',
  'milyon',
  'yüz',
  'tane',
  'adet',
  'kilo',
  'kg',
  'lira',
  'tl',
  'gün',
  'hafta',
  'ay',
  'dakika',
  'dk',
  'saat',
  'kişi',
  'metre',
  'litre',
  'paket',
  'kutu',
  'yıl',
  'sene'
};
const Map<String, String> _bolumler = {
  'sabah': 'sabah',
  'sabahı': 'sabah',
  'sabahına': 'sabah',
  'sabaha': 'sabah',
  'sabahki': 'sabah',
  'öğleni': 'ogle',
  'öğleye': 'ogle',
  'gecesi': 'gece',
  'gecesine': 'gece',
  'akşama': 'aksam',
  'akşamı': 'aksam',
  'akşamına': 'aksam',
  'akşamki': 'aksam',
  'sabahleyin': 'sabah',
  'öğle': 'ogle',
  'öğlen': 'ogle',
  'öğleyin': 'ogle',
  'öğlene': 'ogle',
  'geceye': 'gece',
  'akşam': 'aksam',
  'akşamleyin': 'aksam',
  'akşamüstü': 'aksam',
  'gece': 'gece',
  'geceleyin': 'gece',
};
const Set<String> _zamanBirim = {'dakika', 'dk', 'saat', 'gün', 'hafta', 'ay'};
const Set<String> _sonraSozu = {
  'sonra',
  'içinde',
  'sonrasına',
  'sonraya',
  'sonrasında',
};
const Set<String> _ayGunEki = {'inde', 'ında', 'unda', 'ünde', 'sinde', 'sında'};
final RegExp _saatDk = RegExp(r'^(\d{1,2})[:.](\d{2})$');
final RegExp _sayiRe = RegExp(r'^\d{1,2}$');
final RegExp _rakamEk =
    RegExp(r'^(\d{1,2}(?:[:.]\d{2})?)([a-zA-ZçğıöşüÇĞİÖŞÜ]+)$');

class _Kok {
  final int v;
  final bool sx;
  final String ek;
  _Kok(this.v, this.sx, [this.ek = '']);
}

class _Say {
  final int v;
  final int c;
  final bool sx;
  final bool kelime;
  final String ek;
  _Say(this.v, this.c, this.sx, this.kelime, [this.ek = '']);
}

_Kok? _kokCoz(String t) {
  if (t == 'bira') return null; // "bir" + "a" değil, içecek
  if (_birler.containsKey(t)) return _Kok(_birler[t]!, false);
  if (_onlar.containsKey(t)) return _Kok(_onlar[t]!, false);
  for (final sf in _ekListe) {
    if (t.length > sf.length && t.endsWith(sf)) {
      final b = t.substring(0, t.length - sf.length);
      if (_birler.containsKey(b)) return _Kok(_birler[b]!, true, sf);
      if (_onlar.containsKey(b)) return _Kok(_onlar[b]!, true, sf);
    }
  }
  return null;
}

_Say? _sayiOku(List<String> w, int i, List<bool> used) {
  final n = w.length;
  if (i >= n || used[i]) return null;
  final t = w[i];
  if (_sayiRe.hasMatch(t)) return _Say(int.parse(t), 1, false, false);
  final r = _kokCoz(t);
  if (r == null) return null;
  if (r.v >= 10 && r.v % 10 == 0 && !r.sx && i + 1 < n && !used[i + 1]) {
    final r2 = _kokCoz(w[i + 1]);
    if (r2 != null && r2.v >= 1 && r2.v <= 9) {
      return _Say(r.v + r2.v, 2, r2.sx, true, r2.ek);
    }
  }
  return _Say(r.v, 1, r.sx, true, r.ek);
}

// "yarın 9 toplantı" saattir, "yarın 2 ekmek al" adettir. Sayıdan sonraki söz
// etkinlik ya da yönelme/belirtme ekli bir ad ise ("bankaya") sayı saattir.
final RegExp _etkinlik = RegExp(
    r'^(randevu|toplantı|görüşme|buluş|mülakat|sınav|konser|düğün|nişan|davet|maç|doktor|kahvaltı|ders|kurs|spor|uçuş|uçak|otobüs|mesai|cenaze|mevlit|nikah)');
final RegExp _ekliAd = RegExp(
    r'^.{3,}(ya|ye|yı|yi|yu|yü|na|ne|nı|ni|te|ta|den|dan|ten|tan)$');

bool _bolumeUygun(String? bolum, int v) {
  if (v > 12) return true;
  switch (bolum) {
    case 'sabah':
      return v >= 5 && v <= 11;
    case 'ogle':
      return v >= 11 || v <= 3;
    case 'ogleden':
      return v <= 6;
    case 'aksam':
      return v >= 5;
    case 'gece':
      return v >= 9 || v <= 4;
    case 'sabaha':
      return v >= 3 && v <= 6;
  }
  return false;
}

final RegExp _bolumluAd = RegExp(
    r'^(?:kahvaltı|yemeğ|lamba|namaz|krem|kıyafet|gazete|nöbet|vardiya|program|ezan|spor|haber|okul|mesai|kulüb|elbise|uyku|ilac|çay|gezme|gezi|ders|toplantı|servis|sefer|uçağ)(?:s?[ıiuü]|leri|ları)(?:n[ıiuüea]|n[dt][ae]n?)?$');

bool _sonSaatYok = false;
bool _sonKesin = false;

// Konuşma tanıma çıktısındaki yazım farklarını düzeltir:
// "10 a", "21.15 e", "21:30 da" -> "10'a" ...; "buçuğa" -> "buçuk"
String _trNormalize(String raw) {
  var t = raw.replaceAll('’', "'");
  t = t.replaceAllMapped(
      RegExp(r'(\d{1,2}(?:[.:]\d{2})?)\s+(de|da|te|ta|den|dan|e|a|ye|ya)(?=\s|$|[,.;])'),
      (m) => "${m[1]}'${m[2]}");
  // "9 ile 10 arası", "9-10 arasında": başlangıç saati
  t = t.replaceAllMapped(
      RegExp(r"(\d{1,2}(?:[.:]\d{2})?)(?:'?[a-zçğıöşü]{1,3})?\s*(?:ile|ila|ve|-|–)\s*\d{1,2}(?:[.:]\d{2})?(?:'?[a-zçğıöşü]{1,3})?\s+aras[ıi](?:nda)?(?![a-zçğıöşü])"),
      (m) => "${m[1]}'de");
  // "1,5 saat" / "1.5 saat" -> "1 buçuk saat"
  t = t.replaceAllMapped(RegExp(r'(?<![\d.,])(\d{1,2})[.,]5\s+(?=(?:saat|gün|hafta|ay)\s)'),
      (m) => '${m[1]} buçuk ');
  t = t.replaceAllMapped(RegExp(r'[Bb]uçuğ[a-zçğıöşü]*'), (m) => 'buçuk');
  return t;
}

Parsed parseTr(String raw, DateTime now, {bool komut = false}) {
  _sonSaatYok = false;
  _sonKesin = false;
  final p = _parseTrIc(_trNormalize(raw), now, komut);
  return Parsed(p.title, p.when, !_sonSaatYok, _sonKesin);
}

Parsed _parseTrIc(String raw, DateTime now, bool komut) {
  final temiz = raw.replaceAll('’', "'").replaceAll(RegExp(r',(?!\d)|(?<!\d),'), ' ');
  final orig = <String>[];
  final glue = <bool>[];
  final bag = <String>[]; // önceki parçayla arasındaki işaret
  for (final p0 in temiz.split(RegExp(r'\s+'))) {
    // cümle sonu noktalaması sözcüğe yapışmasın: "cuma." -> "cuma"
    final p = p0.replaceAll(RegExp(r'^["“”(]+|[.!?;:"“”)]+$'), '');
    if (p.isEmpty) continue;
    final parts = p.split("'");
    for (int k = 0; k < parts.length; k++) {
      final q = parts[k];
      if (q.isEmpty) continue;
      final m = k == 0 ? _rakamEk.firstMatch(q) : null;
      if (m != null) {
        orig.add(m.group(1)!);
        glue.add(false);
        bag.add('');
        orig.add(m.group(2)!);
        glue.add(true);
        bag.add('');
      } else {
        orig.add(q);
        glue.add(k > 0);
        bag.add("'");
      }
    }
  }
  final w = orig.map(trLower).toList();
  final n = w.length;
  final used = List<bool>.filled(n, false);
  String nx(int i, [int k = 1]) => (i + k < n && !used[i + k]) ? w[i + k] : '';
  String pv(int i) => (i > 0 && !used[i - 1]) ? w[i - 1] : '';

  int? relMin;
  int? relDays;
  int? relMonths;
  int? dayD;
  int? dayM;
  int? yil;
  int? dayoff;
  int? wday;
  bool haftaya = false;
  bool haftaSonu = false;
  int? ayKay; // "gelecek ayın 5'inde"
  int? haftaKay; // "2 hafta sonra salı"
  bool gelecek = false;
  bool aySonu = false;
  String? period;
  int? hour;
  int minute = 0;
  bool kalaVar = false;
  String? bolumAday;

  // 0) rakamla tarih: 05.01.2027, 5/1/2027, 5/1
  for (int i = 0; i < n; i++) {
    final m = RegExp(r'^(\d{1,2})([./-])(\d{1,2})(?:\2(20\d\d|\d\d))?$').firstMatch(w[i]);
    if (m == null || (m[4] == null && m[2] != '/')) continue;
    final g = int.parse(m[1]!);
    final a = int.parse(m[3]!);
    if (g < 1 || g > 31 || a < 1 || a > 12) continue;
    dayD = g;
    dayM = a;
    if (m[4] != null) yil = m[4]!.length == 2 ? 2000 + int.parse(m[4]!) : int.parse(m[4]!);
    used[i] = true;
    if (i + 1 < n && glue[i + 1]) used[i + 1] = true;
    break;
  }

  // 1) göreli süreler ve "20 Aralık" gibi tarihler
  for (int i = 0; i < n; i++) {
    if (used[i]) continue;
    final t = w[i];
    if (t == 'yarım' && nx(i) == 'saat' && _sonraSozu.contains(nx(i, 2))) {
      relMin = 30;
      used[i] = used[i + 1] = used[i + 2] = true;
      continue;
    }
    if (t == 'çeyrek' && nx(i) == 'saat' && _sonraSozu.contains(nx(i, 2))) {
      relMin = 15;
      used[i] = used[i + 1] = used[i + 2] = true;
      continue;
    }
    if (RegExp(r'^\d{3,4}$').hasMatch(t) &&
        (nx(i) == 'dakika' || nx(i) == 'dk') &&
        _sonraSozu.contains(nx(i, 2))) {
      relMin = int.parse(t);
      used[i] = used[i + 1] = used[i + 2] = true;
      continue;
    }
    final r = _sayiOku(w, i, used);
    if (r != null) {
      int j = i + r.c;
      // "2 saat 30 dakika sonra"
      if (nx(j, 0) == 'saat') {
        final r2 = _sayiOku(w, j + 1, used);
        final k = r2 == null ? n : j + 1 + r2.c;
        if (r2 != null &&
            (nx(k, 0) == 'dakika' || nx(k, 0) == 'dk') &&
            _sonraSozu.contains(nx(k))) {
          relMin = r.v * 60 + r2.v;
          for (int q = i; q <= k + 1; q++) {
            used[q] = true;
          }
          continue;
        }
      }
      bool half = false;
      if (j + 1 < n &&
          !used[j] &&
          w[j] == 'buçuk' &&
          (w[j + 1] == 'saat' ||
              w[j + 1] == 'gün' ||
              w[j + 1] == 'hafta' ||
              w[j + 1] == 'ay')) {
        half = true;
        j++;
      }
      if (j + 1 < n && _zamanBirim.contains(w[j]) && _sonraSozu.contains(w[j + 1])) {
        final u = w[j];
        final val = r.v + (half ? 0.5 : 0.0);
        if (u == 'dakika' || u == 'dk') {
          relMin = val.toInt();
        } else if (u == 'saat') {
          relMin = (val * 60).toInt();
        } else if (u == 'gün') {
          relDays = val.toInt();
        } else if (u == 'hafta') {
          relDays = (val * 7).toInt();
          if (!half) haftaKay = r.v;
        } else {
          relMonths = val.toInt();
        }
        for (int k = i; k <= j + 1; k++) {
          used[k] = true;
        }
        continue;
      }
      if (r.v >= 1 && r.v <= 31 && j < n && !used[j]) {
        for (final a in _aylar) {
          if (w[j].startsWith(a.key)) {
            dayD = r.v;
            dayM = a.value;
            for (int k = i; k <= j; k++) {
              used[k] = true;
            }
            if (j + 1 < n && _ekSet.contains(w[j + 1]) && glue[j + 1]) {
              used[j + 1] = true;
            }
            // "4 Ocak 2027'de": yıl başlığa değil tarihe ait
            for (int k = j + 1; k < n && k <= j + 2; k++) {
              if (used[k] || !RegExp(r'^20\d\d$').hasMatch(w[k])) continue;
              if (k == j + 2 && !used[j + 1]) break;
              if (k + 1 < n && w[k + 1] != 'saat' && _sayiDegil.contains(w[k + 1])) {
                break;
              } // "2050 lira"
              yil = int.parse(w[k]);
              used[k] = true;
              if (k + 1 < n && glue[k + 1]) used[k + 1] = true;
              break;
            }
            break;
          }
        }
      }
    }
  }

  for (int i = 0; i + 1 < n; i++) {
    if (!used[i] && (w[i] == 'gelecek' || w[i] == 'önümüzdeki') && w[i + 1] == 'ayın') {
      ayKay = 1;
      used[i] = true;
    }
  }

  // "ayın on beşinde", "ayın beşi"
  for (int i = 0; i + 1 < n; i++) {
    if (dayD != null || used[i] || w[i] != 'ayın') continue;
    var toplam = 0;
    var j = i + 1;
    if (_onlar.containsKey(w[j]) && j + 1 < n) {
      toplam = _onlar[w[j]]!;
      j++;
    }
    for (final ek in const ['inde', 'ında', 'unda', 'ünde', 'sinde', 'sında', 'i', 'ı', 'u', 'ü', 'si', 'sı']) {
      if (!w[j].endsWith(ek)) continue;
      final k = w[j].substring(0, w[j].length - ek.length);
      final v = _birler[k] ?? (toplam == 0 ? _onlar[k] : null);
      if (v == null || toplam + v < 1 || toplam + v > 31) continue;
      dayD = toplam + v;
      for (int q = i; q <= j; q++) {
        used[q] = true;
      }
      break;
    }
  }

  // 2) ayın günü: "ayın 25'inde", "25'inde", "ayın sonunda"
  for (int i = 0; i < n; i++) {
    if (used[i] || dayD != null) continue;
    final t = w[i];
    if ((t == 'ayın' || t == 'ay') && (nx(i) == 'sonu' || nx(i) == 'sonunda')) {
      aySonu = true;
      used[i] = used[i + 1] = true;
      continue;
    }
    if (t == 'ayın') {
      final r = _sayiOku(w, i + 1, used);
      if (r != null && r.v >= 1 && r.v <= 31) {
        dayD = r.v;
        used[i] = true;
        for (int k = i + 1; k <= i + r.c; k++) {
          used[k] = true;
        }
        final e = i + 1 + r.c;
        if (e < n && glue[e]) used[e] = true;
        if (e < n && w[e] == 'günü') used[e] = true;
        continue;
      }
    }
    if (_sayiRe.hasMatch(t) &&
        _ayGunEki.contains(nx(i)) &&
        int.parse(t) >= 1 &&
        int.parse(t) <= 31) {
      dayD = int.parse(t);
      used[i] = used[i + 1] = true;
    }
  }

  // 3) gün ve günün bölümü sözcükleri
  for (int i = 0; i < n; i++) {
    if (used[i]) continue;
    final t = w[i];
    if ((t == 'hafta' || t == 'haftasonu') &&
        (t == 'haftasonu' || const {'sonu', 'sonuna', 'sonunda'}.contains(nx(i)))) {
      haftaSonu = true;
      used[i] = true;
      if (t == 'hafta') used[i + 1] = true;
    } else if (t == 'yarından' && nx(i) == 'sonraki' && nx(i, 2) == 'gün') {
      dayoff = 2;
      used[i] = used[i + 1] = used[i + 2] = true;
    } else if (t == 'bugün' || t == 'bugun' || t == 'bugünkü' || t == 'bugüne') {
      dayoff = 0;
      used[i] = true;
    } else if (t == 'yarından' && nx(i) == 'sonra') {
      dayoff = 2;
      used[i] = used[i + 1] = true;
    } else if (t == 'yarın' || t == 'yarına' || t == 'yarınki') {
      dayoff = 1;
      used[i] = true;
    } else if ((t == 'öbür' || t == 'öbürsü' || t == 'öteki') && (nx(i) == 'gün' || nx(i) == 'güne')) {
      dayoff = 2;
      used[i] = used[i + 1] = true;
    } else if (t == 'ertesi' && nx(i) == 'gün') {
      dayoff = 1;
      used[i] = used[i + 1] = true;
    } else if (t == 'haftaya') {
      haftaya = true;
      used[i] = true;
    } else if ((t == 'gelecek' || t == 'önümüzdeki') && nx(i) == 'hafta') {
      haftaya = true;
      used[i] = used[i + 1] = true;
    } else if ((t == 'gelecek' || t == 'önümüzdeki') && nx(i) == 'ay') {
      relMonths = 1;
      used[i] = used[i + 1] = true;
    } else if (t == 'önümüzdeki' ||
        (t == 'gelecek' && _gunler.any((g) => nx(i).startsWith(g.key)))) {
      // tek başına "gelecek" fiildir: "kargo gelecek"
      gelecek = true;
      used[i] = true;
    } else if (t == 'bu' &&
        (_bolumler.containsKey(nx(i)) ||
            nx(i) == 'hafta' ||
            _gunler.any((g) => nx(i).startsWith(g.key)))) {
      if (_bolumler.containsKey(nx(i))) dayoff = 0;
      if (nx(i) == 'hafta' && !nx(i, 2).startsWith('sonu')) used[i + 1] = true;
      used[i] = true;
    } else if (t == 'öğleden' && nx(i) == 'sonra') {
      period = 'ogleden';
      used[i] = used[i + 1] = true;
    } else if (t == 'öğleden' && nx(i) == 'önce') {
      period = 'sabah';
      used[i] = used[i + 1] = true;
    } else if (t == 'sabaha' && nx(i) == 'karşı') {
      period = 'sabaha';
      used[i] = used[i + 1] = true;
    } else if (hour == null &&
        (t == 'yarımda' ||
            t == 'yarıma' ||
            (t == 'yarım' && i > 0 && (w[i - 1] == 'saat' || w[i - 1].startsWith('öğle'))))) {
      hour = 12;
      minute = 30;
      used[i] = true;
      if (i > 0 && w[i - 1] == 'saat') used[i - 1] = true;
    } else if (t == 'yılbaşı' &&
        const {'gecesi', 'akşamı', 'günü'}.contains(nx(i))) {
      dayD = nx(i) == 'günü' ? 1 : 31;
      dayM = nx(i) == 'günü' ? 1 : 12;
      used[i] = true;
      if (nx(i) == 'günü') used[i + 1] = true;
    } else if (_bolumler.containsKey(t) && _bolumluAd.hasMatch(nx(i))) {
      // "akşam yemeği", "gece lambası": zaman değil, adın parçası.
      // Yanında saat varsa yine ipucudur: "akşam yemeği saat 8'de" -> 20:00
      bolumAday ??= _bolumler[t];
    } else if (t == 'gece' &&
        const {'yarısı', 'yarısında', 'yarısına'}.contains(nx(i))) {
      period = 'gece';
      hour = 12;
      used[i] = used[i + 1] = true;
    } else if (_bolumler.containsKey(t)) {
      period = _bolumler[t];
      used[i] = true;
      // "akşam üstü", "akşam üzeri", "öğle arası", "sabah saatlerinde"
      if (const {'üstü', 'üzeri', 'arası', 'arasında', 'vakti', 'saatlerinde'}
          .contains(nx(i))) {
        used[i + 1] = true;
      }
    } else if (t.startsWith('akşam') && t.length <= 8) {
      period = 'aksam';
      used[i] = true;
    } else {
      for (final g in _gunler) {
        if (t.startsWith(g.key) &&
            _gunEkleri.contains(t.substring(g.key.length)) &&
            !(g.key == 'pazar' && t != 'pazar' && t != 'pazarı')) {
          wday = g.value;
          used[i] = true;
          if (const {'günü', 'gün', 'gününe', 'gününde'}.contains(nx(i))) {
            used[i + 1] = true;
          }
          break;
        }
      }
    }
  }

  // 4) saat
  for (int i = 0; i < n; i++) {
    if (hour != null) break;
    if (used[i]) continue;
    final t = w[i];
    final m = _saatDk.firstMatch(t);
    int hh;
    int mm = 0;
    int c = 1;
    bool sx = false;
    bool kelime = false;
    final saatMi = m != null && int.parse(m.group(1)!) < 24 && int.parse(m.group(2)!) < 60;
    if (saatMi) {
      // "13.50 lira", "yüzde 10.25", "1.50 kilo" saat değildir
      final sonraki = i + 1 < n ? w[i + 1] : '';
      if ((_sayiDegil.contains(sonraki) && sonraki != 'saat') ||
          sonraki == '₺' || sonraki == 'liralık' || pv(i) == 'yüzde') {
        continue;
      }
      hh = int.parse(m.group(1)!);
      mm = int.parse(m.group(2)!);
    } else {
      final r = _sayiOku(w, i, used);
      if (r == null) continue;
      if (r.v > 24) continue;
      c = r.c;
      sx = r.sx;
      kelime = r.kelime;
      final j0 = i + c;
      final nxt = (j0 < n && !used[j0]) ? w[j0] : '';
      final p = pv(i);
      final pw = i > 0 ? w[i - 1] : '';
      final oncekiKullanildi = i > 0 && used[i - 1];
      bool ctx = p == 'saat' ||
          sx ||
          (_ekSet.contains(nxt) && j0 < n && glue[j0]) ||
          nxt.startsWith('buçuk') ||
          nxt == 'çeyrek';
      // "20 50'de", "yirmi ellide": dakikası ayrı söylenmiş saat
      if (!ctx && nxt.isNotEmpty) {
        final dk = _sayiOku(w, j0, used);
        if (dk != null && dk.v >= 10 && dk.v <= 59) {
          final e = j0 + dk.c;
          ctx = (dk.sx && !_belirtme.contains(dk.ek)) ||
              (e < n && glue[e] && _ekSet.contains(w[e]));
        }
      }
      if (!ctx && oncekiKullanildi && !_sayiDegil.contains(nxt)) {
        final bolumOnce = _bolumler.containsKey(pw) ||
            pw.startsWith('akşam') ||
            (period == 'ogleden' && pw == 'sonra') ||
            (period == 'sabaha' && pw == 'karşı');
        final dk = _sayiOku(w, j0, used);
        if (nxt.isEmpty) {
          ctx = true;
        } else if (r.v == 1 && kelime) {
          ctx = false; // "yarın bir doktora git": saat değil
        } else {
          ctx = _dolgu.contains(nxt) ||
              _uzunEk.contains(nxt) ||
              nxt == 'için' ||
              nxt.startsWith('hatırlat') ||
              (dk != null && dk.v % 5 == 0) ||
              _etkinlik.hasMatch(nxt) ||
              _ekliAd.hasMatch(nxt) ||
              (bolumOnce && _bolumeUygun(period, r.v));
        }
      }
      final gece3 = [for (int k = j0; k < n && k < j0 + 3; k++) w[k]]
          .any((x) => x == 'geçe' || x == 'geçiyor');
      // "biri gelecek", "üçü kaldı": belirtme ekli sayı, "geçe" yoksa saat değil
      if (sx && _belirtme.contains(r.ek) && p != 'saat' && !gece3) ctx = false;
      // "birde" çoğu zaman "bir de" demektir
      if (sx && r.v == 1 && r.ek == 'de' && p != 'saat' && !oncekiKullanildi) {
        ctx = false;
      }
      if (r.v == 10 && kelime && c == 1) {
        final saatOnce = pw == 'saat';
        final bolumOnce = _bolumler.containsKey(pw);
        if (sx && !(saatOnce || bolumOnce)) ctx = false;
        if (!sx &&
            !(saatOnce || bolumOnce || (_ekSet.contains(nxt) && j0 < n && glue[j0]))) {
          ctx = false;
        }
      }
      if (!ctx) continue;
      if (_sayiDegil.contains(nxt) && nxt != 'saat') continue;
      hh = r.v;
      mm = 0;
    }
    int j = i + c;
    used[i] = true;
    for (int k = 1; k < c; k++) {
      used[i + k] = true;
    }
    if (i > 0 && w[i - 1] == 'saat' && !used[i - 1]) used[i - 1] = true;
    while (j < n &&
        !used[j] &&
        ((glue[j] && _ekSet.contains(w[j])) ||
            (_yerEk.contains(w[j]) && _sayiRe.hasMatch(orig[j - 1])))) {
      used[j] = true;
      j++;
    }
    String nxj(int k) => (j + k < n && !used[j + k]) ? w[j + k] : '';
    if (mm == 0) {
      if (nxj(0).startsWith('buçuk')) {
        mm = 30;
        used[j] = true;
        j++;
      } else if (nxj(0) == 'çeyrek' && (nxj(1) == 'var' || nxj(1) == 'kala')) {
        hh = (hh - 1 + 24) % 24;
        kalaVar = true;
        mm = 45;
        used[j] = used[j + 1] = true;
        j += 2;
      } else if (nxj(0) == 'çeyrek' && (nxj(1) == 'geçe' || nxj(1) == 'geçiyor')) {
        mm = 15;
        used[j] = used[j + 1] = true;
        j += 2;
      } else {
        final r2 = _sayiOku(w, j, used);
        if (r2 != null && r2.v >= 0 && r2.v <= 59) {
          // "10 dakika var" = "10 var"
          final dkSoz = j + r2.c + 1 < n &&
              (w[j + r2.c] == 'dakika' || w[j + r2.c] == 'dk') &&
              const {'var', 'kala', 'geçe'}.contains(w[j + r2.c + 1]);
          if (dkSoz) used[j + r2.c] = true;
          final son = j + r2.c + (dkSoz ? 1 : 0);
          final sonraki = son < n ? w[son] : '';
          if (sonraki == 'geçe') {
            mm = r2.v;
            for (int k = j; k <= son; k++) {
              used[k] = true;
            }
            j = son + 1;
          } else if (sonraki == 'var' || sonraki == 'kala') {
            hh = (hh - 1 + 24) % 24;
            kalaVar = true;
            mm = 60 - r2.v;
            for (int k = j; k <= son; k++) {
              used[k] = true;
            }
            j = son + 1;
          } else {
            final saatli = i > 0 && w[i - 1] == 'saat';
            final ikiKelime = !saatMi && kelime && r2.kelime;
            final e = j + r2.c;
            final dkEkli = r2.v >= 10 &&
                ((r2.sx && !_belirtme.contains(r2.ek)) ||
                    (e < n && glue[e] && _ekSet.contains(w[e])));
            if ((saatli || ikiKelime || dkEkli) &&
                (r2.v % 5 == 0 || dkEkli) &&
                !glue[j] &&
                !(j + r2.c < n && _sayiDegil.contains(w[j + r2.c]))) {
              mm = r2.v;
              for (int k = j; k < j + r2.c; k++) {
                used[k] = true;
              }
              j += r2.c;
            }
          }
        }
      }
    }
    while (j < n &&
        !used[j] &&
        _ekSet.contains(w[j]) &&
        (glue[j] || _uzunEk.contains(w[j]))) {
      used[j] = true;
      j++;
    }
    hour = hh;
    minute = mm;
  }
  // "bire on var" gündüz 12:50'dir, 00:50 değil
  if (hour != null) period ??= bolumAday;
  if (kalaVar && hour == 0 && period != 'gece') hour = 12;

  for (int i = 1; i < n; i++) {
    if ((w[i] == 'kadar' || w[i] == 'için' || w[i] == 'olan') &&
        !used[i] &&
        used[i - 1]) {
      used[i] = true;
    }
  }

  // başlık
  final alarmSozu = w.any((x) => x.startsWith('alarm'));
  final words = <String>[];
  bool oncekiKaldi = false;
  for (int i = 0; i < n; i++) {
    final keep = !used[i] &&
        !_dolgu.contains(w[i]) &&
        !((komut || alarmSozu) && _komutFiil.contains(w[i])) &&
        !(alarmSozu && _koyFiil.contains(w[i]));
    if (keep && glue[i]) {
      if (oncekiKaldi && words.isNotEmpty) {
        words[words.length - 1] = '${words.last}${bag[i]}${orig[i]}';
      }
    } else if (keep) {
      words.add(orig[i]);
    }
    oncekiKaldi = keep;
  }
  while (words.length > 1 &&
      (trLower(words[0]) == 'şunu' || trLower(words[0]) == 'şey')) {
    words.removeAt(0);
  }
  if (words.length > 1 && trLower(words.last) == 'için') words.removeLast();
  final title = words.isEmpty ? 'Hatırlatıcı' : trBuyuk(words.join(' '));

  _sonKesin = hour != null || relMin != null;

  // zaman
  final today = DateTime(now.year, now.month, now.day);
  if (relMin != null) {
    final t = now.add(Duration(minutes: relMin));
    return Parsed(title, DateTime(t.year, t.month, t.day, t.hour, t.minute));
  }
  DateTime? date;
  if (relMonths != null) {
    final mo = today.month - 1 + relMonths;
    final y = today.year + mo ~/ 12;
    final m = mo % 12 + 1;
    date = DateTime(y, m, min(today.day, DateTime(y, m + 1, 0).day));
  } else if (relDays != null) {
    date = gunEkle(today, relDays);
    if (haftaKay != null && wday != null) {
      date = gunEkle(today, -(today.weekday - 1) + 7 * haftaKay + wday - 1);
    }
  } else if (dayD != null && dayM != null) {
    final dd = DateTime(yil ?? now.year, dayM, dayD);
    date = dd.month == dayM ? dd : null;
  } else if (dayD != null) {
    int y = today.year;
    int mo = today.month;
    if (ayKay != null) {
      mo += ayKay;
    } else if (dayD < today.day) {
      mo++;
    }
    final dd = DateTime(y, mo, dayD);
    date = dd.day == dayD ? dd : null;
  } else if (aySonu) {
    date = DateTime(today.year, today.month + 1, 0);
  } else if (wday != null) {
    if (haftaya) {
      date = gunEkle(today, -(today.weekday - 1) + 7 + wday - 1);
    } else {
      int d = (wday - today.weekday + 7) % 7;
      if (gelecek && d == 0) d = 7;
      date = gunEkle(today, d);
    }
  } else if (haftaSonu) {
    var d = (6 - today.weekday + 7) % 7;
    if (haftaya) d += today.weekday == 7 ? 0 : 7;
    date = gunEkle(today, d);
  } else if (dayoff != null) {
    date = gunEkle(today, haftaya ? dayoff + 7 : dayoff);
  } else if (haftaya) {
    date = gunEkle(today, 7);
  }

  int hh;
  int mm;
  int gunArti = 0;
  if (hour == null && period == null) {
    if (date == null) return Parsed(title, null);
    _sonSaatYok = true;
    hh = 9;
    mm = 0;
  } else if (hour == null) {
    mm = 0;
    switch (period) {
      case 'sabah':
        hh = 9;
        break;
      case 'ogle':
        hh = 12;
        break;
      case 'ogleden':
        hh = 14;
        break;
      case 'aksam':
        hh = 19;
        break;
      case 'sabaha':
        hh = 6;
        break;
      default:
        hh = 22;
    }
  } else {
    hh = hour;
    mm = minute;
    if (hh == 24 || (hh == 12 && (period == 'aksam' || period == 'gece'))) {
      // gece yarısı: söylenen günün bitişi
      hh = 0;
      gunArti = 1;
    } else if (period == 'aksam' && hh < 12) {
      hh += 12;
    } else if (period == 'gece') {
      if (hh >= 6 && hh < 12) {
        hh += 12;
      }
    } else if (period == 'ogleden' && hh < 12) {
      hh += 12;
    } else if (period == 'ogle' && hh >= 1 && hh <= 6) {
      hh += 12;
    } else if (period == null && hh >= 1 && hh <= 5) {
      // "saat 3'te" -> 15:00 (kimse gece 3'e alarm kurmaz; gece için "gece 3" denir)
      hh += 12;
    }
  }
  if (hh > 23) hh = 23;
  final belirsiz = hour != null && period == null && hh >= 1 && hh <= 11;

  if (date == null) {
    var cand = DateTime(today.year, today.month, today.day, hh, mm);
    if (!cand.isAfter(now) &&
        belirsiz &&
        cand.add(const Duration(hours: 12)).isAfter(now)) {
      cand = cand.add(const Duration(hours: 12));
    }
    if (!cand.isAfter(now)) {
      cand = DateTime(cand.year, cand.month, cand.day + 1, hh, mm);
    }
    return Parsed(title, cand);
  }
  var cand = DateTime(date.year, date.month, date.day + gunArti, hh, mm);
  if (!cand.isAfter(now)) {
    if (gunFarki(date, now) == 0 &&
        belirsiz &&
        wday == null &&
        cand.add(const Duration(hours: 12)).isAfter(now)) {
      cand = cand.add(const Duration(hours: 12));
    } else if (gunFarki(date, now) == 0 && period == 'gece' && hh < 6) {
      cand = DateTime(cand.year, cand.month, cand.day + 1, hh, mm);
    } else if (wday != null && !haftaya && dayD == null) {
      cand = DateTime(cand.year, cand.month, cand.day + 7, hh, mm);
    } else if (dayD != null && dayM == null && ayKay == null) {
      final dd = DateTime(cand.year, cand.month + 1, cand.day, hh, mm);
      if (dd.day != cand.day) return Parsed(title, null);
      cand = dd;
    } else if (dayD != null && yil == null) {
      cand = DateTime(cand.year + 1, cand.month, cand.day, hh, mm);
    } else {
      return Parsed(title, null);
    }
  }
  return Parsed(title, cand);
}

// ---------------------------------------------------------------- bildirimler ve ses

NotificationDetails onceDetails() {
  return const NotificationDetails(
    android: AndroidNotificationDetails(
      kChOnce,
      'Önceden haber',
      channelDescription: 'Bir gün önceden hatırlatma',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );
}

Future<void> initNotifications() async {
  tzdata.initializeTimeZones();
  tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
  const init = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );
  await plugin.initialize(
    init,
    onDidReceiveNotificationResponse: (_) => yenileSinyali.value++,
  );
  final a = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await a?.createNotificationChannel(const AndroidNotificationChannel(
    kChOnce,
    'Önceden haber',
    description: 'Bir gün önceden hatırlatma',
    importance: Importance.high,
  ));
}

Future<void> zamanla(
  int bildirimId,
  int hatId,
  String baslik,
  DateTime when, {
  String? govde,
}) async {
  if (!when.isAfter(DateTime.now())) return;
  final d = tz.TZDateTime.from(when, tz.local);
  final det = onceDetails();
  final body = govde ?? 'Hatırlatma zamanı';
  final payload = '$hatId|$baslik';
  try {
    await plugin.zonedSchedule(
      bildirimId,
      baslik,
      body,
      d,
      det,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  } catch (_) {
    await plugin.zonedSchedule(
      bildirimId,
      baslik,
      body,
      d,
      det,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }
}

alm.AlarmSettings alarmAyari(int id, DateTime when, String baslik) {
  return alm.AlarmSettings(
    id: id,
    dateTime: when,
    assetAudioPath: 'assets/alarm.wav',
    loopAudio: true,
    vibrate: true,
    warningNotificationOnKill: false,
    // Aynı dakikaya kurulan iki hatırlatma birbirini silmesin
    allowSameSecondScheduling: true,
    // Telefon kapalıyken zamanı geçen hatırlatma, açılınca yine çalsın
    androidStaleAfter: const Duration(hours: 12),
    androidFullScreenIntent: true,
    volumeSettings: alm.VolumeSettings.fade(
      volume: 0.9,
      fadeDuration: const Duration(seconds: 3),
      volumeEnforced: false,
    ),
    notificationSettings: alm.NotificationSettings(
      title: emojili(baslik),
      body: 'Hatırlatma zamanı',
      stopButton: 'Durdur',
    ),
  );
}

Future<void> alarmDurdur(int id) async {
  try {
    await alm.Alarm.stop(id);
  } catch (_) {}
}

Future<void> bildirimIptal(int id) async {
  try {
    await plugin.cancel(id);
  } catch (_) {}
}

/// "Bir gün önce" bildiriminin numarası. Alarm numaralarıyla çakışmasın diye
/// ayrı bir aralıkta.
int onceId(int hatId) => 100000000 + hatId;

DateTime onceZamani(DateTime w) => DateTime(w.year, w.month, w.day - 1, 20, 0);

/// Eski sürümlerin çakışabilen bildirimlerini bir kez temizler
Future<void> eskiBildirimleriTemizle() async {
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getBool('bildirim_goc_v2') ?? false) return;
    await plugin.cancelAll();
    await p.setBool('bildirim_goc_v2', true);
  } catch (_) {}
}

Future<void> iptalHat(int id) async {
  await alarmDurdur(id);
  await bildirimIptal(onceId(id));
}

Future<void> kurHat(Hat h) async {
  if (h.done) {
    await iptalHat(h.id);
    return;
  }
  await bildirimIptal(onceId(h.id));
  if (h.when.isAfter(DateTime.now())) {
    await alarmDurdur(h.id);
    await alm.Alarm.set(alarmSettings: alarmAyari(h.id, h.when, h.title));
  }
  if (h.early) {
    final w = h.when;
    await zamanla(onceId(h.id), h.id, 'Yarın: ${h.title}', onceZamani(w),
        govde: 'Yarın saat ${hhmm(w)}');
  }
}

Future<void> hepsiniYenidenKur(List<Hat> l) async {
  for (final h in l) {
    if (!h.done) {
      try {
        await kurHat(h);
      } catch (_) {}
    }
  }
}

// ---------------------------------------------------------------- akıllı çözümleme

class Kat {
  final String ad;
  final IconData ikon;
  final Color renk;
  const Kat(this.ad, this.ikon, this.renk);
}

const kKatGider = Kat('Gider', Icons.payments_outlined, Color(0xFFFFB84D));
const kKatSaglik = Kat('Sağlık', Icons.medication_outlined, Color(0xFF2EE6A6));
const kKatRandevu = Kat('Randevu', Icons.event_outlined, Color(0xFF3D8BFF));
const kKatArac = Kat('Araç', Icons.directions_car_outlined, Color(0xFF8E9BFF));
const kKatKargo = Kat('Kargo', Icons.local_shipping_outlined, Color(0xFFFF8A5C));
const kKatAlisveris =
    Kat('Alışveriş', Icons.shopping_basket_outlined, Color(0xFFFF6FB5));
const kKatArama = Kat('Arama', Icons.call_outlined, Color(0xFF5CD6FF));
const kKatGenel =
    Kat('Not', Icons.sticky_note_2_outlined, Color(0xFF9AA3D6));

final List<MapEntry<Kat, RegExp>> _katKurallari = [
  MapEntry(
      kKatGider,
      RegExp(r'(?<![a-zçğıöşü])(borç|borc|ödeme|öde(?!v)|fatura|kira(?!z)|aidat|taksit|kredi|maaş|gider|havale|eft|iban|tahsilat|senet|cari hesap)')),
  MapEntry(
      kKatSaglik,
      RegExp(r'(?<![a-zçğıöşü])(ilaç|doktor|tahlil|hastane|eczane|diş|aşı|reçete|sağlık)')),
  MapEntry(
      kKatRandevu,
      RegExp(r'(?<![a-zçğıöşü])(randevu|toplantı|görüşme|buluşma|buluş|mülakat|sınav|konser|düğün|nişan|davet|doğum günü|maç)')),
  MapEntry(
      kKatArac,
      RegExp(r'(?<![a-zçğıöşü])(araba|araç|servis|lastik|sigorta|kasko|benzin|muayene)')),
  MapEntry(
      kKatKargo,
      RegExp(r'(?<![a-zçğıöşü])(kargo|paket|teslim|sipariş|koli|gönderi)')),
  MapEntry(
      kKatAlisveris,
      RegExp(r'(?<![a-zçğıöşü])(market|ekmek|süt|yumurta|peynir|alışveriş|bakkal|manav|sebze|meyve|deterjan|bebek bezi|satın al)')),
  MapEntry(
      kKatArama,
      RegExp(r'(?<![a-zçğıöşü])(ara|aray[a-zçğıöşü]*|aram[a-zçğıöşü]*|arar|telefon|whatsapp|mesaj)(?![a-zçğıöşü])')),
];

Kat? katBul(String metin) {
  final t = trLower(metin);
  for (final k in _katKurallari) {
    if (k.value.hasMatch(t)) return k.key;
  }
  if (tutarBul(metin) != null) return kKatGider;
  return null;
}

const Map<String, int> _tBirler = {
  'bir': 1,
  'iki': 2,
  'üç': 3,
  'dört': 4,
  'beş': 5,
  'altı': 6,
  'yedi': 7,
  'sekiz': 8,
  'dokuz': 9,
};
const Map<String, int> _tOnlar = {
  'on': 10,
  'yirmi': 20,
  'otuz': 30,
  'kırk': 40,
  'elli': 50,
  'altmış': 60,
  'yetmiş': 70,
  'seksen': 80,
  'doksan': 90,
};

double? _kelimeTutar(String t) {
  final w = t.split(RegExp(r'\s+'));
  for (int i = 0; i < w.length; i++) {
    int top = 0;
    int cur = 0;
    int j = i;
    bool var_ = false;
    while (j < w.length) {
      final x = w[j];
      if (_tBirler.containsKey(x)) {
        cur += _tBirler[x]!;
      } else if (_tOnlar.containsKey(x)) {
        cur += _tOnlar[x]!;
      } else if (x == 'yüz') {
        cur = (cur == 0 ? 1 : cur) * 100;
      } else if (x == 'bin') {
        top += (cur == 0 ? 1 : cur) * 1000;
        cur = 0;
      } else if (x == 'milyon') {
        top += (cur == 0 ? 1 : cur) * 1000000;
        cur = 0;
      } else {
        break;
      }
      var_ = true;
      j++;
    }
    if (var_ &&
        j < w.length &&
        (w[j] == 'lira' || w[j] == 'tl' || w[j] == 'liralık')) {
      return (top + cur).toDouble();
    }
    if (var_) i = j - 1;
  }
  return null;
}

// Notlar muhasebe değil: toplam/tutar rozetleri kapalı
const bool kNotToplamGoster = false;

double? tutarBul(String metin) {
  final t = trLower(metin).replaceAll('₺', ' tl ');
  final re = RegExp(
      r'(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?\s*(bin|milyon)?\s*(?:tl|lira|liralık)(?![a-zçğıöşü])');
  final m = re.firstMatch(t);
  if (m != null) {
    final tam = m.group(1)!.replaceAll('.', '');
    final kus = m.group(2);
    var v = double.tryParse(kus == null ? tam : '$tam.$kus');
    if (v != null) {
      if (m.group(3) == 'bin') v *= 1000;
      if (m.group(3) == 'milyon') v *= 1000000;
      return v;
    }
  }
  final on = RegExp(r'(?<![a-zçğıöşü])tl\s*(\d{1,3}(?:\.\d{3})+|\d+)').firstMatch(t);
  if (on != null) {
    return double.tryParse(on.group(1)!.replaceAll('.', ''));
  }
  return _kelimeTutar(t);
}

String tlYaz(double v) {
  final tam = v.floor();
  final kurus = ((v - tam) * 100).round();
  final s = tam.toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return kurus == 0 ? '$b ₺' : '$b,${kurus.toString().padLeft(2, '0')} ₺';
}

String notTemizle(String ham) {
  var t = ham.trim();
  t = t.replaceFirst(RegExp(r'^(lütfen|bana)\s+', caseSensitive: false), '');
  t = t.replaceFirst(
      RegExp(r'^not\s*(al|et|düş)?\s*[:,]?\s+(?!defter|kağı)', caseSensitive: false), '');
  t = t.replaceFirst(
      RegExp(r'\s+(diye\s+)?not\s+(al|et|düş)$', caseSensitive: false), '');
  t = t.trim();
  return t.isEmpty ? ham.trim() : t;
}

class Girdi {
  final String ham; // niyet kalıbı temizlenmiş metin
  final String baslik;
  final DateTime? zaman;
  final int niyet; // 0 belirsiz, 1 not, 2 hatırlatma
  final bool saatVar;
  Girdi(this.ham, this.baslik, this.zaman, [this.niyet = 0, this.saatVar = true]);
}

// "not ekle / not yaz / kayıt et / deftere yaz ..." -> NOT
final RegExp _notNiyeti = RegExp(
    r'(?<![a-zçğıöşü])(?:(?:bir\s+)?not\s*(?:olarak\s+)?(?:ekle|ekler\s*misin|ekleyelim|et|edelim|al|alalım|yaz|yazalım|düş|tut|kaydet|yap)|not\s*:|(?:deftere|defterime|notlara|notlarıma|listeye|listeme|not\s+defterine)\s*(?:ekle|yaz|kaydet|not\s*et|not\s*al)|kay[ıi]t\s*(?:et|ekle|yap|al|oluştur)(?:elim)?|kaydet(?:elim|er\s*misin)?|notla|kayda\s+(?:al|geç)|not\s+olarak)(?![a-zçğıöşü])');

// "hatırlat / alarm kur / uyar / haber ver ..." -> HATIRLATMA
final RegExp _hatNiyeti = RegExp(
    r'(?<![a-zçğıöşü])(?:hatırlat[a-zçğıöşü]*(?:\s+(?:kur|ayarla|koy|ekle|oluştur))?|anımsat[a-zçğıöşü]*|(?:bir\s+)?alarm[a-zçğıöşü]*\s+(?:kur|ayarla|koy|ekle|olsun|çal|yap|oluştur|lazım|gerek)[a-zçğıöşü]*|uyandır[a-zçğıöşü]*|(?:takvime|ajandaya)\s+(?:ekle|yaz|kaydet)|bildir(?:im\s+(?:gönder|ver|kur))?|uyarı\s+(?:ver|kur|ekle)|unutma(?:yayım|yalım|mam\s+için|mam\s+lazım)?|aklında\s+olsun|planla|uyar(?!ı)[a-zçğıöşü]*|haber\s+ver[a-zçğıöşü]*|unutturma[a-zçğıöşü]*|çalsın|çalar(?!\s+saat))(?![a-zçğıöşü])');

String _sil(String t, RegExp re) {
  final low = trLower(t);
  String r;
  if (low.length != t.length) {
    r = low.replaceAll(re, ' ');
  } else {
    final b = StringBuffer();
    int son = 0;
    for (final m in re.allMatches(low)) {
      b.write(t.substring(son, m.start));
      b.write(' ');
      son = m.end;
    }
    b.write(t.substring(son));
    r = b.toString();
  }
  r = r.replaceAll(RegExp(r'\s+'), ' ').trim();
  r = r.replaceAll(RegExp(r'^[\s.,;:!?\-]+|[\s.,;:!?\-]+$'), '');
  return r.trim();
}

class Niyet {
  final int tur; // 0 yok, 1 not, 2 hatırlatma
  final String metin;
  Niyet(this.tur, this.metin);
}

bool _sonYazVar = false;
final RegExp _sonYaz = RegExp(
    r'^(.*\S)\s+(?:yaz|ekle|yazar\s+mısın|ekler\s+misin|yazıver|ekleyiver)\s*[.!?]*$');
const Set<String> _yazilanlar = {
  'mektup', 'mesaj', 'rapor', 'yazı', 'cv', 'dilekçe', 'mail', 'kod', 'yorum',
  'adres', 'isim', 'şiir', 'eposta', 'posta', 'hikaye', 'özet', 'cevap',
};

/// Cümle sonundaki "yaz / ekle" komutunu ayırır: "maliyeye gidilecek yaz".
/// Yazmak işin kendisiyse dokunmaz: "Ahmet'e yaz", "masrafı yaz", "rapor yaz".
String _sondakiYaz(String ham, DateTime now) {
  _sonYazVar = false;
  final low = trLower(ham);
  if (low.length != ham.length) return ham;
  final m = _sonYaz.firstMatch(low);
  if (m == null) return ham;
  final on = m[1]!;
  if (_notNiyeti.hasMatch(low) || _hatNiyeti.hasMatch(low)) return ham;
  final oncekiler = on.split(RegExp(r'\s+'));
  final son = oncekiler.last.replaceAll(RegExp(r'[.,!?;:]+$'), '');
  if (_yazilanlar.contains(son)) return ham;
  final eylem = RegExp(r'(acak|ecek|acağız|eceğiz|acağım|eceğim|ması lazım|lazım|gerek|var|yok)$').hasMatch(son) ||
      const {'al', 'git', 'ara', 'öde', 'ver', 'yap', 'gönder', 'getir', 'götür', 'iç', 'say', 'bak', 'sor', 'hazırla', 'yıka', 'topla'}
          .contains(son);
  // Son söz zamanın parçasıysa ("... 13.00'te yaz") yaz komuttur
  final kalan = _kelimeler(parseTr(on, now, komut: true).title);
  final sonSoz = _kelimeler(on);
  final zamanSonda = sonSoz.isEmpty || kalan.isEmpty || kalan.last != sonSoz.last;
  // "doktor randevusu", "yumurta": yalın ad. "masrafı", "Ahmet'e": yazmanın nesnesi
  final yalin = RegExp(r'[aeıiuü]s[ıiuü]$').hasMatch(son) ||
      _konuDizini.any((k) => k.value.any((x) => x.length == 1 && x.first == son));
  if (!eylem && !zamanSonda && !yalin && !RegExp(r'\d').hasMatch(son) &&
      RegExp(r'[aeıiuü]$').hasMatch(son)) {
    return ham;
  }
  _sonYazVar = true;
  return ham.substring(0, on.length);
}

// Olmuş bitmiş iş: "dün 500 lira verdim", "saat 3'te Ahmet geldi" -> not
final RegExp _gecmisFiil = RegExp(
    r"(?<![a-zçğıöşü])(?:gel|git|ver|al|öde|gönder|yap|bırak|kal|ara|getir|götür|iste|çık|bit|söyle|sat|yatır|çek|koy|kapat|aç|iç|ye|konuş|görüş|başla|harca|et|ol|teslim et|havale et)(?:[ıiuü]?n|[ıiuü]l|t)?(?:[dt][ıiuü](?:m|k|n|lar|ler|n[ıiuü]z)?|m[ıiuü]ş(?:t[ıiuü])?(?:lar|ler)?)[.!?]*$");

bool gecmisMi(String metin) {
  final low = trLower(metin.trim());
  if (RegExp(r'(?<![a-zçğıöşü])(dün|evvelsi|geçen (?:hafta|gün|ay|yıl|sene))(?![a-zçğıöşü])')
      .hasMatch(low)) {
    return true;
  }
  // "toplantı yarın 15.30'a alındı": fiil geçmiş ama iş gelecekte
  if (RegExp(r'(?<![a-zçğıöşü])(yarın|öbür|haftaya|gelecek|önümüzdeki|sonra)').hasMatch(low)) {
    return false;
  }
  return _gecmisFiil.hasMatch(low);
}

Niyet niyetBul(String ham, DateTime now) {
  ham = _sondakiYaz(ham.trim(), now);
  final sonYaz = _sonYazVar;
  final low = trLower(ham);
  final not = sonYaz || _notNiyeti.hasMatch(low);
  final hat = _hatNiyeti.hasMatch(low);
  if (not && !hat) {
    return Niyet(1, _notMetni(_sil(ham, _notNiyeti), ham));
  }
  if (hat && !not) {
    final t = _sil(ham, _hatNiyeti);
    return Niyet(2, t.isEmpty ? ham.trim() : t);
  }
  if (not && hat) {
    final t = _sil(_sil(ham, _notNiyeti), _hatNiyeti);
    // hem "not" hem "hatırlat" varsa: saat söylendiyse alarm, yoksa not
    if (parseTr(t, now).when != null) return Niyet(2, t);
    return Niyet(1, _notMetni(t, ham));
  }
  return Niyet(0, ham.trim());
}

String _notMetni(String t, String ham) {
  var r = t.trim();
  r = r.replaceFirst(RegExp(r'^(lütfen|bana|şunu|bunu)\s+', caseSensitive: false), '');
  r = r.replaceFirst(RegExp(r'\s+diye$', caseSensitive: false), '');
  r = r.trim();
  return r.isEmpty ? ham.trim() : r;
}

final RegExp _gunIsareti = RegExp(
    r'(?<![a-zçğıöşü])((?:(?:haftaya|gelecek hafta|önümüzdeki hafta|gelecek|önümüzdeki)\s+)?(?:pazartesi|salı|çarşamba|perşembe|cumartesi|cuma|pazar(?![a-zçğıöşü]))'
    r'|\d{1,2}\s+(?:ocak|şubat|mart|nisan|mayıs|haziran|temmuz|ağustos|eylül|ekim|kasım|aralık)|ayın\s+\d{1,2}|\d{1,2}\s+gün\s+sonra'
    r'|yarından sonra|yarın|bugün|öbür gün|ertesi gün|haftaya)');
final RegExp _ayiranlar =
    RegExp(r'(\s*(?:,(?!\d)|(?<!\d),|;|(?<!\d)[.!?]+(?=\s|$))\s*|\s+(?:ve de|ve|bir de|ayrıca|ardından)\s+)');

// Tek cümlede birden çok iş varsa ayırır:
// "yarın 9'da bankaya git ve akşam 6'da market" -> iki ayrı girdi
// Ses tanıma "on üç bin on dokuz"u "13.00019" veya "13000 19" diye yazabiliyor -> 13.019
final RegExp _sayiDizisi = RegExp(
    r'(?<![\d.,:])((?:\d{1,3}(?:\.\d{3})+|\d+)(?:\s+(?:bin|milyon)(?![a-zçğıöşü]))?'
    r'(?:\s+(?:\d{1,3}(?:\.\d{3})+|\d+)(?:\s+(?:bin|milyon)(?![a-zçğıöşü]))?)+)'
    r'(?=\s*(?:tl(?![a-zçğıöşü])|lira|₺|[.!?]?\s*$))',
    caseSensitive: false);

String _noktali(int v) {
  final s = v.toString();
  final o = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) o.write('.');
    o.write(s[i]);
  }
  return o.toString();
}

// Ses tanıma tek sayıyı parçalı yazabiliyor: "120.000 18 TL" -> "120.018 TL",
// "3.000 200 50 lira" -> "3.250 lira", "120 bin 18 TL" -> "120.018 TL".
// Bir parça, öncekinin sondaki sıfırlarına sığıyorsa aynı sayının devamıdır.
String _parcaliSayi(String t) => t.replaceAllMapped(_sayiDizisi, (m) {
      final ham = m[1]!;
      final parca = <int>[];
      for (final x in RegExp(r'([\d.]+)(?:\s+(bin|milyon))?', caseSensitive: false)
          .allMatches(ham)) {
        final rakam = x[1]!.replaceAll('.', '');
        if (rakam.length > 12 || (rakam.length > 1 && rakam[0] == '0')) return ham;
        final kat = x[2]?.toLowerCase();
        parca.add(int.parse(rakam) *
            (kat == 'bin' ? 1000 : (kat == 'milyon' ? 1000000 : 1)));
      }
      var top = parca.first;
      if (top < 1000) return ham;
      for (final v in parca.skip(1)) {
        var bosluk = 1;
        while (top % (bosluk * 10) == 0) {
          bosluk *= 10;
        }
        if (v == 0 || v >= bosluk) return ham;
        top += v;
      }
      return _noktali(top);
    });

String sayiDuzelt(String t) {
  String bas(int a, int b) {
    final v = a * 1000 + b;
    final s = v.toString();
    final o = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) o.write('.');
      o.write(s[i]);
    }
    return o.toString();
  }

  t = t.replaceAllMapped(RegExp(r'(?<![\d.,])(\d{1,3})\.000(\d{1,3})(?![\d])'),
      (m) => bas(int.parse(m[1]!), int.parse(m[2]!)));
  return _parcaliSayi(t);
}

bool _isVar(String parca, DateTime now) {
  final t = _sil(_sil(_sondakiYaz(parca.trim(), now), _notNiyeti), _hatNiyeti);
  if (t.isEmpty || RegExp(r'^(?:yaz|ekle|not|kaydet)$').hasMatch(trLower(t))) return false;
  return parseTr(t, now, komut: true).title != 'Hatırlatıcı';
}

List<Girdi> girdiCoz(String raw, DateTime now) {
  raw = sayiDuzelt(raw);
  final metin = raw.trim();
  final parcalar = <String>[];
  final ayrac = <String>[];
  int son = 0;
  for (final m in _ayiranlar.allMatches(metin)) {
    parcalar.add(metin.substring(son, m.start));
    ayrac.add(m.group(0)!.trim());
    son = m.end;
  }
  parcalar.add(metin.substring(son));

  final gruplar = <String>[];
  String cur = parcalar.first;
  for (int i = 1; i < parcalar.length; i++) {
    var sg = parcalar[i];
    if (sg.trim().isEmpty) continue;
    final ay = ayrac[i - 1];
    final kendiZamani = parseTr(sg, now).when != null;
    // "Hava soğuk, ceketini giy diye yarın 9'da hatırlat": "diye" öncesi ve
    // zamansız, niyetsiz ön parça tek bir hatırlatma metnidir -> bölme
    final diyeBagli = RegExp(r'(?<![a-zçğıöşü])diye(?![a-zçğıöşü])')
            .hasMatch(trLower(sg)) &&
        parseTr(cur, now).when == null &&
        niyetBul(cur, now).tur == 0;
    // Yalnızca zaman ya da komut olan parça ayrı iş değildir:
    // "Yarın, saat 13.00'te maliyeye git", "ekmek al, yarın 9'da hatırlat"
    final ikisiDeIs = _isVar(cur, now) && _isVar(sg, now);
    // "16.00'da ve 18.00'de ilaç iç", "9'da ilaç iç ve 20.00'de": aynı iş, iki saat
    final a1 = parseTr(cur, now), a2 = parseTr(sg, now);
    if (!ikisiDeIs && a1.kesin && a2.kesin && a1.when != null && a2.when != null &&
        a1.when != a2.when && (_isVar(cur, now) || _isVar(sg, now))) {
      final kaynak = _isVar(cur, now) ? cur : sg;
      final nv = niyetBul(kaynak, now);
      final is_ = parseTr(nv.metin, now, komut: true).title;
      final g = _gunIsareti.firstMatch(trLower(cur))?.group(0);
      final gunlu = g != null && !_gunIsareti.hasMatch(trLower(sg)) ? '$g $sg' : sg;
      if (_isVar(cur, now)) {
        gruplar.add(cur);
        cur = '$gunlu $is_';
      } else {
        gruplar.add('$cur $is_');
        cur = gunlu;
      }
      continue;
    }
    final yeni = ikisiDeIs &&
        (ay == 'bir de' || ay == 'ayrıca' || (kendiZamani && !diyeBagli));
    if (yeni && cur.trim().isNotEmpty) {
      // "yarın ... ve akşam 6'da ..." -> ikinci iş de yarına ait
      if (kendiZamani && !_gunIsareti.hasMatch(trLower(sg))) {
        final g = _gunIsareti.firstMatch(trLower(cur))?.group(0);
        if (g != null) sg = '$g $sg';
      }
      gruplar.add(cur);
      cur = sg;
    } else {
      final bag = RegExp(r'^[,;.!?]+$').hasMatch(ay) ? '$ay ' : ' $ay ';
      cur = '$cur$bag$sg';
    }
  }
  gruplar.add(cur);
  if (gruplar.every((g) => g.trim().isEmpty)) {
    return [Girdi(metin, metin, null)];
  }

  return gruplar
      .where((g) => g.trim().isNotEmpty)
      .map((g) {
        final nv = niyetBul(g, now);
        final p = parseTr(nv.metin, now, komut: nv.tur == 2);
        // Açıkça saat söylendiyse "yaz / not al" dense de hatırlatmadır;
        // olmuş bitmiş bir iş anlatılıyorsa nottur.
        final gecmis = nv.tur != 2 && gecmisMi(nv.metin);
        final saatli = p.kesin && p.when != null && !gecmis;
        if (gecmis || (nv.tur == 1 && !saatli)) {
          return Girdi(nv.metin, trBuyuk(nv.metin), null, 1);
        }
        var baslik = p.title;
        // Saat söylendi ama geçmişte kaldı ("bu akşam 9'da", saat 23.30): sor
        if (p.kesin && p.when == null && nv.tur == 0 && baslik != 'Hatırlatıcı') {
          return Girdi(nv.metin, baslik, null, 2);
        }
        if (baslik == 'Hatırlatıcı') {
          // içerik söylenmedi: "alarm kur" ise Alarm, değilse boş bırak (sorulur)
          baslik = trLower(g).contains('alarm') ? 'Alarm' : '';
        }
        return Girdi(nv.metin, baslik, p.when, saatli && nv.tur == 1 ? 2 : nv.tur, p.saatVar);
      })
      .toList();
}

// ---------------------------------------------------------------- konu işareti

class _Konu {
  final String emoji;
  final int agirlik; // 5 kalıp, 3 belirgin konu, 2 genel konu, 1 yalnız eylem
  final String sozler; // "|" ile ayrılır; "=" ile başlayan ek almaz
  const _Konu(this.emoji, this.agirlik, this.sozler);
}

const List<_Konu> _konular = [
  // kalıplar
  _Konu('🎂', 5, 'doğum günü|yaş günü'),
  _Konu('💍', 5, 'evlilik yıldönümü|evlilik yıl dönümü'),
  _Konu('🍼', 5, 'bebek bezi|bebek maması|mama|biberon'),
  _Konu('🪥', 5, 'diş fırçası|diş macunu'),
  _Konu('👓', 5, 'göz doktoru|göz muayenesi'),
  _Konu('🚗', 5, 'araç muayenesi|araba muayenesi|araç muayene|araba muayene'),
  _Konu('📱', 5, 'telefon faturası|telefon kılıfı|telefon ekranı'),
  _Konu('💡', 5, 'elektrik faturası'),
  _Konu('🚰', 5, 'su faturası|su arıtma'),
  _Konu('🔥', 5, 'doğalgaz faturası'),
  _Konu('🧳', 5, 'bavul|valiz'),
  _Konu('🧼', 5, 'bulaşık deterjanı|çamaşır deterjanı|çamaşır suyu'),
  // sağlık
  _Konu('🦷', 4, 'diş|dişçi|dolgu|kanal tedavisi'),
  _Konu('💊', 4, 'ilaç|hap|vitamin|antibiyotik|reçete|eczane'),
  _Konu('💉', 4, 'aşı|iğne|serum'),
  _Konu('🩸', 4, 'tahlil|kan tahlili|kan testi'),
  _Konu('🏥', 4, 'hastane|ameliyat|röntgen|ultrason|poliklinik|check up'),
  _Konu('🩺', 3, 'doktor|muayene|tansiyon'),
  _Konu('👓', 3, 'gözlük|lens|optik'),
  // yaşam olayları
  _Konu('🕊️', 4, 'cenaze|taziye|mevlit|mevlüt|başsağlığı'),
  _Konu('💒', 3, 'düğün|nikah|nişan|kına'),
  _Konu('🎁', 3, 'hediye|sürpriz'),
  _Konu('🎂', 3, 'pasta|doğumgünü'),
  _Konu('🎄', 3, 'yılbaşı'),
  _Konu('💐', 3, 'çiçek|buket|çiçekçi'),
  _Konu('🕌', 3, 'namaz|cami|iftar|sahur|ramazan|bayram|kurban'),
  // ulaşım, araç
  _Konu('✈️', 3, 'uçak|uçuş|havalimanı|havaalanı|pasaport|vize'),
  _Konu('🚌', 3, 'otobüs|otogar|servis aracı|minibüs|dolmuş'),
  _Konu('🚆', 3, 'tren|metro|tramvay'),
  _Konu('🚕', 3, 'taksi|taksici'),
  _Konu('⛽', 4, 'benzin|mazot|motorin|akaryakıt|lpg'),
  _Konu('🛞', 4, 'lastik|lastikçi'),
  _Konu('🛡️', 4, 'sigorta|kasko|poliçe|dask'),
  _Konu('🚗', 3, 'araba|araç|otomobil|galeri|otopark|yıkama|egzoz'),
  _Konu('🔧', 3, 'tamir|tamirci|usta|servis|arıza|bakım|tesisatçı|montaj|onarım'),
  _Konu('🏖️', 3, 'tatil|plaj|otel|rezervasyon'),
  // yemek, alışveriş
  _Konu('🍞', 3, 'ekmek|fırın|simit|pide|poğaça'),
  _Konu('🥛', 3, 'süt|yoğurt|ayran|kefir'),
  _Konu('🧀', 3, 'peynir|kaşar|kahvaltılık'),
  _Konu('🥚', 3, 'yumurta'),
  _Konu('🥩', 3, 'kıyma|kasap|biftek|köfte|sucuk|kuşbaşı|=et'),
  _Konu('🍗', 3, 'tavuk'),
  _Konu('🐟', 3, 'balık|balıkçı|hamsi'),
  _Konu('🥦', 3, 'sebze|manav|domates|biber|patates|soğan|salatalık|marul'),
  _Konu('🍎', 3, 'meyve|elma|muz|portakal|mandalina|karpuz|çilek|kiraz|üzüm|limon'),
  _Konu('🥜', 3, 'çerez|çerezci|kuruyemiş|fıstık|fındık|badem|leblebi'),
  _Konu('🍫', 3, 'çikolata|şeker|şekerleme|bisküvi|tatlı|baklava'),
  _Konu('🍵', 3, 'çay|çaycı'),
  _Konu('☕', 3, 'kahve|kahveci'),
  _Konu('🍷', 3, 'şarap|viski|votka|rakı|içki|alkol|tekel|tekelci'),
  _Konu('🍺', 3, 'bira'),
  _Konu('🥤', 3, 'kola|gazoz|meşrubat|soda|meyve suyu'),
  _Konu('💧', 3, '=su|=suyu|damacana|sucu'),
  _Konu('🚬', 3, 'sigara|tütün'),
  _Konu('🍽️', 3, 'yemek|restoran|lokanta|akşam yemeği|öğle yemeği'),
  _Konu('🍳', 3, 'kahvaltı'),
  _Konu('🧹', 3, 'temizlik|süpürge|temizlikçi|paspas'),
  _Konu('🧼', 3, 'deterjan|sabun|şampuan'),
  _Konu('🧺', 3, 'çamaşır|ütü|kuru temizleme|bulaşık'),
  _Konu('🧻', 3, 'peçete|tuvalet kağıdı|havlu kağıt'),
  _Konu('👕', 3, 'gömlek|pantolon|elbise|mont|kıyafet|tişört|terzi|kumaş'),
  _Konu('👟', 3, 'ayakkabı|bot|terlik'),
  _Konu('🛒', 2, 'market|alışveriş|bakkal|pazar alışverişi|toptancı'),
  // para, resmî iş
  _Konu('🏦', 3, 'banka|kredi|mevduat|vadeli hesap|bankamatik'),
  _Konu('💳', 3, 'kredi kartı|kart borcu|ekstre'),
  _Konu('🧾', 3, 'fatura|makbuz|fiş|vergi|maliye|muhasebe|muhasebeci|kdv|beyanname|sgk|bağkur|harç|masraf|gider'),
  _Konu('🪙', 3, '=altın|=altını|gram altın|çeyrek altın|kuyumcu'),
  _Konu('💵', 3, 'dolar|euro|döviz'),
  _Konu('📈', 3, 'borsa|hisse|yatırım fonu'),
  _Konu('💰', 2, 'para|borç|ödeme|maaş|avans|alacak|havale|eft|taksit|senet|tahsilat|kasa|iban|hesap|ücret|aidat|bahşiş'),
  _Konu('⚖️', 3, 'avukat|mahkeme|dava|duruşma|icra|noter|vekalet'),
  _Konu('🏛️', 3, 'belediye|tapu|nüfus müdürlüğü|kaymakamlık|valilik|ruhsat|ehliyet|e devlet'),
  _Konu('📝', 3, 'sözleşme|dilekçe|imza|evrak|belge|başvuru|form'),
  // ev, eşya
  _Konu('🏠', 3, 'kira|ev sahibi|emlakçı|emlak|daire|apart|konut|taşınma'),
  _Konu('🌾', 3, 'tarla|arazi|arsa|parsel|hasat'),
  _Konu('🌱', 3, 'fidan|tohum|bahçe|gübre|sulama'),
  _Konu('🔑', 3, 'anahtar|çilingir|kilit'),
  _Konu('🪟', 3, 'perde|panjur|panjurcu|pencere|camcı|perdeci'),
  _Konu('🛋️', 3, 'mobilya|koltuk|kanepe|halı|dolap'),
  _Konu('🪑', 3, 'sandalye|masa'),
  _Konu('💡', 3, 'elektrik|ampul|avize|elektrikçi|lamba'),
  _Konu('🔥', 3, 'doğalgaz|kombi|soba|ocak tüpü|kalorifer'),
  _Konu('❄️', 3, 'klima|buzdolabı'),
  _Konu('🎨', 3, 'boya|boyacı|badana'),
  _Konu('🗑️', 3, 'çöp'),
  _Konu('🔋', 3, 'şarj|pil|batarya|akü'),
  // iletişim, teknoloji
  _Konu('📱', 2, 'telefon'),
  _Konu('💻', 3, 'bilgisayar|laptop|uygulama|yazılım|internet|modem|wifi'),
  _Konu('📧', 3, 'mail|e posta|eposta'),
  _Konu('💬', 2, 'mesaj|whatsapp'),
  _Konu('📸', 3, 'fotoğraf|kamera|video'),
  _Konu('🖨️', 3, 'yazıcı|fotokopi|toner'),
  _Konu('📺', 3, 'televizyon|dizi|=tv'),
  // eğitim, iş, sosyal
  _Konu('🎒', 3, 'okul|kreş|veli toplantısı|öğretmen|anaokulu'),
  _Konu('📚', 3, 'kitap|ders|ödev|sınav|kurs|kütüphane'),
  _Konu('👥', 3, 'toplantı|görüşme|mülakat|personel'),
  _Konu('📅', 2, 'randevu'),
  _Konu('📦', 3, 'kargo|paket|koli|kurye|teslimat|sipariş|iade'),
  _Konu('💇', 3, 'kuaför|berber|saç kesimi|tıraş'),
  _Konu('💅', 3, 'manikür|oje|makyaj'),
  _Konu('🎵', 3, 'konser|müzik|şarkı|sahne|orkestra'),
  _Konu('🎬', 3, 'sinema|film|tiyatro'),
  _Konu('🎉', 3, 'parti|kutlama|konfeti|konfetici|davet|eğlence'),
  _Konu('🎈', 3, 'balon|süsleme'),
  // spor, hayvan, hava
  _Konu('⚽', 3, 'maç|futbol|halı saha|stadyum'),
  _Konu('🏀', 3, 'basketbol'),
  _Konu('🏋️', 3, 'spor|antrenman|fitness|spor salonu'),
  _Konu('🏊', 3, 'yüzme|havuz'),
  _Konu('🎮', 3, 'oyun|playstation|konsol'),
  _Konu('🐶', 3, 'köpek|veteriner'),
  _Konu('🐱', 3, 'kedi|kedi maması'),
  _Konu('🌧️', 2, 'yağmur|şemsiye'),
  _Konu('🧥', 2, 'ceket|kaban|hırka'),
  // kişiler: başka konu yoksa
  _Konu('👶', 2, 'bebek'),
  _Konu('👨‍👩‍👧', 1, 'anne|baba|aile|misafir|akraba'),
  // yalnız eylem
  _Konu('📞', 2, '=ara|=arayacağım|=aranacak|=arayalım|=aramayı|=aramam'),
  _Konu('💰', 1, '=öde|=ödenecek|=ödeyeceğim|=ödemem'),
  _Konu('📤', 1, '=gönder|=gönderilecek|=göndereceğim'),
  _Konu('🛒', 1, '=al|=alınacak|=alacağım|=almam'),
  _Konu('⏰', 1, '=uyan|=kalk|=uyandır|=kalkmam'),
];

// Ad çekimi: "diş-i-m", "randevu-su-na", "fatura-lar-ı-nı"
final RegExp _konuEki = RegExp(
    r'^(?:l[ae]r)?(?:[ıiuü]?[mn](?:[ıiuü]z)?|s?[ıiuü])?(?:n?[ıiuü]n|[yn]?[aeıiuü]|n?[dt][ae]n?|y?l[ae])?(?:ki)?$');

bool _sozUyar(String soz, String kok) {
  if (soz == kok) return true;
  if (soz.startsWith(kok)) return _konuEki.hasMatch(soz.substring(kok.length));
  // yumuşama: ekmek-ekmeği, ilaç-ilacı, kitap-kitabı, süt-südü
  const yumusak = {'k': 'ğ', 'ç': 'c', 'p': 'b', 't': 'd'};
  final y = yumusak[kok[kok.length - 1]];
  if (y == null) return false;
  final k2 = kok.substring(0, kok.length - 1) + y;
  if (!soz.startsWith(k2) || soz.length == k2.length) return false;
  final ek = soz.substring(k2.length);
  return 'aeıiuü'.contains(ek[0]) && _konuEki.hasMatch(ek);
}

final List<MapEntry<_Konu, List<List<String>>>> _konuDizini = [
  for (final k in _konular)
    MapEntry(k, [for (final s in k.sozler.split('|')) s.split(' ')]),
];
final RegExp _emojiVar =
    RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}]', unicode: true);
final Map<String, String> _emojiBellek = {};

/// Metnin konusuna uyan tek işaret; emin değilse boş.
/// En belirgin konu kazanır, eşitlikte cümlede önce geçen.
String emojiBul(String metin) {
  final eski = _emojiBellek[metin];
  if (eski != null) return eski;
  if (_emojiBellek.length > 500) _emojiBellek.clear();
  return _emojiBellek[metin] = _emojiHesapla(metin);
}

String _emojiHesapla(String metin) {
  if (_emojiVar.hasMatch(metin)) return ''; // kullanıcı kendisi koymuş
  // özel ad ekleri ayrılmasın: "Ahmet'in" -> "ahmet"
  final w = _kelimeler(metin.replaceAll(RegExp(r"['’][A-Za-zÇĞİÖŞÜçğıöşü]+"), ' '));
  var en = 0;
  var yer = 1 << 20;
  var sonuc = '';
  for (final k in _konuDizini) {
    for (final kalip in k.value) {
      for (int i = 0; i + kalip.length <= w.length; i++) {
        var uydu = true;
        for (int j = 0; j < kalip.length && uydu; j++) {
          final kok = kalip[j];
          if (kok.startsWith('=')) {
            uydu = w[i + j] == kok.substring(1);
          } else if (j == kalip.length - 1) {
            uydu = _sozUyar(w[i + j], kok);
          } else {
            uydu = w[i + j] == kok;
          }
        }
        if (!uydu) continue;
        // çok sözcüklü kalıp her zaman tek sözcükten daha kesindir
        final a = kalip.length > 1 ? 5 : k.key.agirlik;
        if (a > en || (a == en && i < yer)) {
          en = a;
          yer = i;
          sonuc = k.key.emoji;
        }
      }
    }
  }
  if (en < 2 && tutarBul(metin) != null) return '💰';
  return sonuc;
}

String emojili(String metin) {
  final e = emojiBul(metin);
  return e.isEmpty ? metin : '$metin $e';
}

// ---------------------------------------------------------------- konuşma düzeltme

final RegExp _harfli = RegExp(r'^[a-zçğıöşüâîû]+$');

// Ada gelebilecek ekler: "toptancı-ya", "market-ler-den" (ama "topla-cıyı" değil)
final RegExp _adEki = RegExp(
    r'^(?:l[ae]r)?(?:[ıiuü]?[mn]|[ıiuü]?[mn][ıiuü]z|s?[ıiuü])?(?:[yn]?[aeıiuü]|n?[dt][ae]n?|n?[ıiuü]n|y?l[ae])?$');

List<String> _kelimeler(String s) =>
    trLower(s).split(RegExp(r'[^a-zçğıöşüâîû0-9]+')).where((e) => e.isNotEmpty).toList();

const Set<String> _temelSozler = {
  'al', 'git', 'ara', 'öde', 'gönder', 'yap', 'ver', 'sor', 'bak', 'getir', //
  'götür', 'yaz', 'hazırla', 'iç', 'söyle', 'topla', 'temizle', 'kapat', 'aç',
  'hatırlat', 'not', 'saat', 'dakika', 'gün', 'hafta', 'sonra', 'yarın',
  'bugün', 'akşam', 've', 'için', 'bir', 'lira', 'bin', 'yüz', 'buçuk',
  'toptancı', 'fatura', 'kira', 'borç', 'ödeme', 'ekmek', 'süt', 'su',
  'market', 'banka', 'doktor', 'ilaç', 'randevu', 'toplantı', 'araba',
  'kargo', 'okul', 'telefon', 'anne', 'baba', 'ev', 'iş', 'para',
};

/// Kullanıcının kendi sözcükleri ve düzelttiği yanlışlar.
/// Aynı yanlış iki kez aynı şekilde düzeltilirse sonra kendiliğinden düzelir.
class KonusmaSozlugu {
  static const _k = 'konusma_duzeltme_v1';
  final Set<String> sozler;
  final List<String> ipucu; // ses motoruna verilecek kullanıcı sözcükleri
  final Map<String, List<dynamic>> duzeltme; // yanlış -> [doğru, kaç kez]
  KonusmaSozlugu(this.sozler, this.ipucu, this.duzeltme);

  factory KonusmaSozlugu.metinlerden(
      Iterable<String> metinler, Map<String, List<dynamic>> duzeltme) {
    final sozler = <String>{
      ..._temelSozler,
      ..._birler.keys,
      ..._onlar.keys,
      ..._bolumler.keys,
      ..._gunler.map((e) => e.key),
      ..._aylar.map((e) => e.key),
    };
    final ipucu = <String>{'hatırlat', 'alarm kur', 'not al'};
    for (final m in metinler) {
      for (final x in m.split(RegExp(r"[^A-Za-zÇĞİÖŞÜçğıöşüâîû]+"))) {
        if (x.length < 3) continue;
        sozler.add(trLower(x));
        if (ipucu.length < 100) ipucu.add(x);
      }
    }
    for (final d in duzeltme.values) {
      sozler.add(d[0] as String);
    }
    return KonusmaSozlugu(sozler, ipucu.toList(), duzeltme);
  }

  static Future<KonusmaSozlugu> yukle() async {
    final metinler = <String>[];
    final duz = <String, List<dynamic>>{};
    try {
      final nl = await NotStore.load()
        ..sort((a, b) => b.createdMs.compareTo(a.createdMs));
      final hl = await Store.load()
        ..sort((a, b) => b.whenMs.compareTo(a.whenMs));
      metinler.addAll(nl.map((e) => e.text));
      metinler.addAll(hl.map((e) => e.title));
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_k);
      if (raw != null) {
        (jsonDecode(raw) as Map).forEach((k, v) {
          final l = v as List;
          duz[k as String] = [l[0] as String, (l[1] as num).toInt()];
        });
      }
    } catch (_) {}
    return KonusmaSozlugu.metinlerden(metinler, duz);
  }

  bool _bilinen(String w) {
    if (RegExp(r'^\d+$').hasMatch(w) || sozler.contains(w)) return true;
    // ekli hali: "toptancıya", "markete"
    return sozler.any((v) =>
        v.length >= 4 && w.startsWith(v) && _adEki.hasMatch(w.substring(v.length)));
  }

  double _puan(String s, int sira, DateTime now) {
    final w = _kelimeler(s);
    if (w.isEmpty) return -100;
    var p = -0.5 * sira + 2.0 * w.where(_bilinen).length / w.length;
    final gs = girdiCoz(s, now);
    if (gs.any((g) => g.zaman != null && g.saatVar)) p += 0.8;
    if (gs.any((g) => g.niyet != 0)) p += 0.4;
    return p;
  }

  /// Telefonun verdiği adaylardan cümleye en uygun olanı seçer
  String sec(List<String> adaylar, DateTime now) {
    var iyi = adaylar.first;
    var enIyi = _puan(iyi, 0, now);
    for (int i = 1; i < adaylar.length; i++) {
      final p = _puan(adaylar[i], i, now);
      if (p > enIyi) {
        enIyi = p;
        iyi = adaylar[i];
      }
    }
    return iyi;
  }

  /// Öğrenilmiş düzeltmeleri uygular
  String uygula(String s) => s.replaceAllMapped(
        RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşüâîû]+'),
        (m) {
          final d = duzeltme[trLower(m[0]!)];
          if (d == null || (d[1] as int) < 2) return m[0]!;
          final buyuk = trLower(m[0]![0]) != m[0]![0];
          return buyuk ? trBuyuk(d[0] as String) : d[0] as String;
        },
      );

  /// Kullanıcının elle düzelttiği sözcükleri not eder
  bool ogren(String eski, String yeni) {
    final a = _kelimeler(eski);
    final b = _kelimeler(yeni);
    if (a.length != b.length) return false;
    final fark = [for (int i = 0; i < a.length; i++) if (a[i] != b[i]) i];
    if (fark.isEmpty || fark.length > 2) return false;
    bool oldu = false;
    for (final i in fark) {
      if (duzeltme[b[i]]?[0] == a[i]) {
        duzeltme.remove(b[i]); // öğrenilen düzeltme geri alındı
        oldu = true;
        continue;
      }
      if (a[i].length < 3 || b[i].length < 2) continue;
      if (!_harfli.hasMatch(a[i]) || !_harfli.hasMatch(b[i])) continue;
      final d = duzeltme[a[i]];
      final kac = d != null && d[0] == b[i] ? (d[1] as int) + 1 : 1;
      duzeltme[a[i]] = [b[i], kac];
      sozler.add(b[i]);
      oldu = true;
    }
    return oldu;
  }

  Future<void> kaydet() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_k, jsonEncode(duzeltme));
    } catch (_) {}
  }
}

// ---------------------------------------------------------------- uygulama

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Biri hata verse bile uygulama açılsın
  try {
    await initNotifications();
  } catch (_) {}
  try {
    await alm.Alarm.init();
  } catch (_) {}
  runApp(const HatApp());
}

ThemeData _tema() {
  final cs = ColorScheme.fromSeed(
    seedColor: kMor,
    brightness: Brightness.dark,
  );
  final temel = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    textTheme: GoogleFonts.plusJakartaSansTextTheme(temel.textTheme)
        .apply(bodyColor: Colors.white, displayColor: Colors.white),
    scaffoldBackgroundColor: kArka,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
    appBarTheme: const AppBarTheme(
      backgroundColor: kArka,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kYuzey,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0xFF3A3F4C),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF262A35),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kMor,
      foregroundColor: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kYuzey2,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: kMor.withOpacity(0.7), width: 1.2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kMor,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 52),
        side: const BorderSide(color: Color(0xFF353A47)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );
}

class HatApp extends StatelessWidget {
  const HatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hatırlatıcı',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _tema(),
      darkTheme: _tema(),
      themeMode: ThemeMode.dark,
      home: const AnaSayfa(),
    );
  }
}

class AnaSayfa extends StatefulWidget {
  const AnaSayfa({super.key});

  @override
  State<AnaSayfa> createState() => _AnaSayfaState();
}

class _AnaSayfaState extends State<AnaSayfa>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const MethodChannel _kanal = MethodChannel('hatirlatici/hizli');
  bool _hizliAcik = false;
  int _sekme = 0;
  String _ara = '';
  final TextEditingController _araC = TextEditingController();
  late final AnimationController _nabizAnim = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400))
    ..repeat();
  List<Not> notlar = [];
  List<Hat> items = [];
  Timer? _timer;
  StreamSubscription<dynamic>? _calanDinle;
  final Set<String> _okundu = {};
  bool _uyari = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    yenileSinyali.addListener(_yukle);
    _kanal.setMethodCallHandler((c) async {
      if (c.method == 'sesli') _hizliKayit();
      if (c.method == 'notlar' && mounted) setState(() => _sekme = 1);
    });
    _baslat();
    // Alarm çalar çalmaz ekranda göster (5 saniyelik yoklamayı bekleme)
    _calanDinle = alm.Alarm.ringing.listen((_) => _nabiz());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _nabiz());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    yenileSinyali.removeListener(_yukle);
    _kanal.setMethodCallHandler(null);
    _nabizAnim.dispose();
    _araC.dispose();
    _timer?.cancel();
    _calanDinle?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _yukle();
      _saglikKontrol();
      _nabiz();
    }
  }

  Future<void> _baslat() async {
    final l = await Store.load();
    final nl = await NotStore.load();
    if (!mounted) return;
    setState(() {
      items = l;
      notlar = nl;
    });
    if (nl.isNotEmpty) await NotStore.save(nl); // işaretler widget'a da geçsin
    await eskiBildirimleriTemizle();
    await hepsiniYenidenKur(l);
    await _saglikKontrol();
    try {
      final nt = await _kanal.invokeMethod<bool>('notlarMi') ?? false;
      if (nt && mounted) setState(() => _sekme = 1);
    } catch (_) {}
    try {
      final sesli = await _kanal.invokeMethod<bool>('sesliMi') ?? false;
      if (sesli && mounted) {
        _hizliKayit();
        return;
      }
    } catch (_) {}
    _mikrofonHazirla();
    final sp = await SharedPreferences.getInstance();
    if (!(sp.getBool('kurulum_gosterildi') ?? false)) {
      await sp.setBool('kurulum_gosterildi', true);
      if (mounted) _kurulumAc();
    }
  }

  // İzin zaten verildiyse ses tanımayı önden hazırla: mikrofon hemen açılsın
  Future<void> _mikrofonHazirla() async {
    try {
      final sp = stt.SpeechToText();
      if (await sp.hasPermission) await sp.initialize();
    } catch (_) {}
  }

  Future<void> _yukle() async {
    final l = await Store.load();
    final nl = await NotStore.load();
    if (!mounted) return;
    setState(() {
      items = l;
      notlar = nl;
    });
  }

  Future<void> _saglikKontrol() async {
    try {
      final a = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final n = await a?.areNotificationsEnabled() ?? true;
      final e = await a?.canScheduleExactNotifications() ?? true;
      if (mounted) setState(() => _uyari = !(n && e));
    } catch (_) {}
  }

  bool _dialogAcik = false;

  bool _nabizCalisiyor = false;

  // Zamanı gelen hatırlatmayı ekranda göster. Alarm hâlâ çalıyorsa ne kadar
  // zaman geçmiş olursa olsun göster ki uygulamadan durdurulabilsin.
  Future<void> _nabiz() async {
    if (_nabizCalisiyor) return;
    _nabizCalisiyor = true;
    Hat? calan;
    try {
      await _yukle();
      if (_dialogAcik || !mounted) return;
      final now = DateTime.now();
      for (final h in List<Hat>.from(items)) {
        if (h.done) continue;
        final fark = now.difference(h.when);
        if (fark.isNegative || _okundu.contains('${h.id}-${h.whenMs}')) continue;
        if (fark < const Duration(minutes: 3) || await _caliyor(h.id)) {
          calan = h;
          break;
        }
      }
      if (calan == null || _dialogAcik || !mounted) return;
      _okundu.add('${calan.id}-${calan.whenMs}');
      _dialogAcik = true;
    } finally {
      _nabizCalisiyor = false;
    }
    try {
      await _calDialog(calan);
    } finally {
      _dialogAcik = false;
    }
  }

  Future<bool> _caliyor(int id) async {
    try {
      return await alm.Alarm.isRinging(id);
    } catch (_) {
      return false;
    }
  }

  Future<void> _calDialog(Hat h) async {
    if (!mounted) return;
    final secim = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        backgroundColor: kYuzey,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        icon: const Icon(Icons.alarm, size: 44, color: kSari),
        title: Text(
          emojili(h.title),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
        ),
        content: Text('Saat ${hhmm(h.when)}',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop('ertele'),
            child: const Text('10 dk ertele'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(c).pop('tamam'),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
    await alarmDurdur(h.id);
    if (secim == 'tamam') {
      await _bitti(h, true);
    } else if (secim == 'ertele') {
      final l = await Store.load();
      final k = l.indexWhere((e) => e.id == h.id);
      if (k >= 0) {
        l[k].whenMs =
            DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch;
        l[k].done = false;
        l[k].early = false;
        await Store.save(l);
        try {
          await kurHat(l[k]);
        } catch (_) {}
        if (mounted) setState(() => items = l);
      }
    }
  }

  Future<void> _mikrofon() async {
    final metin = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const SesPenceresi(),
    );
    if (metin == null || metin.trim().isEmpty || !mounted) return;
    final gs = girdiCoz(metin, DateTime.now());
    if (gs.length > 1) {
      // Tek cümlede birden çok iş: hepsini ayrı ayrı kaydet
      final r = await _topluKaydet(gs);
      if (!mounted) return;
      setState(() => _sekme = (r[0] == 0 && r[1] > 0) ? 1 : 0);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${r[0] + r[1]} öğe eklendi: '
            '${r[0]} hatırlatma, ${r[1]} not'),
      ));
      return;
    }
    final g = gs.first;
    if (g.niyet == 1 ||
        (g.niyet == 0 && (g.zaman == null || !g.saatVar))) {
      // "not ekle" dendi ya da saat söylenmedi: not olarak sakla
      final n = await _notEkle(trBuyuk(notTemizle(g.ham)));
      _notBildir(n);
      return;
    }
    // Hatırlatma isteği: saat yoksa saati sor
    await _duzenle(
      baslik: g.baslik,
      zaman: g.zaman,
      duyulan: metin,
      notOlabilir: true,
    );
  }

  Future<List<int>> _topluKaydet(List<Girdi> gs) async {
    int hat = 0;
    int nt = 0;
    final simdi = DateTime.now();
    for (final g in gs) {
      final z = g.zaman;
      if (g.niyet != 1 &&
          z != null &&
          z.isAfter(simdi) &&
          (g.niyet == 2 || g.saatVar)) {
        final erken = z.difference(simdi) >= const Duration(hours: 36);
        final b = g.baslik.trim().isEmpty ? 'Hatırlatma' : g.baslik.trim();
        await _taslagiKaydet(Taslak(b, z, erken), null, sessiz: true);
        hat++;
      } else {
        await _notEkle(trBuyuk(notTemizle(g.ham)));
        nt++;
      }
    }
    return [hat, nt];
  }

  Future<void> _elleEkle() async {
    if (_sekme == 1) {
      await _notDialog();
      return;
    }
    await _duzenle(
        baslik: '', zaman: null, duyulan: null, notOlabilir: true);
  }

  Future<Hat?> _duzenle({
    required String baslik,
    required DateTime? zaman,
    String? duyulan,
    Hat? mevcut,
    bool notOlabilir = false,
  }) async {
    final d = await showModalBottomSheet<Taslak>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DuzenlePenceresi(
        baslik: baslik,
        zaman: zaman,
        erken: mevcut?.early,
        duyulan: duyulan,
        notOlabilir: notOlabilir,
      ),
    );
    if (d == null) return null;
    if (d.not) {
      final n = await _notEkle(d.baslik);
      _notBildir(n);
      return null;
    }
    return _taslagiKaydet(d, mevcut);
  }

  // ------------------------------------------------------------ notlar

  Future<Not> _notEkle(String metin, {bool pin = false}) async {
    final l = await NotStore.load();
    final n = Not(
      id: await Store.nextId(),
      text: metin.trim(),
      createdMs: DateTime.now().millisecondsSinceEpoch,
      pin: pin,
    );
    l.add(n);
    await NotStore.save(l);
    if (mounted) setState(() => notlar = l);
    return n;
  }

  void _notBildir(Not n) {
    if (!mounted) return;
    setState(() => _sekme = 1);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Nota eklendi'),
      persist: false,
      action: SnackBarAction(
        label: 'Saat ekle',
        onPressed: () => _notuHatirlatmayaCevir(n),
      ),
    ));
  }

  Future<void> _notBitir(Not n, bool deger) async {
    final l = await NotStore.load();
    final i = l.indexWhere((e) => e.id == n.id);
    if (i < 0) return;
    l[i].done = deger;
    l[i].doneMs = deger ? DateTime.now().millisecondsSinceEpoch : 0;
    await NotStore.save(l);
    if (mounted) setState(() => notlar = l);
  }

  Future<void> _notPinle(Not n) async {
    HapticFeedback.mediumImpact();
    final l = await NotStore.load();
    final i = l.indexWhere((e) => e.id == n.id);
    if (i < 0) return;
    l[i].pin = !l[i].pin;
    await NotStore.save(l);
    if (mounted) setState(() => notlar = l);
  }

  Future<void> _notYapildi(Not n) async {
    HapticFeedback.lightImpact();
    n.done = true;
    n.doneMs = DateTime.now().millisecondsSinceEpoch;
    setState(() {});
    final l = await NotStore.load();
    final i = l.indexWhere((e) => e.id == n.id);
    if (i >= 0) {
      l[i].done = true;
      l[i].doneMs = n.doneMs;
      await NotStore.save(l);
    }
    if (!mounted) return;
    setState(() => notlar = l);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Yapıldı'),
      duration: const Duration(seconds: 4),
      persist: false,
      action: SnackBarAction(
        label: 'Geri al',
        onPressed: () => _notBitir(n, false),
      ),
    ));
  }

  Future<void> _notSil(List<Not> silinecek) async {
    HapticFeedback.mediumImpact();
    final ids = silinecek.map((e) => e.id).toSet();
    final l = await NotStore.load();
    l.removeWhere((e) => ids.contains(e.id));
    await NotStore.save(l);
    if (!mounted) return;
    setState(() => notlar = l);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(silinecek.length == 1 ? 'Not silindi' : 'Notlar silindi'),
      persist: false,
      action: SnackBarAction(
        label: 'Geri al',
        onPressed: () async {
          final y = await NotStore.load();
          y.addAll(silinecek);
          await NotStore.save(y);
          if (mounted) setState(() => notlar = y);
        },
      ),
    ));
  }

  Future<void> _notDialog({Not? mevcut}) async {
    final c = TextEditingController(text: mevcut?.text ?? '');
    bool pin = mevcut?.pin ?? false;
    final sonuc = await showDialog<_NotSonuc>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: kYuzey,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          scrollable: true,
          title: Text(mevcut == null ? 'Yeni not' : 'Notu düzenle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: c,
                autofocus: true,
                minLines: 2,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 18),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sabitle'),
                subtitle: const Text('Listenin ve widget\'ın en üstünde kalır'),
                value: pin,
                onChanged: (v) => set(() => pin = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(_NotSonuc(c.text.trim(), pin)),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
    // Pencere kapanış animasyonunda alan hâlâ kullanılıyor: sonra bırak
    Future<void>.delayed(const Duration(seconds: 1), c.dispose);
    if (sonuc == null || sonuc.text.isEmpty) return;
    if (mevcut == null) {
      await _notEkle(sonuc.text, pin: sonuc.pin);
      return;
    }
    final l = await NotStore.load();
    final i = l.indexWhere((e) => e.id == mevcut.id);
    if (i < 0) return;
    l[i].text = sonuc.text;
    l[i].pin = sonuc.pin;
    await NotStore.save(l);
    if (mounted) setState(() => notlar = l);
  }

  Future<void> _notuHatirlatmayaCevir(Not n) async {
    final h = await _duzenle(baslik: n.text, zaman: null);
    if (h != null) await _notBitir(n, true);
  }

  String? _sonHata;

  Future<Hat> _taslagiKaydet(Taslak d, Hat? mevcut, {bool sessiz = false}) async {
    final l = await Store.load();
    Hat h;
    if (mevcut != null) {
      final i = l.indexWhere((e) => e.id == mevcut.id);
      if (i >= 0) {
        h = l[i];
      } else {
        h = Hat(id: mevcut.id, title: d.baslik, whenMs: 0);
        l.add(h);
      }
      h.title = d.baslik;
      h.whenMs = d.zaman.millisecondsSinceEpoch;
      h.early = d.erken;
      h.done = false;
    } else {
      h = Hat(
        id: await Store.nextId(),
        title: d.baslik,
        whenMs: d.zaman.millisecondsSinceEpoch,
        early: d.erken,
      );
      l.add(h);
    }
    // Önceki akşam geçmişse "bir gün önce haber" verilemez; vermiş gibi gösterme
    if (h.early && !onceZamani(h.when).isAfter(DateTime.now())) h.early = false;
    await Store.save(l);
    String? hata;
    if (!h.when.isAfter(DateTime.now())) hata = 'Bu saat geçti, alarm kurulmadı.';
    try {
      await kurHat(h);
    } catch (_) {
      hata = 'Alarm kurulamadı. Kalkan simgesinden izinleri kontrol et.';
    }
    _sonHata = hata;
    if (!mounted) return h;
    setState(() => items = l);
    if (!sessiz || hata != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(hata ?? 'Kuruldu: ${zamanYazisi(h.when, DateTime.now())}'),
      ));
    }
    return h;
  }

  /// Kısa onay gösterir; kullanıcı "Düzelt"e basarsa true döner
  Future<bool> _onay(String ust, String alt,
      {bool hata = false, bool duzelt = false}) async {
    if (!mounted) return false;
    final secim = showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        backgroundColor: kYuzey,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        icon: Icon(hata ? Icons.error_outline : Icons.check_circle,
            size: 48, color: hata ? kKirmizi : kYesil),
        title: Text(ust,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        content: Text(alt,
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
        actionsAlignment: MainAxisAlignment.center,
        actions: duzelt
            ? [
                TextButton(
                  onPressed: () => Navigator.of(c).pop(true),
                  child: const Text('Düzelt', style: TextStyle(fontSize: 17)),
                ),
              ]
            : null,
      ),
    );
    final sure = Duration(milliseconds: hata ? 4500 : (duzelt ? 3500 : 2200));
    return await Future.any<bool?>([
          secim,
          Future<bool?>.delayed(sure, () => null),
        ]) ??
        false;
  }

  // Ana ekran widget'ından: dinle, anladıysa kur, kapanıp ana ekrana dön
  Future<void> _hizliKayit() async {
    if (_hizliAcik || !mounted) return;
    _hizliAcik = true;
    try {
      final metin = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const SesPenceresi(),
      );
      if (metin == null || metin.trim().isEmpty || !mounted) return;
      final simdi = DateTime.now();
      final gs = girdiCoz(metin, simdi);
      if (gs.length > 1) {
        final r = await _topluKaydet(gs);
        await _onay('${r[0] + r[1]} öğe eklendi',
            '${r[0]} hatırlatma · ${r[1]} not');
        return;
      }
      final p = Parsed(gs.first.baslik, gs.first.zaman);
      final z = p.when;
      if (z == null) {
        if (gs.first.niyet == 2) {
          // "hatırlat" dendi ama saat anlaşılamadı: saati sor
          await _duzenle(baslik: p.title, zaman: null, duyulan: metin);
          return;
        }
        final n = await _notEkle(trBuyuk(notTemizle(gs.first.ham)));
        if (await _onay('Nota eklendi', n.text, duzelt: true)) {
          await _notDialog(mevcut: n);
        }
        return;
      }
      if (gs.first.niyet == 0 && !gs.first.saatVar) {
        // Sadece gün söylendi, "hatırlat/alarm" denmedi: not olarak sakla
        final n = await _notEkle(trBuyuk(notTemizle(gs.first.ham)));
        if (await _onay('Nota eklendi', n.text, duzelt: true)) {
          await _notDialog(mevcut: n);
        }
        return;
      }
      if (p.title.trim().isEmpty || z.isBefore(simdi) || !gs.first.saatVar) {
        // Saati anlayamadım ya da söylenmedi: normal düzenleme penceresiyle sor
        await _duzenle(baslik: p.title, zaman: p.when, duyulan: metin);
        return;
      }
      final erken = z.difference(simdi) >= const Duration(hours: 36);
      final h = await _taslagiKaydet(Taslak(p.title.trim(), z, erken), null,
          sessiz: true);
      final duzeltsin = await _onay(h.title,
          _sonHata ?? 'Kuruldu: ${zamanYazisi(h.when, DateTime.now())}',
          hata: _sonHata != null,
          duzelt: true);
      if (duzeltsin) {
        await _duzenle(baslik: h.title, zaman: h.when, mevcut: h);
      }
    } finally {
      _hizliAcik = false;
      await SystemNavigator.pop();
    }
  }

  Future<void> _bitti(Hat h, bool deger) async {
    final l = await Store.load();
    final i = l.indexWhere((e) => e.id == h.id);
    if (i < 0) return;
    l[i].done = deger;
    await Store.save(l);
    try {
      if (deger) {
        await iptalHat(h.id);
      } else {
        await kurHat(l[i]);
      }
    } catch (_) {}
    if (mounted) setState(() => items = l);
  }

  Future<void> _sil(Hat h) async {
    setState(() => items = items.where((e) => e.id != h.id).toList());
    final l = await Store.load();
    l.removeWhere((e) => e.id == h.id);
    await Store.save(l);
    try {
      await iptalHat(h.id);
    } catch (_) {}
    if (!mounted) return;
    setState(() => items = l);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Silindi: ${h.title}'),
      persist: false,
      action: SnackBarAction(
        label: 'Geri al',
        onPressed: () async {
          final l2 = await Store.load();
          l2.add(h);
          await Store.save(l2);
          try {
            await kurHat(h);
          } catch (_) {}
          if (mounted) setState(() => items = l2);
        },
      ),
    ));
  }

  void _yedekAc() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: const Text('Yedeği kopyala'),
              subtitle: const Text(
                  'Hatırlatma ve notlar kopyalanır. WhatsApp\'ta kendine ya da bir not uygulamasına yapıştır.'),
              onTap: () {
                Navigator.pop(ctx);
                _yedekKopyala();
              },
            ),
            ListTile(
              leading: const Icon(Icons.restore_outlined),
              title: const Text('Yedeği panodan geri yükle'),
              subtitle:
                  const Text('Önce yedek metnini kopyala, sonra buna dokun.'),
              onTap: () {
                Navigator.pop(ctx);
                _yedekGeriYukle();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _yedekKopyala() async {
    await Clipboard.setData(ClipboardData(text: yedekMetni(items, notlar)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Yedek kopyalandı (${items.length} hatırlatma, ${notlar.length} not). Şimdi yapıştırıp kendine gönder.')));
  }

  Future<void> _yedekGeriYukle() async {
    final pano = await Clipboard.getData('text/plain');
    final y = yedekCoz(pano?.text ?? '');
    if (!mounted) return;
    if (y == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Panoda geçerli bir yedek yok. Önce yedek metnini kopyala.')));
      return;
    }
    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yedek geri yüklensin mi?'),
        content: Text(
            'Şu anki hatırlatma ve notların silinip yedekteki ${y.hat.length} hatırlatma ve ${y.not.length} not yüklenecek.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Vazgeç')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Geri yükle')),
        ],
      ),
    );
    if (onay != true) return;
    for (final h in items) {
      try {
        await iptalHat(h.id);
      } catch (_) {}
    }
    var enBuyuk = 0;
    for (final h in y.hat) {
      if (h.id > enBuyuk) enBuyuk = h.id;
    }
    for (final n in y.not) {
      if (n.id > enBuyuk) enBuyuk = n.id;
    }
    await Store.sayacEnAz(enBuyuk);
    await Store.save(y.hat);
    await NotStore.save(y.not);
    await hepsiniYenidenKur(y.hat);
    await _yukle();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yedek geri yüklendi.')));
  }

  void _kurulumAc() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const KurulumPenceresi(),
    ).then((_) => _saglikKontrol());
  }

  String _kalanYazi(DateTime when, DateTime now) {
    final d = when.difference(now);
    if (d.isNegative) return 'Zamanı geçti';
    if (d.inMinutes < 1) return 'şimdi';
    if (d.inMinutes < 60) return '${d.inMinutes} dk sonra';
    if (d.inHours < 24) {
      final m = d.inMinutes % 60;
      return m == 0 ? '${d.inHours} sa sonra' : '${d.inHours} sa $m dk sonra';
    }
    return '${d.inDays} gün sonra';
  }

  Widget _satir(Hat h, DateTime now) {
    final gecmis = !h.done && h.when.isBefore(now);
    final f = gunFarki(h.when, now);
    final Color renk = h.done
        ? kGri
        : gecmis
            ? kKirmizi
            : f == 0
                ? kSari
                : f == 1
                    ? kMavi
                    : kMor;
    return Dismissible(
      key: ValueKey('h${h.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3.5),
        decoration: BoxDecoration(
          color: kKirmizi.withOpacity(0.25),
          borderRadius: BorderRadius.circular(17),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 26),
        child: const Icon(Icons.delete_outline, color: kKirmizi),
      ),
      onDismissed: (_) => _sil(h),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3.5),
        child: Material(
          color: kYuzey,
          borderRadius: BorderRadius.circular(17),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _duzenle(baslik: h.title, zaman: h.when, mevcut: h),
            onLongPress: () => _sil(h),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 4, color: renk),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 7, 2, 7),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 58,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  hhmm(h.when),
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: renk,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  gunEtiketi(h.when, now),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: kSoluk),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  emojili(h.title),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: h.done ? kSoluk : Colors.white,
                                    decoration: h.done
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                if (h.early && !h.done)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 1),
                                    child: Text('Bir gün önce de haber verir',
                                        style: TextStyle(
                                            fontSize: 11, color: kSoluk)),
                                  ),
                                if (gecmis)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 1),
                                    child: Text('Zamanı geçti',
                                        style: TextStyle(
                                            fontSize: 11, color: kKirmizi)),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              h.done
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: h.done ? kYesil : renk,
                              size: 23,
                            ),
                            onPressed: () => _bitti(h, !h.done),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _bolum(String ad, List<Hat> l, DateTime now, {Color? renk}) {
    if (l.isEmpty) return [];
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(26, 14, 24, 3),
        child: Row(
          children: [
            Text(
              ad,
              style: TextStyle(
                fontSize: 13,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w700,
                color: renk ?? kSoluk,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (renk ?? kSoluk).withOpacity(0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('${l.length}',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: renk ?? kSoluk)),
            ),
          ],
        ),
      ),
      ...l.asMap().entries.map((e) => _giris(_satir(e.value, now), sira: e.key)),
    ];
  }

  Widget _baslik(DateTime now, int bekleyen, {String? ozet}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 18, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_gunTam[now.weekday - 1]}, ${now.day} ${_ayTam[now.month - 1]}',
                  style: const TextStyle(fontSize: 14, color: kSoluk),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Hatırlatıcı',
                  style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.1),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: kMor.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    ozet ?? (bekleyen == 0 ? 'Her şey yolunda' : '$bekleyen hatırlatma bekliyor'),
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFC4BCFF)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 8),
            child: GestureDetector(
              onTap: _yedekAc,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: kYuzey,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF2B2F3A)),
                ),
                child: const Icon(Icons.cloud_upload_outlined,
                    color: Colors.white, size: 22),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: GestureDetector(
              onTap: _kurulumAc,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: kYuzey,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF2B2F3A)),
                ),
                child: Badge(
                  isLabelVisible: _uyari,
                  child: const Icon(Icons.shield_outlined,
                      color: Colors.white, size: 22),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(Hat h, DateTime now) {
    return Dismissible(
      key: ValueKey('hero${h.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 3),
        decoration: BoxDecoration(
          color: kKirmizi.withOpacity(0.25),
          borderRadius: BorderRadius.circular(22),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 30),
        child: const Icon(Icons.delete_outline, color: kKirmizi, size: 30),
      ),
      onDismissed: (_) => _sil(h),
      child: GestureDetector(
      onTap: () => _duzenle(baslik: h.title, zaman: h.when, mevcut: h),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 3),
        padding: const EdgeInsets.fromLTRB(16, 11, 12, 13),
        decoration: BoxDecoration(
          gradient: kGradyan,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: kMor.withOpacity(0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.alarm, color: Colors.white70, size: 15),
                const SizedBox(width: 6),
                Text(
                  'SIRADAKİ',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withOpacity(0.8),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _sil(h),
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.delete_outline,
                        color: Colors.white, size: 17),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              emojili(h.title),
              style: TextStyle(
                fontSize: h.title.length > 90
                    ? 15
                    : (h.title.length > 45 ? 16 : 19),
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  hhmm(h.when),
                  style: const TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${gunEtiketi(h.when, now)} • ${_kalanYazi(h.when, now)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withOpacity(0.85),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _bos() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 56, 32, 0),
      child: Column(
        children: [
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              gradient: kGradyan,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: kMor.withOpacity(0.4),
                  blurRadius: 40,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: const Icon(Icons.mic, size: 56, color: Colors.white),
          ),
          const SizedBox(height: 28),
          const Text(
            'Mikrofona bas ve söyle',
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 6),
          const Text(
            'Gün ve saati kendim anlarım',
            style: TextStyle(fontSize: 15, color: kSoluk),
          ),
          const SizedBox(height: 24),
          for (final s in const [
            'Yarın saat 9\'a toptancıyı ara',
            'Haftaya salı akşam 6\'da doktor',
            '2 saat sonra ütüyü kapat',
          ])
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: kYuzey,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFF2B2F3A)),
              ),
              child: Text('“$s”',
                  style: const TextStyle(fontSize: 15, color: Color(0xFFD5D8E3))),
            ),
        ],
      ),
    );
  }

  Widget _sekmeler(int hs, int ns) {
    Widget pil(int i, String ad, int sayi) {
      final secili = _sekme == i;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _sekme = i);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: secili ? kMor : kYuzey,
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Text(
              '$ad${sayi > 0 ? '  $sayi' : ''}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: secili ? Colors.white : kSoluk,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Row(
        children: [
          pil(0, 'Hatırlatmalar', hs),
          const SizedBox(width: 10),
          pil(1, 'Notlar', ns),
        ],
      ),
    );
  }

  Widget _giris(Widget child, {int sira = 0}) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 320 + min(sira, 6) * 45),
      curve: Curves.easeOutCubic,
      builder: (c, v, ch) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 14), child: ch),
      ),
      child: child,
    );
  }

  List<Widget> _notlarGovde(DateTime now) {
    final ara = trLower(_ara.trim());
    final tumAktif = notlar.where((e) => !e.done).toList();
    var aktif = List<Not>.from(tumAktif)
      ..sort((a, b) {
        if (a.pin != b.pin) return a.pin ? -1 : 1;
        return b.createdMs.compareTo(a.createdMs);
      });
    if (ara.isNotEmpty) {
      aktif = aktif.where((e) => trLower(e.text).contains(ara)).toList();
    }
    final biten = notlar.where((e) => e.done).toList()
      ..sort((a, b) => b.doneMs.compareTo(a.doneMs));
    if (tumAktif.isEmpty && biten.isEmpty) return [_notBos()];
    final w = <Widget>[];
    if (tumAktif.length >= 4 || ara.isNotEmpty) {
      w.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: TextField(
          controller: _araC,
          onChanged: (v) => setState(() => _ara = v),
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            hintText: 'Notlarda ara',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 13),
            prefixIcon: const Icon(Icons.search, color: kSoluk),
            suffixIcon: _ara.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close, color: kSoluk),
                    onPressed: () {
                      _araC.clear();
                      setState(() => _ara = '');
                    },
                  ),
          ),
        ),
      ));
    }
    double toplam = 0;
    int say = 0;
    for (final n in aktif) {
      final t = tutarBul(n.text);
      if (t != null) {
        toplam += t;
        say++;
      }
    }
    if (kNotToplamGoster && say > 0) {
      w.add(Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0x33FFB84D), Color(0x1AFF8A5C)],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0x55FFB84D)),
        ),
        child: Row(
          children: [
            const Icon(Icons.payments_outlined, color: kSari, size: 28),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Tutarlı notların toplamı',
                      style: TextStyle(fontSize: 12.5, color: kSoluk)),
                  const SizedBox(height: 2),
                  Text(tlYaz(toplam),
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                ],
              ),
            ),
            Text('$say not',
                style: const TextStyle(fontSize: 13, color: kSoluk)),
          ],
        ),
      ));
    }
    w.add(const SizedBox(height: 6));
    for (int i = 0; i < aktif.length; i++) {
      w.add(_giris(_notSatir(aktif[i], now), sira: i));
    }
    if (aktif.isEmpty) {
      w.add(Padding(
        padding: const EdgeInsets.fromLTRB(32, 30, 32, 10),
        child: Text(ara.isNotEmpty ? 'Eşleşen not yok.' : 'Bekleyen not yok.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: kSoluk)),
      ));
    }
    if (biten.isNotEmpty) {
      w.add(Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 26),
            iconColor: kSoluk,
            collapsedIconColor: kSoluk,
            title: Text('YAPILANLAR (${biten.length})',
                style: const TextStyle(
                    fontSize: 13,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700,
                    color: kSoluk)),
            subtitle: const Text('7 gün saklanır · geri al veya çöp kutusuyla sil',
                style: TextStyle(fontSize: 12, color: kSoluk)),
            children: biten
                .map((n) => Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18)),
                        tileColor: kYuzey,
                        title: Text(emojili(n.text),
                            style: const TextStyle(
                                color: kSoluk,
                                decoration: TextDecoration.lineThrough)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Geri al',
                              icon: const Icon(Icons.undo, color: kSoluk),
                              onPressed: () => _notBitir(n, false),
                            ),
                            IconButton(
                              tooltip: 'Sil',
                              icon: const Icon(Icons.delete_outline,
                                  color: Color(0xFFFF7A7A)),
                              onPressed: () => _notSil([n]),
                            ),
                          ],
                        ),
                        onTap: () => _notBitir(n, false),
                      ),
                    ))
                .toList()
              ..add(Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextButton.icon(
                  onPressed: () => _notSil(List<Not>.from(biten)),
                  icon: const Icon(Icons.delete_sweep_outlined,
                      color: Color(0xFFFF7A7A)),
                  label: const Text('Hepsini sil',
                      style: TextStyle(color: Color(0xFFFF7A7A))),
                ),
              )),
          ),
        ),
      ));
    }
    return w;
  }

  Widget _notBos() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(32, 56, 32, 0),
      child: Column(
        children: [
          Icon(Icons.sticky_note_2_outlined, size: 72, color: kSoluk),
          SizedBox(height: 18),
          Text('Henüz not yok',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
          SizedBox(height: 8),
          Text(
            'Mikrofona bas ve saat söylemeden konuş, not olarak saklanır. '
            'Saat söylersen alarm kurulur.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: kSoluk),
          ),
        ],
      ),
    );
  }

  Widget _notSatir(Not n, DateTime now) {
    final yas = gunFarki(now, n.created);
    final Color yasRenk = yas <= 0 ? kMavi : (yas <= 2 ? kSari : kKirmizi);
    final String etiket =
        yas <= 0 ? 'Bugün' : (yas == 1 ? 'Dün' : '$yas gün önce');
    final kat = katBul(n.text) ?? kKatGenel;
    final double? tutar = kNotToplamGoster ? tutarBul(n.text) : null;
    Widget chip(String t, Color c, {IconData? ikon}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: c.withOpacity(0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (ikon != null) Icon(ikon, size: 12, color: c),
              if (ikon != null) const SizedBox(width: 4),
              Text(t,
                  style: TextStyle(
                      fontSize: 10.5, fontWeight: FontWeight.w700, color: c)),
            ],
          ),
        );
    return Dismissible(
      key: ValueKey('n${n.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3.5),
        decoration: BoxDecoration(
          color: kYesil.withOpacity(0.22),
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 26),
        child: const Icon(Icons.check, color: kYesil),
      ),
      onDismissed: (_) => _notYapildi(n),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3.5),
        child: Material(
          color: kYuzey,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _notDialog(mevcut: n),
            onLongPress: () => _notPinle(n),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: n.pin
                      ? kMor.withOpacity(0.55)
                      : Colors.white.withOpacity(0.05),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(11, 9, 0, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: kat.renk.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(kat.ikon, color: kat.renk, size: 17),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(emojili(n.text),
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                  color: Colors.white)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (n.pin)
                                chip('Sabit', kMor, ikon: Icons.push_pin),
                              chip(etiket, yasRenk),
                              if (tutar != null)
                                chip(tlYaz(tutar), kSari,
                                    ikon: Icons.payments_outlined),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hatırlatma kur',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.alarm_add_outlined,
                        color: kSoluk, size: 19),
                    onPressed: () => _notuHatirlatmayaCevir(n),
                  ),
                  IconButton(
                    tooltip: 'Yapıldı',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.radio_button_unchecked,
                        color: yasRenk, size: 23),
                    onPressed: () => _notYapildi(n),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _daire({
    required double boy,
    required Widget child,
    required VoidCallback onTap,
    Gradient? gradient,
    Color? renk,
    List<BoxShadow>? golge,
    Border? kenar,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: boy,
        height: boy,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: gradient,
          color: renk,
          boxShadow: golge,
          border: kenar,
        ),
        child: Center(child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final aktif = items.where((e) => !e.done).toList()
      ..sort((a, b) => a.whenMs.compareTo(b.whenMs));
    final bitenler = items.where((e) => e.done).toList()
      ..sort((a, b) => b.whenMs.compareTo(a.whenMs));
    final kacan = aktif.where((e) => e.when.isBefore(now)).toList();
    final gelecek = aktif.where((e) => !e.when.isBefore(now)).toList();
    final sirada = gelecek.isEmpty ? null : gelecek.first;
    final kalan = sirada == null
        ? gelecek
        : gelecek.where((e) => e.id != sirada.id).toList();
    final bugun = kalan.where((e) => gunFarki(e.when, now) == 0).toList();
    final yarin = kalan.where((e) => gunFarki(e.when, now) == 1).toList();
    final hafta = kalan
        .where((e) => gunFarki(e.when, now) >= 2 && gunFarki(e.when, now) <= 7)
        .toList();
    final sonra = kalan.where((e) => gunFarki(e.when, now) > 7).toList();

    final govde = <Widget>[
      _baslik(now, aktif.length,
          ozet: _sekme == 1
              ? '${notlar.where((e) => !e.done).length} not · ${aktif.length} hatırlatma'
              : null)
    ];
    if (_uyari) {
      govde.add(GestureDetector(
        onTap: _kurulumAc,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: kKirmizi.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kKirmizi.withOpacity(0.5)),
          ),
          child: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: kKirmizi),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Alarmın çalması için bir izin eksik. Dokun ve düzelt.',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.white54),
            ],
          ),
        ),
      ));
    }
    govde.add(_sekmeler(aktif.length, notlar.where((e) => !e.done).length));
    final icerik = <Widget>[];
    if (_sekme == 1) {
      icerik.addAll(_notlarGovde(now));
    } else if (aktif.isEmpty && bitenler.isEmpty) {
      icerik.add(_bos());
    } else {
      if (sirada != null) icerik.add(_hero(sirada, now));
      icerik.addAll(_bolum('ZAMANI GEÇEN', kacan, now, renk: kKirmizi));
      icerik.addAll(_bolum('BUGÜN', bugun, now));
      icerik.addAll(_bolum('YARIN', yarin, now));
      icerik.addAll(_bolum('BU HAFTA', hafta, now));
      icerik.addAll(_bolum('DAHA SONRA', sonra, now));
      if (bitenler.isNotEmpty) {
        icerik.add(Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 26),
              iconColor: kSoluk,
              collapsedIconColor: kSoluk,
              title: Text('TAMAMLANANLAR (${bitenler.length})',
                  style: const TextStyle(
                      fontSize: 13,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w700,
                      color: kSoluk)),
              children: bitenler.map((h) => _satir(h, now)).toList(),
            ),
          ),
        ));
      }
    }

    govde.add(AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
              .animate(a),
          child: c,
        ),
      ),
      child: Column(
        key: ValueKey(_sekme),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: icerik,
      ),
    ));

    return Scaffold(
      backgroundColor: kArka,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1B1D2B), kArka],
            stops: [0.0, 0.5],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -300 && _sekme == 0) {
                HapticFeedback.selectionClick();
                setState(() => _sekme = 1);
              } else if (v > 300 && _sekme == 1) {
                HapticFeedback.selectionClick();
                setState(() => _sekme = 0);
              }
            },
            child: ListView(
              padding: const EdgeInsets.only(bottom: 170),
              children: govde,
            ),
          ),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _daire(
            boy: 58,
            renk: kYuzey2,
            kenar: Border.all(color: const Color(0xFF353A47)),
            onTap: _elleEkle,
            child: const Icon(Icons.edit_outlined, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 22),
          SizedBox(
            width: 86,
            height: 86,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _nabizAnim,
                    builder: (c, _) {
                      final t = _nabizAnim.value;
                      return Container(
                        width: 86 + 46 * t,
                        height: 86 + 46 * t,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: kMor.withOpacity((1 - t) * 0.55),
                            width: 2,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                _daire(
                  boy: 86,
                  gradient: kGradyan,
                  golge: [
                    BoxShadow(
                      color: kMor.withOpacity(0.6),
                      blurRadius: 32,
                      spreadRadius: 2,
                    ),
                  ],
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    _mikrofon();
                  },
                  child: const Icon(Icons.mic, color: Colors.white, size: 42),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- ses motoru

class Duyum {
  final List<String> adaylar;
  final bool son;
  Duyum(this.adaylar, this.son);
  String get ilk => adaylar.isEmpty ? '' : adaylar.first.trim();
}

class Motor {
  final String id; // boş: telefonun varsayılanı
  final String ad;
  const Motor(this.id, this.ad);
}

/// android_ekler/SesTanima.kt ile konuşur
class SesMotoru {
  static const kanal = MethodChannel('hatirlatici/ses');
  static int _sayac = 0;
  int _no = 0;
  void Function()? onBasladi;
  void Function(Duyum)? onDuyum;
  void Function(String)? onHata;
  void Function(double)? onSeviye;

  void bagla() {
    kanal.setMethodCallHandler((c) async {
      final m = c.arguments as Map;
      if (m['no'] != _no) return;
      final v = m['veri'];
      switch (c.method) {
        case 'basladi':
          onBasladi?.call();
          break;
        case 'taslak':
          onDuyum?.call(Duyum((v as List).cast<String>(), false));
          break;
        case 'kesin':
          onDuyum?.call(Duyum((v as List).cast<String>(), true));
          break;
        case 'hata':
          onHata?.call(v as String);
          break;
        case 'seviye':
          onSeviye?.call((v as num).toDouble());
          break;
      }
    });
  }

  Future<List<Motor>> motorlar() async {
    final l = <Motor>[];
    try {
      final r = await kanal.invokeMethod<List<dynamic>>('motorlar') ?? [];
      for (final e in r) {
        l.add(Motor((e as Map)['id'] as String, e['ad'] as String));
      }
    } catch (_) {}
    return [...l, const Motor('', 'Telefonun varsayılanı')];
  }

  Future<void> dinle(String motor, List<String> ipucu) async {
    _no = ++_sayac;
    await kanal.invokeMethod('dinle', {'motor': motor, 'ipucu': ipucu, 'no': _no});
  }

  Future<void> dur() async {
    try {
      await kanal.invokeMethod('dur');
    } catch (_) {}
  }

  Future<void> iptal() async {
    _no = 0;
    try {
      await kanal.invokeMethod('iptal');
    } catch (_) {}
  }
}

// ---------------------------------------------------------------- ses penceresi

class SesPenceresi extends StatefulWidget {
  const SesPenceresi({super.key});

  @override
  State<SesPenceresi> createState() => _SesPenceresiState();
}

class _SesPenceresiState extends State<SesPenceresi> {
  final SesMotoru _sp = SesMotoru();
  List<Motor> _motorlar = const [Motor('', 'Telefonun varsayılanı')];
  int _motor = 0;
  int _denenen = 1;
  static const _kMotor = 'ses_motoru_v1';
  String _metin = '';
  String _biriken = '';
  String _gecici = '';
  String _mesaj = 'Hazırlanıyor…';
  double _seviye = 0;
  bool _kapandi = false;
  bool _hata = false;
  bool _oturumKelime = false;
  bool _bitisIsleniyor = false;
  bool _dinliyor = false; // bu oturum için "listening" geldi mi
  String _oturumBasi = ''; // oturum başlarken birikmiş metin
  String _sonOturum = ''; // biten son oturumun metni
  bool _kesinGeldi = true; // bu oturumun kesin (düzeltilmiş) metni geldi mi
  bool _bitiriliyor = false;
  Timer? _sus; // sessizlik sayacı
  bool _duzenliyor = false;
  bool _klavye = false; // klavyenin kendi mikrofonuyla yazma
  bool _hazir = false;
  static const _kYontem = 'ses_yontemi_v2';
  String _duzeltmeOncesi = '';
  String _secenekBasi = '';
  List<String> _secenekler = [];
  final TextEditingController _c = TextEditingController();
  KonusmaSozlugu _soz = KonusmaSozlugu.metinlerden(const [], {});

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _yontemOku());
  }

  @override
  void dispose() {
    _kapandi = true;
    try {
      _sp.iptal();
    } catch (_) {}
    _sus?.cancel();
    _c.dispose();
    super.dispose();
  }

  String _birles(String a, String b) {
    if (a.isEmpty) return b;
    if (b.isEmpty) return a;
    return '$a $b';
  }

  // "Bitti": telefon konuşmanın düzeltilmiş son halini birazdan verir.
  // Ham taslağı kaydetmemek için en çok 2 saniye bekle.
  void _bitir() {
    if (_kapandi || _bitiriliyor) return;
    if (_duzenliyor) {
      _duzeltmeyiKaydet();
      return;
    }
    if (_kesinGeldi || !_oturumKelime) {
      _kapat();
      return;
    }
    setState(() {
      _bitiriliyor = true;
      _mesaj = 'Toparlıyorum…';
    });
    try {
      _sp.dur();
    } catch (_) {}
    _sus?.cancel();
    _sus = Timer(const Duration(milliseconds: 1500), _kapat);
  }

  // Son kelimeden sonra kısa bir sessizlik olunca oturumu bitir ki telefon
  // düzeltilmiş metni hemen versin
  void _sessizlikBekle() {
    _sus?.cancel();
    _sus = Timer(const Duration(milliseconds: 1800), () {
      if (_kapandi || _bitiriliyor || _duzenliyor) return;
      _sp.dur();
      // Motor kesin sonucu hiç vermezse eldeki taslakla sürdür
      _sus = Timer(const Duration(milliseconds: 2500), () {
        if (!_kesinGeldi) _oturumBitti();
      });
    });
  }

  // Metin hazır, yeni söz gelmiyorsa kendiliğinden kaydet
  void _otomatikKapat() {
    _sus?.cancel();
    _sus = Timer(Duration(seconds: _secenekler.isEmpty ? 4 : 7), () {
      if (!_bitiriliyor && !_duzenliyor) _kapat();
    });
  }

  // Yeniden dinlemeden önce, yoldaki kesin sonucu en çok 1,2 saniye bekle
  Future<void> _yenidenDinle() async {
    for (int i = 0; i < 12 && !_kesinGeldi; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await _dinle();
  }

  void _kapat() {
    if (_kapandi) return;
    _kapandi = true;
    _sus?.cancel();
    try {
      _sp.dur();
    } catch (_) {}
    final son = _yazi.trim();
    if (mounted) Navigator.of(context).pop(_soz.uygula(son));
  }

  // Parçalı gelen sayılar ekranda da düzgün görünsün
  String get _yazi => sayiDuzelt(_metin);

  void _duzeltmeyeBasla() {
    if (_kapandi || _bitiriliyor || _duzenliyor || _metin.trim().isEmpty) return;
    try {
      _sp.iptal();
    } catch (_) {}
    _sus?.cancel();
    _duzeltmeOncesi = _yazi.trim();
    _c.text = _duzeltmeOncesi;
    _c.selection = TextSelection.collapsed(offset: _c.text.length);
    setState(() {
      _duzenliyor = true;
      _hata = false;
      _seviye = 0;
      _secenekler = [];
      _mesaj = 'Yanlış yeri düzelt, sonra Kaydet';
    });
  }

  // Klavyenin mikrofonu (SwiftKey, Gboard...) uygulamanınkinden iyi olabilir:
  // hangisi seçildiyse sonraki açılışta da o gelir.
  Future<void> _yontemOku() async {
    var klavye = false;
    try {
      final p = await SharedPreferences.getInstance();
      klavye = (p.getString(_kYontem) ?? 'mikrofon') == 'klavye';
    } catch (_) {}
    if (!mounted || _kapandi) return;
    _yontemUygula(klavye);
  }

  void _yontemUygula(bool klavye) {
    _sus?.cancel();
    if (klavye) {
      try {
        _sp.iptal();
      } catch (_) {}
      _duzeltmeOncesi = '';
      _c.text = _yazi.trim();
      _c.selection = TextSelection.collapsed(offset: _c.text.length);
      setState(() {
        _hazir = true;
        _klavye = true;
        _duzenliyor = true;
        _hata = false;
        _secenekler = [];
        _mesaj = 'Klavyendeki mikrofona dokun ve konuş';
      });
    } else {
      setState(() {
        _hazir = true;
        _klavye = false;
        _duzenliyor = false;
        _denenen = 1;
      });
      _basla();
    }
  }

  Future<void> _yontemDegistir(bool klavye) async {
    if (_kapandi || _bitiriliyor) return;
    HapticFeedback.selectionClick();
    _yontemUygula(klavye);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kYontem, klavye ? 'klavye' : 'mikrofon');
    } catch (_) {}
  }

  void _duzeltmeyiKaydet() {
    final yeni = _c.text.trim();
    if (yeni.isEmpty) return;
    if (!_klavye && _soz.ogren(_duzeltmeOncesi, yeni)) _soz.kaydet();
    _kapandi = true;
    Navigator.of(context).pop(sayiDuzelt(yeni));
  }

  // Kesin sonuçtaki adaylardan en uygununu al, diğerlerini seçenek göster
  void _kesinIsle(Duyum r) {
    final adaylar = <String>[];
    final gorulen = <String>{};
    for (final a in r.adaylar) {
      // biçimleme cümle sonuna nokta koyabiliyor
      final t = sayiDuzelt(a.trim().replaceFirst(RegExp(r'[.,;]+$'), ''));
      if (t.isNotEmpty && gorulen.add(_kelimeler(t).join(' '))) adaylar.add(t);
    }
    if (adaylar.isEmpty) return;
    final secilen = _soz.uygula(_soz.sec(adaylar, DateTime.now()));
    _sonOturum = r.ilk;
    _oturumKelime = true;
    _kesinGeldi = true;
    _gecici = '';
    setState(() {
      _secenekBasi = _oturumBasi;
      _secenekler = adaylar.where((e) => e != secilen).take(3).toList();
      _biriken = _birles(_oturumBasi, secilen);
      _metin = _biriken;
    });
  }

  void _secenekSec(String t) {
    if (_kapandi || _bitiriliyor) return;
    HapticFeedback.selectionClick();
    final eski = _metin;
    setState(() {
      _biriken = _birles(_secenekBasi, t);
      _oturumBasi = _biriken;
      _metin = _biriken;
      _secenekler = [];
    });
    _otomatikKapat();
    if (_soz.ogren(eski, _metin)) _soz.kaydet();
  }

  void _basarisiz(String m) {
    if (!mounted || _kapandi) return;
    if (_duzenliyor) return;
    if (_metin.trim().isNotEmpty) {
      _kapat();
      return;
    }
    setState(() {
      _hata = true;
      _mesaj = m;
    });
  }

  // Bir dinleme oturumu bitti. Konuşma sürüyor olabilir: yeniden dinle.
  // Art arda sessiz bir oturum olursa (kullanıcı bitirdi) kaydı kapat.
  void _oturumBitti() {
    if (_kapandi || !mounted || _bitisIsleniyor) return;
    if (_bitiriliyor || _duzenliyor) return;
    _bitisIsleniyor = true;
    if (_gecici.trim().isNotEmpty) {
      _sonOturum = _gecici.trim();
      _biriken = _birles(_oturumBasi, _sonOturum);
      _gecici = '';
      _oturumKelime = true;
    }
    if (_biriken.trim().isEmpty) {
      _basarisiz('Ses duyamadım. Tekrar dene.');
      return;
    }
    setState(() => _metin = _biriken);
    if (!_oturumKelime) {
      _kapat();
      return;
    }
    setState(() => _mesaj = 'Devam et ya da "Bitti"ye dokun. Yanlışsa yazıya dokun.');
    _sus?.cancel();
    _yenidenDinle();
  }

  void _sonuc(Duyum r) {
    if (!mounted || _kapandi || _duzenliyor) return;
    final w = r.ilk;
    // Önceki oturumun sonucu yeni oturumda tekrar geldiyse yazma
    if (!_dinliyor && _kesinGeldi && w.isNotEmpty && w == _sonOturum) return;
    if (_bitiriliyor) {
      if (r.son) {
        if (w.isNotEmpty) _kesinIsle(r);
        _kapat();
      }
      return;
    }
    if (_bitisIsleniyor) {
      // Oturum kapandıktan sonra gelen kesin sonuç: ekleme, yerine koy
      if (!r.son || w.isEmpty) return;
      _kesinIsle(r);
      if (_hata) {
        _hata = false;
        _bitisIsleniyor = false;
        _oturumBitti();
      }
      return;
    }
    if (r.son) {
      if (w.isNotEmpty) _kesinIsle(r);
      _oturumBitti();
      return;
    }
    if (w.isEmpty) return;
    _sessizlikBekle();
    _oturumKelime = true;
    _kesinGeldi = false;
    setState(() {
      _secenekler = [];
      _gecici = w;
      _metin = _birles(_oturumBasi, w);
    });
  }

  Future<void> _dinle() async {
    if (!mounted || _kapandi || _bitiriliyor || _duzenliyor) return;
    _bitisIsleniyor = false;
    _oturumKelime = false;
    _dinliyor = false;
    _kesinGeldi = true;
    _oturumBasi = _biriken;
    if (_biriken.isNotEmpty) _otomatikKapat();
    try {
      await _sp.dinle(_motorlar[_motor].id, _soz.ipucu);
    } catch (_) {
      if (!_sonrakiMotor()) _oturumBitti();
    }
  }

  // Seçili motor hiç çalışmıyorsa sıradakini dene
  bool _sonrakiMotor() {
    if (_metin.isNotEmpty || _denenen >= _motorlar.length) return false;
    if (_kapandi || _duzenliyor || !mounted) return false;
    _denenen++;
    setState(() => _motor = (_motor + 1) % _motorlar.length);
    Future<void>.delayed(const Duration(milliseconds: 200), _dinle);
    return true;
  }

  Future<void> _motorDegistir() async {
    if (_kapandi || _bitiriliyor || _motorlar.length < 2) return;
    HapticFeedback.selectionClick();
    _sus?.cancel();
    await _sp.iptal();
    if (!mounted) return;
    setState(() {
      _motor = (_motor + 1) % _motorlar.length;
      _denenen = _motorlar.length; // elle seçilen motorda kal
    });
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kMotor, _motorlar[_motor].id);
    } catch (_) {}
    _basla();
  }

  Future<void> _basla() async {
    if (!mounted) return;
    setState(() {
      _hata = false;
      _metin = '';
      _biriken = '';
      _gecici = '';
      _oturumBasi = '';
      _sonOturum = '';
      _mesaj = 'Hazırlanıyor…';
    });
    _sp.onBasladi = () {
      _dinliyor = true;
      // Mikrofon gerçekten açılınca söyle ki cümlenin başı kaybolmasın
      if (mounted && !_kapandi && !_duzenliyor && _metin.isEmpty) {
        setState(() => _mesaj = 'Dinliyorum… konuş');
      }
    };
    _sp.onDuyum = _sonuc;
    _sp.onSeviye = (v) {
      if (mounted && !_kapandi && !_duzenliyor) setState(() => _seviye = v);
    };
    _sp.onHata = (m) {
      if (_kapandi || !mounted || _duzenliyor) return;
      if (_bitiriliyor) {
        _kapat();
        return;
      }
      if (m == 'no_match' || m == 'speech_timeout') {
        _oturumBitti();
      } else if (m != 'network' && _sonrakiMotor()) {
        return;
      } else if (m == 'network') {
        _basarisiz('İnternete ulaşamadım. Bağlantını kontrol edip tekrar dene.');
      } else if (m == 'permission') {
        _basarisiz('Google uygulamasına mikrofon izni ver ya da ses motorunu değiştir.');
      } else if (m == 'language') {
        _basarisiz('Bu ses motorunda Türkçe yok. Aşağıdan motoru değiştir.');
      } else {
        _oturumBitti();
      }
    };
    _sp.bagla();
    // Mikrofonu bekletmemek için sözlük arkadan yüklensin
    KonusmaSozlugu.yukle().then((v) => _soz = v);
    bool ok = false;
    try {
      // Mikrofon izni bu paketle istenir
      ok = await stt.SpeechToText().initialize();
      if (_motorlar.length < 2) {
        final l = await _sp.motorlar();
        final p = await SharedPreferences.getInstance();
        final i = l.indexWhere((e) => e.id == p.getString(_kMotor));
        _motorlar = l;
        _motor = i < 0 ? 0 : i;
      }
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      _basarisiz(
          'Mikrofon izni verilmedi ya da ses tanıma kapalı. Telefon ayarlarından izin ver.');
      return;
    }
    if (!mounted || _kapandi) return;
    await _dinle();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final boy = 96.0 + max(0.0, min(10.0, _seviye)) * 6.0;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            24, 24, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_hazir && !_duzenliyor) SizedBox(
              height: 170,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: boy,
                  height: boy,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: _hata ? null : kGradyan,
                    color: _hata ? cs.errorContainer : null,
                    boxShadow: [
                      BoxShadow(
                        color: (_hata ? kKirmizi : kMor).withOpacity(0.5),
                        blurRadius: 30 + _seviye.clamp(0.0, 10.0) * 3,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    _hata ? Icons.mic_off : Icons.mic,
                    size: 48,
                    color: _hata ? cs.onErrorContainer : Colors.white,
                  ),
                ),
              ),
            ),
            Text(_mesaj, style: TextStyle(color: cs.outline, fontSize: 15)),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: _duzenliyor
                  ? TextField(
                      controller: _c,
                      autofocus: true,
                      minLines: _klavye ? 2 : 1,
                      maxLines: 5,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _duzeltmeyiKaydet(),
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.sentences,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w600),
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _duzeltmeyeBasla,
                      child: Text(
                        _yazi,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w600),
                      ),
                    ),
            ),
            if (_duzenliyor && sayiDuzelt(_c.text.trim()) != _c.text.trim())
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Kaydedilecek: ${sayiDuzelt(_c.text.trim())}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: kYesil,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
              ),
            if (_hazir && (_klavye || !_duzenliyor))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton.icon(
                  icon: Icon(_klavye ? Icons.mic : Icons.keyboard_outlined,
                      size: 20),
                  label: Text(
                      _klavye
                          ? 'Uygulamanın mikrofonunu kullan'
                          : 'Klavyeyle yaz',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: () => _yontemDegistir(!_klavye),
                ),
              ),
            if (_hazir && !_duzenliyor && _motorlar.length > 1)
              TextButton(
                onPressed: _motorDegistir,
                child: Text('Ses motoru: ${_motorlar[_motor].ad} · Değiştir',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.outline, fontSize: 13)),
              ),
            if (_secenekler.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Yoksa bunu mu dedin?',
                  style: TextStyle(color: cs.outline, fontSize: 13)),
              const SizedBox(height: 6),
              for (final t in _secenekler)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: kYuzey2,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _secenekSec(t),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        child: Text(t,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _kapandi = true;
                      Navigator.of(context).pop();
                    },
                    child: const Text('Vazgeç'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _hata
                        ? () {
                            _kapandi = false;
                            _basla();
                          }
                        : _bitir,
                    child: Text(_hata
                        ? 'Tekrar dene'
                        : (_duzenliyor ? 'Kaydet' : 'Bitti')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- düzenleme penceresi

class Taslak {
  final String baslik;
  final DateTime zaman;
  final bool erken;
  final bool not;
  Taslak(this.baslik, this.zaman, this.erken, {this.not = false});
}

class DuzenlePenceresi extends StatefulWidget {
  final String baslik;
  final DateTime? zaman;
  final bool? erken;
  final String? duyulan;
  final bool notOlabilir;
  const DuzenlePenceresi({
    super.key,
    required this.baslik,
    required this.zaman,
    this.erken,
    this.duyulan,
    this.notOlabilir = false,
  });

  @override
  State<DuzenlePenceresi> createState() => _DuzenlePenceresiState();
}

class _DuzenlePenceresiState extends State<DuzenlePenceresi> {
  late final TextEditingController _c;
  late DateTime _zaman;
  late bool _zamanBelli;
  late bool _erken;
  bool _erkenElle = false;

  @override
  void initState() {
    super.initState();
    _c = TextEditingController(text: widget.baslik);
    final now = DateTime.now();
    _zamanBelli = widget.zaman != null;
    _zaman = widget.zaman ??
        DateTime(now.year, now.month, now.day, now.hour + 1, 0);
    _erkenElle = widget.erken != null;
    _erken = widget.erken ?? _otoErken();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool _otoErken() =>
      _zamanBelli && _zaman.difference(DateTime.now()) >= const Duration(hours: 36);

  void _zamanDegisti(DateTime z) {
    setState(() {
      _zaman = z;
      _zamanBelli = true;
      if (!_erkenElle) _erken = _otoErken();
    });
  }

  Future<void> _tarihSec() async {
    final bugun = DateTime.now();
    final ilk = DateTime(bugun.year, bugun.month, bugun.day);
    var baslangic = DateTime(_zaman.year, _zaman.month, _zaman.day);
    if (baslangic.isBefore(ilk)) baslangic = ilk;
    final sonGun = DateTime(bugun.year + 3, 12, 31);
    if (baslangic.isAfter(sonGun)) baslangic = sonGun;
    final d = await showDatePicker(
      context: context,
      initialDate: baslangic,
      firstDate: ilk,
      lastDate: sonGun,
      helpText: 'Hangi gün?',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
    );
    if (d == null) return;
    _zamanDegisti(DateTime(d.year, d.month, d.day, _zaman.hour, _zaman.minute));
  }

  Future<void> _saatSec() async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _zaman.hour, minute: _zaman.minute),
      helpText: 'Saat kaç?',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    _zamanDegisti(DateTime(_zaman.year, _zaman.month, _zaman.day, t.hour, t.minute));
  }

  Widget _hizli(String ad, DateTime Function(DateTime) f) {
    return ActionChip(
      label: Text(ad),
      onPressed: () => _zamanDegisti(f(DateTime.now())),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final gecmis = !_zaman.isAfter(now);
    final gecerli = _c.text.trim().isNotEmpty && _zamanBelli && !gecmis;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.duyulan != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('Duydum: “${widget.duyulan}”',
                      style: TextStyle(color: cs.outline)),
                ),
              TextField(
                controller: _c,
                autofocus: widget.baslik.isEmpty,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 20),
                decoration: const InputDecoration(
                  labelText: 'Ne yapılacak?',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              if (!_zamanBelli)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Zamanı anlayamadım, aşağıdan seç.',
                      style: TextStyle(color: cs.error)),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today, size: 18),
                      onPressed: _tarihSec,
                      label: Text(_zamanBelli ? gunEtiketi(_zaman, now) : 'Gün seç'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.access_time, size: 18),
                      onPressed: _saatSec,
                      label: Text(_zamanBelli ? hhmm(_zaman) : 'Saat seç'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  _hizli('10 dk', (n) => n.add(const Duration(minutes: 10))),
                  _hizli('1 saat', (n) => n.add(const Duration(hours: 1))),
                  _hizli('Bu akşam',
                      (n) => DateTime(n.year, n.month, n.day, 20, 0)),
                  _hizli('Yarın sabah',
                      (n) => DateTime(n.year, n.month, n.day + 1, 9, 0)),
                  _hizli('Haftaya',
                      (n) => DateTime(n.year, n.month, n.day + 7, 9, 0)),
                ],
              ),
              if (gecmis && _zamanBelli)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Bu zaman geçmişte, başka bir zaman seç.',
                      style: TextStyle(color: cs.error)),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bir gün önce de haber ver'),
                subtitle: const Text('Önceki akşam saat 20:00'),
                value: _erken,
                onChanged: (v) => setState(() {
                  _erken = v;
                  _erkenElle = true;
                }),
              ),
              if (widget.notOlabilir)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: TextButton.icon(
                    icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                    label: const Text('Saat yok, not olarak sakla'),
                    onPressed: _c.text.trim().isEmpty
                        ? null
                        : () => Navigator.of(context).pop(
                              Taslak(_c.text.trim(), DateTime.now(), false,
                                  not: true),
                            ),
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Vazgeç'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: gecerli
                          ? () {
                              // Pencere açıkken saat geçmiş olabilir
                              if (!_zaman.isAfter(DateTime.now())) {
                                setState(() {});
                                return;
                              }
                              Navigator.of(context).pop(
                                Taslak(_c.text.trim(), _zaman, _erken),
                              );
                            }
                          : null,
                      child: const Text('Kaydet'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- telefon ayarları

class KurulumPenceresi extends StatefulWidget {
  const KurulumPenceresi({super.key});

  @override
  State<KurulumPenceresi> createState() => _KurulumPenceresiState();
}

class _KurulumPenceresiState extends State<KurulumPenceresi>
    with WidgetsBindingObserver {
  bool? _bildirim;
  bool? _alarm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _kontrol();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _kontrol();
  }

  AndroidFlutterLocalNotificationsPlugin? get _a => plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<void> _kontrol() async {
    try {
      final n = await _a?.areNotificationsEnabled();
      final e = await _a?.canScheduleExactNotifications();
      if (mounted) {
        setState(() {
          _bildirim = n;
          _alarm = e;
        });
      }
    } catch (_) {}
  }

  Future<void> _intent(String action, {String? data}) async {
    try {
      await AndroidIntent(action: action, data: data).launch();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Bu ayar sayfası telefonunda açılmadı. '
                'Ayarlar > Uygulamalar > Hatırlatıcı yolunu dene.')));
      }
    }
  }

  Widget _madde({
    required String baslik,
    required String aciklama,
    required String buton,
    required VoidCallback onPressed,
    bool? tamam,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            tamam == null
                ? Icons.info_outline
                : (tamam ? Icons.check_circle : Icons.error_outline),
            color: tamam == null ? cs.outline : (tamam ? Colors.green : cs.error),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(baslik,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(aciklama, style: TextStyle(color: cs.outline, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (tamam != true)
            FilledButton.tonal(onPressed: onPressed, child: Text(buton)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Alarmın unutulmaması için',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Bu dört ayarı bir kez yap, sonra hiç dokunma.'),
            const SizedBox(height: 8),
            _madde(
              baslik: '1. Bildirim izni',
              aciklama: 'Hatırlatma görünsün ve çalsın',
              buton: 'İzin ver',
              tamam: _bildirim,
              onPressed: () async {
                await _a?.requestNotificationsPermission();
                _kontrol();
              },
            ),
            _madde(
              baslik: '2. Tam zamanında alarm',
              aciklama: 'Saati dakikası dakikasına tutsun',
              buton: 'İzin ver',
              tamam: _alarm,
              onPressed: () async {
                await _a?.requestExactAlarmsPermission();
                _kontrol();
              },
            ),
            _madde(
              baslik: '3. Pil kısıtlaması yok',
              aciklama:
                  'Açılan listede Hatırlatıcı’yı bul, “Kısıtlama yok / Optimize etme” seç',
              buton: 'Aç',
              onPressed: () =>
                  _intent('android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS'),
            ),
            _madde(
              baslik: '4. Kilit ekranında aç',
              aciklama: 'Ekran kilitliyken alarm ekranı açılsın (Android 14)',
              buton: 'Aç',
              onPressed: () => _intent(
                'android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT',
                data: 'package:$kPaket',
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.volume_up),
                label: const Text('Dene: 6 saniye sonra alarm çalsın'),
                onPressed: () async {
                  final nav = ScaffoldMessenger.of(context);
                  try {
                    await alarmDurdur(999998);
                    await alm.Alarm.set(
                      alarmSettings: alarmAyari(
                        999998,
                        DateTime.now().add(const Duration(seconds: 6)),
                        'Deneme hatırlatması',
                      ),
                    );
                  } catch (e) {
                    nav.showSnackBar(SnackBar(content: Text('Hata: $e')));
                    return;
                  }
                  if (!mounted) return;
                  await showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (c) => AlertDialog(
                      title: const Text('Alarm 6 saniye sonra çalacak'),
                      content: const Text(
                          'Telefonu sessizde bırak. Çalınca aşağıdaki tuşla durdur.'),
                      actions: [
                        FilledButton(
                          onPressed: () async {
                            await alarmDurdur(999998);
                            if (c.mounted) Navigator.of(c).pop();
                          },
                          child: const Text('Durdur'),
                        ),
                      ],
                    ),
                  );
                  await alarmDurdur(999998);
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Samsung, Xiaomi, Huawei gibi telefonlarda ayrıca “uyku moduna alınan '
              'uygulamalar” listesinden Hatırlatıcı’yı çıkar.',
              style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
