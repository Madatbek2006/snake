import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/ui/game_page.dart';

/// ============================================================================
/// УПРАВЛЕНИЕ НА КАРТЕ — СВАЙПЫ И СТРЕЛКИ ПО СТОРОНАМ ПОЛЯ
/// ============================================================================
///
/// На карте экран неподвижен, север сверху. Поэтому «куда провёл — туда и
/// ползёт», а не руль относительно головы: змейка ползёт вниз, и её «налево»
/// было бы вправо на экране. В остальных видах — прежний руль.
///
/// Змейка в этих проверках начинает с курсом на север (0, −1).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const north = Cell(0, -1), south = Cell(0, 1);
  const west = Cell(-1, 0), east = Cell(1, 0);

  /// Змейка посреди поля 15×15 с курсом на север.
  SnakeGame game({SnakeView view = SnakeView.map}) => SnakeGame(view: view)
    ..setupForTest(
        body: const [Cell(7, 7), Cell(7, 8), Cell(7, 9)], dir: north);

  group('правила курса по сторонам', () {
    test('свайп вбок — следующий шаг туда', () {
      final g = game()..steer(east);
      expect(g.nextDirForTest, east);
      g.stepForTest();
      expect(g.dirForTest, east);
      expect(g.bodyForTest.first, const Cell(8, 7));
    });

    test('назад нельзя: змейка въехала бы в себя', () {
      final g = game()..steer(south);
      expect(g.nextDirForTest, north);
    });

    test('«вправо и сразу вниз» за один шаг — оба поворота по очереди', () {
      final g = game()
        ..steer(east)
        ..steer(south);
      g.stepForTest();
      expect(g.dirForTest, east);
      expect(g.nextDirForTest, south);
      g.stepForTest();
      expect(g.dirForTest, south);
      expect(g.bodyForTest.first, const Cell(8, 8));
    });

    test('в очередь не встаёт разворот ждущего поворота', () {
      final g = game()
        ..steer(east)
        ..steer(west); // назад от «восток» — нельзя
      g.stepForTest();
      expect(g.dirForTest, east);
      expect(g.nextDirForTest, east);
    });

    test('руль отменяет очередь свайпов', () {
      final g = game()
        ..steer(east)
        ..steer(south)
        ..turnLeft(); // от «восток» налево — север
      g.stepForTest();
      expect(g.dirForTest, north);
      expect(g.nextDirForTest, north);
    });

    test('на паузе свайпы не действуют', () {
      final g = game()..paused = true;
      g.steer(east);
      expect(g.nextDirForTest, north);
    });
  });

  group('клавиши', () {
    KeyDownEvent down(LogicalKeyboardKey k, PhysicalKeyboardKey p) =>
        KeyDownEvent(physicalKey: p, logicalKey: k, timeStamp: Duration.zero);

    // Змейка ползёт на ЮГ: тут сторона и руль расходятся. На север «вправо»
    // и «на восток» совпадали — и проверка не видела, что карта перестала
    // слушать стрелки как стороны поля.
    SnakeGame southbound() => SnakeGame(view: SnakeView.map)
      ..setupForTest(
          body: const [Cell(7, 9), Cell(7, 8), Cell(7, 7)], dir: south);

    test('на карте стрелки и WASD — стороны поля', () {
      final g = southbound();
      g.onKeyEvent(down(LogicalKeyboardKey.arrowRight,
          PhysicalKeyboardKey.arrowRight), {});
      expect(g.nextDirForTest, east, reason: 'руль дал бы запад');
      final h = southbound();
      h.onKeyEvent(
          down(LogicalKeyboardKey.keyA, PhysicalKeyboardKey.keyA), {});
      expect(h.nextDirForTest, west, reason: 'руль дал бы восток');
    });

    test('в третьем лице ← и → — руль, ↑ ничего не делает', () {
      final g = game(view: SnakeView.thirdPerson);
      g.onKeyEvent(
          down(LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp), {});
      expect(g.nextDirForTest, north);
      g.onKeyEvent(down(LogicalKeyboardKey.arrowRight,
          PhysicalKeyboardKey.arrowRight), {});
      expect(g.nextDirForTest, east); // от «север» направо — восток
    });
  });

  group('экран', () {
    Future<void> host(WidgetTester t, SnakeGame g) => t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 800,
                height: 400,
                child: ControlLayer(game: g),
              ),
            ),
          ),
        );

    testWidgets('на карте свайп вправо — змейка на восток', (t) async {
      final g = game();
      await host(t, g);
      await t.dragFrom(const Offset(300, 200), const Offset(120, 10));
      expect(g.nextDirForTest, east);
    });

    testWidgets('на карте тап ничего не поворачивает', (t) async {
      final g = game();
      await host(t, g);
      await t.tapAt(const Offset(100, 200));
      await t.tapAt(const Offset(700, 200));
      expect(g.nextDirForTest, north);
    });

    testWidgets('свайп «углом» — два поворота', (t) async {
      final g = game();
      await host(t, g);
      // Вниз — короче, чем вправо: поворот считается от точки прошлого,
      // а не от начала свайпа (иначе вышло бы «всё ещё вправо»).
      final p = await t.startGesture(const Offset(300, 150));
      await p.moveBy(const Offset(100, 0));
      await p.moveBy(const Offset(0, 40));
      await p.up();
      expect(g.nextDirForTest, east);
      g.stepForTest();
      expect(g.dirForTest, east);
      expect(g.nextDirForTest, south);
    });

    testWidgets('в третьем лице тап слева — поворот налево', (t) async {
      final g = game(view: SnakeView.thirdPerson);
      await host(t, g);
      await t.tapAt(const Offset(100, 200));
      expect(g.nextDirForTest, west); // от «север» налево — запад
    });

    testWidgets('смена вида посреди партии меняет и управление', (t) async {
      final g = game(view: SnakeView.thirdPerson);
      await host(t, g);
      g.setView(SnakeView.map);
      await t.pump();
      await t.dragFrom(const Offset(300, 200), const Offset(-120, 0));
      expect(g.nextDirForTest, west);
    });
  });
}
