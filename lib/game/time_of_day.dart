import 'dart:math' as math;
import 'dart:ui' show Color, lerpDouble;

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'package:vector_math/vector_math_64.dart' show Vector3;

import 'season.dart';

/// ============================================================================
/// ВРЕМЯ СУТОК — по часам телефона: рассвет, день, закат, сумерки, ночь
/// ============================================================================
///
/// Остров классики запечён с дневным светом и рисуется без света движка.
/// Время суток ложится ПОВЕРХ: небо (свои панорамы, соседние смешиваются),
/// тон мира (тёплый на рассвете и закате, холодный лунный ночью — им красится
/// и остров, и змейка), свет змейки, туман и фон. Огни ночи (светлячки,
/// светящиеся грибы, яблоко) тон не трогает — они горят, а свечение даёт им
/// ореол.
///
/// Ключевые моменты дня — [kDayKeys]; между соседними — плавная смесь по
/// минутам, поэтому смена идёт вживую и незаметно, как в жизни.

/// Один ключевой момент дня.
class DayKey {
  const DayKey({
    required this.minute,
    required this.sky,
    required this.tint,
    Color? shadowTint,
    this.saturation = 1.0,
    required this.sunColor,
    required this.sun,
    required this.ambient,
    required this.ambientSky,
    required this.ambientGround,
    required this.sunElevation,
    required this.sunAzimuth,
    required this.fog,
    required this.night,
    required this.bloom,
  }) : shadowTint = shadowTint ?? tint;

  /// Тот же момент в другую минуту суток (сутки по дате — [dayKeysFor]).
  DayKey at(int m) => DayKey(
        minute: m,
        sky: sky,
        tint: tint,
        shadowTint: shadowTint,
        saturation: saturation,
        sunColor: sunColor,
        sun: sun,
        ambient: ambient,
        ambientSky: ambientSky,
        ambientGround: ambientGround,
        sunElevation: sunElevation,
        sunAzimuth: sunAzimuth,
        fog: fog,
        night: night,
        bloom: bloom,
      );

  /// Минута суток 0..1440.
  final int minute;

  /// Панорама неба: `assets/sky/sky_{sky}.png`.
  final String sky;

  /// Тон мира: множитель цвета всей сцены, кроме неба и огней. [tint] —
  /// освещённого, [shadowTint] — теней (закат: тёплый свет, сиреневые тени).
  final Color tint;
  final Color shadowTint;

  /// Насыщенность мира (ночью цвета блекнут — так видит глаз в темноте).
  final double saturation;

  /// Свет змейки и еды.
  final Color sunColor;
  final double sun, ambient;
  final Color ambientSky, ambientGround;

  /// Солнце: высота над горизонтом и азимут, градусы. Азимут утра, вечера и
  /// ночи — по солнцу и луне НА ПАНОРАМЕ неба этого часа (камера классики
  /// смотрит на них): тени ложатся от видимого светила. Днём солнце на небе
  /// выше кадра — там азимут подобран под свет змейки (швы между звеньями).
  /// Высота у горизонта — не меньше 8–12°: при настоящих 2–6° тень бусины
  /// вытягивалась на полполя.
  final double sunElevation, sunAzimuth;

  /// Туман — сшит с горизонтом неба этого часа.
  final Color fog;

  /// Сила ночной магии 0..1: светлячки, светящиеся грибы, свечение яблока.
  final double night;

  /// Сила свечения (bloom).
  final double bloom;
}

