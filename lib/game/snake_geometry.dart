import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/render/mesh.dart';
import 'package:vector_math/vector_math_64.dart';

/// ============================================================================
/// SNAKE GEOMETRY — чистые геометрические хелперы модели змейки и арены
/// ============================================================================
/// Функции без состояния: сглаживание/перевыборка позвоночника, профиль
/// радиуса тела, меш языка, интерполяция угла и шахматная текстура пола.
/// Убирает подряд идущие совпадающие точки (иначе сегмент нулевой длины даёт
/// NaN при перевыборке/построении касательных). Гарантирует ≥2 точки.
List<Vector3> dedupePoints(List<Vector3> pts) {
  if (pts.length < 2) return pts;
  final out = <Vector3>[pts.first];
  for (var i = 1; i < pts.length; i++) {
    if ((pts[i] - out.last).length2 > 1e-8) out.add(pts[i]);
  }
  if (out.length < 2) {
    // Всё тело схлопнулось в точку — добавим микросмещение, чтобы труба
    // построилась (вырожденный, но конечный меш).
    out.add(out.first + Vector3(0, 0, 0.01));
  }
  return out;
}

/// Сглаживание ломаной по Чайкину: скругляет прямые углы на поворотах,
/// концы (голова/хвост) остаются на месте.
List<Vector3> chaikin(List<Vector3> pts, int iters) {
  var p = pts;
  for (var it = 0; it < iters; it++) {
    if (p.length < 3) break;
    final out = <Vector3>[p.first];
    for (var i = 0; i < p.length - 1; i++) {
      final a = p[i], b = p[i + 1];
      out.add(a + (b - a) * 0.25);
      out.add(a + (b - a) * 0.75);
    }
    out.add(p.last);
    p = out;
  }
  return p;
}

/// Перевыборка ломаной в [n] точек, равномерно по длине дуги.
List<Vector3> resamplePolyline(List<Vector3> pts, int n) {
  if (pts.length < 2 || n < 2) return pts;
  final seg = <double>[];
  var total = 0.0;
  for (var i = 0; i < pts.length - 1; i++) {
    final d = (pts[i + 1] - pts[i]).length;
    seg.add(d);
    total += d;
  }
  if (total < 1e-6) return List.generate(n, (_) => pts.first.clone());
  final out = <Vector3>[pts.first.clone()];
  final step = total / (n - 1);
  var si = 0;
  var acc = 0.0;
  for (var k = 1; k < n - 1; k++) {
    final target = step * k;
    while (si < seg.length && acc + seg[si] < target) {
      acc += seg[si];
      si++;
    }
    if (si >= seg.length) {
      out.add(pts.last.clone());
      continue;
    }
    // Защита от деления на ноль: нулевой сегмент → берём его начало (f=0).
    final f = seg[si] > 1e-9 ? (target - acc) / seg[si] : 0.0;
    out.add(pts[si] + (pts[si + 1] - pts[si]) * f);
  }
  out.add(pts.last.clone());
  return out;
}

/// Профиль радиуса тела: [u]=0 у головы, 1 у хвоста. Тонкая шея → полное
/// брюшко → длинное сужение в остриё хвоста.
double bodyRadius(double u) {
  const rMax = 0.50;
  final uu = u.clamp(0.0, 1.0);
  // Шея → полная толщина к 12% → почти постоянная до 60% → плавное остриё.
  final neck = 0.84 + 0.16 * math.min(1.0, uu / 0.12);
  final tail =
      uu < 0.6 ? 1.0 : math.pow((1.0 - uu) / 0.4, 0.85).toDouble();
  return rMax * neck * (0.08 + 0.92 * tail);
}

/// Плоский раздвоенный язык в локальных координатах головы (курс = −Z).
List<MeshTriangle> forkedTongueMesh() {
  const y = -0.06;
  MeshTriangle tri(Vector3 a, Vector3 b, Vector3 c) => MeshTriangle(
      MeshVertex(a, Vector2.zero()),
      MeshVertex(b, Vector2.zero()),
      MeshVertex(c, Vector2.zero()));
  List<MeshTriangle> quad(Vector3 a, Vector3 b, Vector3 c, Vector3 d) =>
      [tri(a, b, c), tri(a, c, d)];
  return [
    // ствол
    ...quad(Vector3(-0.05, y, -0.48), Vector3(0.05, y, -0.48),
        Vector3(0.045, y, -0.72), Vector3(-0.045, y, -0.72)),
    // левый ус
    ...quad(Vector3(0.0, y, -0.70), Vector3(0.045, y, -0.72),
        Vector3(0.19, y, -1.02), Vector3(0.13, y, -1.00)),
    // правый ус
    ...quad(Vector3(-0.045, y, -0.72), Vector3(0.0, y, -0.70),
        Vector3(-0.13, y, -1.00), Vector3(-0.19, y, -1.02)),
  ];
}

double lerpAngle(double a, double b, double t) {
  var d = (b - a) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  if (d < -math.pi) d += 2 * math.pi;
  return a + d * t;
}

/// Шахматная текстура пола: [cells] клеток на сторону, ровно как игровая сетка.
/// Шахматная текстура [cellsX]×[cellsZ] клеток; [parity] сдвигает чётность —
/// так шахматка каждой «комнаты» продолжает глобальный узор без швов.
CpuTexture checkerTexture(
    Color a, Color b, int size, int cellsX, int cellsZ, int parity) {
  int abgr(Color c) {
    final v = c.toARGB32();
    return 0xFF000000 | ((v & 0xFF) << 16) | (v & 0xFF00) | ((v >> 16) & 0xFF);
  }

  final pa = abgr(a), pb = abgr(b);
  final px = Uint32List(size * size);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final on =
          ((x * cellsX ~/ size) + (y * cellsZ ~/ size) + parity).isEven;
      px[y * size + x] = on ? pa : pb;
    }
  }
  return CpuTexture(size, size, px);
}
