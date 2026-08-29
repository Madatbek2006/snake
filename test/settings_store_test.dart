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
    // СБРАСЫВАЕМ КЭШ ХРАНИЛИЩА. `SharedPreferences` держит созданный экземпляр
    // статически, и `setMockInitialValues` в уже начатом прогоне до него не
    // доезжает: тест читает значения ПРЕДЫДУЩЕГО. Поймано на живом примере —
    // проверка испорченного прогресса проходила в одиночку и падала в общем
    // прогоне, причём падала на ровном месте, а не по делу.
    SharedPreferences.resetStatic();
    disableAutosaveForTest();
    // Возвращаем состояние к умолчаниям: значения глобальные и текут между
    // тестами, а тест, зависящий от порядка, хуже отсутствующего.
    gLevelProgress.value = 0;
    gSkinIndex.value = 0;
    gClassicSize.value = 15;
    gTutorialSeen = false;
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

  group('дыры, которые нашёл мутационный прогон', () {
    test('ПРОГРЕСС СОХРАНЯЕТСЯ, а не только читается', () {
      // Весь этот файл написан ради прогресса по уровням — и проверял только
      // ЧТЕНИЕ. Путь ЗАПИСИ не был покрыт ничем: строку `p.setInt(levelProgress…)`
      // можно было удалить, и набор оставался зелёным. Для игрока это значит
      // пройти десять уровней, закрыть игру и вернуться на первый.
      SharedPreferences.setMockInitialValues({});
      return loadSettings().then((_) async {
        gLevelProgress.value = 7; // автосохранение идёт по слушателю
        final p = await SharedPreferences.getInstance();
        expect(p.getInt('levelProgress'), 7,
            reason: 'прогресс не записан в хранилище');
      });
    });

    test('ИСПОРЧЕН САМ ПРОГРЕСС — остальное всё равно читается', () {
      // Мутационный прогон снял защиту `_read` именно с чтения ПРОГРЕССА — с
      // того поля, ради которого написан весь файл, — и все проверки остались
      // зелёными: они портят skinIndex и customHue, но никогда сам
      // levelProgress. Всё чтение обёрнуто одним общим `catch`, поэтому бросок
      // на прогрессе молча обрывает остаток: теряются размер поля классики и
      // флаг обучалки.
      //
      // ЧТОБЫ ПРОВЕРКА СТАЛА ВОЗМОЖНОЙ, автосохранение отключается на время
      // теста. Без этого подмена хранилища не держалась: любое присваивание
      // настройке дёргает запись, а она асинхронна и приземляется уже ПОСЛЕ
      // подмены (замерено — в хранилище оказывались ключи, которых тест не
      // клал).
      disableAutosaveForTest();
      SharedPreferences.setMockInitialValues({
        'skinIndex': 2,
        'levelProgress': 'было целым, стало строкой',
        'tutorialSeen': true,
      });
      return loadSettings().then((_) {
        expect(gSkinIndex.value, 2,
            reason: 'испорченный прогресс утащил за собой остальные настройки');
        expect(gLevelProgress.value, 0);
        // Свидетель — флаг обучалки: он читается ПОСЛЕ прогресса, значит по
        // нему и видно, оборвался ли остаток чтения.
        expect(gTutorialSeen, isTrue,
            reason: 'настройка ПОСЛЕ прогресса не прочиталась — значит бросок '
                'на прогрессе оборвал всё чтение');
      });
    });

    test('размер поля классики принимается только ИЗ СПИСКА', () {
      // Список размеров мог измениться между версиями, и рядом с проверкой об
      // этом сказано прямо. Стороны обязаны быть нечётными, иначе старт
      // смещается от центра на полклетки. Снять проверку можно было незаметно.
      SharedPreferences.setMockInitialValues({'classicSize': 12345});
      final before = gClassicSize.value;
      return loadSettings().then((_) {
        expect(gClassicSize.value, before,
            reason: 'принят неизвестный размер поля 12345');
      });
    });

    test('обучалка на ПЕРВОМ запуске показывается', () {
      // Флаг «уже видел» при пустом хранилище обязан быть ложным. Перевернёшь
      // умолчание — новый игрок никогда не узнает, как управлять. Прежняя
      // проверка пустого хранилища смотрела только прогресс и скин.
      SharedPreferences.setMockInitialValues({});
      return loadSettings().then((_) {
        expect(gTutorialSeen, isFalse,
            reason: 'обучалка считается пройденной на первом же запуске');
      });
    });
  });
}
