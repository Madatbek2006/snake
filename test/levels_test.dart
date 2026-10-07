// Валидность раскладок уровней при произвольных размерах и ФОРМАХ полей:
// препятствия внутри игровой формы, спавн и стартовый коридор свободны,
// клетки не дублируются, арки корректны.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:snake/models/level.dart';

import 'level_fixtures.dart';

/// Игровые клетки уровня (объединение комнат; пусто — вся сетка).
Set<int> playableOf(SnakeLevel lvl) {
  int key(int x, int z) => x * lvl.gridH + z;
  if (lvl.rooms.isEmpty) {
    return {
      for (var x = 0; x < lvl.gridW; x++)
        for (var z = 0; z < lvl.gridH; z++) key(x, z),
    };
  }
  final s = <int>{};
  for (final r in lvl.rooms) {
    for (var x = r.$1; x < r.$1 + r.$3; x++) {
      for (var z = r.$2; z < r.$2 + r.$4; z++) {
        expect(x, inInclusiveRange(0, lvl.gridW - 1),
            reason: '${lvl.name}: комната выходит за сетку по x');
        expect(z, inInclusiveRange(0, lvl.gridH - 1),
            reason: '${lvl.name}: комната выходит за сетку по z');
        s.add(key(x, z));
      }
    }
  }
  return s;
}

