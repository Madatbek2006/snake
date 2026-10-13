import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/camera3d.dart';
import 'package:vector_math/vector_math_64.dart' show Vector2, Vector3;

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/controls.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/settings_store.dart';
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

    test('два «налево» за один шаг — петля через клетку, не разворот', () {
      final g = game()
        ..turnLeft()
        ..turnLeft();
      g.stepForTest();
      expect(g.dirForTest, west);
      g.stepForTest();
      expect(g.dirForTest, south);
      expect(g.gameOver.value, isFalse);
    });

    test('на паузе свайпы не действуют', () {
      final g = game()..paused = true;
      g.steer(east);
      expect(g.nextDirForTest, north);
    });
  });

  group('старт по первому касанию', () {
    // Проверка «как человек»: змейка трогалась сразу, и на большом поле,
    // видном сверху, врезалась в стену за три секунды — игрок не успевал её
    // найти глазами. В партии она ждёт первого касания или клавиши.
    SnakeGame waiting() => SnakeGame(view: SnakeView.map, waitForStart: true)
      ..restart() // в игре это делает загрузка мира
      ..setupForTest(
          body: const [Cell(7, 7), Cell(7, 8), Cell(7, 9)], dir: north);

    test('пока ждёт — повороты не действуют, после старта — да', () {
      final g = waiting();
      expect(g.waiting.value, isTrue);
      g.steer(east);
      g.turnLeft();
      expect(g.nextDirForTest, north, reason: 'ждущая змейка повернула');
      g.start();
      g.steer(east);
      expect(g.nextDirForTest, east);
    });

    test('после паузы — снова ждёт касания', () {
      final g = waiting()..start();
      g.togglePause();
      g.togglePause();
      expect(g.paused, isFalse);
      expect(g.waiting.value, isTrue,
          reason: 'после паузы змейка поехала сразу');
    });

    test('без ожидания (ролики, проверки) пауза не добавляет ожидания', () {
      final g = SnakeGame()..restart();
      g.togglePause();
      g.togglePause();
      expect(g.waiting.value, isFalse);
    });

    test('«Заново» — снова ждёт', () {
      final g = waiting()..start();
      g.restart();
      expect(g.waiting.value, isTrue);
    });

    test('без ожидания (демо, проверки, ролики) — едет сразу', () {
      expect((SnakeGame()..restart()).waiting.value, isFalse);
    });

    test('стрелка запускает и сразу задаёт ход', () {
      final g = waiting();
      g.onKeyEvent(
          const KeyDownEvent(
              physicalKey: PhysicalKeyboardKey.arrowRight,
              logicalKey: LogicalKeyboardKey.arrowRight,
              timeStamp: Duration.zero),
          {});
      expect(g.waiting.value, isFalse);
      expect(g.nextDirForTest, east);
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
    // Экран 800×400; камера — та же, что поставила бы игра, только без
    // загрузки мира ([SnakeGame.placeCameraForTest]).
    SnakeGame placed(SnakeView view, {Cell dir = north}) {
      final g = SnakeGame(view: view)
        ..setupForTest(body: [
          const Cell(7, 7),
          Cell(7 - dir.x, 7 - dir.z),
          Cell(7 - 2 * dir.x, 7 - 2 * dir.z),
        ], dir: dir);
      g.size = Vector2(800, 400);
      g.placeCameraForTest(
          Camera3D.free(eye: Vector3.zero(), lookAt: Vector3(0, 0, -1)));
      return g;
    }

    // Как в игре: под слоем управления — вид движка со СВОИМИ тапом и
    // щипком. Без него проверки не видели главного: в «споре жестов» тап
    // отдавался лишь через 0,1 с, а свайп целиком забирал щипок — в игре
    // змейка на свайп не поворачивала, а проверки были зелёные.
    Widget engineBelow(Widget controls) => Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) {},
              onTapUp: (_) {},
              onScaleStart: (_) {},
              onScaleUpdate: (_) {},
              onScaleEnd: (_) {},
            ),
          ),
          Positioned.fill(child: controls),
        ]);

    Future<void> host(WidgetTester t, SnakeGame g, ControlScheme scheme) =>
        t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 800,
                  height: 400,
                  child: engineBelow(ControlLayer(
                      game: g, controls: ValueNotifier(scheme))),
                ),
              ),
            ),
          ),
        );

    testWidgets('поворот — в миг касания, не дожидаясь отпускания', (t) async {
      // Змейка шагает раз в 0,09–0,2 с: опоздать на 0,1 с — опоздать на
      // клетку. Палец ещё на экране — поворот уже принят.
      for (final scheme in [ControlScheme.halves, ControlScheme.head]) {
        final g = placed(SnakeView.map, dir: east);
        await host(t, g, scheme);
        final p = await t.startGesture(
            scheme == ControlScheme.halves
                ? const Offset(100, 200)
                : g.headOnScreen()! + const Offset(0, -90));
        expect(g.nextDirForTest, north, reason: '$scheme: поворот опоздал');
        await p.up();
      }
    });

    testWidgets('два больших пальца по очереди — два поворота', (t) async {
      // Левый палец ещё не отпущен, а правый уже нажал: оба поворота.
      final g = placed(SnakeView.thirdPerson);
      await host(t, g, ControlScheme.halves);
      final left = await t.startGesture(const Offset(100, 200), pointer: 1);
      final right = await t.startGesture(const Offset(700, 200), pointer: 2);
      await left.up();
      await right.up();
      expect(g.nextDirForTest, west, reason: 'первый — налево');
      g.stepForTest();
      expect(g.dirForTest, west);
      // Второй встал в очередь: направо от запада — север.
      g.stepForTest();
      expect(g.dirForTest, north, reason: 'второй палец потерялся');
    });

    testWidgets('тап у головы на карте: выше — север, ниже — юг', (t) async {
      final g = placed(SnakeView.map, dir: east);
      await host(t, g, ControlScheme.head);
      final h = g.headOnScreen()!;
      await t.tapAt(h + const Offset(0, -90));
      expect(g.nextDirForTest, north);
      final g2 = placed(SnakeView.map, dir: east);
      await host(t, g2, ControlScheme.head);
      await t.tapAt(g2.headOnScreen()! + const Offset(0, 90));
      expect(g2.nextDirForTest, south);
    });

    testWidgets('моё лево — лево и для змеи, даже когда она ползёт ко мне',
        (t) async {
      // Змейка ползёт вниз, к игроку. Её «налево» по рулю — вправо на
      // экране; а игрок, тапнув левее головы, ждёт, что она поползёт влево.
      final g = placed(SnakeView.map, dir: south);
      await host(t, g, ControlScheme.head);
      await t.tapAt(g.headOnScreen()! + const Offset(-90, 0));
      expect(g.nextDirForTest, west, reason: 'тап левее головы — влево');
      final g2 = placed(SnakeView.map, dir: south);
      await host(t, g2, ControlScheme.head);
      await t.tapAt(g2.headOnScreen()! + const Offset(90, 0));
      expect(g2.nextDirForTest, east, reason: 'тап правее головы — вправо');
    });

    testWidgets('тап по ходу ничего не меняет', (t) async {
      // Ползёт влево, тап левее головы — так и ползёт. Раньше решала только
      // сторона поперёк курса, и змейка сворачивала вверх или вниз — по
      // тому, чуть выше или чуть ниже пришёлся палец.
      final g = placed(SnakeView.map, dir: west);
      await host(t, g, ControlScheme.head);
      await t.tapAt(g.headOnScreen()! + const Offset(-120, 12));
      expect(g.nextDirForTest, west);
    });

    testWidgets('тап у головы: два быстрых тапа — разворот петлёй', (t) async {
      final g = placed(SnakeView.map, dir: east);
      await host(t, g, ControlScheme.head);
      final h = g.headOnScreen()!;
      await t.tapAt(h + const Offset(0, -90)); // наверх
      await t.tapAt(h + const Offset(-90, 0)); // и сразу налево
      g.stepForTest();
      expect(g.dirForTest, north);
      g.stepForTest();
      expect(g.dirForTest, west);
    });

    testWidgets('тап у головы в третьем лице: левее головы — налево',
        (t) async {
      // Курс — восток, камера за змейкой: «левее» на экране — север.
      final g = placed(SnakeView.thirdPerson, dir: east);
      await host(t, g, ControlScheme.head);
      await t.tapAt(g.headOnScreen()! + const Offset(-120, 0));
      expect(g.nextDirForTest, north);
    });

    testWidgets('свайпы на карте: вправо — восток', (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.swipe);
      await t.dragFrom(const Offset(300, 200), const Offset(120, 10));
      expect(g.nextDirForTest, east);
    });

    testWidgets('свайп в третьем лице идёт по камере, а не по полю', (t) async {
      // Курс — восток, камера смотрит на восток: свайп влево на экране —
      // это поворот налево, на север. По сторонам поля «влево» был бы
      // запад — разворот, который игра бы отбросила.
      final g = placed(SnakeView.thirdPerson, dir: east);
      await host(t, g, ControlScheme.swipe);
      await t.dragFrom(const Offset(500, 200), const Offset(-150, 0));
      expect(g.nextDirForTest, north);
    });

    testWidgets('свайп «углом» — два поворота', (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.swipe);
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

    testWidgets('на карте при свайпах тап ничего не поворачивает', (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.swipe);
      await t.tapAt(const Offset(100, 200));
      await t.tapAt(const Offset(700, 200));
      expect(g.nextDirForTest, north);
    });

    testWidgets('кнопки на карте: стрелка вниз от «восток» — юг', (t) async {
      final g = placed(SnakeView.map, dir: east);
      await host(t, g, ControlScheme.buttons);
      await t.tap(find.byKey(const ValueKey('down')));
      expect(g.nextDirForTest, south);
    });

    testWidgets('на паузе и после проигрыша кнопок нет', (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.buttons);
      expect(find.byKey(const ValueKey('up')), findsOneWidget);
      g.paused = true;
      await t.pump();
      expect(find.byKey(const ValueKey('up')), findsNothing,
          reason: 'кнопки остались рядом с окном паузы');
      g.paused = false;
      g.gameOver.value = true;
      await t.pump();
      expect(find.byKey(const ValueKey('up')), findsNothing,
          reason: 'кнопки остались рядом с окном проигрыша');
    });

    testWidgets('кнопки в третьем лице: две кнопки поворота', (t) async {
      final g = placed(SnakeView.thirdPerson);
      await host(t, g, ControlScheme.buttons);
      expect(find.byKey(const ValueKey('up')), findsNothing);
      await t.tap(find.byKey(const ValueKey('left')));
      expect(g.nextDirForTest, west); // от «север» налево
    });

    testWidgets('половины на карте — руль, как выбрал игрок', (t) async {
      // Змейка ползёт на юг: «налево» руля — восток, а на экране — справа.
      final g = placed(SnakeView.map, dir: south);
      await host(t, g, ControlScheme.halves);
      await t.tapAt(const Offset(100, 200));
      expect(g.nextDirForTest, east);
    });

    testWidgets('по умолчанию — половины: и на карте поворот ОТ СЕБЯ',
        (t) async {
      // Владелец: «левую часть нажал — змейка идёт влево от себя». Змейка на
      // карте ползёт вниз, к игроку: тап слева — она поворачивает налево от
      // себя, то есть на восток (на экране — вправо), а не на запад.
      expect(gControls.value, ControlScheme.halves);
      final g = placed(SnakeView.map, dir: south);
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
                width: 800,
                height: 400,
                child: engineBelow(ControlLayer(game: g))),
          ),
        ),
      ));
      await t.tapAt(const Offset(100, 200));
      expect(g.nextDirForTest, east, reason: 'налево от себя');
      final g2 = placed(SnakeView.map, dir: south);
      await host(t, g2, ControlScheme.halves);
      await t.tapAt(const Offset(700, 200));
      expect(g2.nextDirForTest, west, reason: 'направо от себя');
    });

    testWidgets('джойстик на карте: вправо — восток, не отрывая вниз — юг',
        (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.joystick);
      final p = await t.startGesture(const Offset(300, 200));
      await p.moveTo(const Offset(360, 200));
      await t.pump();
      expect(g.nextDirForTest, east);
      // Палец ушёл влево-вниз ОТ ЦЕНТРА джойстика — это «вниз». Центр не
      // переезжает за пальцем: от точки (360, 200) это было бы «влево»,
      // то есть разворот, и поворота не случилось бы.
      await p.moveTo(const Offset(290, 250));
      await t.pump();
      await p.up();
      g.stepForTest();
      expect(g.dirForTest, east);
      expect(g.nextDirForTest, south);
    });

    testWidgets('джойстик: лёгкое касание без движения не поворачивает',
        (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.joystick);
      final p = await t.startGesture(const Offset(300, 200));
      await p.moveTo(const Offset(310, 203));
      await t.pump();
      await p.up();
      expect(g.nextDirForTest, north);
    });

    testWidgets('джойстик в третьем лице: влево — поворот налево', (t) async {
      final g = placed(SnakeView.thirdPerson, dir: east);
      await host(t, g, ControlScheme.joystick);
      final p = await t.startGesture(const Offset(400, 250));
      await p.moveTo(const Offset(320, 250));
      await t.pump();
      await p.up();
      expect(g.nextDirForTest, north);
    });

    testWidgets('джойстик виден, пока палец на экране', (t) async {
      final g = placed(SnakeView.map);
      await host(t, g, ControlScheme.joystick);
      expect(find.byKey(const ValueKey('joystick')), findsNothing);
      final p = await t.startGesture(const Offset(300, 200));
      await t.pump();
      expect(find.byKey(const ValueKey('joystick')), findsOneWidget);
      await p.up();
      await t.pump();
      expect(find.byKey(const ValueKey('joystick')), findsNothing);
    });

    testWidgets('первое касание только запускает, второе — поворачивает',
        (t) async {
      for (final scheme in ControlScheme.values) {
        final g = SnakeGame(view: SnakeView.thirdPerson, waitForStart: true)
          ..restart()
          ..setupForTest(
              body: const [Cell(7, 7), Cell(7, 8), Cell(7, 9)], dir: north);
        g.size = Vector2(800, 400);
        g.placeCameraForTest(
            Camera3D.free(eye: Vector3.zero(), lookAt: Vector3(0, 0, -1)));
        await host(t, g, scheme);
        // Касание левой нижней кнопки / левой половины / слева от головы.
        final at = scheme == ControlScheme.buttons
            ? t.getCenter(find.byKey(const ValueKey('left')))
            : const Offset(100, 300);
        await t.tapAt(at);
        await t.pump();
        expect(g.waiting.value, isFalse, reason: '$scheme: не запустилась');
        expect(g.nextDirForTest, north,
            reason: '$scheme: первое касание повернуло');
      }
    });

    testWidgets('пока мир грузится, касания мимо и без падения', (t) async {
      // Камеры у игры ещё нет: тап у головы и свайп ничего не делают.
      final g = game()..size = Vector2(800, 400);
      await host(t, g, ControlScheme.head);
      await t.tapAt(const Offset(400, 50));
      await host(t, g, ControlScheme.swipe);
      await t.dragFrom(const Offset(300, 200), const Offset(150, 0));
      expect(g.nextDirForTest, north);
    });
  });

  test('пояснение в настройках — под вид камеры', () {
    // Один выбор на все виды, но работает способ по-разному: на карте
    // стороны экрана — стороны поля, в остальных видах — повороты.
    for (final c in ControlScheme.values) {
      expect(controlsHelp(c, SnakeView.map), isNotEmpty);
    }
    expect(controlsHelp(ControlScheme.buttons, SnakeView.map),
        isNot(controlsHelp(ControlScheme.buttons, SnakeView.thirdPerson)));
    expect(controlsHelp(ControlScheme.joystick, SnakeView.map),
        isNot(controlsHelp(ControlScheme.joystick, SnakeView.topDown)));
    // Половины — «от себя» в любом виде, пояснение одно.
    expect(controlsHelp(ControlScheme.halves, SnakeView.map),
        controlsHelp(ControlScheme.halves, SnakeView.thirdPerson));
  });
}
