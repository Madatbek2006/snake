import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/arena_builder.dart';
import 'package:snake/game/snake_game.dart';
import 'package:tiny3d/build/scene_builder.dart';
import 'package:tiny3d/math/aabb3d.dart';

import 'package:snake/models/level.dart';
import 'package:snake/models/snake_view.dart';

import 'level_fixtures.dart';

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

  group('ПОСТРОЕННЫЙ МИР, а не только индексы клеток', () {
    // Проверки выше смотрят на склейку рёбер — на индексы. Но игрок видит
    // не индексы, а коробки: пол, стены и декор препятствий. Мутационный
    // прогон показал, что между тем и другим есть зазор, и в нём умещаются
    // четыре поломки: стена с противоположной стороны клетки, стена короче
    // своего контура на клетку, пол со сдвигом на полклетки и декор камня,
    // уехавший от смертельной клетки.
    //
    // Здесь строится НАСТОЯЩИЙ мир (`ArenaBuilder.build`), и его коробки
    // сверяются с игровой формой поля.

    /// Коробки, которые лежат в диапазоне высот [lo, hi] — так отделяются
    /// стены (около 0…1.2) от пола (−0.5…0) и от всего остального.
    List<AABB3D> boxesAtHeight(World w, double lo, double hi) => [
          for (final o in w.statics)
            if (o.worldBounds.min.y >= lo - 1e-6 &&
                o.worldBounds.max.y <= hi + 1e-6)
              o.worldBounds,
        ];

    bool insideXZ(AABB3D b, double x, double z) =>
        x >= b.min.x - 1e-6 &&
        x <= b.max.x + 1e-6 &&
        z >= b.min.z - 1e-6 &&
        z <= b.max.z + 1e-6;

    void checkWorld(SnakeLevel? lvl, String what) {
      final game = SnakeGame(view: SnakeView.thirdPerson, level: lvl);
      final geo = game.geoForTest;
      final world = ArenaBuilder(geo, lvl).build();

      // ── ПОЛ ─────────────────────────────────────────────────────────────
      // Пол лежит ниже нуля: плита толщиной 0.5 с центром на −0.25.
      final floor = boxesAtHeight(world, -0.6, 0.01);
      expect(floor, isNotEmpty, reason: '$what: пола нет вовсе');
      for (var x = 0; x < geo.gw; x++) {
        for (var z = 0; z < geo.gh; z++) {
          if (!geo.isPlayable(x, z)) continue;
          // Щупаем УГЛЫ клетки, а не её центр. Сдвиг плиты ровно на полклетки
          // ставит крайние центры точно на кромку — по центрам такая поломка
          // проходит (проверено). Углы же уходят за край сразу.
          for (final (ox, oz) in const [
            (0.0, 0.0),
            (-0.45, -0.45),
            (0.45, -0.45),
            (-0.45, 0.45),
            (0.45, 0.45),
          ]) {
            final wx = geo.worldX(x + ox), wz = geo.worldZ(z + oz);
            expect(floor.any((b) => insideXZ(b, wx, wz)), isTrue,
                reason: '$what: под игровой клеткой ($x,$z) в углу ($ox,$oz) '
                    'нет пола — плита уехала, и змейка ползёт над обрывом');
          }
        }
      }

      // ── СТЕНЫ ───────────────────────────────────────────────────────────
      final walls = boxesAtHeight(world, -0.01, 1.3)
          .where((b) => b.max.y > 0.9) // отсечь низкий декор
          .toList();
      expect(walls, isNotEmpty, reason: '$what: стен нет вовсе');

      for (var x = 0; x < geo.gw; x++) {
        for (var z = 0; z < geo.gh; z++) {
          if (!geo.isPlayable(x, z)) continue;
          for (final (dx, dz) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            if (geo.isPlayable(x + dx, z + dz)) continue;
            // Три точки на ребре, чуть СНАРУЖИ игровой клетки: середина и оба
            // конца. Концы важны не меньше середины — стена, укороченная на
            // клетку, теряет по половине клетки с каждого края отрезка, и
            // проверка только по серединам её пропускает (проверено поломкой).
            for (final t in const [-0.45, 0.0, 0.45]) {
              final ex = geo.worldX(x + dx * 0.6 + (dx == 0 ? t : 0));
              final ez = geo.worldZ(z + dz * 0.6 + (dz == 0 ? t : 0));
              expect(walls.any((b) => insideXZ(b, ex, ez)), isTrue,
                  reason: '$what: у клетки ($x,$z) со стороны ($dx,$dz) в '
                      'точке t=$t НЕТ стены — обещание «сюда нельзя» '
                      'нарисовано не полностью');
            }
          }
          // И обратное: над самой игровой клеткой стены быть не должно.
          final cx = geo.worldX(x.toDouble()), cz = geo.worldZ(z.toDouble());
          expect(walls.any((b) => insideXZ(b, cx, cz)), isFalse,
              reason: '$what: стена накрыла игровую клетку ($x,$z) — '
                  'нарисовано «нельзя» там, где можно');
        }
      }

      // ── ДЕКОР ПРЕПЯТСТВИЙ ───────────────────────────────────────────────
      // Ровно тот страх, о котором предупреждает шапка ArenaGeometry:
      // «камень стоит не там, где убивает».
      for (final o in lvl?.obstacles ?? const <LevelObstacle>[]) {
        final x0 = geo.worldX(o.x - 0.5), x1 = geo.worldX(o.x + o.w - 0.5);
        final z0 = geo.worldZ(o.z - 0.5), z1 = geo.worldZ(o.z + o.d - 0.5);
        final hit = world.statics.any((s) {
          final b = s.worldBounds;
          if (b.max.y < 0.2) return false; // пол
          final cx = (b.min.x + b.max.x) / 2, cz = (b.min.z + b.max.z) / 2;
          return cx >= x0 - 1e-6 &&
              cx <= x1 + 1e-6 &&
              cz >= z0 - 1e-6 &&
              cz <= z1 + 1e-6;
        });
        expect(hit, isTrue,
            reason: '$what: у препятствия (${o.x},${o.z}) ${o.w}×${o.d} нет '
                'ни одного объекта в его следе — камень стоит не там, где '
                'убивает');
      }
    }

    test('классика', () => checkWorld(null, 'классика'));

    for (final lvl in kLevels) {
      test(lvl.name, () => checkWorld(lvl, lvl.name));
    }
  });
}
