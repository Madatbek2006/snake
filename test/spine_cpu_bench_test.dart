@Tags(['bench'])
library;

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:vector_math/vector_math_64.dart';

import 'package:snake/game/snake_geometry.dart';

/// Сколько стоит CPU-часть кадра змейки (позвоночник + расстановка сегментов),
/// т.е. РОВНО то, что можно было бы «перенести на C». Замеряем в Dart-AOT-стиле
/// и сравниваем с известной стоимостью растеризации (~8 мс @600p).
/// Запуск: flutter test --tags bench test/spine_cpu_bench_test.dart
void main() {
  test('CPU-пайплайн _buildFrame: позвоночник + сегменты', () {
    // Реалистичный «змеиный» позвоночник: длинное извивающееся тело.
    const bodyLen = 90; // длинная змейка
    List<Vector3> spine() => [
          for (var i = 0; i < bodyLen; i++)
            Vector3(math.sin(i * 0.35) * 3.0, 0.55, -i * 1.0),
        ];

    // Пул трансформов сегментов — как _bodySegs в игре (переиспользуется).
    final pool = <Transform3D>[];
    final waves = <double>[0.15, 0.55]; // пара активных «глотков»
    const waveWidth = 0.12, waveAmp = 0.6, slitherAmp = 0.25;

    // Полный проход одного кадра (копия математики _buildFrame, без рендера).
    void oneFrame(double animTime) {
      final smooth = chaikin(dedupePoints(spine()), 2);
      var arc = 0.0;
      for (var i = 1; i < smooth.length; i++) {
        final dx = smooth[i].x - smooth[i - 1].x;
        final dz = smooth[i].z - smooth[i - 1].z;
        arc += math.sqrt(dx * dx + dz * dz);
      }
      const spacing = 0.26;
      final count = (arc / spacing).round().clamp(8, 130);
      final effSpacing = count > 1 ? arc / (count - 1) : spacing;
      final halfLen = math.max(0.30, effSpacing * 0.85);
      final samples = resamplePolyline(smooth, count);
      while (pool.length < count) {
        pool.add(Transform3D());
      }
      for (var i = 0; i < count; i++) {
        final u = count > 1 ? i / (count - 1) : 0.0;
        double tanX, tanZ;
        if (i == 0) {
          tanX = samples[1].x - samples[0].x;
          tanZ = samples[1].z - samples[0].z;
        } else if (i == count - 1) {
          tanX = samples[i].x - samples[i - 1].x;
          tanZ = samples[i].z - samples[i - 1].z;
        } else {
          tanX = samples[i + 1].x - samples[i - 1].x;
          tanZ = samples[i + 1].z - samples[i - 1].z;
        }
        final yaw = (tanX.abs() + tanZ.abs()) > 1e-6 ? math.atan2(tanX, tanZ) : 0.0;
        var bulge = 0.0;
        for (final w in waves) {
          final d = (u - w) / waveWidth;
          bulge += waveAmp * math.exp(-d * d);
        }
        final r = math.max(0.05, bodyRadius(u) * (1.0 + bulge.clamp(0.0, 3.0)));
        final lz = halfLen * (u < 0.9 ? 1.0 : (1.0 - (u - 0.9) / 0.1 * 0.5));
        var px = samples[i].x, pz = samples[i].z;
        final tl = math.sqrt(tanX * tanX + tanZ * tanZ);
        if (tl > 1e-6) {
          final env = math.min(1.0, u * 3.0);
          final s = slitherAmp * env * math.sin(animTime * 6.0 - u * 3.2 * math.pi);
          px += tanZ / tl * s;
          pz += -tanX / tl * s;
        }
        final ry = r * 0.72;
        pool[i]
          ..position.setValues(px, ry, pz)
          ..yaw = yaw
          ..scale.setValues(r, ry, lz);
      }
    }

    // Прогрев (JIT/AOT-инлайнинг).
    for (var i = 0; i < 200; i++) {
      oneFrame(i * 0.016);
    }

    const frames = 5000;
    final sw = Stopwatch()..start();
    for (var i = 0; i < frames; i++) {
      oneFrame(i * 0.016);
    }
    sw.stop();
    final usPerFrame = sw.elapsedMicroseconds / frames;

    // ignore: avoid_print
    print('\n=== CPU-пайплайн змейки (тело=$bodyLen сегм.) ===');
    // ignore: avoid_print
    print('на кадр: ${usPerFrame.toStringAsFixed(1)} мкс '
        '(${(usPerFrame / 1000).toStringAsFixed(3)} мс)');
    // ignore: avoid_print
    print('для сравнения: растеризация ~8000 мкс (8 мс) @600p');
    // ignore: avoid_print
    print('доля CPU-математики в кадре: '
        '~${(usPerFrame / 8000 * 100).toStringAsFixed(1)}%');

    expect(usPerFrame, greaterThan(0));
  }, tags: ['bench']);
}