/// Ключевые моменты — для РАВНОДЕНСТВИЯ (восход 6:30, закат 18:15). Первый и
/// последний — одна и та же ночь (полночь), чтобы сутки замыкались без
/// скачка. На конкретную дату они сдвигаются за восходом и закатом
/// ([dayKeysFor]).
final List<DayKey> kDayKeys = [
  _night(0),
  _night(4 * 60 + 40),
  DayKey(
    minute: 5 * 60 + 40,
    sky: 'dusk',
    tint: Color(0xFFB4A0DA),
    shadowTint: Color(0xFF464488),
    saturation: 0.75,
    sunColor: Color(0xFFFFB9A0),
    sun: 0.30,
    ambient: 0.36,
    ambientSky: Color(0xFF9C8FD0),
    ambientGround: Color(0xFF5E4E7A),
    sunElevation: 8,
    sunAzimuth: 333,
    fog: Color(0xFF8C7FB8),
    night: 0.6,
    bloom: 0.7,
  ),
  DayKey(
    minute: 6 * 60 + 30,
    sky: 'dawn',
    tint: Color(0xFFFFE2CC),
    shadowTint: Color(0xFF9C88D0),
    saturation: 1.0,
    sunColor: Color(0xFFFFC79A),
    sun: 0.55,
    ambient: 0.40,
    ambientSky: Color(0xFFE6C9E6),
    ambientGround: Color(0xFFC9A98C),
    sunElevation: 12,
    sunAzimuth: 333,
    fog: Color(0xFFFFC4A6),
    night: 0.0,
    bloom: 0.6,
  ),
  _day(8 * 60 + 30),
  _day(16 * 60 + 30),
  DayKey(
    minute: 18 * 60 + 15,
    sky: 'sunset',
    tint: Color(0xFFFF9488),
    shadowTint: Color(0xFF5E4490),
    saturation: 0.9,
    sunColor: Color(0xFFFFA860),
    sun: 0.62,
    ambient: 0.38,
    ambientSky: Color(0xFFE09AB4),
    ambientGround: Color(0xFFB9785C),
    sunElevation: 12,
    sunAzimuth: 153,
    fog: Color(0xFFFF9E6E),
    night: 0.0,
    bloom: 0.65,
  ),
  DayKey(
    minute: 19 * 60 + 25,
    sky: 'dusk',
    tint: Color(0xFFA898D0),
    shadowTint: Color(0xFF34347E),
    saturation: 0.75,
    sunColor: Color(0xFFFF9A84),
    sun: 0.25,
    ambient: 0.34,
    ambientSky: Color(0xFF8A7CC8),
    ambientGround: Color(0xFF4E3F6E),
    sunElevation: 10,
    sunAzimuth: 160,
    fog: Color(0xFF6E5C9C),
    night: 0.55,
    bloom: 0.75,
  ),
  _night(20 * 60 + 40),
  _night(24 * 60),
];

/// Ночь — лунная: мир темнеет и синеет, цвета блекнут, а огни (светлячки,
/// шляпки грибов, цветы, яблоко) тона не берут — горят на синем. Змейке луна
/// светит сильнее дневного «солнца» по доле: иначе на тёмном поле её не видно.
DayKey _night(int minute) => DayKey(
  minute: minute,
  sky: 'night',
  tint: const Color(0xFF5468B8),
  shadowTint: const Color(0xFF1A2452),
  saturation: 0.6,
  sunColor: const Color(0xFFA8BCFF),
  sun: 0.5,
  ambient: 0.38,
  ambientSky: const Color(0xFF6C80C8),
  ambientGround: const Color(0xFF2E3560),
  sunElevation: 35,
  sunAzimuth: 189,
  fog: const Color(0xFF1E2C5C),
  night: 1.0,
  bloom: 0.8,
);

/// Сутки на дату [date]: те же моменты, привязанные к восходу и закату этого
/// дня ([sunTimes]). Зимой ночь наступает к семи вечера, летом — к десяти.
List<DayKey> dayKeysFor(DateTime date) {
  final key = date.year * 1000 + date.difference(DateTime(date.year)).inDays;
  final hit = _keysCache;
  if (hit != null && hit.$1 == key) return hit.$2;
  final (rise, set) = sunTimes(date);
  final sr = rise.round(), ss = set.round();
  // Сдвиг каждого момента от восхода или заката — как в шаблоне
  // (равноденствие: восход 6:30, закат 18:15).
  final minutes = [
    0,
    sr - 110, // конец ночи
    sr - 50, // предрассветные сумерки
    sr, // рассвет
    sr + 120, // день
    ss - 105, // день кончается
    ss, // закат
    ss + 70, // сумерки
    ss + 145, // ночь
    24 * 60,
  ];
  final keys = [
    for (var i = 0; i < kDayKeys.length; i++) kDayKeys[i].at(minutes[i]),
  ];
  _keysCache = (key, keys);
  return keys;
}

(int, List<DayKey>)? _keysCache;

