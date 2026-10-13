import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/settings_store.dart';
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
    expect(find.text('Вся карта сверху'), findsOneWidget);
    expect(find.text('От 3-го лица'), findsOneWidget);
    expect(find.text('Сверху (2.5D)'), findsOneWidget);

    // Смена вида применяется сразу.
    await tester.tap(find.text('Вся карта сверху'));
    await tester.pump();
    expect(game.view.value, SnakeView.map);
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

  testWidgets('вид, выбранный в паузе, запоминается для следующей партии',
      (tester) async {
    // Жалоба владельца: «изменения вида камеры не сохраняются» — вид из
    // паузы жил до конца партии, новая начиналась с вида из настроек.
    gView.value = SnakeView.thirdPerson;
    addTearDown(() => gView.value = SnakeView.thirdPerson);
    final game = SnakeGame(view: gView.value);
    game.paused = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RememberView(
          game: game,
          child: Stack(children: [PausePanel(game: game)]),
        ),
      ),
    ));
    await tester.tap(find.text('Вся карта сверху'));
    await tester.pump();
    expect(gView.value, SnakeView.map, reason: 'вид из паузы не сохранён');
    // Следующая партия строится с вида из настроек — то есть с выбранного.
    expect(SnakeGame(view: gView.value).view.value, SnakeView.map);
    await tester.tap(find.text('Сверху (2.5D)'));
    await tester.pump();
    expect(gView.value, SnakeView.topDown);
  });
}