void main() {
  test('препятствия уровней валидны и внутри формы поля', () {
    for (final lvl in kLevels) {
      int key(int x, int z) => x * lvl.gridH + z;
      final playable = playableOf(lvl);
      final seen = <int>{}; // ВСЕ занятые клетки (включая пролёты арок)
      for (final o in lvl.obstacles) {
        if (o.kind == ObstacleKind.arch) {
          expect((o.w >= 3 && o.d == 1) || (o.w == 1 && o.d >= 3), isTrue,
              reason: '${lvl.name}: арка (${o.x},${o.z}) — пролёт должен быть '
                  '≥3 клеток вдоль одной оси (w=${o.w}, d=${o.d})');
        }
        for (var dx = 0; dx < o.w; dx++) {
          for (var dz = 0; dz < o.d; dz++) {
            final x = o.x + dx, z = o.z + dz;
            expect(playable.contains(key(x, z)), isTrue,
                reason: '${lvl.name}: клетка препятствия вне формы ($x,$z)');
            expect(seen.add(key(x, z)), isTrue,
                reason: '${lvl.name}: дубль/пересечение клетки ($x,$z)');
          }
        }
      }

      // Спавн: голова + 2 клетки тела (на +Z) внутри формы и не в препятствиях.
      for (var i = 0; i <= 2; i++) {
        final k = key(lvl.spawnX, lvl.spawnZ + i);
        expect(playable.contains(k), isTrue,
            reason: '${lvl.name}: тело спавна вне формы '
                '(${lvl.spawnX},${lvl.spawnZ + i})');
        expect(seen.contains(k), isFalse,
            reason: '${lvl.name}: препятствие на теле спавна');
      }
      // Стартовый коридор: 5 клеток по курсу (−Z) свободны — мгновенная
      // смерть невозможна, у игрока есть время среагировать.
      for (var i = 1; i <= 5; i++) {
        final k = key(lvl.spawnX, lvl.spawnZ - i);
        expect(playable.contains(k), isTrue,
            reason: '${lvl.name}: коридор спавна вне формы '
                '(${lvl.spawnX},${lvl.spawnZ - i})');
        expect(seen.contains(k), isFalse,
            reason: '${lvl.name}: препятствие в коридоре спавна '
                '(${lvl.spawnX},${lvl.spawnZ - i})');
      }
    }
  });

  test('индексы уровней соответствуют позициям', () {
    for (var i = 0; i < kLevels.length; i++) {
      expect(kLevels[i].index, i, reason: kLevels[i].name);
    }
  });

  // Стартовое тело — ЧЕТЫРЕ клетки хвоста на +Z (см. SnakeGame._reset), а не
  // две: проверка выше их не покрывала, и уровень с полем, кончающимся сразу
  // за спавном, ловился бы только в игре.
  test('стартовый хвост целиком на поле и вне препятствий', () {
    for (final lvl in kLevels) {
      int key(int x, int z) => x * lvl.gridH + z;
      final playable = playableOf(lvl);
      final blocked = blockedOf(lvl);
      for (var i = 1; i <= 4; i++) {
        final k = key(lvl.spawnX, lvl.spawnZ + i);
        expect(lvl.spawnZ + i, lessThan(lvl.gridH),
            reason: '${lvl.name}: хвост выходит за сетку по z');
        expect(playable.contains(k), isTrue,
            reason: '${lvl.name}: хвост вне формы '
                '(${lvl.spawnX},${lvl.spawnZ + i})');
        expect(blocked.contains(k), isFalse,
            reason: '${lvl.name}: препятствие под хвостом '
                '(${lvl.spawnX},${lvl.spawnZ + i})');
      }
    }
  });

  // Стартовый цикл выше проверяет ХВОСТ (клетки sz+1…sz+4), а сама клетка
  // спавна и то, что ПЕРЕД головой, оставались без присмотра. Обе ошибки в
  // данных нового уровня дают не кривую картинку, а несыгранную партию.
  test('клетка СПАВНА свободна — голова не внутри камня', () {
    for (final lvl in kLevels) {
      int key(int x, int z) => x * lvl.gridH + z;
      final k = key(lvl.spawnX, lvl.spawnZ);
      expect(playableOf(lvl).contains(k), isTrue,
          reason: '${lvl.name}: спавн (${lvl.spawnX},${lvl.spawnZ}) вне формы поля');
      expect(blockedOf(lvl).contains(k), isFalse,
          reason: '${lvl.name}: спавн внутри препятствия');
    }
  });

  test('ПЕРЕД ГОЛОВОЙ есть куда шагнуть — иначе смерть на первом шаге', () {
    // Змейка стартует курсом на −Z (SnakeGame: _dir = Cell(0, -1)).
    // Камень или край прямо по курсу — это партия, проигранная раньше, чем
    // игрок успел коснуться экрана. Требуем ТРИ свободные клетки: одной мало,
    // на такой скорости повернуть не успеть.
    const need = 3;
    for (final lvl in kLevels) {
      int key(int x, int z) => x * lvl.gridH + z;
      final playable = playableOf(lvl);
      final blocked = blockedOf(lvl);
      for (var i = 1; i <= need; i++) {
        final z = lvl.spawnZ - i;
        expect(z, greaterThanOrEqualTo(0),
            reason: '${lvl.name}: до края поля ${i - 1} клеток по курсу');
        final k = key(lvl.spawnX, z);
        expect(playable.contains(k) && !blocked.contains(k), isTrue,
            reason: '${lvl.name}: на $i-м шаге по курсу (${lvl.spawnX},$z) '
                'стена или препятствие');
      }
    }
  });

  test('у каждого уровня своё имя и достижимая цель', () {
    final names = <String>{};
    for (final lvl in kLevels) {
      expect(lvl.name.trim(), isNotEmpty, reason: 'уровень без имени');
      expect(names.add(lvl.name), isTrue,
          reason: 'имя «${lvl.name}» встречается дважды — в списке уровней '
              'их будет не различить');
      expect(lvl.targetScore, greaterThan(0),
          reason: '${lvl.name}: цель ${lvl.targetScore} — уровень выигран сразу');
    }
  });

  // Еда встаёт в ЛЮБУЮ свободную клетку поля. Если часть поля отрезана
  // препятствиями, яблоко рано или поздно появится там, куда не доползти, и
  // уровень станет непроходимым. Проверяем, что свободные клетки связны.
  test('всё свободное поле достижимо от спавна', () {
    for (final lvl in kLevels) {
      int key(int x, int z) => x * lvl.gridH + z;
      final playable = playableOf(lvl);
      final blocked = blockedOf(lvl);
      final free = playable.where((k) => !blocked.contains(k)).toSet();

      final start = key(lvl.spawnX, lvl.spawnZ);
      final seen = <int>{start};
      final queue = <int>[start];
      while (queue.isNotEmpty) {
        final k = queue.removeLast();
        final x = k ~/ lvl.gridH, z = k % lvl.gridH;
        for (final (dx, dz) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final n = key(x + dx, z + dz);
          if (x + dx < 0 || x + dx >= lvl.gridW) continue;
          if (z + dz < 0 || z + dz >= lvl.gridH) continue;
          if (!free.contains(n) || !seen.add(n)) continue;
          queue.add(n);
        }
      }
      final unreachable = free.difference(seen);
      expect(unreachable, isEmpty,
          reason: '${lvl.name}: ${unreachable.length} свободных клеток '
              'отрезаны от спавна — там может появиться недостижимая еда');
    }
  });
  group('дыры, которые нашёл мутационный прогон', () {

    test('цель уровня ДОСТИЖИМА, а не просто больше нуля', () {
      // Проверка называлась «достижимая цель», а требовала лишь targetScore > 0.
      // Верхней границы не было, и цель в 999 очков на поле 25×25 её
      // устраивала — уровень непроходим, а набор зелёный.
      for (final lvl in kLevels) {
        final playable = playableOf(lvl);
        final blocked = blockedOf(lvl);
        final free = playable.length - blocked.length;
        expect(lvl.targetScore, lessThan(free),
            reason: '${lvl.name}: цель ${lvl.targetScore} при $free свободных '
                'клетках — столько яблок на поле не поместится');
      }
    });

    test('размер поля СОВПАДАЕТ с тем, что обещает описание', () {
      // Сетку не сверял ни один тест — ни с описанием, ни с чем-либо ещё.
      // Урезать поле на целый столбец можно было незаметно. А описание размер
      // называет, и это второй, независимый источник правды.
      final re = RegExp(r'(\d+)\s*[×x]\s*(\d+)');
      var checked = 0;
      for (final lvl in kLevels) {
        final m = re.firstMatch(lvl.description);
        if (m == null) continue;
        checked++;
        expect([int.parse(m.group(1)!), int.parse(m.group(2)!)],
            [lvl.gridW, lvl.gridH],
            reason: '${lvl.name}: описание обещает ${m.group(0)}, '
                'а поле ${lvl.gridW}×${lvl.gridH}');
      }
      expect(checked, greaterThan(3),
          reason: 'размеры называют всего $checked описаний — проверять нечего');
    });

    test('форма поля ЗАНИМАЕТ всю объявленную сетку', () {
      // Если поле объявлено 19×19, а комнаты покрывают только 17 строк, то
      // объявленный размер — неправда: у одного края поля выступ есть, у
      // противоположного обрыв. Прежние проверки требовали лишь, чтобы
      // препятствия и спавн лежали ВНУТРИ формы, а сама форма могла ужаться.
      for (final lvl in kLevels) {
        if (lvl.rooms.isEmpty) continue;
        var maxX = 0, maxZ = 0, minX = 1 << 30, minZ = 1 << 30;
        for (final r in lvl.rooms) {
          minX = math.min(minX, r.$1);
          minZ = math.min(minZ, r.$2);
          maxX = math.max(maxX, r.$1 + r.$3);
          maxZ = math.max(maxZ, r.$2 + r.$4);
        }
        expect([minX, minZ, maxX, maxZ], [0, 0, lvl.gridW, lvl.gridH],
            reason: '${lvl.name}: форма занимает x $minX..$maxX, z $minZ..$maxZ '
                'при поле ${lvl.gridW}×${lvl.gridH} — объявленный размер '
                'больше настоящего');
      }
    });

    test('коридор «Вулкана» перекрыт аркой — иначе уровень теряет замысел', () {
      // ПОЧЕМУ ПРОВЕРКА ИМЕННАЯ, А НЕ ОБЩАЯ. Сначала я написал общее правило
      // «закрой любую арку — поле развалится». Оно упало на «Лесе»: там арка
      // стоит посреди открытого поля, это УКРАШЕНИЕ, под которым просто
      // проходят. Арки в игре двух родов — ворота и декорация, — а данные их
      // никак не различают, и вывести одно из другого нельзя.
      //
      // Поэтому закрепляется то, что можно закрепить честно: у «Вулкана» две
      // камеры соединены ТОЛЬКО пролётом арки, и об этом прямо сказано в
      // комментарии рядом с раскладкой. Разверни арку на 90° — опоры встанут
      // вдоль стены, проход останется открытым рядом, и замысел уровня
      // исчезнет. Мутационный прогон это и проделал: набор остался зелёным.
      //
      // Проверка сломается, если уровень СОЗНАТЕЛЬНО перерисуют — и это
      // правильно: перерисовка должна заставить перечитать замысел.
      final lvl = kLevels.firstWhere((l) => l.name == 'Вулкан');
      int key(int x, int z) => x * lvl.gridH + z;
      final playable = playableOf(lvl);
      final blocked = blockedOf(lvl);

      final arch = lvl.obstacles.firstWhere((o) => o.kind == ObstacleKind.arch);
      final closed = <int>{
        for (var dx = 0; dx < arch.w; dx++)
          for (var dz = 0; dz < arch.d; dz++) key(arch.x + dx, arch.z + dz),
      };
      final free = playable
          .where((k) => !blocked.contains(k) && !closed.contains(k))
          .toSet();

      final start = key(lvl.spawnX, lvl.spawnZ);
      expect(free.contains(start), isTrue, reason: 'спавн оказался под аркой');
      final seen = <int>{start};
      final queue = <int>[start];
      while (queue.isNotEmpty) {
        final k = queue.removeLast();
        final x = k ~/ lvl.gridH, z = k % lvl.gridH;
        for (final (dx, dz) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final nx = x + dx, nz = z + dz;
          if (nx < 0 || nx >= lvl.gridW || nz < 0 || nz >= lvl.gridH) continue;
          final n = key(nx, nz);
          if (!free.contains(n) || !seen.add(n)) continue;
          queue.add(n);
        }
      }
      expect(seen.length, lessThan(free.length),
          reason: 'закрыли арку (${arch.x},${arch.z}) w=${arch.w} d=${arch.d}, '
              'а поле осталось связным: значит она стоит не поперёк коридора '
              'и вторая камера достижима в обход');
    });
  });
}

/// Смертельные клетки уровня — зеркало `SnakeGame._obstacles`: у арки это
/// ТОЛЬКО опоры (крайние клетки пролёта), под перекладиной проход открыт.
Set<int> blockedOf(SnakeLevel lvl) {
  int key(int x, int z) => x * lvl.gridH + z;
  final s = <int>{};
  for (final o in lvl.obstacles) {
    if (o.kind == ObstacleKind.arch) {
      s.add(key(o.x, o.z));
      s.add(key(o.x + o.w - 1, o.z + o.d - 1));
    } else {
      for (var dx = 0; dx < o.w; dx++) {
        for (var dz = 0; dz < o.d; dz++) {
          s.add(key(o.x + dx, o.z + dz));
        }
      }
    }
  }
  return s;

}