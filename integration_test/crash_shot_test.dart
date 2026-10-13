import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:vector_math/vector_math_64.dart' show Vector2;

import 'package:snake/game/season.dart';
import 'package:snake/game/snake_game.dart';
import 'package:snake/models/cell.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';

/// ============================================================================
/// СНИМОК УДАРА О КРОМКУ — «было / стало» с одного прогона
/// ============================================================================
///
/// Голова едет до куста и в пути проходит то место, где раньше замирала
/// (доля 0.12 пути до роковой клетки). Кадр там — «было», кадр в миг удара —
/// «стало»: одна сцена, один расклад, разница только в доезде.
///
/// ```
/// flutter test integration_test/crash_shot_test.dart -d macos
/// ```
/// Ключи: CS_VIEW=third|map, CS_CELLS — сторона поля.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('crash shot', (tester) async {
    const viewName = String.fromEnvironment('CS_VIEW', defaultValue: 'third');
    const cells = int.fromEnvironment('CS_CELLS', defaultValue: 15);
    SeasonClock.override = Season.summer;
    await loadSnakeModel();
    final game = SnakeGame(
      view: viewName == 'map' ? SnakeView.map : SnakeView.thirdPerson,
      classicSize: cells,
      randomSeed: 20250828,
    );
    game.size = Vector2(1600, 900);
    await game.onLoad();
    for (var i = 0; i < 3; i++) {
      game.update(0.016);
    }
    final r = game.renderer3d;
    final lg = game.lighting;
    Future<void> shoot(String name) async {
      r
        ..ambient = lg.ambient
        ..sunWeight = lg.sun
        ..lightCeiling = lg.ceiling
        ..setAmbientColors(lg.ambientSky, lg.ambientGround)
        ..setSunColor(lg.sunColor)
        ..setSceneTint(
          lg.sceneTint,
          lg.sceneSaturation,
          shadow: lg.sceneShadowTint,
        )
        ..skybox = game.environment?.skybox;
      final objects = [
        ...game.scene.statics,
        ...game.scene.dynamics,
        ...game.transientObjects,
      ];
      r.renderFrame(
        16 / 9,
        game.camera3d,
        objects,
        pointLights: game.sceneLights,
        sunDirection: lg.sunDirection,
        shadingMode: game.shadingMode,
      );
      final img = r.debugFrameImage!;
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      final out =
          '${Directory.systemTemp.path}/snake_crash_${viewName}_$name.png';
      File(out).writeAsBytesSync(png!.buffer.asUint8List());
      final h = game.headOnScreen();
      // ignore: avoid_print
      print(
        '[crash-shot] $out ${img.width}x${img.height} '
        'голова=${h == null ? '-' : '${(h.dx / 1600 * img.width).round()},'
                  '${(h.dy / 900 * img.height).round()}'}',
      );
    }

    // Три места: север, восток, юг.
    final spots = <(Cell, Cell)>[
      (Cell(cells ~/ 2 - 2, 0), const Cell(0, -1)),
      (Cell(cells - 1, cells ~/ 2 + 3), const Cell(1, 0)),
      (Cell(3, cells - 1), const Cell(0, 1)),
    ];
    for (var k = 0; k < spots.length; k++) {
      final (head, dir) = spots[k];
      game.restart();
      game.setupForTest(
        body: [
          for (var i = 0; i < 6; i++)
            Cell(head.x - dir.x * i, head.z - dir.z * i),
        ],
        dir: dir,
      );
      game.update(0.0001);
      game.update(0.0001);
      game.stepForTest();
      // Голова проходит прежнее место остановки: 0.12 пути.
      game.update(0.12 * game.stepIntervalForTest);
      await shoot('${k}_old');
      while (game.crash.value == null) {
        game.update(0.004);
      }
      await shoot('${k}_new');
    }
    expect(r.usesGpu, isTrue, reason: r.gpuUnavailableReason);
  });
}
