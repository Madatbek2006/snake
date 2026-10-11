import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/season.dart';
import '../game/time_of_day.dart';
import '../models/snake_skin.dart';
import '../models/snake_view.dart';

/// ============================================================================
/// SETTINGS STORE — глобальные настройки и их сохранение между запусками
/// ============================================================================
///
/// Единая точка правды для выбора расцветки, вида камеры, прогресса уровней и
/// флага обучалки. Значения — [ValueNotifier], на которые подписаны меню,
/// настройки и игра; изменения автоматически пишутся в shared_preferences.

/// Выбранная расцветка змейки (индекс в [kSnakeSkins]) — общая для меню,
/// настроек и игры. Значение [kCustomIndex] означает «свой цвет» ([gCustomHsv]).
final ValueNotifier<int> gSkinIndex = ValueNotifier<int>(0);

/// Произвольный базовый цвет змейки (HSV) — когда выбран пункт «Свой цвет».
final ValueNotifier<HSVColor> gCustomHsv =
    ValueNotifier<HSVColor>(const HSVColor.fromAHSV(1, 190, 0.62, 0.86));

/// Вид камеры по умолчанию (выбирается в настройках, применяется при старте
/// партии; клавиша V меняет вид вживую внутри партии).
final ValueNotifier<SnakeView> gView =
    ValueNotifier<SnakeView>(SnakeView.thirdPerson);

/// Сторона квадратного поля классики.
/// Только значения из [kClassicSizes].
final ValueNotifier<int> gClassicSize = ValueNotifier<int>(15);

/// Доступные размеры поля классики: (сторона, подпись).
///
/// Стороны НЕЧЁТНЫЕ — у поля должна быть ровно одна центральная клетка, в ней
/// появляется змейка ([SnakeGame] берёт `размер ~/ 2`). При чётной стороне
/// старт смещался бы от центра на полклетки.
const List<(int, String)> kClassicSizes = [
  (11, 'Малое'),
  (15, 'Обычное'),
  (21, 'Большое'),
  (27, 'Огромное'),
];

/// Время суток мира и меню: индекс в [kTimesOfDay]. 0 — по часам телефона.
final ValueNotifier<int> gTimeOfDay = ValueNotifier<int>(0)
  ..addListener(_applyTimeOfDay);

/// Пункты выбора времени суток. Закреплённые — ключевые моменты [kDayKeys]
/// СЕГОДНЯШНЕЙ даты (восход и закат зимой и летом в разное время): каждый
/// вид ровно такой, каким его задумали, а не случайная смесь соседних.
const List<String> kTimesOfDay = [
  'Авто',
  'Рассвет',
  'День',
  'Закат',
  'Сумерки',
  'Ночь',
];

void _applyTimeOfDay() {
  DayLook.overrideMinute = switch (gTimeOfDay.value) {
    1 => DayLook.keyMinute(3),
    2 => (DayLook.keyMinute(4) + DayLook.keyMinute(5)) / 2,
    3 => DayLook.keyMinute(6),
    4 => DayLook.keyMinute(7),
    5 => 23 * 60 + 30,
    _ => null,
  };
}

/// Время года: 0 — по дате телефона, дальше — [Season] по порядку
/// ([kSeasons]).
final ValueNotifier<int> gSeason = ValueNotifier<int>(0)
  ..addListener(_applySeason);

/// Пункты выбора времени года.
final List<String> kSeasons = ['Авто', for (final s in Season.values) s.title];

void _applySeason() {
  final i = gSeason.value;
  SeasonClock.override =
      i >= 1 && i <= Season.values.length ? Season.values[i - 1] : null;
}

/// Показана ли обучалка управлению (первый запуск — false).
bool gTutorialSeen = false;

/// Индекс пункта «Свой цвет» (сразу после всех пресетов).
final int kCustomIndex = kSnakeSkins.length;

/// Расцветка из базового HSV: тело — сам цвет, тёмные «кольца» и голова — те же
/// тон/насыщенность с пониженной яркостью (когерентная схема, как у пресетов).
SnakeSkin skinFromHsv(HSVColor base) {
  Color shade(double valueMul, double satBoost) => base
      .withValue((base.value * valueMul).clamp(0.0, 1.0))
      .withSaturation((base.saturation * satBoost).clamp(0.0, 1.0))
      .toColor();
  return SnakeSkin(
    name: 'Свой',
    bodyLight: base.toColor(),
    bodyDark: shade(0.72, 1.08),
    head: shade(0.55, 1.12),
  );
}

/// Активная расцветка: выбранный пресет или произвольная (HSV).
SnakeSkin currentSkin() => gSkinIndex.value == kCustomIndex
    ? skinFromHsv(gCustomHsv.value)
    : kSnakeSkins[gSkinIndex.value.clamp(0, kSnakeSkins.length - 1)];

// ── Сохранение выбора между запусками (shared_preferences) ──────────────────

SharedPreferences? _prefs;
const String _kPrefIndex = 'skinIndex';
const String _kPrefHue = 'customHue';
const String _kPrefSat = 'customSat';
const String _kPrefVal = 'customVal';
const String _kPrefView = 'viewMode';
const String _kPrefTutorial = 'tutorialSeen';
const String _kPrefClassicSize = 'classicSize';
const String _kPrefTimeOfDay = 'timeOfDay';
const String _kPrefSeason = 'season';

