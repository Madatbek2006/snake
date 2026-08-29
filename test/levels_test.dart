// Валидность раскладок уровней при произвольных размерах и ФОРМАХ полей:
// препятствия внутри игровой формы, спавн и стартовый коридор свободны,
// клетки не дублируются, арки корректны.

import 'package:flutter_test/flutter_test.dart';

import 'package:snake/models/level.dart';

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
