@Tags(['bench'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/render/renderer3d.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/level.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';

/// Скриншот НАСТОЯЩЕГО игрового кадра: арена, змейка из GLB, еда — с ТЕМИ ЖЕ
/// [GraphicsSettings], что в игре (ambient/sun/туман/фон), а не с голым
/// Renderer3D по умолчанию. Нужен, чтобы судить о картинке по факту, а не по
/// синтетическому бенчу.
///
/// Запуск: GS_OUT=/tmp/game.png flutter test --tags bench test/game_shot_test.dart
/// ENV: GS_VIEW=third|top|first, GS_STEPS=<кадров прогрева>, GS_RES=<высота>.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('game frame shot', () async {
    final view = switch (Platform.environment['GS_VIEW'] ?? 'third') {
      'top' => SnakeView.topDown,
      'first' => SnakeView.firstPerson,
      _ => SnakeView.thirdPerson,
    };
    // В приложении модель грузится ФОНОМ (main.dart), здесь ждём её явно —
    // иначе кадр снимется с запасной процедурной трубой, а не с моделью.
    await loadSnakeModel();
    expect(gSnakeModel, isNotNull, reason: 'GLB змейки не загрузился');

    // GS_LEVEL=<индекс>: снять кадр уровня (иначе классика).
    final lvlIdx = int.tryParse(Platform.environment['GS_LEVEL'] ?? '');
    final game = SnakeGame(
        view: view,
        level: lvlIdx != null && lvlIdx >= 0 && lvlIdx < kLevels.length
            ? kLevels[lvlIdx]
            : null);
    await game.onLoad();
    final steps = int.parse(Platform.environment['GS_STEPS'] ?? '40');
    for (var i = 0; i < steps; i++) {
      game.update(0.016);
    }

    final g = game.graphics;
    final h = int.parse(Platform.environment['GS_RES'] ?? '720');
    final w = (h * 16 / 9).round();
    final r = Renderer3D(
      resolutionHeight: h,
      filterQuality: g.filterQuality,
      ambient: g.ambient,
      sunWeight: g.sunWeight,
      backgroundTop: g.backgroundTop,
      backgroundBottom: g.backgroundBottom,
      backgroundGlow: g.backgroundGlow,
      backgroundVignette: g.backgroundVignette,
      fogStart: g.fogStart,
      fogEnd: g.fogEnd,
      fogColor: g.fogColor,
      textureFilter: g.textureFilter,
      msaa: g.msaa,
      post: g.post,
    );
    // Небо 360°: тест рисует СВОИМ Renderer3D, а окружение движок кладёт в
    // свой — переносим кубмапу вручную, иначе кадр остаётся на градиенте.
    r.skybox = game.environment?.skybox;
    r.renderFrame(w / h, game.camera3d, [
      ...game.scene.statics,
      ...game.scene.dynamics,
      ...game.transientObjects,
    ], pointLights: game.sceneLights, sunDirection: g.sunDirection);

    final color = r.debugFrameColor;
    final bytes = color.buffer.asUint8List(color.offsetInBytes, w * h * 4);
    final comp = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        bytes, w, h, ui.PixelFormat.rgba8888, comp.complete);
    final png =
        await (await comp.future).toByteData(format: ui.ImageByteFormat.png);
    final out = Platform.environment['GS_OUT'] ?? '/tmp/game_shot.png';
    File(out).writeAsBytesSync(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('game shot -> $out (${w}x$h, ambient=${g.ambient}, '
        'sun=${g.sunWeight}, msaa=${g.msaa.name}, '
        'objs=${game.transientObjects.length}+${game.scene.statics.length})');
    expect(game.transientObjects, isNotEmpty);
  }, tags: ['bench']);
}
