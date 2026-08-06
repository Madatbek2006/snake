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

import 'package:snake/game/snake_geometry.dart';

/// Сравнение стоимости растеризации ТЕЛА змейки двумя способами при одинаковой
/// сцене/камере/разрешении:
///   A) текущий — цепочка перекрывающихся сфер (много треугольников + overdraw);
///   B) единая «труба» вдоль позвоночника (мало треугольников, без overdraw).
/// Показывает реальный потолок выигрыша варианта B2.
/// Запуск: flutter test --tags bench test/tube_vs_spheres_bench_test.dart
void main() {
  test('тело: сферы vs труба @600p', () {
    // Позвоночник длинной извивающейся змейки.
    const bodyLen = 90;
    final spine = <Vector3>[
      for (var i = 0; i < bodyLen; i++)
        Vector3(math.sin(i * 0.35) * 3.0, 0.55, -i * 0.5),
    ];

    // Пол — как в игре.
    const fs = 256;
    final fp = Uint32List(fs * fs);
    for (var y = 0; y < fs; y++) {
      for (var x = 0; x < fs; x++) {
        final on = ((x * 15 ~/ fs) + (y * 15 ~/ fs)).isEven;
        fp[y * fs + x] = on ? 0xFF3A4C14 : 0xFF4E521C;
      }
    }
    final floor = GameObject3D(
      mesh: Mesh(Primitives.box(30, 0.5, 30)),
      material: Material.textured(CpuTexture(fs, fs, fp)..generateMips()),
      transform: Transform3D(position: Vector3(0, -0.25, 0)),
    )..updateWorldBounds();

    final bodyMat = Material.color(const Color(0xFF3C9A55));

    // A) СФЕРЫ: общий меш-сфера 8×6, по сегменту через каждые 0.26 длины дуги.
    final segMesh = Mesh(Primitives.sphere(1.0, sectors: 8, rings: 6));
    final smooth = chaikin(dedupePoints(spine), 2);
    var arc = 0.0;
    for (var i = 1; i < smooth.length; i++) {
      arc += (smooth[i] - smooth[i - 1]).length;
    }
    final count = (arc / 0.26).round().clamp(8, 130);
    final samples = resamplePolyline(smooth, count);
    final spheres = <GameObject3D>[floor];
    for (var i = 0; i < count; i++) {
      final u = i / (count - 1);
      final r = bodyRadius(u);
      spheres.add(GameObject3D(
        mesh: segMesh,
        material: bodyMat,
        transform: Transform3D(
          position: samples[i],
          scale: Vector3(r, r * 0.72, 0.32),
        ),
      )..updateWorldBounds());
    }

    // B) ТРУБА: единый меш, кольца K сторон вдоль позвоночника.
    Mesh buildTube(List<Vector3> path, int sides) {
      final n = path.length;
      final rings = <List<Vector3>>[];
      for (var i = 0; i < n; i++) {
        final u = n > 1 ? i / (n - 1) : 0.0;
        final r = bodyRadius(u);
        Vector3 t;
        if (i == 0) {
          t = path[1] - path[0];
        } else if (i == n - 1) {
          t = path[i] - path[i - 1];
        } else {
          t = path[i + 1] - path[i - 1];
        }
        if (t.length2 < 1e-9) t = Vector3(0, 0, 1);
        t.normalize();
        var right = t.cross(Vector3(0, 1, 0));
        if (right.length2 < 1e-9) right = Vector3(1, 0, 0);
        right.normalize();
        final realUp = right.cross(t)..normalize();
        final ring = <Vector3>[];
        for (var k = 0; k < sides; k++) {
          final ang = k / sides * 2 * math.pi;
          ring.add(path[i] +
              right * (math.cos(ang) * r) +
              realUp * (math.sin(ang) * r * 0.72));
        }
        rings.add(ring);
      }
      MeshVertex mv(Vector3 p) => MeshVertex(p, Vector2.zero());
      final tris = <MeshTriangle>[];
      for (var i = 0; i < n - 1; i++) {
        for (var k = 0; k < sides; k++) {
          final k2 = (k + 1) % sides;
          final a = rings[i][k], b = rings[i][k2];
          final c = rings[i + 1][k2], d = rings[i + 1][k];
          tris.add(MeshTriangle(mv(a), mv(b), mv(c)));
          tris.add(MeshTriangle(mv(a), mv(c), mv(d)));
        }
      }
      return Mesh(tris);
    }

    // Труба не нуждается в 360 кольцах — это гладкая поверхность. Ресемплим
    // позвоночник до разумного числа колец.
    List<GameObject3D> tubeWith(int rings, int sides) => <GameObject3D>[
          floor,
          GameObject3D(
              mesh: buildTube(resamplePolyline(smooth, rings), sides),
              material: bodyMat,
              transform: Transform3D())
            ..updateWorldBounds(),
        ];

    final tube = tubeWith(80, 8); // основной кандидат
    final tubeLite = tubeWith(60, 6); // экономный

    final sphereTris =
        spheres.fold<int>(0, (a, o) => a + o.mesh.triangles.length);
    final tubeTris = tube.fold<int>(0, (a, o) => a + o.mesh.triangles.length);
    final tubeLiteTris =
        tubeLite.fold<int>(0, (a, o) => a + o.mesh.triangles.length);

    final cam = Camera3D.free(
      eye: Vector3(0, 6, 9),
      lookAt: Vector3(0, 0.4, -8),
      fovY: 70 * math.pi / 180,
      near: 0.1,
      far: 140,
    );
    final lights = [
      PointLight(Vector3(0, 12, 0)),
      PointLight(Vector3(11, 6, 11)),
      PointLight(Vector3(-11, 6, -11)),
    ];

    double measure(List<GameObject3D> objs) {
      final r = Renderer3D(resolutionHeight: 600, textureFilter: TextureFilter.bilinear);
      const aspect = 16 / 9;
      for (var i = 0; i < 5; i++) {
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

    final sMs = measure(spheres);
    final tMs = measure(tube);
    final tlMs = measure(tubeLite);

    // ignore: avoid_print
    print('\n=== ТЕЛО: СФЕРЫ vs ТРУБА @600p ===');
    // ignore: avoid_print
    print('A) сферы (сейчас): ${spheres.length - 1} об., $sphereTris тр. '
        '→ ${sMs.toStringAsFixed(2)} мс');
    // ignore: avoid_print
    print('B) труба 80×8:     1 об., $tubeTris тр. '
        '→ ${tMs.toStringAsFixed(2)} мс  (${(sMs / tMs).toStringAsFixed(2)}x)');
    // ignore: avoid_print
    print('C) труба 60×6:     1 об., $tubeLiteTris тр. '
        '→ ${tlMs.toStringAsFixed(2)} мс  (${(sMs / tlMs).toStringAsFixed(2)}x)');

    expect(sphereTris, greaterThan(tubeTris));
  }, tags: ['bench']);
}
