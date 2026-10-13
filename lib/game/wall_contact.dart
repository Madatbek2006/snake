import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tiny3d/render/mesh.dart' show Mesh;
import 'package:vector_math/vector_math_64.dart';

/// ============================================================================
/// ДОКУДА ДОЕДЕТ НОС — расстояние от головы до кромки поля
/// ============================================================================
///
/// Стен у классики нет: край поля — запечённая кромка острова (кусты, валуны,
/// брёвна, пни), и стоит она НЕ по линии края, а в полуметре-метре за ней,
/// каждый куст на своём месте. Игра же решает «врезалась» по клеткам: шаг за
/// край поля — проигрыш. Если остановить нос на краю клетки, он не достаёт до
/// куста, и игроку кажется, что змейка умерла «ни обо что».
///
/// Поэтому в миг удара игра меряет ПО САМОЙ ГЕОМЕТРИИ КРОМКИ, сколько голове
/// ехать до первого касания, — и доезжает ровно туда.

/// Расстояние вдоль [dir] (единичный вектор) от [origin] до ближайшего
/// треугольника сеток [meshes]; null — ничего ближе [maxDist].
///
/// Сетки — плоские данные движка ([Mesh.gpuData]): по [Mesh.floatsPerVertex]
/// чисел на вершину, первые три — место, по три вершины на треугольник.
/// Треугольники двусторонние: травинки кромки — одна грань.
double? rayDistance(
  Iterable<Float32List> meshes,
  Vector3 origin,
  Vector3 dir,
  double maxDist,
) {
  const stride = Mesh.floatsPerVertex;
  final ox = origin.x, oy = origin.y, oz = origin.z;
  final dx = dir.x, dy = dir.y, dz = dir.z;
  // Габарит отрезка луча: треугольник вне его не проверяем вовсе — у кромки
  // десятки тысяч граней, а рядом с головой из них единицы.
  final ex = ox + dx * maxDist, ey = oy + dy * maxDist, ez = oz + dz * maxDist;
  final minX = math.min(ox, ex), maxX = math.max(ox, ex);
  final minY = math.min(oy, ey), maxY = math.max(oy, ey);
  final minZ = math.min(oz, ez), maxZ = math.max(oz, ez);
  double? best;
  for (final d in meshes) {
    for (var o = 0; o + 3 * stride <= d.length; o += 3 * stride) {
      final ax = d[o], ay = d[o + 1], az = d[o + 2];
      final bx = d[o + stride], by = d[o + stride + 1], bz = d[o + stride + 2];
      final cx = d[o + 2 * stride],
          cy = d[o + 2 * stride + 1],
          cz = d[o + 2 * stride + 2];
      if (math.max(ax, math.max(bx, cx)) < minX ||
          math.min(ax, math.min(bx, cx)) > maxX ||
          math.max(ay, math.max(by, cy)) < minY ||
          math.min(ay, math.min(by, cy)) > maxY ||
          math.max(az, math.max(bz, cz)) < minZ ||
          math.min(az, math.min(bz, cz)) > maxZ) {
        continue;
      }
      // Мёллер — Трумбор.
      final e1x = bx - ax, e1y = by - ay, e1z = bz - az;
      final e2x = cx - ax, e2y = cy - ay, e2z = cz - az;
      final px = dy * e2z - dz * e2y;
      final py = dz * e2x - dx * e2z;
      final pz = dx * e2y - dy * e2x;
      final det = e1x * px + e1y * py + e1z * pz;
      if (det.abs() < 1e-12) continue;
      final inv = 1 / det;
      final tx = ox - ax, ty = oy - ay, tz = oz - az;
      final u = (tx * px + ty * py + tz * pz) * inv;
      if (u < 0 || u > 1) continue;
      final qx = ty * e1z - tz * e1y;
      final qy = tz * e1x - tx * e1z;
      final qz = tx * e1y - ty * e1x;
      final v = (dx * qx + dy * qy + dz * qz) * inv;
      if (v < 0 || u + v > 1) continue;
      final t = (e2x * qx + e2y * qy + e2z * qz) * inv;
      if (t < 0 || t > maxDist) continue;
      if (best == null || t < best) best = t;
    }
  }
  return best;
}

/// Сколько голова может проехать вперёд по [dir] (единичный, по земле) до
/// первого касания кромки [meshes]; null — до [maxDist] ничего нет.
///
/// Голова сверху — полукруг радиуса [halfWidth] с носом в [nose]: лучи идут
/// не только из носа, но и из боков лба (они отстают от носа), на двух
/// высотах — низкое бревно и высокий куст ловятся одинаково.
double? headClearance(
  Iterable<Float32List> meshes,
  Vector3 nose,
  Vector3 dir, {
  required double halfWidth,
  required double height,
  required double maxDist,
}) {
  final side = Vector3(-dir.z, 0, dir.x);
  double? best;
  for (final f in const [-0.8, -0.4, 0.0, 0.4, 0.8]) {
    final l = f * halfWidth;
    // Насколько эта точка лба позади носа.
    final back = halfWidth - math.sqrt(halfWidth * halfWidth - l * l);
    for (final h in const [0.3, 0.7]) {
      final o = Vector3(
        nose.x - dir.x * back + side.x * l,
        height * h,
        nose.z - dir.z * back + side.z * l,
      );
      final d = rayDistance(meshes, o, dir, maxDist);
      if (d == null) continue;
      if (best == null || d < best) best = d;
    }
  }
  return best;
}
