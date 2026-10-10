import 'dart:convert' show base64Encode;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:snake/app.dart';
import 'package:snake/state/model_store.dart';
import 'package:snake/state/settings_store.dart';

/// ============================================================================
/// СНИМКИ ЭКРАНОВ ИНТЕРФЕЙСА — настоящее приложение, настоящий кадр
/// ============================================================================
///
/// Проходит по экранам так, как прошёл бы игрок: главный → настройки →
/// игра (обучалка, ход партии, пауза, проигрыш) — и сохраняет PNG каждого
/// во временную папку приложения. Нужен, чтобы оценивать вёрстку ГЛАЗАМИ
/// на телефонном размере, а не по коду.
///
/// Запуск:
/// ```
/// flutter test integration_test/ui_shots_test.dart -d macos
/// ```
/// Ключи (`--dart-define`): UI_W / UI_H — логический размер экрана
/// (по умолчанию 390×844, iPhone), UI_TAG — суффикс имён файлов.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ui shots', (tester) async {
    const w = int.fromEnvironment('UI_W', defaultValue: 390);
    const h = int.fromEnvironment('UI_H', defaultValue: 844);
    const tag = String.fromEnvironment('UI_TAG', defaultValue: 'ui');
    // Размер — и холсту, и MediaQuery: одного setSurfaceSize мало, интерфейс
    // читает размер экрана из MediaQuery (масштаб, раскладка в колонки), а
    // тот без этого сообщает размер настоящего окна.
    await binding.setSurfaceSize(Size(w.toDouble(), h.toDouble()));
    if (const bool.fromEnvironment('UI_VIEW', defaultValue: true)) {
      tester.view.physicalSize = Size(w * 2.0, h * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
    }
    await loadSettings();
    gTutorialSeen = false; // обучалка — часть снимков
    // Поле — одинаковое на всех устройствах: снимки сравниваются между собой.
    gClassicSize.value = const int.fromEnvironment('UI_CELLS', defaultValue: 15);
    await loadSnakeModel();

    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: const SnakeApp()));

    final dir = Directory.systemTemp;
    Future<void> shot(String name) async {
      await tester.pump(const Duration(milliseconds: 50));
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 2);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      final f = File('${dir.path}/snake_${tag}_$name.png');
      await f.writeAsBytes(png!.buffer.asUint8List());
      // ignore: avoid_print
      print('[ui-shot] ${f.path}');
      // На телефоне файл недоступен после прогона (приложение удаляется):
      // UI_DUMP=1 печатает снимок в лог, уменьшенный вдвое.
      if (const bool.fromEnvironment('UI_DUMP')) {
        final small = await boundary.toImage(pixelRatio: 1);
        final sp = await small.toByteData(format: ui.ImageByteFormat.png);
        final b64 = base64Encode(sp!.buffer.asUint8List());
        // ignore: avoid_print
        print('[ui-dump:begin $name]');
        for (var i = 0; i < b64.length; i += 800) {
          // ignore: avoid_print
          print(b64.substring(i, i + 800 > b64.length ? b64.length : i + 800));
        }
        // ignore: avoid_print
        print('[ui-dump:end $name]');
      }
    }

    Future<void> wait(int ms) async {
      for (var t = 0; t < ms; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // Главный экран: остров грузится в демо-окне — даём ему время.
    await wait(4000);
    await shot('1_home');

    // Превью модели.
    if (!const bool.fromEnvironment('UI_SKIP_PREVIEW')) {
    await tester.tap(find.text('Превью'));
    await wait(7000);
    await shot('1b_preview');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await wait(800);
    }

    // Настройки: верх и низ.
    await tester.tap(find.text('Настройки'));
    await wait(1500);
    await shot('2a_settings_early');
    await wait(2500);
    await shot('2_settings_top');
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await wait(800);
    await shot('3_settings_bottom');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await wait(800);

    // Игра: обучалка → ход партии → пауза → проигрыш (змейка сама
    // доползает до края поля).
    // Окно проверки часто без фокуса (рядом работают), и тогда приложение
    // «неактивно»: движок по замыслу не заводит игровой цикл до возврата —
    // на снимках остров без змейки и кадр замирает. Снимкам нужен цикл.
    debugPrint('[ui-shot] lifecycle перед игрой: '
        '${WidgetsBinding.instance.lifecycleState}');
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.tap(find.text('ИГРАТЬ'));
    await wait(3500);
    await shot('4_tutorial');
    await tester.tap(find.text('Понятно, играть!'));
    // Пауза — сразу: без поворотов змейка доходит до края поля за секунду,
    // и после снимка игры жать было бы уже нечего.
    await wait(150);
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await wait(500);
    await shot('6_pause');
    await tester.tap(find.text('Продолжить'));
    await wait(400);
    await shot('5_game');
    for (var i = 0; i < 400 && find.text('ИГРА ОКОНЧЕНА').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await wait(600);
    await shot('7_game_over');
  });
}
