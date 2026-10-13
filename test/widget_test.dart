// Smoke-тест: приложение поднимается и показывает стартовый экран.

import 'package:flutter_test/flutter_test.dart';

import 'package:tiny3d/engine/engine_view.dart';

import 'package:snake/app.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/models/controls.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/ui/game_page.dart';
import 'package:flutter/material.dart';
import 'package:snake/state/settings_store.dart';
import 'package:snake/ui/home_page.dart';
import 'package:snake/ui/live_snake_preview.dart';
import 'package:snake/ui/widgets.dart';

void main() {
  testWidgets('Home page shows Play and Settings', (WidgetTester tester) async {
    await tester.pumpWidget(const SnakeApp());
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('ИГРАТЬ'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    // Раздела «Превью» больше нет.
    expect(find.text('Превью'), findsNothing);
  });

  testWidgets('окно на главной — остров того же размера, что в партии', (
    tester,
  ) async {
    // В памяти остров ОДИН. Окно строило всегда 15×15, партия — размер из
    // настроек, и каждый переход меню ↔ игра пересобирал остров заново:
    // секунды тёмного экрана «Загрузка уровня» и в партии, и в окне.
    gClassicSize.value = 27;
    addTearDown(() => gClassicSize.value = 15);
    await tester.pumpWidget(const SnakeApp());
    // Размер — у САМОЙ игры в окне, а не у настройки виджета.
    SnakeGame window() =>
        tester.widget<Engine3DView>(find.byType(Engine3DView)).engine
            as SnakeGame;
    expect(find.byType(LiveSnakePreview), findsOneWidget);
    expect(window().demoArena, isTrue);
    expect(window().classicSize, 27);
    // Сменили размер — окно строится заново, с новым.
    gClassicSize.value = 21;
    await tester.pump();
    expect(window().classicSize, 21);
    // Пока мир собирается, окно закрыто небом, а не экраном загрузки
    // движка: тот появляется после 0,2 с сборки — ждём дольше.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(WorldCurtain), findsOneWidget);
    expect(
      find.textContaining('Загрузка'),
      findsNothing,
      reason: 'в окне на главной — тёмный экран загрузки',
    );
  });

  testWidgets('партия: вместо экрана загрузки — небо; вид запоминается', (
    tester,
  ) async {
    gTutorialSeen.addAll(ControlScheme.values);
    gView.value = SnakeView.thirdPerson;
    addTearDown(() {
      gTutorialSeen.clear();
      gView.value = SnakeView.thirdPerson;
    });
    await tester.pumpWidget(const MaterialApp(home: GamePage()));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(WorldCurtain), findsOneWidget);
    expect(
      find.textContaining('Загрузка'),
      findsNothing,
      reason: 'в партии — тёмный экран загрузки',
    );

    final game =
        tester.widget<Engine3DView>(find.byType(Engine3DView)).engine
            as SnakeGame;
    game.setView(SnakeView.map); // пауза или клавиша V
    expect(
      gView.value,
      SnakeView.map,
      reason: 'вид из партии не попал в настройки',
    );
  });
}
