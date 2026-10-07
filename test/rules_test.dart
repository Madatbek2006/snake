import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/level.dart';

import 'level_fixtures.dart';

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
      // ТЕЛО ИЗ ТРЁХ КЛЕТОК, и это не мелочь. С телом из двух развернувшаяся
      // голова входит в клетку ПОСЛЕДНЕГО элемента — то есть законно уходящего
      // хвоста, — и смерти не происходит независимо от того, работает запрет
      // или нет. Мутационный прогон это и показал: запрет можно было
      // превратить в мёртвый код, и тест оставался зелёным.
      g.setupForTest(
        body: const [Cell(5, 5), Cell(4, 5), Cell(3, 5)],
        dir: const Cell(1, 0), // идём вправо
      );
      // Два поворота подряд в одну сторону складываются в разворот. Второй
      // обязан быть отклонён — иначе змейка воткнётся в собственную шею.
      g..turnLeft()..turnLeft();
      g.stepForTest();
      expect(g.gameOver.value, isFalse,
          reason: 'разворот пропущен — змейка убилась о собственную шею');
      // ПЕРВЫЙ поворот применяется (курс становится (0,−1)), а второй —
      // отклоняется, потому что он и есть разворот относительно фактического
      // курса. Значит голова уходит НАЛЕВО, а не назад.
      expect(g.dirForTest, const Cell(0, -1),
          reason: 'курс не тот: применились либо оба поворота, либо ни одного');
      expect(g.bodyForTest.first, const Cell(5, 4),
          reason: 'голова пошла не налево');
    });

    test('обычный поворот применяется', () async {
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(4, 5)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      // СТОРОНА ПОВОРОТА ПРОВЕРЯЕТСЯ ЯВНО. Раньше здесь стояло «по X остаться,
      // по Z сдвинуться» — этому одинаково удовлетворяют оба поворота, и
      // перевёрнутый руль (влево едет вправо) проходил мимо.
      //
      // Ось экрана: змейка смотрит в +X, «налево» для неё — это −Z (модель
      // стоит лицом в +Z, слева от курса +X лежит −Z).
      g.turnLeft();
      g.stepForTest();
      expect(g.bodyForTest.first, const Cell(5, 4),
          reason: 'поворот налево увёл голову не туда — руль перевёрнут?');

      final g2 = await game();
      g2.setupForTest(
        body: const [Cell(5, 5), Cell(4, 5)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      g2.turnRight();
      g2.stepForTest();
      expect(g2.bodyForTest.first, const Cell(5, 6),
          reason: 'поворот направо увёл голову не туда');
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

  group('дыры, которые нашёл мутационный прогон', () {
    // Каждая проверка здесь закрывает поломку, которую прежние 82 теста
    // пропускали молча. Названия — то, что увидел бы игрок.

    test('убивает КАЖДАЯ из четырёх стен, а не только левая', () async {
      // Раньше проверялся один левый край. Сдвиг границы по нижнему краю на
      // клетку проходил мимо — и не безобидно: ключ клетки `x*_gh + z` при
      // z == _gh совпадает с ключом (x+1, 0), то есть выход за нижний край
      // выглядит для игры входом в СОСЕДНИЙ СТОЛБЕЦ. Голова уезжает за поле,
      // и партия продолжается.
      for (final (name, start, dir) in [
        ('левая', const Cell(0, 5), const Cell(-1, 0)),
        ('правая', null, const Cell(1, 0)),
        ('верхняя', const Cell(5, 0), const Cell(0, -1)),
        ('нижняя', null, const Cell(0, 1)),
      ]) {
        final g = await game();
        final (gw, gh) = g.gridForTest;
        final from = start ??
            (dir.x > 0 ? Cell(gw - 1, 5) : Cell(5, gh - 1));
        g.setupForTest(body: [from], dir: dir);
        g.stepForTest();
        expect(g.gameOver.value, isTrue,
            reason: '$name стена не убивает: из $from шагнули за поле и живы');
      }
    });

    test('препятствие уровня убивает', () async {
      // Набор ни разу не ставил голову в клетку камня: удаление проверки
      // препятствий проходило мимо, и змейка ездила сквозь лес.
      final lvl = kLevels.firstWhere((l) => l.obstacles.isNotEmpty);
      final g = SnakeGame(randomSeed: 1, level: lvl);
      await g.onLoad();
      final o = lvl.obstacles.first;
      // Встаём вплотную слева от препятствия и шагаем в него.
      g.setupForTest(body: [Cell(o.x - 1, o.z)], dir: const Cell(1, 0));
      g.stepForTest();
      expect(g.gameOver.value, isTrue,
          reason: '${lvl.name}: змейка прошла сквозь препятствие '
              '(${o.x},${o.z})');
    });

    test('ХВОСТ уходит, а не шея — тело остаётся цельным', () async {
      // Прежняя проверка смотрела только ДЛИНУ, поэтому «снимать не хвост, а
      // шею» проходило: длина та же, а тело рвётся на части и хвост навсегда
      // прибит к клетке рождения.
      final g = await game();
      g.setupForTest(
        body: const [Cell(5, 5), Cell(4, 5), Cell(3, 5)],
        dir: const Cell(1, 0),
        apple: const Cell(0, 0),
      );
      g.stepForTest();
      expect(g.bodyForTest, const [Cell(6, 5), Cell(5, 5), Cell(4, 5)],
          reason: 'тело сдвинулось не как змейка: ушёл не хвост');
    });

    test('ТЕМП растёт с едой и упирается в потолок', () async {
      // Разгон не проверялся ничем: его можно было отключить целиком.
      final g = await game();
      final start = g.stepIntervalForTest;
      expect(start, greaterThan(0), reason: 'шаг нулевой длины');

      var prev = start;
      for (var i = 0; i < 4; i++) {
        g.setupForTest(
          body: const [Cell(5, 5)],
          dir: const Cell(1, 0),
          apple: const Cell(6, 5),
        );
        g.stepForTest(); // съедаем
        expect(g.stepIntervalForTest, lessThan(prev),
            reason: 'после ${i + 1}-го яблока темп не вырос');
        prev = g.stepIntervalForTest;
      }
      // Дальше разгон обязан упереться: иначе игра станет неиграбельной.
      for (var i = 0; i < 6; i++) {
        g.setupForTest(
          body: const [Cell(5, 5)],
          dir: const Cell(1, 0),
          apple: const Cell(6, 5),
        );
        g.stepForTest();
      }
      expect(g.stepIntervalForTest, equals(prev),
          reason: 'разгон не остановился: ${g.stepIntervalForTest}');
    });

    test('КЛАССИКА выиграна, когда тело заняло всё свободное поле', () async {
      // Ветку победы по заполнению не проверял никто: сравнение >= можно было
      // сменить на >, и партия зависала бы без экрана победы.
      final g = await game();
      final (gw, gh) = g.gridForTest;
      // Тело во все клетки, кроме одной, куда и кладём яблоко.
      final all = <Cell>[];
      for (var x = 0; x < gw; x++) {
        for (var z = 0; z < gh; z++) {
          all.add(Cell(x, z));
        }
      }
      final target = all.removeLast();
      // Голова — сосед целевой клетки, чтобы шагнуть в неё.
      final head = Cell(target.x, target.z - 1);
      all.remove(head);
      g.setupForTest(
        body: [head, ...all.reversed],
        dir: const Cell(0, 1),
        apple: target,
      );
      g.stepForTest();
      expect(g.won.value, isTrue,
          reason: 'поле заполнено целиком, а победы нет');
    });

    test('после ПОБЕДЫ игра тоже замирает', () async {
      // Брат-близнец проверки про проигрыш, и промахивался он так же: один
      // большой update до шага не доводит.
      final lvl = kLevels.first;
      final g = SnakeGame(randomSeed: 3, level: lvl);
      await g.onLoad();
      g.setupForTest(
        body: const [Cell(5, 5)],
        dir: const Cell(1, 0),
        apple: const Cell(6, 5),
      );
      for (var i = 0; i < lvl.targetScore; i++) {
        g.setupForTest(
          body: const [Cell(5, 5)],
          dir: const Cell(1, 0),
          apple: const Cell(6, 5),
        );
        g.stepForTest();
      }
      expect(g.won.value, isTrue, reason: 'цель уровня не засчитана');
      final body = g.bodyForTest;
      for (var i = 0; i < 60; i++) {
        g.update(1 / 60);
      }
      expect(g.bodyForTest, body,
          reason: 'под экраном победы змейка продолжила ползти');
    });

    test('яблоко встаёт СЛУЧАЙНО, а не всегда в один угол', () async {
      // Замена случайной клетки на первую свободную проходила мимо: спавн
      // проверялся только на «клетка проходима и не под змейкой».
      final seen = <Cell>{};
      for (var seed = 0; seed < 12; seed++) {
        final g = SnakeGame(randomSeed: seed);
        await g.onLoad();
        seen.add(g.appleForTest);
      }
      expect(seen.length, greaterThan(3),
          reason: 'на двенадцати сидах яблоко встало всего в ${seen.length} '
              'разных клеток — раскладка перестала быть случайной');
    });

    test('один и тот же сид даёт одну и ту же партию', () async {
      // Обратная сторона: без воспроизводимости снимки кадров перестали бы
      // что-либо значить.
      final a = SnakeGame(randomSeed: 777);
      await a.onLoad();
      final b = SnakeGame(randomSeed: 777);
      await b.onLoad();
      expect(a.appleForTest, b.appleForTest);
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
    // ГОНЯЕМ МНОГО ОБЫЧНЫХ КАДРОВ, а не один большой update. Раньше здесь
    // стояло `g.update(1.0)` — и тест не проверял НИЧЕГО: предохранитель
    // режет кадр до 1/15 с ≈ 0.067 с, а шаг длится 0.20 с, так что до
    // единственного шага не хватало даже одного кадра, и тело сравнивалось
    // само с собой. Мутационный прогон снял заморозку целиком, и тест
    // остался зелёным.
    for (var i = 0; i < 60; i++) {
      g.update(1 / 60);
    }
    expect(g.bodyForTest, body, reason: 'мёртвая змейка продолжила ползти');
    expect(g.score.value, score);
  });
}
