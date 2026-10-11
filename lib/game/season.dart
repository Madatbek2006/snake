import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show ValueNotifier;

/// ============================================================================
/// ВРЕМЕНА ГОДА — по дате телефона: весна, лето, осень, зима
/// ============================================================================
///
/// Остров запечён летним. Время года ложится на него перекраской текстур при
/// загрузке ([paintSeason] в season_paint.dart): осенью кроны рыжие, красные
/// и жёлтые, трава — солома; зимой всё в снегу, хвоя тёмная под белыми
/// шапками; весной зелень свежее, часть деревьев цветёт сакурой. Сверху —
/// погода сезона (season_weather.dart): снег, листопад, лепестки, пух.
///
/// Дата влияет и на ДЛИНУ ДНЯ: зимой темнеет к пяти, летом светло до девяти
/// ([sunTimes]) — сутки в time_of_day.dart строятся от восхода и заката.

enum Season { spring, summer, autumn, winter }

extension SeasonTitle on Season {
  String get title => switch (this) {
    Season.spring => 'Весна',
    Season.summer => 'Лето',
    Season.autumn => 'Осень',
    Season.winter => 'Зима',
  };
}

/// Сезон по месяцу (северное полушарие, как метеорологи: зима — декабрь,
/// январь, февраль).
Season seasonOf(DateTime d) => switch (d.month) {
  12 || 1 || 2 => Season.winter,
  3 || 4 || 5 => Season.spring,
  6 || 7 || 8 => Season.summer,
  _ => Season.autumn,
};

/// Часы сезона: какой сегодня день и какое время года показывать.
class SeasonClock {
  SeasonClock._();

  /// Время года, выбранное игроком; null — по дате телефона.
  static Season? get override => _override;
  static set override(Season? s) {
    if (s == _override) return;
    _override = s;
    changes.value++;
  }

  static Season? _override;

  /// Тикает, когда игрок сменил время года в настройках.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// Сегодняшняя дата. Для снимков и проверок — `--dart-define=SNAKE_DATE=01-15`
  /// (месяц-день).
  static DateTime today() => _defineDate ?? DateTime.now();

  /// Время года, которое игра показывает сейчас.
  static Season current() => _override ?? seasonOf(today());

  static const String _kDate = String.fromEnvironment('SNAKE_DATE');
  static final DateTime? _defineDate = () {
    final p = _kDate.split('-');
    if (p.length != 2) return null;
    final m = int.tryParse(p[0]), d = int.tryParse(p[1]);
    if (m == null || d == null) return null;
    final now = DateTime.now();
    return DateTime(now.year, m, d, now.hour, now.minute);
  }();
}

/// Восход и закат (минуты суток) на дату [d].
///
/// Широта — 41° (Ташкент; для всей средней полосы разница — минуты), полдень
/// по часам — 12:20. Склонение Солнца — по дню года, длина дня — из
/// cos H = −tg φ · tg δ. Зимой выходит 7:50 – 16:50, летом 4:50 – 19:50, в
/// равноденствие 6:20 – 18:20 — как в жизни.
(double, double) sunTimes(DateTime d) {
  final doy = d.difference(DateTime(d.year)).inDays + 1;
  final decl =
      23.44 * math.pi / 180 * math.sin(2 * math.pi * (284 + doy) / 365);
  const lat = 41.0 * math.pi / 180;
  final cosH = (-math.tan(lat) * math.tan(decl)).clamp(-1.0, 1.0);
  final half = math.acos(cosH) * 180 / math.pi * 4; // минут от полудня
  const noon = 12 * 60 + 20.0;
  return (noon - half, noon + half);
}

/// Как сезон красит мир поверх времени суток.
class SeasonStyle {
  const SeasonStyle({
    this.tint = const Color(0xFFFFFFFF),
    this.shadowTint = const Color(0xFFFFFFFF),
  });

  /// Множители тона дня ([DayLook.tint]) — света и теней.
  final Color tint, shadowTint;
}

const Map<Season, SeasonStyle> kSeasonStyles = {
  Season.spring: SeasonStyle(),
  Season.summer: SeasonStyle(),
  // Осень — чуть теплее и золотистее.
  Season.autumn: SeasonStyle(
    tint: Color(0xFFFFF4E4),
    shadowTint: Color(0xFFF4ECF4),
  ),
  // Зима — холоднее: голубые тени на снегу.
  Season.winter: SeasonStyle(
    tint: Color(0xFFF4F8FF),
    shadowTint: Color(0xFFD8E4FF),
  ),
};
