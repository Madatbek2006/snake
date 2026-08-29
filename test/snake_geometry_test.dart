import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart';

import 'package:snake/game/snake_geometry.dart';

/// ============================================================================
/// ГЕОМЕТРИЯ ТЕЛА ЗМЕЙКИ
/// ============================================================================
///
/// Пять чистых функций, из которых каждый кадр строится труба тела: убрать
/// совпадающие точки, скруглить углы, разложить равномерно по длине, задать
/// толщину, повернуть голову. Состояния у них нет, входы и выходы — числа,
/// поэтому проверять их можно НЕЗАВИСИМОЙ ИСТИНОЙ: посчитать ответ другим
/// способом и сравнить, а не смотреть на кадр.
///
/// Цена ошибки тут не косметическая. Труба строится по касательным между
/// соседними точками: два совпадающих узла дают нулевой вектор, нормализация
/// — NaN, и весь меш уходит в никуда. Ровно от этого стоит [dedupePoints], и
/// ровно это проверяется первым.
void main() {
  Vector3 v(double x, double z) => Vector3(x, 0, z);

  group('dedupePoints — защита от нулевых сегментов', () {
    test('совпадающие подряд точки убираются', () {
      final out = dedupePoints([v(0, 0), v(0, 0), v(1, 0), v(1, 0), v(2, 0)]);
      expect(out, hasLength(3));
    });

    test('НИ ОДНОЙ пары совпадающих точек на выходе — иначе NaN в трубе', () {
      // Главное свойство: не «стало короче», а «нулевых сегментов не осталось».
      final out = dedupePoints([
        for (var i = 0; i < 10; i++) v(i ~/ 3 * 1.0, 0),
      ]);
      for (var i = 1; i < out.length; i++) {
        expect((out[i] - out[i - 1]).length, greaterThan(1e-4),
            reason: 'сегмент $i нулевой — касательная выродится в NaN');
      }
    });

    test('тело, схлопнувшееся в ТОЧКУ, всё равно даёт две разные точки', () {
      // Так бывает на первом кадре партии, пока тело ещё не растянулось.
      final out = dedupePoints([v(3, 3), v(3, 3), v(3, 3)]);
      expect(out.length, greaterThanOrEqualTo(2));
      expect((out[1] - out[0]).length, greaterThan(0),
          reason: 'две одинаковые точки — это и есть NaN в трубе');
    });

    test('одна точка на входе — вход возвращается как есть', () {
      expect(dedupePoints([v(1, 1)]), hasLength(1));
    });
  });

  group('resamplePolyline — равномерно ПО ДЛИНЕ, а не по узлам', () {
    test('шаги между точками одинаковы', () {
      // Ломаная ПРЯМАЯ, но с нарочно неравными звеньями (1 и 100). Прямая
      // взята не для простоты: только на ней расстояние по прямой между
      // соседними точками РАВНО пройденной длине дуги, и «шаги одинаковы»
      // становится честным утверждением.
      //
      // Неравные звенья при этом сохраняют разницу между «равномерно по
      // длине» и «равномерно по узлам»: раскладка по узлам дала бы сгущение
      // у начала.
      final src = [v(0, 0), v(1, 0), v(101, 0)];
      final out = resamplePolyline(src, 25);
      expect(out, hasLength(25));

      final steps = [
        for (var i = 1; i < out.length; i++) (out[i] - out[i - 1]).length,
      ];
      final expected = 101.0 / 24;
      for (final s in steps) {
        expect(s, closeTo(expected, 1e-9),
            reason: 'шаги разошлись: ${steps.map((x) => x.toStringAsFixed(4))}');
      }
    });

    test('на ПОВОРОТАХ точки остаются НА ломаной, а не срезают угол', () {
      // Для ломаной с углом «шаги одинаковы» проверять нельзя: расстояние по
      // прямой через угол КОРОЧЕ пройденной дуги, и так и должно быть.
      // Проверяемое здесь свойство другое и не менее важное: перевыборка не
      // уводит тело с траектории.
      final src = [v(0, 0), v(1, 0), v(1, 9), v(4, 9)];
      final out = resamplePolyline(src, 25);

      double distToSegment(Vector3 p, Vector3 a, Vector3 b) {
        final ab = b - a;
        final len2 = ab.length2;
        if (len2 < 1e-12) return (p - a).length;
        final t = ((p - a).dot(ab) / len2).clamp(0.0, 1.0);
        return (p - (a + ab * t)).length;
      }

      for (final p in out) {
        var best = double.infinity;
        for (var i = 0; i < src.length - 1; i++) {
          final d = distToSegment(p, src[i], src[i + 1]);
          if (d < best) best = d;
        }
        expect(best, closeTo(0, 1e-9),
            reason: 'точка $p сошла с ломаной на $best');
      }
    });

    test('ДЛИННОЕ звено получает больше точек, чем короткое', () {
      // Разница между «равномерно по длине» и «равномерно по узлам» видна
      // только на резко неравных звеньях. Здесь второе звено в 100 раз длиннее
      // первого, и середина обязана попасть в него, а не в узел.
      final out = resamplePolyline([v(0, 0), v(1, 0), v(101, 0)], 3);
      expect(out[1].x, closeTo(50.5, 1e-9),
          reason: 'середина встала в узел ломаной — значит раскладка идёт по '
              'звеньям, а не по длине дуги');
    });

    test('концы остаются на месте', () {
      final src = [v(0, 0), v(2, 5), v(-3, 1)];
      final out = resamplePolyline(src, 17);
      expect((out.first - src.first).length, closeTo(0, 1e-12));
      expect((out.last - src.last).length, closeTo(0, 1e-12));
    });

    test('вырожденная ломаная не даёт NaN', () {
      // Всё тело в одной точке: делить на общую длину нельзя.
      final out = resamplePolyline([v(2, 2), v(2, 2)], 8);
      expect(out, hasLength(8));
      for (final p in out) {
        expect(p.x.isFinite && p.y.isFinite && p.z.isFinite, isTrue);
      }
    });
  });

  group('chaikin — скругление углов', () {
    test('концы НЕ уезжают: голова и хвост там же, где были', () {
      final src = [v(0, 0), v(5, 0), v(5, 5)];
      final out = chaikin(src, 3);
      expect((out.first - src.first).length, closeTo(0, 1e-12));
      expect((out.last - src.last).length, closeTo(0, 1e-12));
    });

    test('острый угол ИСЧЕЗАЕТ — иначе скругления не было', () {
      // Проверка направленная: не «точек стало больше», а «самой вершины угла
      // на ломаной больше нет».
      final corner = v(5, 0);
      final out = chaikin([v(0, 0), corner, v(5, 5)], 2);
      for (final p in out) {
        expect((p - corner).length, greaterThan(1e-6),
            reason: 'вершина угла осталась на месте — угол не скруглён');
      }
    });

    test('прямая остаётся прямой', () {
      // Скругление не должно выгибать то, что и так прямое.
      final out = chaikin([v(0, 0), v(1, 0), v(2, 0), v(3, 0)], 4);
      for (final p in out) {
        expect(p.z, closeTo(0, 1e-12), reason: 'прямую выгнуло');
        expect(p.x, inInclusiveRange(0, 3));
      }
    });

    test('точки идут ПО ПОРЯДКУ, а не вперёд-назад', () {
      // Две новые точки на звене (0.25 и 0.75) обязаны лечь именно в этом
      // порядке. Переставь их местами — и вместо сглаживания выйдет пила:
      // ломаная идёт вперёд-назад на каждом звене, а длина её растёт втрое.
      // Прежние проверки этого не видели: концы на месте, вершина угла ушла,
      // все точки внутри отрезка — всё выполняется и у пилы.
      final out = chaikin([v(0, 0), v(1, 0), v(2, 0), v(3, 0)], 3);
      for (var i = 1; i < out.length; i++) {
        expect(out[i].x, greaterThanOrEqualTo(out[i - 1].x - 1e-12),
            reason: 'точка $i уехала назад (${out[i].x} после ${out[i - 1].x})'
                ' — ломаная стала пилой');
      }
      // Длина сглаженной ломаной не может превысить исходную: скругление
      // срезает углы, а не добавляет их.
      var len = 0.0;
      for (var i = 1; i < out.length; i++) {
        len += (out[i] - out[i - 1]).length;
      }
      expect(len, lessThan(3.0 + 1e-9), reason: 'длина выросла до $len');
    });

    test('меньше трёх точек — не трогаем', () {
      final src = [v(0, 0), v(1, 1)];
      expect(chaikin(src, 5), hasLength(2));
    });
  });

  group('bodyRadius — профиль толщины', () {
    test('толщина ВСЮДУ положительна, включая самый кончик хвоста', () {
      // Нулевой радиус — это кольцо из совпавших вершин, то есть снова
      // вырожденные треугольники в меше.
      for (var i = 0; i <= 100; i++) {
        final r = bodyRadius(i / 100);
        expect(r, greaterThan(0), reason: 'u=${i / 100}: радиус $r');
      }
    });

    test('шея тоньше брюшка, хвост тоньше шеи', () {
      final neck = bodyRadius(0), belly = bodyRadius(0.3), tail = bodyRadius(1);
      expect(neck, lessThan(belly));
      expect(tail, lessThan(neck));
    });

    test('толщина НИГДЕ не превышает предела', () {
      // Шея добирает толщину к 12% длины и дальше НЕ РАСТЁТ — за это отвечает
      // зажим `math.min(1.0, uu / 0.12)`. Уберут его — тело раздувается к
      // середине почти вдвое. Прежние проверки смотрели только знак, порядок
      // трёх точек и монотонность хвоста; все они у раздутой змейки тоже
      // выполняются.
      for (var i = 0; i <= 200; i++) {
        final r = bodyRadius(i / 200);
        expect(r, lessThanOrEqualTo(0.5 + 1e-9),
            reason: 'при u=${i / 200} радиус $r — толще задуманного предела');
      }
      // И предел ДОСТИГАЕТСЯ: иначе проверка выше прошла бы и у нитки.
      expect(bodyRadius(0.3), closeTo(0.5, 1e-9));
    });

    test('за пределами [0,1] значения не разбегаются', () {
      expect(bodyRadius(-5), bodyRadius(0));
      expect(bodyRadius(5), bodyRadius(1));
    });

    test('хвост сужается монотонно', () {
      var prev = bodyRadius(0.6);
      for (var i = 61; i <= 100; i++) {
        final r = bodyRadius(i / 100);
        expect(r, lessThanOrEqualTo(prev + 1e-12),
            reason: 'у u=${i / 100} хвост потолстел');
        prev = r;
      }
    });
  });

  group('lerpAngle — поворот головы КОРОТКОЙ дорогой', () {
    test('через ±π идём коротким путём, а не через круг', () {
      // Классическое место ошибки: 170° → −170° это 20° через π, а не 340°
      // обратно. При ошибке голова на повороте прокручивается вокруг оси.
      const a = 3.0, b = -3.0; // ≈ 172° и ≈ −172°
      final mid = lerpAngle(a, b, 0.5);
      // Короткий путь ведёт через π (≈3.1416), а не через 0.
      final dist = (mid.abs() - math.pi).abs();
      expect(dist, lessThan(0.15),
          reason: 'середина оказалась в $mid — голова поехала длинной дорогой');
    });

    test('концы точны', () {
      expect(lerpAngle(1.2, 2.4, 0), closeTo(1.2, 1e-12));
      // t=1 даёт b с точностью до полного оборота.
      final end = lerpAngle(1.2, 2.4, 1);
      expect((end - 2.4) % (2 * math.pi), closeTo(0, 1e-9));
    });

    test('шаг никогда не длиннее полуоборота', () {
      // Из любой пары углов поворот не превышает π — иначе это длинная дорога.
      for (var i = 0; i < 40; i++) {
        for (var j = 0; j < 40; j++) {
          final a = i * math.pi / 20, b = j * math.pi / 20;
          expect((lerpAngle(a, b, 1) - a).abs(), lessThanOrEqualTo(math.pi + 1e-9),
              reason: 'a=$a b=$b');
        }
      }
    });
  });

  group('checkerTexture — шахматка пола', () {
    int at(dynamic tex, int x, int y, int size) => tex.pixels[y * size + x];

    test('одна клетка на сторону — сплошной цвет, чётность его меняет', () {
      const size = 8;
      final a = checkerTexture(
          const Color(0xFF102030), const Color(0xFF405060), size, 1, 1, 0);
      final b = checkerTexture(
          const Color(0xFF102030), const Color(0xFF405060), size, 1, 1, 1);
      final first = at(a, 0, 0, size);
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          expect(at(a, x, y, size), first, reason: 'одна клетка, а цвет разный');
        }
      }
      expect(at(b, 0, 0, size), isNot(first),
          reason: 'сдвиг чётности не поменял цвет — швы между комнатами');
    });

    test('2×2: соседние клетки разного цвета, диагональные — одного', () {
      const size = 8; // по 4 пикселя на клетку
      final t = checkerTexture(
          const Color(0xFF000000), const Color(0xFFFFFFFF), size, 2, 2, 0);
      expect(at(t, 1, 1, size), isNot(at(t, 5, 1, size)));
      expect(at(t, 1, 1, size), isNot(at(t, 1, 5, size)));
      expect(at(t, 1, 1, size), at(t, 5, 5, size));
    });

    test('оси не перепутаны: НЕквадратная комната расчерчена правильно', () {
      // Прежняя проверка брала 3×3 — на квадрате перестановка осей не видна
      // вовсе. А комнат неквадратных в уровнях полно: 11×19, 12×20, 21×7.
      // Перепутанные оси расчерчивают пол 19 клетками по ширине вместо 11.
      const size = 8;
      final t = checkerTexture(const Color(0xFF000000), const Color(0xFFFFFFFF),
          size, 2, 4, 0); // 2 клетки по X, 4 по Z
      // По X граница одна (на середине), по Y — три.
      var flipsX = 0, flipsY = 0;
      for (var i = 1; i < size; i++) {
        if (at(t, i, 0, size) != at(t, i - 1, 0, size)) flipsX++;
        if (at(t, 0, i, size) != at(t, 0, i - 1, size)) flipsY++;
      }
      expect(flipsX, 1, reason: 'по X насчитано $flipsX границ вместо одной');
      expect(flipsY, 3, reason: 'по Y насчитано $flipsY границ вместо трёх');
    });

    test('клетки РОВНЫЕ: границы ровно там, где делит сетка', () {
      // Если делить с ошибкой, у краёв текстуры появляется клетка-обрубок, и
      // на полу видны разной ширины полосы.
      const size = 12;
      final t = checkerTexture(
          const Color(0xFF000000), const Color(0xFFFFFFFF), size, 3, 3, 0);
      for (var x = 0; x < size; x++) {
        final want = ((x ~/ 4) % 2 == 0);
        final isFirst = at(t, x, 0, size) == at(t, 0, 0, size);
        expect(isFirst, want, reason: 'граница клетки съехала на x=$x');
      }
    });
  });

  test('язык торчит ВПЕРЁД от головы (курс = −Z)', () {
    // Змейка смотрит на −Z. Язык с положительным Z уехал бы внутрь головы.
    final tris = forkedTongueMesh();
    expect(tris, isNotEmpty);
    for (final t in tris) {
      for (final p in [t.a.position, t.b.position, t.c.position]) {
        expect(p.z, lessThan(0), reason: 'вершина языка при z=${p.z}');
      }
    }
  });
}