/// День — нынешний вид классики: тон белый (остров как запечён), свет змейки
/// прежний (см. SnakeGame._snakeGraphics).
DayKey _day(int minute) => DayKey(
  minute: minute,
  sky: 'day',
  tint: const Color(0xFFFFFFFF),
  sunColor: const Color(0xFFFFF6E2),
  sun: 0.62,
  ambient: 0.45,
  ambientSky: const Color(0xFFDCEBFF),
  ambientGround: const Color(0xFFC2C79A),
  // Как в SnakeGame._snakeGraphics: «от солнца» (−0.35, −0.70, −0.62).
  sunElevation: 44,
  sunAzimuth: 30,
  fog: const Color(0xFFCDEBFF),
  night: 0.0,
  bloom: 0.55,
);

/// Состояние неба и света на конкретную минуту — уже смешанное.
class DayLook {
  DayLook._(this.a, this.b, this.t, this.season);

  /// Соседние ключевые моменты и доля второго (0..1, сглаженная).
  final DayKey a, b;
  final double t;

  /// Время года: красит тон дня ([SeasonStyle]).
  final Season season;

  String get skyA => a.sky;
  String get skyB => b.sky;

  /// Доля неба [skyB]; 0, если небо одно и то же.
  double get skyMix => a.sky == b.sky ? 0.0 : t;

  Color get tint =>
      _times(Color.lerp(a.tint, b.tint, t)!, kSeasonStyles[season]!.tint);
  Color get shadowTint => _times(Color.lerp(a.shadowTint, b.shadowTint, t)!,
      kSeasonStyles[season]!.shadowTint);

  static Color _times(Color x, Color y) =>
      Color.from(alpha: 1, red: x.r * y.r, green: x.g * y.g, blue: x.b * y.b);
  double get saturation => lerpDouble(a.saturation, b.saturation, t)!;
  Color get sunColor => Color.lerp(a.sunColor, b.sunColor, t)!;
  double get sun => lerpDouble(a.sun, b.sun, t)!;
  double get ambient => lerpDouble(a.ambient, b.ambient, t)!;
  Color get ambientSky => Color.lerp(a.ambientSky, b.ambientSky, t)!;
  Color get ambientGround => Color.lerp(a.ambientGround, b.ambientGround, t)!;
  Color get fog => Color.lerp(a.fog, b.fog, t)!;
  double get night => lerpDouble(a.night, b.night, t)!;
  double get bloom => lerpDouble(a.bloom, b.bloom, t)!;

  /// Плотность тени солнца: днём плотная, ночью от луны — бледная.
  double get shadowStrength => lerpDouble(0.5, 0.28, night)!;

  /// Куда светит солнце (вектор «от солнца»), для света змейки.
  Vector3 get sunDirection {
    final el = lerpDouble(a.sunElevation, b.sunElevation, t)! * math.pi / 180;
    final az = _lerpAngle(a.sunAzimuth, b.sunAzimuth, t) * math.pi / 180;
    return Vector3(
      -math.cos(el) * math.sin(az),
      -math.sin(el),
      -math.cos(el) * math.cos(az),
    );
  }

  static double _lerpAngle(double x, double y, double t) {
    var d = (y - x) % 360;
    if (d > 180) d -= 360;
    return x + d * t;
  }

  /// Вид на минуту суток [minute] (0..1440) дня [date] (по умолчанию —
  /// сегодня, [SeasonClock.today]).
  factory DayLook.at(double minute, [DateTime? date]) {
    final d = date ?? SeasonClock.today();
    final keys = dayKeysFor(d);
    final season = SeasonClock.current();
    final m = minute % 1440;
    for (var i = 0; i < keys.length - 1; i++) {
      final a = keys[i], b = keys[i + 1];
      if (m >= a.minute && m <= b.minute) {
        final raw = (m - a.minute) / math.max(1, b.minute - a.minute);
        // Сглаживание: смена ускоряется в середине перехода, у ключей — плато.
        return DayLook._(a, b, raw * raw * (3 - 2 * raw), season);
      }
    }
    return DayLook._(keys.first, keys.first, 0, season);
  }

  /// Минута ключевого момента [index] ([kDayKeys]) сегодня — для выбора
  /// «Рассвет», «Закат»… в настройках: вид ровно такой, каким его задумали.
  static double keyMinute(int index) =>
      dayKeysFor(SeasonClock.today())[index].minute.toDouble();

  /// Вид на текущий час телефона.
  factory DayLook.now([DateTime? clock]) {
    final c = clock ?? DateTime.now();
    return DayLook.at(c.hour * 60 + c.minute + c.second / 60);
  }

