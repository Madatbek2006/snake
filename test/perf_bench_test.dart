@Tags(['bench'])
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/settings/graphics_settings.dart' show TextureFilter;
import 'package:tiny3d/build/material.dart';
import 'package:tiny3d/build/primitives.dart';
import 'package:tiny3d/camera3d.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/render/mesh.dart';
import 'package:tiny3d/render/renderer3d.dart';
import 'package:tiny3d/world/game_object.dart';
import 'package:tiny3d/world/point_light.dart';
import 'package:vector_math/vector_math_64.dart';

/// Бенч кадра ИГРЫ (пол + тело-сегменты + голова) при разных разрешениях.
/// Меряет реальную стоимость растеризации → потолок FPS. Без браузера/троттлинга.
/// Запуск: flutter test --tags bench test/perf_bench_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('кадр snake: 720 vs 540 vs 480', () {
    // Пол — большой шахматный бокс (как в игре, покрывает почти весь экран).
    const fs = 256;
    final fp = Uint32List(fs * fs);
    for (var y = 0; y < fs; y++) {
      for (var x = 0; x < fs; x++) {
        final on = ((x * 15 ~/ fs) + (y * 15 ~/ fs)).isEven;
        fp[y * fs + x] = on ? 0xFF3A4C14 : 0xFF4E521C;
      }
    }
    final floorTex = CpuTexture(fs, fs, fp)..generateMips();
    final floorMat = Material.textured(floorTex);
    final floor = GameObject3D(
      mesh: Mesh(Primitives.box(22.5, 0.5, 22.5)),
      material: floorMat,
      transform: Transform3D(position: Vector3(0, -0.25, 0)),
      isStatic: false,
    )..updateWorldBounds();

    // Тело — цепочка сегментов, общий меш-сфера (sectors 8, rings 6 как в игре).
    final segMesh = Mesh(Primitives.sphere(1.0, sectors: 8, rings: 6));
    final bodyMat = Material.color(const Color(0xFF3C9A55));
    const bodyLen = 80; // средняя длина змейки
    final body = <GameObject3D>[
      for (var i = 0; i < bodyLen; i++)
        GameObject3D(
          mesh: segMesh,
          material: bodyMat,
          transform: Transform3D(
            position: Vector3(math.sin(i * 0.3) * 3, 0.4, -i * 0.22),
            yaw: i * 0.1,
            scale: Vector3(0.5, 0.36, 0.5),
          ),
          isStatic: false,
        )..updateWorldBounds(),
    ];

    // Голова — 3 эллипсоида (sectors 12 rings 9).
    final headMesh = Mesh(Primitives.sphere(1.0, sectors: 12, rings: 9));
    final headMat = Material.color(const Color(0xFF317A44));
    final head = <GameObject3D>[
      for (var i = 0; i < 3; i++)
        GameObject3D(
          mesh: headMesh,
          material: headMat,
          transform: Transform3D(
              position: Vector3(0, 0.4, 0.3 + i * 0.2),
              scale: Vector3(0.5, 0.4, 0.5)),
          isStatic: false,
        )..updateWorldBounds(),
    ];

    final objs = <GameObject3D>[floor, ...body, ...head];
    final tris =
        objs.fold<int>(0, (a, o) => a + o.mesh.triangles.length);

    final cam = Camera3D.free(
      eye: Vector3(0, 5.6, 8),
      lookAt: Vector3(0, 0.4, -1),
      fovY: 70 * math.pi / 180,
      near: 0.1,
      far: 140,
    );
    final lights = [
      PointLight(Vector3(0, 12, 0)),
      PointLight(Vector3(11, 6, 11)),
      PointLight(Vector3(-11, 6, -11)),
    ];

    double measure(int resH) {
      final r = Renderer3D(
        resolutionHeight: resH,
        textureFilter: TextureFilter.bilinear,
      );
      const aspect = 16 / 9;
      for (var i = 0; i < 3; i++) {
        r.renderFrame(aspect, cam, List.of(objs),
            pointLights: lights, sunDirection: Vector3(-0.4, -1.0, -0.35));
      }
      const frames = 30;
      final sw = Stopwatch()..start();
      for (var i = 0; i < frames; i++) {
        r.renderFrame(aspect, cam, List.of(objs),
            pointLights: lights, sunDirection: Vector3(-0.4, -1.0, -0.35));
      }
      sw.stop();
      return sw.elapsedMicroseconds / 1000 / frames;
    }

    String line(int res) {
      final ms = measure(res);
      final fps = 1000 / ms;
      final w = (res * 16 / 9).round();
      return 'res=$res (${w}x$res) ${ms.toStringAsFixed(2)}мс → потолок ${fps.toStringAsFixed(0)} fps';
    }

    // ignore: avoid_print
    print('\n=== БЕНЧ КАДРА SNAKE (объектов=${objs.length}, tris=$tris) ===');
    for (final res in [720, 600, 540, 480]) {
      // ignore: avoid_print
      print(line(res));
    }
    expect(tris, greaterThan(0));
  }, tags: ['bench']);
}
