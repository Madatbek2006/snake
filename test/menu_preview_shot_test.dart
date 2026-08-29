@Tags(['bench'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'frame_checks.dart';
import 'package:tiny3d/render/renderer3d.dart';
import 'package:vector_math/vector_math_64.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';

/// Скриншот превью-змейки главного меню БЕЗ браузера: тот же demo-режим, что в
/// LiveSnakePreview (bare, прозрачный фон), аспект как у виджета 360×150.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('menu preview render', () async {
    // В приложении модель грузится фоном на старте (main.dart), поэтому к
    // моменту показа превью она уже есть. Без явного ожидания тест снимал бы
    // ЗАПАСНУЮ процедурную трубу и не показывал бы то, что видит игрок.
    await loadSnakeModel();

    final game = SnakeGame(demo: true, demoView: SnakeView.topDown);
    await game.onLoad();
    final steps =
        int.parse(Platform.environment['MP_STEPS'] ?? '5'); // фаза анимации
    for (var i = 0; i < steps; i++) {
      game.update(0.016);
    }

    const w = 720, h = 300; // ×2 от виджета 360×150, тот же аспект 2.4

    // Кадр ОДНОГО ФОНА — эталон для проверки «модель доехала». Без него
    // проверка ловится на градиенте фона: см. шапку frame_checks.dart.
    final bgOnly = Renderer3D(resolutionHeight: h)
      ..renderFrame(w / h, game.camera3d, const [],
          pointLights: game.sceneLights,
          sunDirection: Vector3(-0.4, -1.0, -0.35));
    final background = Uint32List.fromList(bgOnly.debugFrameColor);

    final r = Renderer3D(resolutionHeight: h);
    r.renderFrame(w / h, game.camera3d, [
      ...game.scene.statics,
      ...game.scene.dynamics,
      ...game.transientObjects,
    ], pointLights: game.sceneLights, sunDirection: Vector3(-0.4, -1.0, -0.35));

    final color = r.debugFrameColor;
    final bytes = color.buffer.asUint8List(color.offsetInBytes, w * h * 4);
    final comp = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        bytes, w, h, ui.PixelFormat.rgba8888, comp.complete);
    final png =
        await (await comp.future).toByteData(format: ui.ImageByteFormat.png);
    final out = Platform.environment['MP_OUT'] ?? '/tmp/menu_preview.png';
    File(out).writeAsBytesSync(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('menu preview -> $out (objs=${game.transientObjects.length})');
    expect(game.transientObjects, isNotEmpty);
    expectModelVisible(color, background, reason: 'превью меню');
  }, tags: ['bench']);
}
