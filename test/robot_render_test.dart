@Tags(['bench'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';

import 'frame_checks.dart';
import 'package:tiny3d/build/material.dart';
import 'package:tiny3d/camera3d.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:tiny3d/render/blender_manifest.dart';
import 'package:tiny3d/render/glb_loader.dart';
import 'package:tiny3d/render/renderer3d.dart';
import 'package:tiny3d/world/game_object.dart';
import 'package:tiny3d/world/point_light.dart';
import 'package:vector_math/vector_math_64.dart';

/// Собирает робо-змею (голова + цепочка сегментов + хвост) вдоль ПРЯМОГО
/// позвоночника и рендерит в PNG — чтобы увидеть масштаб/ориентацию без браузера.
/// Параметры (масштаб, разворот головы) читаются из ENV, чтобы быстро тюнить.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render robot snake', () async {
    final scale = double.parse(
        Platform.environment['RS_SCALE'] ?? '0.8');
    final yawOff = double.parse(
        Platform.environment['RS_YAWOFF'] ?? '0'); // доп. разворот сегментов
    final headFlip = Platform.environment['RS_HEADFLIP'] == '1';

    Future<GlbParts> load(String f) =>
        GlbLoader.loadAssetParts('assets/models/$f.glb');

    // RS_ONLY=<имя glb>: отрендерить ОДНО звено крупно (диагностика).
    final only = Platform.environment['RS_ONLY'];
    if (only != null && only.isNotEmpty) {
      final unit = await load(only);
      final man0 = BlenderSceneManifest.parse(
          File('assets/models/snake_materials.json').readAsStringSync());
      final objs0 = <GameObject3D>[
        for (final p in unit.parts)
          GameObject3D(
            mesh: p.mesh,
            material: man0.materialFor(p, fallback: const Color(0xFF505050)),
            transform: Transform3D(yaw: 0.8),
          )..updateWorldBounds(),
      ];
      final sz = unit.boundsMax - unit.boundsMin;
      final rad = sz.length * 0.75;
      final cam0 = Camera3D.free(
        eye: Vector3(rad, rad * 0.6, rad),
        lookAt: (unit.boundsMin + unit.boundsMax) * 0.5,
        fovY: 50 * math.pi / 180,
        near: 0.05,
        far: 100,
      );
      const h0 = 700;
      final r0 = Renderer3D(resolutionHeight: h0);
      r0.renderFrame(16 / 9, cam0, objs0,
          pointLights: [PointLight(Vector3(3, 6, 4))],
          sunDirection: Vector3(-0.4, -1.0, -0.35));
      final c0 = r0.debugFrameColor;
      final w0 = (h0 * 16 / 9).round();
      final b0 = c0.buffer.asUint8List(c0.offsetInBytes, w0 * h0 * 4);
      final comp0 = Completer<ui.Image>();
      ui.decodeImageFromPixels(
          b0, w0, h0, ui.PixelFormat.rgba8888, comp0.complete);
      final png0 = await (await comp0.future)
          .toByteData(format: ui.ImageByteFormat.png);
      final out0 = Platform.environment['RS_OUT'] ?? '/tmp/unit.png';
      File(out0).writeAsBytesSync(png0!.buffer.asUint8List());
      // ignore: avoid_print
      print('rendered unit $only -> $out0 '
          '(${unit.parts.fold<int>(0, (a, p) => a + p.mesh.triangles.length)} tris)');
      return;
    }
    final head = await load('snake_head');
    final neck1 = await load('snake_neck1');
    final neck2 = await load('snake_neck2');
    final seg = await load('snake_body_segment');
    final tail1 = await load('snake_tail1');
    final tail = await load('snake_tail');

    // Материалы — движковым манифестом (как в игре).
    final man = BlenderSceneManifest.parse(
        File('assets/models/snake_materials.json').readAsStringSync());
    Material matFor(GlbPart p) =>
        man.materialFor(p, fallback: const Color(0xFF505050));

    final objs = <GameObject3D>[];
    final bodyY = (seg.boundsMax.y - seg.boundsMin.y) * scale * 0.5;
    // Игровая ориентация: модель смотрит ПРОТИВ касательной. Здесь цепочка
    // растёт вдоль +X от головы к хвосту → касательная +X → yaw = atan2(-1,0).
    final yawBody = math.atan2(-1, 0) + yawOff + (headFlip ? math.pi : 0);

    void place(GlbParts parts, double x) {
      // Как в игре: брюхо на пол по СОБСТВЕННОЙ высоте детали.
      final y = (parts.boundsMax.y - parts.boundsMin.y) * 0.5 * scale;
      for (final p in parts.parts) {
        objs.add(GameObject3D(
          mesh: p.mesh,
          material: matFor(p),
          transform: Transform3D(
              position: Vector3(x, y, 0),
              yaw: yawBody,
              scale: Vector3(scale, scale, scale)),
        )..updateWorldBounds());
      }
    }

    // Укладка по реальным длинам звеньев (как в игре): голова → шея×2 →
    // сегменты → переход хвоста → шип.
    double lenOf(GlbParts p) => (p.boundsMax.z - p.boundsMin.z) * scale;
    const ov = 0.86;
    var s = 0.0;
    void put(GlbParts parts) {
      final span = lenOf(parts) * ov;
      place(parts, s + span * 0.5);
      s += span;
    }

    put(head);
    put(neck1);
    put(neck2);
    const N = 7;
    final pitch = lenOf(seg) * 0.98; // как в игре: бусины почти встык
    for (var i = 0; i < N; i++) {
      place(seg, s + (i + 0.5) * pitch);
    }
    s += N * pitch;
    put(tail1);
    put(tail);

    final cx = s * 0.5;
    final cam = Camera3D.free(
      eye: Vector3(cx, 4.4, 8.0),
      lookAt: Vector3(cx, bodyY, 0),
      fovY: 55 * math.pi / 180,
      near: 0.1,
      far: 100,
    );
    final lights = [
      PointLight(Vector3(cx, 10, 3)),
      PointLight(Vector3(cx + 6, 5, 6)),
      PointLight(Vector3(cx - 6, 5, -4)),
    ];

    const hRes = 520;
    const aspect = 16 / 9;
    final r = Renderer3D(resolutionHeight: hRes);
    // Кадр ОДНОГО ФОНА — эталон для «модель доехала» (см. frame_checks.dart).
    final background = Uint32List.fromList(
        (Renderer3D(resolutionHeight: hRes)..renderFrame(aspect, cam, const [],
                pointLights: lights, sunDirection: Vector3(-0.4, -1.0, -0.35)))
            .debugFrameColor);

    r.renderFrame(aspect, cam, objs,
        pointLights: lights, sunDirection: Vector3(-0.4, -1.0, -0.35));

    final color = r.debugFrameColor;
    final w = (hRes * aspect).round();
    final bytes = color.buffer.asUint8List(color.offsetInBytes, w * hRes * 4);
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        bytes, w, hRes, ui.PixelFormat.rgba8888, completer.complete);
    final img = await completer.future;
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final out = Platform.environment['RS_OUT'] ?? '/tmp/robot_render.png';
    File(out).writeAsBytesSync(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('rendered $out  (scale=$scale yawOff=$yawOff headFlip=$headFlip, '
        'objs=${objs.length})');
    expect(objs, isNotEmpty);
    expectModelVisible(color, background, reason: 'робот');
  }, tags: ['bench']);
}
