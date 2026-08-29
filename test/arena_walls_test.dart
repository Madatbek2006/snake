import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/arena_builder.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/models/level.dart';
import 'package:snake/models/snake_view.dart';

/// ============================================================================
/// НАРИСОВАННАЯ СТЕНА СТОИТ ТАМ ЖЕ, ГДЕ УБИВАЕТ ГРАНИЦА
/// ============================================================================
///
/// Стена — обещание игроку: «сюда нельзя». Но убивает не она, а игровая
/// логика: [ArenaGeometry.isPlayable]. Это две разные вещи, и держатся они
/// вместе только тем, что построены из одной формы поля.
///
/// Разъедутся — игрок либо умрёт на пустом месте, либо пройдёт сквозь стену.
/// По снимку кадра такое почти не видно: стены длинные, ошибка в одну клетку
/// теряется в общем контуре. Поэтому проверка идёт не по картинке, а по
/// клеткам.
///
/// Способ — независимая истина: нужные рёбра считаются В ЛОБ, перебором всех
/// клеток и всех четырёх соседей. Это заведомо верно и заведомо медленно.
/// Быстрая склейка в длинные отрезки (`outlineRuns`) сверяется с этим
/// перебором. Совпали множества — склейка не потеряла и не выдумала ребра.
void main() {
  /// Рёбра, требующие стены, посчитанные перебором: клетка игровая, а сосед в
  /// направлении (dx,dz) — нет. Ключ описывает РЕБРО, а не отрезок.
  Set<String> edgesByBruteForce(ArenaGeometry geo) {
    final need = <String>{};
    for (var x = 0; x < geo.gw; x++) {
      for (var z = 0; z < geo.gh; z++) {
        if (!geo.isPlayable(x, z)) continue;
        for (final (dx, dz) in const [(0, -1), (0, 1), (-1, 0), (1, 0)]) {
          if (!geo.isPlayable(x + dx, z + dz)) need.add('$x,$z,$dx,$dz');
        }
      }
    }
    return need;
  }

  /// Те же рёбра, но разложенные обратно из склеенных отрезков.
  List<String> edgesFromRuns(ArenaGeometry geo) {
    final out = <String>[];
    for (final r in ArenaBuilder.outlineRuns(geo)) {
      for (var i = r.from; i <= r.to; i++) {
        out.add(r.alongX
            ? '$i,${r.line},0,${r.side}'
            : '${r.line},$i,${r.side},0');
      }
    }
    return out;
  }

  void checkShape(ArenaGeometry geo, String what) {
    final need = edgesByBruteForce(geo);
    final got = edgesFromRuns(geo);

    // Ни одно ребро не закрыто дважды: два бокса на одном месте — это
    // z-fighting и лишняя геометрия в каждом кадре.
    expect(got.length, got.toSet().length,
        reason: '$what: одно ребро закрыто стеной дважды');
    expect(got.toSet(), need, reason: '$what: контур стен разошёлся с формой');
    expect(need, isNotEmpty,
        reason: '$what: у формы нет ни одного края — проверять нечего, '
            'а значит проверка ничего и не значит');
  }

  ArenaGeometry shape(List<String> rows) {
    // Карта задана рисунком: '#' — игровая клетка, '.' — обрыв. Строка = ряд
    // по X, номер строки = z. Так форму видно глазом прямо в тесте.
    final gh = rows.length, gw = rows.first.length;
    for (final r in rows) {
      expect(r.length, gw, reason: 'строки карты разной длины');
    }
    final playable = <int>{};
    for (var z = 0; z < gh; z++) {
      for (var x = 0; x < gw; x++) {
        if (rows[z][x] == '#') playable.add(x * gh + z);
      }
    }
    return ArenaGeometry(gw: gw, gh: gh, cell: 1.6, playable: playable);
  }

  group('склейка стен не теряет и не выдумывает рёбра', () {
    test('одна клетка — четыре стены', () {
      final geo = shape(['#']);
      expect(ArenaBuilder.outlineRuns(geo), hasLength(4));
      checkShape(geo, 'одна клетка');
    });

    test('прямоугольник', () {
      checkShape(shape(['####', '####', '####']), 'прямоугольник');
    });

    test('Г-образное поле', () {
      checkShape(
          shape([
            '###..',
            '###..',
            '#####',
            '#####',
          ]),
          'Г-образное');
    });

    test('КОЛЬЦО: у дырки внутри поля свой контур', () {
      // Самый трудный случай для склейки: внутренний контур идёт в обратную
      // сторону, и его рёбра легко потерять.
      checkShape(
          shape([
            '#####',
            '#...#',
            '#...#',
            '#####',
          ]),
          'кольцо');
    });

    test('два острова: отрезки не склеиваются ЧЕРЕЗ пропуск', () {
      // Если бы склейка шла «пока не кончился ряд», два острова слились бы в
      // одну стену поперёк пустоты.
      final geo = shape(['##.##', '##.##']);
      checkShape(geo, 'два острова');
      final top = ArenaBuilder.outlineRuns(geo)
          .where((r) => r.alongX && r.line == 0 && r.side == -1);
      expect(top, hasLength(2),
          reason: 'верхний край двух островов должен быть ДВУМЯ отрезками');
    });

    test('шахматка: ни одно ребро не склеивается', () {
      final geo = shape(['#.#.#', '.#.#.', '#.#.#']);
      checkShape(geo, 'шахматка');
      for (final r in ArenaBuilder.outlineRuns(geo)) {
        expect(r.from, r.to, reason: 'у отдельных клеток нечего склеивать');
      }
    });

    test('коридор в одну клетку', () {
      checkShape(shape(['#', '#', '#', '#']), 'вертикальный коридор');
      checkShape(shape(['####']), 'горизонтальный коридор');
    });
  });

  test('РЕАЛЬНЫЕ уровни: стены совпадают с формой, по которой судит игра', () {
    // Форма берётся у самой игры (`geoForTest`), а не собирается тестом из
    // комнат заново: вторая копия правил проверяла бы саму себя.
    checkShape(SnakeGame(view: SnakeView.thirdPerson).geoForTest, 'классика');
    for (final lvl in kLevels) {
      final g = SnakeGame(view: SnakeView.thirdPerson, level: lvl).geoForTest;
      checkShape(g, lvl.name);
    }
  });
}
