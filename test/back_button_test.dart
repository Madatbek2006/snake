import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/ui/game_page.dart';

/// ============================================================================
/// «НАЗАД» ПОСРЕДИ ПАРТИИ — ПАУЗА, А НЕ ВЫХОД
/// ============================================================================
///
/// Системная кнопка «назад», жест с края экрана и «домой» в углу игры (он
/// тоже зовёт «назад») раньше закрывали партию сразу. Живой игрок попадает в
/// них случайно — пальцем у края, тапом по левой половине — и терял партию
/// без вопроса. Теперь первое «назад» — пауза; с паузы, после проигрыша или
/// победы — в меню.
void main() {
  Future<void> open(WidgetTester t, SnakeGame g, {bool live = true}) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                PauseOnBack(game: g, live: live, child: const Text('партия')),
          )),
          child: const Text('меню'),
        ),
      ),
    ));
    await t.tap(find.text('меню'));
    await t.pumpAndSettle();
    expect(find.text('партия'), findsOneWidget);
  }

  testWidgets('«назад» в игре — пауза; ещё раз — в меню', (t) async {
    final g = SnakeGame();
    await open(t, g);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('партия'), findsOneWidget, reason: 'партия закрылась');
    expect(g.paused, isTrue, reason: '«назад» не поставило паузу');

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('партия'), findsNothing,
        reason: 'с паузы «назад» обязано уводить в меню');
  });

  testWidgets('после проигрыша «назад» — сразу в меню', (t) async {
    final g = SnakeGame();
    await open(t, g);
    g.gameOver.value = true;
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('партия'), findsNothing);
  });

  testWidgets('на обучалке «назад» — в меню, без паузы', (t) async {
    final g = SnakeGame();
    await open(t, g, live: false);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('партия'), findsNothing);
    expect(g.paused, isFalse);
  });

  testWidgets('змейка ещё не тронулась — «назад» сразу в меню', (t) async {
    final g = SnakeGame(waitForStart: true)..restart();
    await open(t, g);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('партия'), findsNothing);
    expect(g.paused, isFalse);
  });
}
