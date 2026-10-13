import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart';

import 'package:snake/game/season.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/classic_island_store.dart';
import 'package:snake/state/model_store.dart';

/// ============================================================================
/// УДАР О КРАЙ ПОЛЯ: НОС КАСАЕТСЯ КУСТА
/// ============================================================================
///
/// Жалоба владельца: «голова змейки не касается стены, а игра заканчивается».
/// Кромка поля — кусты, валуны, брёвна острова — стоит за краем клетки на
/// разном удалении, и голова, замершая у края клетки, до неё не доставала.
///
/// Проверка смотрит на ту же геометрию острова, что видит игрок, но СВОИМ
/// способом: не лучом, как игра, а расстоянием от точек лба до ближайшего
/// треугольника кромки. В миг удара оно должно быть почти нулевым, голова при
/// этом не должна уйти в куст, а потом — отскочить.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Одной проверкой: кэш rootBundle из зоны одной проверки следующей не
  // отвечает.
  test(
    'удар о кромку: нос касается, не тонет, голова отскакивает',
    () async {
      await loadSnakeModel();
      SeasonClock.override = Season.summer;
      addTearDown(() => SeasonClock.override = null);

      for (final cells in const [11, 15, 27]) {
        final island = (await loadClassicIsland(cells))!;
        final border = [
          for (final p in island)
            if ((p.materialName ?? '').contains('border') ||
                (p.materialName ?? '').contains('near'))
              p.mesh.gpuData,
        ];
        expect(border, isNotEmpty, reason: 'у острова $cells нет кромки');

        final g = SnakeGame(
          view: SnakeView.map,
          classicSize: cells,
          randomSeed: 3,
        );
        g.size = Vector2(844, 390);
        await g.onLoad();
        g.update(1 / 60);
        final (halfW, height) = g.headSizeForTest;

        final rnd = math.Random(cells);
        final gaps = <double>[];
        // По два места на каждую сторону, в случайных точках вдоль неё.
        for (var k = 0; k < 8; k++) {
          final side = k % 4;
          final along = 1 + rnd.nextInt(cells - 2);
          final (Cell head, Cell dir) = switch (side) {
            0 => (Cell(along, 0), const Cell(0, -1)),
            1 => (Cell(cells - 1, along), const Cell(1, 0)),
            2 => (Cell(along, cells - 1), const Cell(0, 1)),
            _ => (Cell(0, along), const Cell(-1, 0)),
          };
          final why =
              'поле $cells, клетка (${head.x}, ${head.z}) → '
              '(${dir.x}, ${dir.z})';
          g.restart();
          g.setupForTest(
            body: [
              for (var i = 0; i < 5; i++)
                Cell(head.x - dir.x * i, head.z - dir.z * i),
            ],
            dir: dir,
          );
          g.stepForTest();
          expect(g.gameOver.value, isTrue, reason: why);
          // Удара ещё нет: голова сперва ДОЕЗЖАЕТ до куста.
          expect(g.crash.value, isNull, reason: '$why: удар раньше касания');
          final start = g.headWorldForTest.clone();
          var frames = 0;
          while (g.crash.value == null && frames < 120) {
            g.update(1 / 60);
            frames++;
          }
          expect(g.crash.value, CrashKind.wall, reason: why);
          expect(frames, greaterThan(1), reason: '$why: доезд мгновенный');

          final d = Vector3(dir.x.toDouble(), 0, dir.z.toDouble());
          final s = Vector3(-d.z, 0, d.x);
          final nose = g.headWorldForTest;
          expect(
            (nose - start).dot(d),
            greaterThan(0.3),
            reason: '$why: голова не доехала дальше центра клетки',
          );

          // Лоб: полукруг полуширины головы, на двух высотах.
          var gap = double.infinity;
          for (final f in const [-0.7, -0.35, 0.0, 0.35, 0.7]) {
            final l = f * halfW;
            final back = halfW - math.sqrt(halfW * halfW - l * l);
            for (final h in const [0.3, 0.7]) {
              final p = Vector3(
                nose.x - d.x * back + s.x * l,
                height * h,
                nose.z - d.z * back + s.z * l,
              );
              gap = math.min(gap, _nearest(border, p, 1.5));
            }
          }
          gaps.add(gap);
          expect(
            gap,
            lessThan(0.2),
            reason: '$why: лоб не достал до кромки (${gap.toStringAsFixed(2)})',
          );

          // Не утонул: середина головы далеко от кромки.
          final mid = Vector3(
            nose.x - d.x * halfW,
            height * 0.5,
            nose.z - d.z * halfW,
          );
          expect(
            _nearest(border, mid, 1.5),
            greaterThan(0.12),
            reason: '$why: голова ушла в кромку',
          );

          // Отскок: через полсекунды голова отъехала назад.
          for (var i = 0; i < 30; i++) {
            g.update(1 / 60);
          }
          final back = (nose - g.headWorldForTest).dot(d);
          expect(back, greaterThan(0.12), reason: '$why: нет отскока');
          expect(back, lessThan(0.5), reason: '$why: отскок слишком далеко');
        }
        // ignore: avoid_print
        print(
          '[кромка $cells] зазор лба: '
          '${gaps.map((v) => v.toStringAsFixed(2)).join(' ')}',
        );
        g.onRemove();
      }
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

/// Расстояние от [p] до ближайшего треугольника сеток (плоские данные движка,
/// 12 чисел на вершину); дальше [far] — [far].
double _nearest(List<Float32List> meshes, Vector3 p, double far) {
  var best = far;
  final a = Vector3.zero(), b = Vector3.zero(), c = Vector3.zero();
  for (final m in meshes) {
    for (var o = 0; o + 36 <= m.length; o += 36) {
      final ax = m[o], ay = m[o + 1], az = m[o + 2];
      final bx = m[o + 12], by = m[o + 13], bz = m[o + 14];
      final cx = m[o + 24], cy = m[o + 25], cz = m[o + 26];
      if (math.min(ax, math.min(bx, cx)) > p.x + best ||
          math.max(ax, math.max(bx, cx)) < p.x - best ||
          math.min(ay, math.min(by, cy)) > p.y + best ||
          math.max(ay, math.max(by, cy)) < p.y - best ||
          math.min(az, math.min(bz, cz)) > p.z + best ||
          math.max(az, math.max(bz, cz)) < p.z - best) {
        continue;
      }
      a.setValues(ax, ay, az);
      b.setValues(bx, by, bz);
      c.setValues(cx, cy, cz);
      final dist = (_closestOnTriangle(p, a, b, c) - p).length;
      if (dist < best) best = dist;
    }
  }
  return best;
}

/// Ближайшая к [p] точка треугольника [a][b][c] (Эриксон, «Real-Time
/// Collision Detection», 5.1.5).
Vector3 _closestOnTriangle(Vector3 p, Vector3 a, Vector3 b, Vector3 c) {
  final ab = b - a, ac = c - a, ap = p - a;
  final d1 = ab.dot(ap), d2 = ac.dot(ap);
  if (d1 <= 0 && d2 <= 0) return a.clone();
  final bp = p - b;
  final d3 = ab.dot(bp), d4 = ac.dot(bp);
  if (d3 >= 0 && d4 <= d3) return b.clone();
  final vc = d1 * d4 - d3 * d2;
  if (vc <= 0 && d1 >= 0 && d3 <= 0) return a + ab * (d1 / (d1 - d3));
  final cp = p - c;
  final d5 = ab.dot(cp), d6 = ac.dot(cp);
  if (d6 >= 0 && d5 <= d6) return c.clone();
  final vb = d5 * d2 - d1 * d6;
  if (vb <= 0 && d2 >= 0 && d6 <= 0) return a + ac * (d2 / (d2 - d6));
  final va = d3 * d6 - d5 * d4;
  if (va <= 0 && (d4 - d3) >= 0 && (d5 - d6) >= 0) {
    return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)));
  }
  final denom = 1 / (va + vb + vc);
  return a + ab * (vb * denom) + ac * (vc * denom);
}
