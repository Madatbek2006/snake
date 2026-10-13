import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/state/audio_store.dart';
import 'package:snake/state/settings_store.dart';
import 'package:snake/ui/game_page.dart';
import 'package:snake/ui/widgets.dart';

/// ============================================================================
/// ПОСЛЕ УДАРА: ЗВЁЗДОЧКИ, ПОТОМ ОКНО — С НУЖНЫМ ЗВУКОМ И СЛОВАМИ
/// ============================================================================
///
/// Просьба владельца: змейка врезается — над головой звёздочки, со звуком, —
/// и ПОТОМ выходит окно проигрыша со своим звуком. Окно, выскочившее сразу,
/// закрыло бы удар; окно, которое ждёт удара вечно, повесило бы игру, если
/// кадры встали. Рекорд называется лентой и фанфарой, обычный проигрыш —
/// грустной мелодией.
void main() {
  setUp(() {
    debugUiSounds = [];
    gBest.clear();
  });
  tearDown(() => debugUiSounds = null);

  Future<void> pumpPanel(WidgetTester tester, SnakeGame g) async {
    await tester.binding.setSurfaceSize(const Size(844, 390));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(children: [GameOverPanel(game: g)]),
        ),
      ),
    );
  }

  testWidgets('окно ждёт удара, потом звёздочек, и выходит под мелодию', (
    tester,
  ) async {
    final g = SnakeGame()..gameOver.value = true;
    await pumpPanel(tester, g);
    // Голова ещё едет к кусту — окна нет.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(
      find.text('ИГРА ОКОНЧЕНА'),
      findsNothing,
      reason: 'окно вышло раньше удара',
    );

    g.crash.value = CrashKind.wall;
    await tester.pump(
      GameOverPanel.afterCrash - const Duration(milliseconds: 50),
    );
    expect(
      find.text('ИГРА ОКОНЧЕНА'),
      findsNothing,
      reason: 'окно не дало посмотреть на звёздочки',
    );
    expect(debugUiSounds, isEmpty, reason: 'мелодия раньше окна');

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('ИГРА ОКОНЧЕНА'), findsOneWidget);
    expect(find.text('Бам! Прямо в кусты!'), findsOneWidget);
    expect(debugUiSounds, [Sfx.lose]);
    expect(find.text('Счёт: 0'), findsOneWidget);
  });

  testWidgets('удара так и не было (кадры встали) — окно выходит само', (
    tester,
  ) async {
    final g = SnakeGame()..gameOver.value = true;
    await pumpPanel(tester, g);
    await tester.pump(
      GameOverPanel.fallback - const Duration(milliseconds: 50),
    );
    expect(find.text('ИГРА ОКОНЧЕНА'), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.text('ИГРА ОКОНЧЕНА'),
      findsOneWidget,
      reason: 'без удара окно не вышло вовсе — игра повисла бы',
    );
  });

  testWidgets('побитый рекорд: лента, прошлый рекорд, фанфара, счёт набегает', (
    tester,
  ) async {
    final g = SnakeGame(initialBest: 3)..gameOver.value = true;
    g.score.value = 5;
    await pumpPanel(tester, g);
    g.crash.value = CrashKind.self;
    await tester.pump(GameOverPanel.afterCrash);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('НОВЫЙ РЕКОРД!'), findsOneWidget);
    expect(find.text('ИГРА ОКОНЧЕНА'), findsNothing);
    expect(find.text('Змейка укусила себя!'), findsOneWidget);
    expect(find.text('Прошлый рекорд: 3'), findsOneWidget);
    expect(debugUiSounds, [Sfx.record]);
    expect(bestFor(15), 5, reason: 'рекорд не записан в рекорды поля');
    // Счёт набегает с нуля, а не стоит сразу итоговым.
    expect(find.text('Счёт: 5'), findsNothing, reason: 'счёт не набегает');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Счёт: 5'), findsOneWidget);
  });

  testWidgets('первая партия на поле: рекорд без «прошлого рекорда: 0»', (
    tester,
  ) async {
    final g = SnakeGame()..gameOver.value = true;
    g.score.value = 2;
    await pumpPanel(tester, g);
    g.crash.value = CrashKind.wall;
    await tester.pump(GameOverPanel.afterCrash);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('НОВЫЙ РЕКОРД!'), findsOneWidget);
    expect(find.textContaining('Прошлый рекорд'), findsNothing);
  });

  testWidgets('повторил рекорд — не побил: обычный проигрыш', (tester) async {
    final g = SnakeGame(initialBest: 5)..gameOver.value = true;
    g.score.value = 5;
    await pumpPanel(tester, g);
    g.crash.value = CrashKind.wall;
    await tester.pump(GameOverPanel.afterCrash);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('ИГРА ОКОНЧЕНА'), findsOneWidget);
    expect(find.text('НОВЫЙ РЕКОРД!'), findsNothing);
    expect(debugUiSounds, [Sfx.lose]);
  });

  testWidgets('новая партия меряется рекордом, поставленным прошлой', (
    tester,
  ) async {
    // Рекорд игры растёт со счётом; новая партия должна сравнивать уже с
    // ним, иначе «Новый рекорд!» выходил бы каждой партии подряд.
    final g = SnakeGame(initialBest: 2);
    g.score.value = 4;
    g.best.value = 4; // так его поднимает поедание
    expect(g.newRecord, isTrue);
    expect(g.roundBest, 2);
    g.restart();
    expect(g.score.value, 0);
    g.score.value = 3;
    expect(g.roundBest, 4);
    expect(g.newRecord, isFalse, reason: '3 после 4 — не рекорд');
  });

  testWidgets('кнопки щёлкают; кнопка со своим звуком — молчит', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChunkyButton(label: 'Щёлк', onTap: () => taps++),
              ChunkyButton(label: 'Тихо', onTap: () => taps++, sound: null),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Щёлк'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(debugUiSounds, [Sfx.click]);
    await tester.tap(find.text('Тихо'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(debugUiSounds, [Sfx.click], reason: 'молчащая кнопка щёлкнула');
    expect(taps, 2);
  });

  testWidgets('тряска НЕ снимает мир под собой', (tester) async {
    // Под тряской — вид движка, а его снятие выключает движок насовсем.
    // Первая версия убирала обёртки после тряски, и в миг удара мир на
    // телефоне исчезал: оставался голый фон со звёздочками.
    final g = SnakeGame();
    _Probe.mounts = 0;
    _Probe.unmounts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CrashShake(game: g, child: const _Probe()),
      ),
    );
    final before = tester.getTopLeft(find.byType(_Probe));
    g.crash.value = CrashKind.wall;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(
      tester.getTopLeft(find.byType(_Probe)),
      isNot(before),
      reason: 'экран не вздрогнул',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.getTopLeft(find.byType(_Probe)),
      before,
      reason: 'после тряски мир не встал на место',
    );
    expect(_Probe.unmounts, 0, reason: 'тряска сняла мир');
    expect(_Probe.mounts, 1, reason: 'тряска поставила мир заново');
  });

  test('слова удара — по тому, обо что', () {
    expect(crashMessage(CrashKind.wall), contains('кусты'));
    expect(crashMessage(CrashKind.obstacle), contains('камень'));
    expect(crashMessage(CrashKind.self), contains('себя'));
  });

  test('звёздочки кружат НАД головой и движутся', () {
    const head = Offset(400, 300);
    const scale = 1.3;
    CrashPainter at(double age) =>
        CrashPainter(head: head, age: age, scale: scale, word: 'БАМ!');
    for (final age in const [0.3, 0.7, 1.6, 4.0]) {
      final p = at(age);
      for (var i = 0; i < CrashPainter.stars; i++) {
        final (s, depth) = p.star(i);
        expect(
          s.dy,
          lessThan(head.dy - 15 * scale),
          reason: 'звёздочка $i в $age с не над головой',
        );
        expect(
          (s.dx - head.dx).abs(),
          lessThanOrEqualTo(31 * scale),
          reason: 'звёздочка $i улетела вбок',
        );
        expect(depth, inInclusiveRange(0, 1));
      }
    }
    // Кружат: за четверть секунды каждая сдвинулась заметно.
    for (var i = 0; i < CrashPainter.stars; i++) {
      final a = at(0.5).star(i).$1, b = at(0.75).star(i).$1;
      expect(
        (a - b).distance,
        greaterThan(8 * scale),
        reason: 'звёздочка $i стоит на месте',
      );
    }
    // «БАМ!» — над головой; у верхнего края экрана — под ней, не за краем.
    expect(at(0.2).wordAt(0.2).dy, lessThan(head.dy));
    final top = CrashPainter(
      head: const Offset(400, 40),
      age: 0.2,
      scale: scale,
      word: 'БАМ!',
    );
    expect(
      top.wordAt(0.2).dy,
      greaterThan(40 + 20 * scale),
      reason: '«БАМ!» ушёл за верх экрана',
    );
    for (var i = 0; i < CrashPainter.stars; i++) {
      expect(
        top.star(i).$1.dy,
        greaterThan(0),
        reason: 'звёздочка $i за верхом экрана',
      );
    }
    // Рисуется без падений на всём пути: вспышка, «БАМ!», звёздочки.
    for (final age in const [0.0, 0.05, 0.2, 0.5, 1.0, 3.0]) {
      final rec = ui.PictureRecorder();
      at(age).paint(Canvas(rec), const Size(800, 600));
      rec.endRecording().dispose();
    }
  });
}

/// Стоит на месте вида движка и считает, сколько раз его ставили и снимали.
class _Probe extends StatefulWidget {
  const _Probe();
  static int mounts = 0, unmounts = 0;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    _Probe.mounts++;
  }

  @override
  void dispose() {
    _Probe.unmounts++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 100, height: 100);
}