/// Загружает сохранённые настройки и подписывает автосохранение на изменения.
/// Вызывается один раз в [main] (в фоне — не блокирует первый кадр).
/// Прочитать одно сохранённое значение, не рискуя остальными.
///
/// ЗАЧЕМ ПООТДЕЛЬНОСТИ. Раньше всё чтение стояло под ОДНИМ перехватом, и
/// спотыкание любого поля пропускало все следующие. Само по себе это выглядело
/// безобидно («поиграем с настройками по умолчанию»), но дальше срабатывала
/// цепочка: прогресс по уровням оставался нулевым, слушатели навешивались, и
/// ПЕРВОЕ ЖЕ изменение настроек записывало этот ноль поверх сохранённого
/// прогресса. Один негодный байт стирал пройденные уровни насовсем.
///
/// Спотыкание тут не выдумка: тип ключа мог смениться между версиями игры —
/// ровно этого опасается проверка размера поля ниже.
T? _read<T>(T? Function() get) {
  try {
    return get();
  } catch (_) {
    return null; // это поле потеряно, остальные — нет
  }
}

Future<void> loadSettings() async {
  try {
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    final idx = _read(() => p.getInt(_kPrefIndex));
    if (idx != null && idx >= 0 && idx <= kCustomIndex) gSkinIndex.value = idx;
    final h = _read(() => p.getDouble(_kPrefHue));
    final s = _read(() => p.getDouble(_kPrefSat));
    final v = _read(() => p.getDouble(_kPrefVal));
    // Нечисловое значение отсеиваем ДО clamp: он на нём бросает исключение.
    if (h != null && s != null && v != null &&
        h.isFinite && s.isFinite && v.isFinite) {
      gCustomHsv.value = HSVColor.fromAHSV(
          1, h.clamp(0.0, 359.9), s.clamp(0.0, 1.0), v.clamp(0.0, 1.0));
    }
    final vm = _read(() => p.getInt(_kPrefView));
    if (vm != null && vm >= 0 && vm < SnakeView.values.length) {
      gView.value = SnakeView.values[vm];
    }
    final cs = _read(() => p.getInt(_kPrefClassicSize));
    // Принимаем только известный размер: список мог измениться между версиями.
    if (cs != null && kClassicSizes.any((o) => o.$1 == cs)) {
      gClassicSize.value = cs;
    }
    final tod = _read(() => p.getInt(_kPrefTimeOfDay));
    if (tod != null && tod >= 0 && tod < kTimesOfDay.length) {
      gTimeOfDay.value = tod;
    }
    final se = _read(() => p.getInt(_kPrefSeason));
    if (se != null && se >= 0 && se < kSeasons.length) gSeason.value = se;
    gTutorialSeen = _read(() => p.getBool(_kPrefTutorial)) ?? false;
  } catch (_) {
    // Prefs недоступны — играем с дефолтами, без сохранения.
  }
  _attachAutosave();
}

/// Автосохранение при любом изменении выбора/цвета/вида/размера поля.
///
/// СНАЧАЛА СНИМАЕМ, ПОТОМ ВЕШАЕМ. [loadSettings] может быть вызван не один раз
/// (перезапуск сцены, тесты), а [ValueNotifier] одинаковых слушателей не
/// объединяет: без снятия каждый вызов добавлял бы ещё одну копию, и одно
/// изменение прогресса писало бы в хранилище столько раз, сколько раз
/// загружались настройки.
void _attachAutosave() {
  for (final n in <Listenable>[
    gSkinIndex,
    gCustomHsv,
    gView,
    gClassicSize,
    gTimeOfDay,
    gSeason,
  ]) {
    (n as dynamic).removeListener(_save);
    (n as dynamic).addListener(_save);
  }
}

/// Отключить автосохранение — только для тестов.
///
/// Без этого проверить защиту чтения было НЕЧЕМ: чтобы поймать снятую защиту,
/// нужно подменить хранилище одним испорченным ключом, но любое присваивание
/// настройке дёргает автосохранение, а его запись асинхронна и приземляется
/// уже ПОСЛЕ подмены, затирая её. Замерено: в хранилище оказывались ключи,
/// которых тест не клал.
@visibleForTesting
void disableAutosaveForTest() {
  for (final n in <Listenable>[
    gSkinIndex,
    gCustomHsv,
    gView,
    gClassicSize,
    gTimeOfDay,
    gSeason,
  ]) {
    (n as dynamic).removeListener(_save);
  }
}

void _save() {
  final p = _prefs;
  if (p == null) return;
  p.setInt(_kPrefIndex, gSkinIndex.value);
  final hsv = gCustomHsv.value;
  p.setDouble(_kPrefHue, hsv.hue);
  p.setDouble(_kPrefSat, hsv.saturation);
  p.setDouble(_kPrefVal, hsv.value);
  p.setInt(_kPrefView, gView.value.index);
  p.setInt(_kPrefClassicSize, gClassicSize.value);
  p.setInt(_kPrefTimeOfDay, gTimeOfDay.value);
  p.setInt(_kPrefSeason, gSeason.value);
}

/// Отмечает обучалку пройденной (после первого показа).
void markTutorialSeen() {
  gTutorialSeen = true;
  _prefs?.setBool(_kPrefTutorial, true);
}
