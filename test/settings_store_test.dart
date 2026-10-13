import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tiny3d/settings/feedback_settings.dart';
import 'package:snake/models/controls.dart';
import 'package:snake/models/snake_view.dart';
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
/// То есть непрочитанная настройка (размер поля, скин) не «не показалась», а
/// СТЁРЛАСЬ. Для игрока это потеря без объяснения и без способа вернуть.
///
/// Испорченное значение — не выдумка: тип ключа мог смениться между версиями
/// игры. Ровно этого опасается и проверка размера поля в самом коде.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // СБРАСЫВАЕМ КЭШ ХРАНИЛИЩА. `SharedPreferences` держит созданный экземпляр
    // статически, и `setMockInitialValues` в уже начатом прогоне до него не
    // доезжает: тест читает значения ПРЕДЫДУЩЕГО. Поймано на живом примере —
    // проверка испорченного значения проходила в одиночку и падала в общем
    // прогоне, причём падала на ровном месте, а не по делу.
    SharedPreferences.resetStatic();
    disableAutosaveForTest();
    // Возвращаем состояние к умолчаниям: значения глобальные и текут между
    // тестами, а тест, зависящий от порядка, хуже отсутствующего.
    gSkinIndex.value = 0;
    gView.value = SnakeView.thirdPerson;
    gClassicSize.value = 15;
    gControls.value = ControlScheme.halves;
    gTutorialSeen.clear();
    gSound.value = true;
    gBest.clear();
  });

  test('целые настройки читаются', () async {
    SharedPreferences.setMockInitialValues({
      'classicSize': 21,
      'skinIndex': 2,
    });
    await loadSettings();
    expect(gClassicSize.value, 21);
    expect(gSkinIndex.value, 2);
  });

  test('ИСПОРЧЕННОЕ поле не утаскивает за собой ОСТАЛЬНЫЕ', () async {
    // Главная проверка. Тип скина сменился на строку (как бывает между
    // версиями), а размер поля цел — и обязан прочитаться.
    SharedPreferences.setMockInitialValues({
      'skinIndex': 'было целым, стало строкой',
      'classicSize': 21,
    });
    await loadSettings();
    expect(gClassicSize.value, 21,
        reason: 'размер поля потерян из-за чужого испорченного поля — а '
            'значит будет затёрт первым же автосохранением');
  });

  test('нечисловой цвет не роняет чтение', () async {
    // `clamp` на нечисловом БРОСАЕТ исключение, поэтому такое значение
    // отсеивается раньше него.
    SharedPreferences.setMockInitialValues({
      'customHue': double.nan,
      'customSat': 0.5,
      'customVal': 0.5,
      'classicSize': 27,
    });
    await loadSettings();
    expect(gClassicSize.value, 27);
  });

  test('значения вне диапазона отвергаются, а не калечат состояние', () async {
    SharedPreferences.setMockInitialValues({
      'skinIndex': -5,
      'viewMode': 999,
    });
    await loadSettings();
    expect(gSkinIndex.value, 0, reason: 'отрицательный скин принят');
    expect(gView.value, SnakeView.thirdPerson,
        reason: 'вид камеры за пределами списка принят');
  });

  test('пустое хранилище даёт умолчания без падения', () async {
    SharedPreferences.setMockInitialValues({});
    await loadSettings();
    expect(gClassicSize.value, 15);
    expect(gSkinIndex.value, 0);
  });

  group('дыры, которые нашёл мутационный прогон', () {
    test('НАСТРОЙКА СОХРАНЯЕТСЯ, а не только читается', () {
      // Файл долго проверял только ЧТЕНИЕ. Путь ЗАПИСИ не был покрыт ничем:
      // строку `p.setInt(...)` можно было удалить, и набор оставался зелёным.
      // Для игрока это значит выбрать поле, закрыть игру и вернуться к
      // прежнему.
      SharedPreferences.setMockInitialValues({});
      return loadSettings().then((_) async {
        gClassicSize.value = 21; // автосохранение идёт по слушателю
        final p = await SharedPreferences.getInstance();
        expect(p.getInt('classicSize'), 21,
            reason: 'размер поля не записан в хранилище');
      });
    });

    test('ИСПОРЧЕН САМ РАЗМЕР ПОЛЯ — остальное всё равно читается', () {
      // Мутационный прогон снимал защиту `_read` с чтения одного поля, и все
      // проверки оставались зелёными: они портили соседние ключи, но никогда
      // само поле. Без защиты бросок на нём молча обрывает остаток чтения.
      //
      // ЧТОБЫ ПРОВЕРКА СТАЛА ВОЗМОЖНОЙ, автосохранение отключается на время
      // теста. Без этого подмена хранилища не держалась: любое присваивание
      // настройке дёргает запись, а она асинхронна и приземляется уже ПОСЛЕ
      // подмены (замерено — в хранилище оказывались ключи, которых тест не
      // клал).
      disableAutosaveForTest();
      SharedPreferences.setMockInitialValues({
        'skinIndex': 2,
        'classicSize': 'было целым, стало строкой',
        'tutorialSeen': true,
      });
      return loadSettings().then((_) {
        expect(gSkinIndex.value, 2,
            reason: 'испорченный размер поля утащил за собой остальные');
        expect(gClassicSize.value, 15);
        // Свидетель — флаг обучалки: он читается ПОСЛЕ размера поля, значит
        // по нему и видно, оборвался ли остаток чтения.
        expect(tutorialSeen(ControlScheme.halves), isTrue,
            reason: 'настройка ПОСЛЕ размера поля не прочиталась — значит '
                'бросок на нём оборвал всё чтение');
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
      // умолчание — новый игрок никогда не узнает, как управлять.
      SharedPreferences.setMockInitialValues({});
      return loadSettings().then((_) {
        expect(gTutorialSeen, isEmpty,
            reason: 'обучалка считается пройденной на первом же запуске');
      });
    });
  });

  group('управление', () {
    test('способ сохраняется ИМЕНЕМ и читается', () async {
      SharedPreferences.setMockInitialValues({});
      await loadSettings(); // подписывает автосохранение
      gControls.value = ControlScheme.swipe;
      final p = await SharedPreferences.getInstance();
      expect(p.getString('controlsName'), 'swipe');

      SharedPreferences.resetStatic();
      disableAutosaveForTest();
      gControls.value = ControlScheme.halves;
      SharedPreferences.setMockInitialValues({'controlsName': 'buttons'});
      await loadSettings();
      expect(gControls.value, ControlScheme.buttons);
    });

    test('старый номер способа читается по нынешнему порядку', () async {
      // Номер менял смысл вместе со списком; последним он показывался по
      // нынешнему порядку — так его и читаем, а сохраняем уже именем.
      SharedPreferences.setMockInitialValues(
          {'controls': ControlScheme.buttons.index});
      await loadSettings();
      expect(gControls.value, ControlScheme.buttons);
    });

    test('незнакомое имя или номер — остаются половины', () async {
      SharedPreferences.setMockInitialValues(
          {'controlsName': 'нет такого', 'controls': 99});
      await loadSettings();
      expect(gControls.value, ControlScheme.halves);
    });

    test('обучалка помнится по способам, мусор в списке — мимо', () async {
      SharedPreferences.setMockInitialValues({
        'tutorialSeenFor': ['swipe', 'нет такого'],
      });
      await loadSettings();
      expect(gTutorialSeen, {ControlScheme.swipe});

      markTutorialSeen(ControlScheme.head);
      final p = await SharedPreferences.getInstance();
      expect(p.getStringList('tutorialSeenFor'),
          unorderedEquals(['swipe', 'head']));
    });

    test('старый флаг «обучалка пройдена» — это обучалка половин', () async {
      // До выбора управления способ был один — тап по половинам. Игроку,
      // который его уже видел, обучалку половин второй раз не показываем, а
      // новые способы — покажем.
      SharedPreferences.setMockInitialValues({'tutorialSeen': true});
      await loadSettings();
      expect(gTutorialSeen, {ControlScheme.halves});
    });
  });

  group('звук и рекорды', () {
    test('звук: выключенный сохраняется, читается и глушит отдачу', () async {
      SharedPreferences.setMockInitialValues({});
      await loadSettings();
      gSound.value = false;
      expect(FeedbackSettings.shared.sound, isFalse,
          reason: 'переключатель не дошёл до звука движка');
      expect(FeedbackSettings.shared.hapticsOn, isFalse,
          reason: 'вибрация не следует за звуком');
      final p = await SharedPreferences.getInstance();
      expect(p.getBool('sound'), isFalse);

      SharedPreferences.resetStatic();
      disableAutosaveForTest();
      gSound.value = true;
      SharedPreferences.setMockInitialValues({'sound': false});
      await loadSettings();
      expect(gSound.value, isFalse);
      expect(FeedbackSettings.shared.sound, isFalse);
      gSound.value = true;
      expect(FeedbackSettings.shared.sound, isTrue);
    });

    test('рекорд — свой у каждого поля и переживает перезапуск', () async {
      SharedPreferences.setMockInitialValues({
        'best_15': 7,
        'best_11': 'было целым, стало строкой',
        'best_21': -3,
      });
      await loadSettings();
      expect(bestFor(15), 7);
      expect(bestFor(11), 0, reason: 'испорченный рекорд принят');
      expect(bestFor(21), 0, reason: 'отрицательный рекорд принят');

      expect(recordScore(15, 7), isFalse, reason: 'ничья — не рекорд');
      expect(recordScore(15, 5), isFalse);
      expect(bestFor(15), 7, reason: 'меньший счёт затёр рекорд');
      expect(recordScore(15, 9), isTrue);
      expect(bestFor(15), 9);
      expect(bestFor(27), 0, reason: 'рекорд одного поля ушёл другому');
      final p = await SharedPreferences.getInstance();
      expect(p.getInt('best_15'), 9, reason: 'рекорд не сохранён');

      // Перезапуск: рекорд читается из хранилища.
      gBest.clear();
      SharedPreferences.resetStatic();
      disableAutosaveForTest();
      SharedPreferences.setMockInitialValues({'best_15': 9});
      await loadSettings();
      expect(bestFor(15), 9);
    });
  });
}
