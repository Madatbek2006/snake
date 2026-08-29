import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/level.dart';

/// ============================================================================
/// ПРАВИЛА ИГРЫ
/// ============================================================================
///
/// Всё, что было у игры до сих пор, — снимки кадра и замеры: они показывают,
/// как игра ВЫГЛЯДИТ, но не как она СУДИТ. А судит она по правилам, ошибка в
/// которых не рисуется криво, а отнимает у игрока партию: «я же не врезался».
///
/// Проверяются ровно правила, по одному шагу за раз, с разложенной вручную
/// змейкой — иначе нужную ситуацию не построить.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ЗВУК В ТЕСТАХ ЗАГЛУШЕН. Съедание играет «хруст», а плагина звука в тестовой
  // среде нет: он бросает MissingPluginException УЖЕ ПОСЛЕ завершения теста, и
  // прогон падает с сообщением про правила, к правилам отношения не имеющим.
  // Глушим канал, а не игру: подменять её код ради теста значило бы проверять
  // не ту игру, в которую играют.
  setUpAll(() {
    // Плагин звука тянет за собой ещё и путь к временной папке. Отдавать ему
    // '.' НЕЛЬЗЯ, и это стоило репозиторию мусора: точка — это корень проекта,
    // и audioplayers складывал туда свой кэш, создавая каталог со случайным
    // именем вида «08c1fa45-…/sfx/eat.wav» ПРИ КАЖДОМ ПРОГОНЕ. За ночь их
    // накопилось 19, и они разъехались по десяти коммитам, потому что я
    // добавлял правки командой `git add -A`, не глядя.
    //
    // Отдаём НАСТОЯЩУЮ временную папку: тогда кэшу есть куда лечь, и в
    // репозиторий он не попадает.
    final tmp = Directory.systemTemp.createTempSync('snake_test_').path;
    final channels = <String, Object?>{
      'xyz.luan/audioplayers.global': null,
      'xyz.luan/audioplayers': null,
      'plugins.flutter.io/path_provider': tmp,
    };
    channels.forEach((name, reply) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name), (_) async => reply);
    });
  });

  /// Готовая к шагу игра. Сид фиксирован: раскладка еды не должна менять исход.
  Future<SnakeGame> game() async {
    final g = SnakeGame(randomSeed: 20260829);
    await g.onLoad();
    return g;
  }

  group('смерть', () {
    test('удар в стену заканчивает партию', () async {
      final g = await game();
      // Ставим голову у левого края и идём в стену.
      g.setupForTest(body: [const Cell(0, 5)], dir: const Cell(-1, 0));
      expect(g.gameOver.value, isFalse);
      g.stepForTest();
      expect(g.gameOver.value, isTrue);
    });

    test('удар в СЕБЯ заканчивает партию', () async {
      final g = await game();
      // Голова (5,5) идёт вправо в (6,5) — а там СЕРЕДИНА тела, не хвост.
      // Первая версия этого теста целила в хвост и падала: хвост в тот же шаг
      // законно освобождается (см. следующую проверку). Ошибка была в
      // постановке, а не в игре.
      g.setupForTest(
        body: const [Cell(5, 5), Cell(6, 5), Cell(6, 6), Cell(5, 6), Cell(4, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      g.stepForTest();
      expect(g.gameOver.value, isTrue,
          reason: 'голова вошла в середину тела — это смерть');
    });

    test('ГЛАВНОЕ ПРАВИЛО: в клетку УХОДЯЩЕГО хвоста войти МОЖНО', () async {
      // Самая тонкая из правил и самая обидная при ошибке. За этот шаг хвост
      // освобождает свою клетку, поэтому голова вправе занять её: змейка,
      // ползущая по кругу вплотную, не обязана умирать. Проверь тело «как
      // есть», без поправки на хвост, — и игрок будет умирать в поворотах без
      // всякой видимой причины.
      final g = await game();
      // Голова (5,5) идёт вниз в (5,6) — там ХВОСТ, и он в этот шаг уходит.
      g.setupForTest(
        body: const [Cell(5, 5), Cell(6, 5), Cell(6, 6), Cell(5, 6)],
        dir: const Cell(0, 1),
        apple: const Cell(0, 0), // еды рядом нет — хвост точно освободится
      );
      g.stepForTest();
      expect(g.gameOver.value, isFalse,
          reason: 'змейка умерла, войдя в клетку уходящего хвоста');
      expect(g.bodyForTest.first, const Cell(5, 6));
    });

    test('но если В ЭТОТ ЖЕ шаг едим — хвост остаётся, и это смерть', () async {
      // Пара к предыдущему. Съев яблоко, змейка не укорачивается, значит хвост
      // свою клетку НЕ освобождает — и вход в неё смертелен. Без этой пары
      // предыдущий тест доказывал бы лишь «в хвост можно всегда».
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(6, 5), Cell(6, 6), Cell(5, 6)],
        dir: const Cell(0, 1),
        apple: const Cell(5, 6), // яблоко ровно в клетке хвоста
      );
      g.stepForTest();
      expect(g.gameOver.value, isTrue,
          reason: 'съев яблоко, змейка не укоротилась — клетка занята');
    });
  });

  group('рост и счёт', () {
    test('съеденное яблоко удлиняет змейку и даёт очко', () async {
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      final before = g.bodyForTest.length;
      g.stepForTest();
      expect(g.score.value, 1);
      expect(g.bodyForTest.length, before + 1, reason: 'змейка не выросла');
    });

    test('без еды длина НЕ меняется', () async {
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      g.stepForTest();
      expect(g.bodyForTest.length, 2);
      expect(g.score.value, 0);
    });

    test('рекорд поднимается вместе со счётом', () async {
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      g.stepForTest();
      expect(g.best.value, greaterThanOrEqualTo(1));
    });
  });

  group('новое яблоко', () {
    test('не появляется ПОД змейкой и вне проходимых клеток', () async {
      // Яблоко в теле недостижимо, яблоко в стене — тем более: партия
      // встала бы намертво. Проверяем на многих подряд съеданиях.
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6), Cell(5, 7)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      for (var i = 0; i < 30; i++) {
        g.stepForTest();
        if (g.gameOver.value || g.won.value) break;
        final a = g.appleForTest;
        expect(g.passableForTest(a.x, a.z), isTrue,
            reason: 'яблоко ($a) встало в стену или препятствие');
        expect(g.bodyForTest.contains(a), isFalse,
            reason: 'яблоко ($a) встало под змейкой');
        // Ведём змейку к яблоку, чтобы съедания шли одно за другим.
        final head = g.bodyForTest.first;
        final dx = a.x - head.x;
        g.setupForTest(
          body: g.bodyForTest,
          dir: dx != 0
              ? Cell(dx > 0 ? 1 : -1, 0)
              : Cell(0, a.z > head.z ? 1 : -1),
        );
      }
    });
  });

  group('поворот', () {
    test('разворот на 180° запрещён — иначе мгновенная смерть', () async {
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(4, 5)],
        dir: const Cell(1, 0), // идём вправо
      );
      // Два поворота подряд в одну сторону складываются в разворот. Второй
      // обязан быть отклонён — иначе змейка воткнётся в собственную шею.
      g..turnLeft()..turnLeft();
      g.stepForTest();
      expect(g.gameOver.value, isFalse,
          reason: 'разворот пропущен — змейка убилась о собственную шею');
    });

    test('обычный поворот применяется', () async {
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(4, 5)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      g.turnLeft();
      g.stepForTest();
      final head = g.bodyForTest.first;
      expect(head.x, 5, reason: 'по X голова остаться должна');
      expect(head.z, isNot(5), reason: 'а по Z — сдвинуться');
    });
  });

  group('победа', () {
    /// Игра на конкретном уровне (у уровня есть цель по счёту).
    Future<SnakeGame> levelGame(SnakeLevel lvl) async {
      final g = SnakeGame(level: lvl, randomSeed: 20260829);
      await g.onLoad();
      return g;
    }

    test('в режиме уровней победа наступает по ЦЕЛИ, а не по полю', () async {
      // Поле уровня огромно, заполнить его нереально — выигрывают по счёту.
      final lvl = kLevels.first;
      final g = await levelGame(lvl);
      g.score.value = lvl.targetScore - 1; // не хватает одного яблока
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      expect(g.won.value, isFalse);
      g.stepForTest();
      expect(g.won.value, isTrue, reason: 'цель достигнута, а победы нет');
    });

    test('до цели победы НЕТ', () async {
      // Пара к предыдущему: иначе тот доказывал бы лишь «побеждает всегда».
      final lvl = kLevels.first;
      final g = await levelGame(lvl);
      g.score.value = lvl.targetScore - 2;
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      g.stepForTest();
      expect(g.won.value, isFalse);
      expect(g.score.value, lvl.targetScore - 1);
    });

    test('после победы новое яблоко НЕ появляется', () async {
      // Партия окончена: подкидывать еду не за чем, и её появление под
      // экраном победы выглядело бы как продолжение игры.
      final lvl = kLevels.first;
      final g = await levelGame(lvl);
      g.score.value = lvl.targetScore - 1;
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      g.stepForTest();
      expect(g.won.value, isTrue);
      // Яблоко осталось там, где его съели, — новое не разложено.
      expect(g.appleForTest, const Cell(6, 5));
    });

    test('после победы шаги больше ничего не меняют', () async {
      final lvl = kLevels.first;
      final g = await levelGame(lvl);
      g.score.value = lvl.targetScore - 1;
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      g.stepForTest();
      final body = g.bodyForTest;
      final score = g.score.value;
      g.update(1.0);
      expect(g.bodyForTest, body);
      expect(g.score.value, score);
    });

    test('в КЛАССИКЕ цели по счёту нет — играют, пока не заполнят поле',
        () async {
      // Классика без уровня: сколько бы ни съели, победа не наступает, пока
      // тело не займёт всё свободное поле. Проверяем, что счёт сам по себе
      // победы не даёт.
      final g = await game();
      g.score.value = 999;
      g.setupForTest(
        body: const [Cell(5, 5), Cell(5, 6)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      g.stepForTest();
      expect(g.won.value, isFalse,
          reason: 'в классике победу даёт заполненное поле, а не счёт');
    });
  });

  group('время: пауза и рывок кадра', () {
    /// Сколько клеток проехала голова.
    int distance(Cell a, Cell b) => (a.x - b.x).abs() + (a.z - b.z).abs();

    test('на ПАУЗЕ змейка не двигается и не копит ход', () async {
      // Если бы время копилось на паузе, при снятии змейка рванула бы сразу на
      // несколько клеток — обычно прямо в стену, и игрок «проиграл на паузе».
      final g = await game();
      g.setupForTest(
        body: const [Cell(8, 8), Cell(8, 9)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      final start = g.bodyForTest.first;

      g.paused = true;
      for (var i = 0; i < 100; i++) {
        g.update(0.05); // пять секунд игрового времени на паузе
      }
      expect(g.bodyForTest.first, start, reason: 'на паузе змейка поехала');

      g.paused = false;
      g.update(0.05);
      expect(distance(g.bodyForTest.first, start), lessThanOrEqualTo(1),
          reason: 'после снятия паузы змейка прыгнула — значит ход всё-таки '
              'копился');
    });

    test('ОДИН ДЛИННЫЙ КАДР не протаскивает змейку через всё поле', () async {
      // Телефон заснул, приложение свернули, устройство подвисло — и в игру
      // приходит кадр длиной в секунды. Без ограничения сверху змейка прошла
      // бы десятки клеток за раз и умерла бы «сама».
      final g = await game();
      g.setupForTest(
        body: const [Cell(8, 8), Cell(8, 9)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      final start = g.bodyForTest.first;

      g.update(10.0); // десять секунд одним кадром

      final moved = distance(g.bodyForTest.first, start);
      expect(moved, lessThanOrEqualTo(2),
          reason: 'за один кадр пройдено $moved клеток — ограничение шага '
              'времени не сработало');
      expect(g.gameOver.value, isFalse,
          reason: 'змейка успела врезаться за один кадр');
    });

    test('но время идёт: за много обычных кадров змейка едет', () async {
      // Пара к двум проверкам выше: без неё они доказывали бы, что игра просто
      // стоит на месте.
      final g = await game();
      g.setupForTest(
        body: const [Cell(3, 8), Cell(3, 9)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      final start = g.bodyForTest.first;
      for (var i = 0; i < 30; i++) {
        g.update(0.05);
      }
      expect(distance(g.bodyForTest.first, start), greaterThan(1),
          reason: 'за полторы секунды змейка обязана проехать');
    });
  });

  test('после конца партии шаги больше ничего не меняют', () async {
    // Иначе «мёртвая» змейка продолжала бы ползти и набирать очки под
    // экраном проигрыша.
    final g = await game();
    g.setupForTest(body: [const Cell(0, 5)], dir: const Cell(-1, 0));
    g.stepForTest();
    expect(g.gameOver.value, isTrue);
    final body = g.bodyForTest;
    final score = g.score.value;
    g.update(1.0);
    expect(g.bodyForTest, body);
    expect(g.score.value, score);
  });
}
