@Tags(['bench'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'frame_checks.dart';
import 'package:tiny3d/render/blender_manifest.dart';
import 'package:tiny3d/render/glb_loader.dart';
import 'package:tiny3d/render/renderer3d.dart';
import 'package:vector_math/vector_math_64.dart';

import 'package:snake/game/model_viewer.dart';
import 'package:snake/state/model_store.dart';

/// Скриншот раздела «Превью» БЕЗ браузера: тот же [ModelViewerGame], что
/// открывает страница, — загрузка модели, сборка цепочки, орбитальная камера,
/// рендер в PNG. ENV: MV_YAW/MV_PITCH (рад), MV_ZOOM (кратность), MV_OUT.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('model viewer orbit shot', () async {
    // Модель + манифест — как loadSnakeModel() на старте приложения.
    gSnakeManifest = await BlenderSceneManifest.loadAsset(
        'assets/models/snake_materials.json');
    Future<GlbParts> load(String f) =>
        GlbLoader.loadAssetParts('assets/models/$f.glb');
    gSnakeModel = SnakeModel(
      await load('snake_head'),
      await load('snake_neck1'),
      await load('snake_neck2'),
      await load('snake_body_segment'),
      await load('snake_tail1'),
      await load('snake_tail'),
    );

    final viewer = ModelViewerGame();
    await viewer.onLoad();
    viewer.orbit(double.parse(Platform.environment['MV_YAW'] ?? '0'),
        double.parse(Platform.environment['MV_PITCH'] ?? '0'));
    viewer.zoomBy(double.parse(Platform.environment['MV_ZOOM'] ?? '1'));
    viewer.update(0.016);

    const hRes = 900;
    const aspect = 16 / 9;
    final r = Renderer3D(
      resolutionHeight: hRes,
      ambient: 0.6,
      sunWeight: 0.55,
      backgroundTop: const ui.Color(0xFF152A40),
      backgroundBottom: const ui.Color(0xFF0A1622),
    );
    // Кадр ОДНОГО ФОНА — эталон для «модель доехала» (см. frame_checks.dart).
    final background = Uint32List.fromList((Renderer3D(
      resolutionHeight: hRes,
      ambient: 0.6,
      sunWeight: 0.55,
      backgroundTop: const ui.Color(0xFF152A40),
      backgroundBottom: const ui.Color(0xFF0A1622),
    )..renderFrame(aspect, viewer.camera3d, const [],
            pointLights: viewer.sceneLights,
            sunDirection: Vector3(-0.4, -1.0, -0.35)))
        .debugFrameColor);

    r.renderFrame(aspect, viewer.camera3d, List.of(viewer.transientObjects),
        pointLights: viewer.sceneLights,
        sunDirection: Vector3(-0.4, -1.0, -0.35));

    final color = r.debugFrameColor;
    final w = (hRes * aspect).round();
    final bytes = color.buffer.asUint8List(color.offsetInBytes, w * hRes * 4);
    final comp = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        bytes, w, hRes, ui.PixelFormat.rgba8888, comp.complete);
    final png =
        await (await comp.future).toByteData(format: ui.ImageByteFormat.png);
    final out = Platform.environment['MV_OUT'] ?? '/tmp/viewer.png';
    File(out).writeAsBytesSync(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('viewer shot -> $out (objs=${viewer.transientObjects.length})');
    expect(viewer.transientObjects, isNotEmpty);
    expectModelVisible(color, background, reason: 'просмотрщик моделей');
  }, tags: ['bench']);
}
