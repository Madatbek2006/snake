import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/ui/game_page.dart';

void main() {
  Widget host(SnakeGame game) => MaterialApp(
        home: Scaffold(body: Stack(children: [PausePanel(game: game)])),
      );

  testWidgets('диалог паузы: кнопки и выбор вида', (tester) async {
    final game = SnakeGame(view: SnakeView.topDown);
    game.paused = true;
    await tester.pumpWidget(host(game));

    // Все элементы на месте.
    expect(find.text('ПАУЗА'), findsOneWidget);
    expect(find.text('Продолжить'), findsOneWidget);
    expect(find.text('Заново'), findsOneWidget);
    expect(find.text('Меню'), findsOneWidget);
    expect(find.text('От 1-го лица'), findsOneWidget);
    expect(find.text('От 3-го лица'), findsOneWidget);
    expect(find.text('Сверху (2.5D)'), findsOneWidget);

    // Смена вида применяется сразу.
    await tester.tap(find.text('От 1-го лица'));
    await tester.pump();
    expect(game.view.value, SnakeView.firstPerson);
    await tester.tap(find.text('От 3-го лица'));
    await tester.pump();
    expect(game.view.value, SnakeView.thirdPerson);

    // «Продолжить» снимает паузу.
    await tester.tap(find.text('Продолжить'));
    await tester.pump();
    expect(game.paused, isFalse);
  });

  testWidgets('тап по фону — продолжить', (tester) async {
    final game = SnakeGame(view: SnakeView.topDown);
    game.paused = true;
    await tester.pumpWidget(host(game));
    // Тап в самый угол — мимо панели.
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    expect(game.paused, isFalse);
  });
}