  /// Вид, который игра показывает сейчас: выбранное в настройках время
  /// ([overrideMinute]), иначе — часы телефона. Для снимков и проверок время
  /// задаётся сборкой: `--dart-define=SNAKE_CLOCK=19:10`.
  factory DayLook.current() {
    final m = overrideMinute ?? _defineMinute;
    return m != null ? DayLook.at(m) : DayLook.now();
  }

  /// Время суток, выбранное игроком (минуты 0..1440); null — по часам.
  static double? get overrideMinute => _override;
  static set overrideMinute(double? m) {
    if (m == _override) return;
    _override = m;
    changes.value++;
  }

  static double? _override;

  /// Тикает, когда игрок сменил время в настройках: меню и мир
  /// перекрашиваются сразу, а не на следующей минуте.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// Небо меню (главная, настройки, заставка) этого часа: смесь тех же
  /// панорам, что у мира.
  UiSky get uiSky =>
      UiSky.lerp(kUiSkies[skyA]!, kUiSkies[skyB]!, skyMix, night);

  static const String _kClock = String.fromEnvironment('SNAKE_CLOCK');
  static final double? _defineMinute = () {
    final p = _kClock.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return h == null || m == null ? null : (h * 60 + m).toDouble();
  }();

  /// Тот же ли вид для света и неба (чтобы не пересобирать небо зря).
  String get skyKey => '$skyA>$skyB@${(skyMix * 50).round()}';
}

/// Небо меню — плоский градиент с облаками (рисует SkyBackdrop), цвета —
/// с панорам неба мира, чтобы меню и игра жили в одном часе.
class UiSky {
  const UiSky({
    required this.top,
    required this.mid,
    required this.low,
    required this.cloud,
    required this.cloudShade,
    this.cloudAlpha = 1.0,
    this.stars = 0.0,
  });

  final Color top, mid, low;

  /// Облака: тело и подбрюшье, прозрачность (ночью — дымка).
  final Color cloud, cloudShade;
  final double cloudAlpha;

  /// Звёзды и луна 0..1.
  final double stars;

  static UiSky lerp(UiSky a, UiSky b, double t, double night) => UiSky(
    top: Color.lerp(a.top, b.top, t)!,
    mid: Color.lerp(a.mid, b.mid, t)!,
    low: Color.lerp(a.low, b.low, t)!,
    cloud: Color.lerp(a.cloud, b.cloud, t)!,
    cloudShade: Color.lerp(a.cloudShade, b.cloudShade, t)!,
    cloudAlpha: lerpDouble(a.cloudAlpha, b.cloudAlpha, t)!,
    stars: night,
  );

  /// Ключ для перерисовки: тот же вид — тот же ключ.
  @override
  bool operator ==(Object other) =>
      other is UiSky &&
      other.top == top &&
      other.mid == mid &&
      other.low == low &&
      other.cloud == cloud &&
      other.stars == stars;

  @override
  int get hashCode => Object.hash(top, mid, low, cloud, stars);
}

/// Небо меню на каждую панораму мира.
const Map<String, UiSky> kUiSkies = {
  'dawn': UiSky(
    top: Color(0xFF4F67BE),
    mid: Color(0xFFB79CDA),
    low: Color(0xFFFFC7A6),
    cloud: Color(0xFFFFE7DC),
    cloudShade: Color(0xFFCBB0E0),
  ),
  'day': UiSky(
    top: Color(0xFF2F8FF0),
    mid: Color(0xFF6CC0FF),
    low: Color(0xFFCDEBFF),
    cloud: Color(0xFFFFFFFF),
    cloudShade: Color(0xFFBFD3F5),
  ),
  'sunset': UiSky(
    top: Color(0xFF3B3F8E),
    mid: Color(0xFFD0629C),
    low: Color(0xFFFFA65C),
    cloud: Color(0xFFFFD9C4),
    cloudShade: Color(0xFFD48AAA),
  ),
  'dusk': UiSky(
    top: Color(0xFF162058),
    mid: Color(0xFF55468E),
    low: Color(0xFFD9788F),
    cloud: Color(0xFFB79AD0),
    cloudShade: Color(0xFF6E5EA6),
    cloudAlpha: 0.8,
  ),
  'night': UiSky(
    top: Color(0xFF070D2C),
    mid: Color(0xFF16265E),
    low: Color(0xFF2E4684),
    cloud: Color(0xFF52649E),
    cloudShade: Color(0xFF2C3A70),
    cloudAlpha: 0.55,
  ),
};
