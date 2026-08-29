import 'package:flutter_test/flutter_test.dart';
import 'package:snake/game/arena_builder.dart';

/// ============================================================================
/// ПЕРЕВОД «КЛЕТКА → МИР»
/// ============================================================================
///
/// Одна формула обслуживает две стороны игры: логику, которая СУДИТ (где камень
/// убивает), и сцену, которая РИСУЕТ (где камень виден). Пока она была выписана
/// пятью копиями — одной в `SnakeGame` и четырьмя в `ArenaBuilder`, — ничто не
/// мешало им разъехаться, а расхождение даёт худшую из возможных ошибок: камень
/// стоит не там, где убивает. В движке ровно так разъехался выбор LOD.
///
/// Теперь формула одна, и здесь закреплены её свойства.
void main() {
  ArenaGeometry geo(int gw, int gh, {double cell = 2}) => ArenaGeometry(
        gw: gw,
        gh: gh,
        cell: cell,
        playable: {for (var x = 0; x < gw; x++) for (var z = 0; z < gh; z++) x * gh + z},
      );

  test('поле центрировано: середина НЕЧЁТНОЙ сетки стоит в нуле', () {
    final g = geo(15, 15);
    expect(g.worldX(7), 0);
    expect(g.worldZ(7), 0);
  });

  test('у ЧЁТНОЙ сетки нуль приходится между клетками', () {
    // Не ошибка, а следствие центрирования: у чётной стороны середины-клетки
    // не существует. Закреплено, чтобы это не приняли за смещение поля.
    final g = geo(16, 16);
    expect(g.worldX(7), -1.0);
    expect(g.worldX(8), 1.0);
  });

  test('соседние клетки отстоят ровно на размер клетки', () {
    final g = geo(15, 15, cell: 2);
    for (var x = 0; x < 14; x++) {
      expect(g.worldX((x + 1).toDouble()) - g.worldX(x.toDouble()),
          closeTo(2, 1e-12));
    }
  });

  test('края поля симметричны относительно центра', () {
    // Несимметрия означала бы, что поле нарисовано со сдвигом: у одной стены
    // зазор, у противоположной — наползание.
    final g = geo(15, 21);
    expect(g.worldX(0), -g.worldX(14));
    expect(g.worldZ(0), -g.worldZ(20));
  });

  test('поле целиком помещается в свои полуразмеры', () {
    // halfW/halfD задают, где стоят стены. Клетка, вылезшая за них, — это
    // пол, торчащий из-под стены.
    final g = geo(15, 21, cell: 2);
    expect(g.worldX(0).abs(), lessThan(g.halfW));
    expect(g.worldX(14).abs(), lessThan(g.halfW));
    expect(g.worldZ(0).abs(), lessThan(g.halfD));
    expect(g.worldZ(20).abs(), lessThan(g.halfD));
  });

  test('ДРОБНЫЙ индекс даёт центр прямоугольника', () {
    // Этим пользуется строитель: комната или камень шириной в несколько клеток
    // ставится одним объектом по своему центру.
    final g = geo(15, 15, cell: 2);
    // Клетки 3 и 4 → центр между ними.
    final mid = g.worldX(3.5);
    expect(mid, closeTo((g.worldX(3) + g.worldX(4)) / 2, 1e-12));
  });

  test('размер клетки масштабирует всё поле', () {
    expect(geo(15, 15, cell: 1).worldX(0) * 2,
        closeTo(geo(15, 15, cell: 2).worldX(0), 1e-12));
  });

  test('isPlayable отсекает выход за сетку', () {
    final g = geo(4, 4);
    expect(g.isPlayable(0, 0), isTrue);
    expect(g.isPlayable(3, 3), isTrue);
    expect(g.isPlayable(-1, 0), isFalse);
    expect(g.isPlayable(4, 0), isFalse);
    expect(g.isPlayable(0, -1), isFalse);
    expect(g.isPlayable(0, 4), isFalse);
  });
}
