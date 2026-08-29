import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:snake/models/level.dart';
import 'package:snake/state/settings_store.dart';

/// ============================================================================
/// СОХРАНЁННЫЕ НАСТРОЙКИ ПЕРЕЖИВАЮТ ИСПОРЧЕННЫЕ ЗНАЧЕНИЯ
/// ============================================================================
///
/// Настройки читаются один раз при запуске, а потом любое изменение
/// сохраняется автоматически. Из этой пары следует неочевидная опасность:
/// значение, которое НЕ УДАЛОСЬ прочитать, остаётся в памяти умолчанием — и
/// первое же автосохранение записывает умолчание поверх сохранённого.
///
/// То есть непрочитанный прогресс по уровням не «не показался», а СТЁРСЯ. Для
/// игрока это потеря без объяснения и без способа вернуть.
///
/// Испорченное значение — не выдумка: тип ключа мог смениться между версиями
/// игры. Ровно этого опасается и проверка размера поля в самом коде.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // Возвращаем состояние к умолчаниям: значения глобальные и текут между
    // тестами, а тест, зависящий от порядка, хуже отсутствующего.
    gLevelProgress.value = 0;
    gSkinIndex.value = 0;
  });

  test('целые настройки читаются', () async {
    SharedPreferences.setMockInitialValues({
      'levelProgress': 3,
      'skinIndex': 2,
    });
    await loadSettings();
    expect(gLevelProgress.value, 3);
    expect(gSkinIndex.value, 2);
  });

  test('ИСПОРЧЕННОЕ поле не утаскивает за собой ОСТАЛЬНЫЕ', () async {
    // Главная проверка. Тип скина сменился на строку (как бывает между
    // версиями), а прогресс по уровням цел — и обязан прочитаться.
    SharedPreferences.setMockInitialValues({
      'skinIndex': 'было целым, стало строкой',
      'levelProgress': 7,
    });
    await loadSettings();
    expect(gLevelProgress.value, 7,
        reason: 'прогресс потерян из-за чужого испорченного поля — а значит '
            'будет затёрт первым же автосохранением');
  });

  test('нечисловой цвет не роняет чтение', () async {
    // `clamp` на нечисловом БРОСАЕТ исключение, поэтому такое значение
    // отсеивается раньше него.
    SharedPreferences.setMockInitialValues({
      'customHue': double.nan,
      'customSat': 0.5,
      'customVal': 0.5,
      'levelProgress': 4,
    });
    await loadSettings();
    expect(gLevelProgress.value, 4);
  });

  test('значения вне диапазона отвергаются, а не калечат состояние', () async {
    SharedPreferences.setMockInitialValues({
      'skinIndex': -5,
      'viewMode': 999,
      'levelProgress': 100000,
    });
    await loadSettings();
    expect(gSkinIndex.value, 0, reason: 'отрицательный скин принят');
    expect(gLevelProgress.value, lessThanOrEqualTo(kLevels.length),
        reason: 'прогресс больше числа уровней');
  });

  test('пустое хранилище даёт умолчания без падения', () async {
    SharedPreferences.setMockInitialValues({});
    await loadSettings();
    expect(gLevelProgress.value, 0);
    expect(gSkinIndex.value, 0);
  });
}
