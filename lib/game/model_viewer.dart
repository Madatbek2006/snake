import 'dart:math' as math;
import 'dart:ui' show Color, FilterQuality;

import 'package:tiny3d/build/material.dart';
import 'package:tiny3d/build/scene_builder.dart';
import 'package:tiny3d/camera3d.dart';
import 'package:tiny3d/engine3d.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:tiny3d/render/glb_loader.dart';
import 'package:tiny3d/render/renderer3d.dart' show ShadingMode;
import 'package:tiny3d/settings/graphics_settings.dart';
import 'package:tiny3d/world/game_object.dart';
import 'package:vector_math/vector_math_64.dart';

import '../state/model_store.dart';

/// ============================================================================
/// MODEL VIEWER — интерактивный осмотр модели робо-змеи (раздел «Превью»)
/// ============================================================================
///
/// Показывает собранную цепочку (голова → шея×2 → сегменты → переход → шип) на
/// чистом фоне. Орбитальная камера: [orbit] вращает вокруг модели (тяни
/// пальцем/мышью), [zoomBy] приближает/отдаляет (щипок/колесо). Рендер в
/// повышенном разрешении — чтобы разглядывать модель без «пикселей» игры.
class ModelViewerGame extends Engine3D {
  ModelViewerGame()
      : super(
            graphics: GraphicsSettings(
          // Максимум качества: это витрина, FPS тут не критичен.
          resolutionHeight: 1080,
          shadingMode: ShadingMode.gouraud,
          filterQuality: FilterQuality.high,
          fovY: 55 * math.pi / 180,
          near: 0.05,
          far: 200,
          ambient: 0.6,
          sunWeight: 0.55,
          sunDirection: Vector3(-0.4, -1.0, -0.35),
          renderBackend: RenderBackend.gpu, // web/старые → тихий откат на CPU
          textureFilter: TextureFilter.bilinear,
          // Небо классики — витрина в тон интерфейсу и карте.
          backgroundTop: const Color(0xFF2F8FF0),
          backgroundBottom: const Color(0xFFCDEBFF),
          backgroundGlow: 0.2,
          backgroundVignette: 0.15,
          fogStart: 0, // без тумана — модель всегда чёткая
          fogEnd: 0,
          rasterThreads: 0,
        ));

  // ── Орбитальная камера ──────────────────────────────────────────────────────
  double _yaw = 0.7; // азимут (рад)
  double _pitch = 0.35; // высота (рад), клампится
  // Дистанция до центра модели: с запасом под узкий экран телефона — на
  // 9.0 цепочка в портрете выходила за края.
  double _dist = 14.0;
  final Vector3 _center = Vector3(0, 0.4, 0);

  /// Повернуть орбиту (в радианах): [dYaw] — вокруг вертикали, [dPitch] — выше/ниже.
  void orbit(double dYaw, double dPitch) {
    _yaw += dYaw;
    _pitch = (_pitch + dPitch).clamp(-0.25, 1.35);
  }

  /// Приблизить/отдалить: [factor] >1 — ближе, <1 — дальше.
  void zoomBy(double factor) {
    _dist = (_dist / factor).clamp(2.5, 30.0);
  }

  // Кэш материалов частей.
  final Map<GlbParts, List<Material>> _mats = {};

  List<Material> _matsFor(GlbParts parts) => _mats.putIfAbsent(
      parts,
      () => [
            for (final p in parts.parts)
              gSnakeManifest?.materialFor(p,
                      fallback: const Color(0xFF505050)) ??
                  (p.texture != null
                      ? Material.textured(p.texture!)
                      : Material.color(const Color(0xFF505050))),
          ]);

  @override
  Future<World> buildScene() async {
    allowThirdPerson = false;
    final b = SceneBuilder(halfExtent: 40);
    // Трёхточечный «студийный» свет.
    b.lightAt(0, 12, 6, color: const Color(0xFFFFF1D6), intensity: 1.6, range: 70);
    b.lightAt(-10, 6, -6, color: const Color(0xFFBFD9FF), intensity: 1.0, range: 70);
    b.lightAt(10, 4, -8, color: const Color(0xFFFFFFFF), intensity: 0.8, range: 70);
    return b.build();
  }

  @override
  Camera3D createCamera(World scene) => Camera3D.free(
        eye: Vector3(6, 4, 6),
        lookAt: _center,
        fovY: graphics.fovY,
        near: graphics.near,
        far: graphics.far,
      );

  @override
  void update(double dt) {
    final model = gSnakeModel;
    final out = <GameObject3D>[];
    if (model != null) {
      // Цепочка вдоль +X, центрированная у нуля (как в игре: реальные длины
      // звеньев из bounds, модель смотрит против направления роста цепочки).
      const scale = 0.8;
      double lenOf(GlbParts p) => (p.boundsMax.z - p.boundsMin.z) * scale;
      const ov = 0.86;
      final bodyY = 0.78 * scale * 0.5;
      final yaw = math.atan2(-1, 0); // цепочка растёт в +X → морда смотрит в −X

      var s = 0.0;
      void put(GlbParts parts, double xCenter) {
        final mats = _matsFor(parts);
        for (var i = 0; i < parts.parts.length; i++) {
          out.add(GameObject3D(
            mesh: parts.parts[i].mesh,
            material: mats[i],
            transform: Transform3D(
                position: Vector3(xCenter, bodyY, 0),
                yaw: yaw,
                scale: Vector3(scale, scale, scale)),
            isStatic: false,
          )..updateWorldBounds());
        }
      }

      void putNext(GlbParts parts) {
        final span = lenOf(parts) * ov;
        put(parts, s + span * 0.5);
        s += span;
      }

      putNext(model.head);
      putNext(model.neck1);
      putNext(model.neck2);
      const segCount = 5;
      final pitch = lenOf(model.segment) * 0.82;
      for (var i = 0; i < segCount; i++) {
        put(model.segment, s + (i + 0.5) * pitch);
      }
      s += segCount * pitch;
      putNext(model.tail1);
      putNext(model.tail);

      // Центрируем цепочку: сдвигаем так, чтобы середина была в нуле.
      final half = s * 0.5;
      for (final g in out) {
        g.transform.position.x -= half;
        g.updateWorldBounds();
      }
    }
    transientObjects = out;

    // Орбитальная камера.
    final cp = math.cos(_pitch), sp = math.sin(_pitch);
    camera3d.freeEye.setValues(
      _center.x + _dist * cp * math.sin(_yaw),
      _center.y + _dist * sp,
      _center.z + _dist * cp * math.cos(_yaw),
    );
    camera3d.freeLookAt.setFrom(_center);

    // Кадр строит и рисует сам движок в своём update: без этого вызова
    // просмотрщик готовил модель и камеру, но не нарисовал ни одного кадра —
    // страница «Превью» оставалась пустой.
    super.update(dt);
  }
}
