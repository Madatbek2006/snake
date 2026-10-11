import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:tiny3d/build/material.dart';
import 'package:tiny3d/build/object3d.dart';
import 'package:tiny3d/build/primitives.dart';
import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:tiny3d/render/mesh.dart' show Mesh, MeshTriangle, MeshVertex;
import 'package:tiny3d/world/game_object.dart';
import 'package:tiny3d/world/point_light.dart';
import 'package:vector_math/vector_math_64.dart';

import '../state/classic_island_store.dart' show GlowSpot;

/// ============================================================================
/// НОЧНАЯ МАГИЯ — светлячки, светящиеся грибы и цветы, свет яблока
/// ============================================================================
///
/// Ночью мир темнеет и синеет (тон сцены, см. time_of_day.dart), а огни —
/// нет: у них светящиеся материалы ([Material.glows]), и свечение кадра даёт
/// им ореол. Сила всего — [night] (0 днём, 1 глубокой ночью): магия
/// проступает в сумерках и тает к рассвету вместе с небом.
///
/// Грибы и клумбы запечены в остров и сами светиться не умеют — где они
/// стоят, знает сборка острова ([GlowSpot], build_classic_island.py
/// --glow-json). Над шляпкой гриба зажигается бирюзовое свечение, под ним на
/// земле — пятно света; над клумбой мерцают искры её цвета. Остров ламп не
/// принимает (свет в нём запечён) — свет на землю кладут пятна сложения.
class NightMagic {
  NightMagic({
    required double halfW,
    required double halfD,
    List<GlowSpot> spots = const [],
    int fireflies = 72,
    int seed = 11,
  }) {
    final rnd = math.Random(seed);
    // Огни ночи тень не отбрасывают: светлячок — свет, а не заслонка.
    final flyMat =
        Material.emissive(const Color(0xFFF4FF8E)).copyWith(castShadow: false);
    final mushrooms = [
      for (final s in spots)
        if (s.isMushroom) s,
    ];

    // Светлячки: треть — у грибов, остальные — над кромкой и полем.
    for (var i = 0; i < fireflies; i++) {
      Vector3 base;
      if (mushrooms.isNotEmpty && i % 3 == 0) {
        final m = mushrooms[rnd.nextInt(mushrooms.length)];
        base = Vector3(
          m.pos.x + (rnd.nextDouble() - 0.5) * 2.4,
          m.pos.y + 0.2 + rnd.nextDouble() * 1.3,
          m.pos.z + (rnd.nextDouble() - 0.5) * 2.4,
        );
      } else {
        final overField = i % 4 == 1;
        final a = rnd.nextDouble() * math.pi * 2;
        final k = overField
            ? 0.2 + rnd.nextDouble() * 0.65
            : 0.95 + rnd.nextDouble() * 0.5;
        base = Vector3(
          math.cos(a) * halfW * k,
          0.5 + rnd.nextDouble() * (overField ? 1.6 : 2.4),
          math.sin(a) * halfD * k,
        );
      }
      _flies.add(_Fly(_ball(0.11, flyMat), base, rnd));
    }

    // Грибы: шляпка светится сама (светящаяся «оболочка» поверх запечённой)
    // и кладёт на землю бирюзовое пятно.
    if (mushrooms.isNotEmpty) {
      _shells.add(
        _Shell(
          [
            for (final m in mushrooms)
              // Шляпка в сборке — эллипсоид 0.42·s × 0.26·s, центр на 0.07·s ниже
              // точки огня; оболочка чуть больше, чтобы закрыть её целиком.
              (
                Vector3(m.pos.x, m.pos.y - 0.07 * m.size, m.pos.z),
                Vector3(0.45 * m.size, 0.285 * m.size, 0.45 * m.size),
              ),
          ],
          top: const Color(0xFFD8FFF8),
          mid: const Color(0xFF5CF2DA),
          bottom: const Color(0xFF1F9E96),
          sectors: 10,
          rings: 6,
        ),
      );
    }
    for (final m in mushrooms) {
      final ground = m.pos.y - 0.62 * m.size;
      _pools.add(
        _Pool(
          _pool(const Color(0xFF3FE6C8)),
          Vector3(m.pos.x, ground + 0.04, m.pos.z),
          1.7 * m.size + 0.5,
          rnd,
        ),
      );
    }

    // Цветы: каждая головка светится своим цветом (одна сетка на цвет —
    // сотни цветков рисуются разом), над клумбой — пара искр и пятно.
    final heads = <String, List<(Vector3, Vector3)>>{};
    for (final f in spots.where((s) => s.kind == 'flower')) {
      (heads[f.color ?? ''] ??= []).add((
        f.pos,
        // Головка в сборке — диск 0.16 × 0.08.
        Vector3(0.175, 0.095, 0.175),
      ));
    }
    for (final e in heads.entries) {
      final c = _flowerColor(e.key);
      _shells.add(
        _Shell(
          e.value,
          top: Color.lerp(c, const Color(0xFFFFFFFF), 0.55)!,
          mid: c,
          bottom: Color.lerp(c, const Color(0xFF000000), 0.35)!,
          sectors: 6,
          rings: 4,
        ),
      );
    }
    for (final f in spots.where((s) => s.kind == 'flowers')) {
      final c = _flowerColor(f.color);
      final mat = Material.emissive(c).copyWith(castShadow: false);
      for (var k = 0; k < 2; k++) {
        final a = rnd.nextDouble() * math.pi * 2;
        final d = rnd.nextDouble() * 0.7;
        _glows.add(
          _Glow(
            _ball(0.055, mat),
            Vector3(
              f.pos.x + math.cos(a) * d,
              f.pos.y + 0.25 + rnd.nextDouble() * 0.4,
              f.pos.z + math.sin(a) * d,
            ),
            rnd,
            breath: 1.6,
            scale: 1.0,
            drift: 0.14,
          ),
        );
      }
      _pools.add(
        _Pool(
          _pool(c),
          Vector3(f.pos.x, f.pos.y - 0.31, f.pos.z),
          1.3,
          rnd,
          strength: 0.75,
        ),
      );
    }

    _applePool = _Pool(
      _pool(const Color(0xFFFF8A4A)),
      Vector3.zero(),
      1.6,
      rnd,
    );
  }

  final List<_Fly> _flies = [];
  final List<_Glow> _glows = [];
  final List<_Pool> _pools = [];
  final List<_Shell> _shells = [];
  late final _Pool _applePool;

  /// Яблоко ночью — «фонарик»: светится само, сверху теплее и ярче, к низу
  /// темнеет (иначе — плоский красный круг без объёма).
  static final Material appleMaterial = Material(
    albedo: _Shell._gradient(
      const Color(0xFFFFB27A),
      const Color(0xFFFF4A30),
      const Color(0xFF8E1A16),
      1.0,
    ),
    unlit: true,
    glows: true,
  );

  /// Свет от яблока: подсвечивает змейку, когда она рядом (остров запечён и
  /// ламп не принимает — на нём свет рисует пятно).
  final PointLight appleLight = PointLight(
    Vector3.zero(),
    color: const Color(0xFFFF7A45),
    intensity: 0,
    range: 4.5,
  );

  double _t = 0;

  /// Сила ночи 0..1.
  double night = 0;

  /// Сдвинуть время и разложить огни. [apple] — где яблоко.
  void update(double dt, Vector3 apple) {
    _t += dt;
    final glow = ((night - 0.15) / 0.85).clamp(0.0, 1.0);
    for (final f in _flies) {
      f.place(_t, night);
    }
    for (final g in _glows) {
      g.place(_t, glow);
    }
    for (final p in _pools) {
      p.place(_t, glow);
    }
    for (final s in _shells) {
      s.place(glow);
    }
    _applePool.at.setValues(apple.x, 0.03, apple.z);
    _applePool.place(_t, glow);
    appleLight.position.setValues(apple.x, apple.y + 0.6, apple.z);
    appleLight.intensity = 1.6 * glow;
  }

  /// Видимые огни этого кадра.
  void addVisuals(List<GameObject3D> out) {
    if (night <= 0.01) return;
    for (final f in _flies) {
      if (f.obj.transform.scale.x > 0.02) out.add(f.obj);
    }
    for (final g in _glows) {
      if (g.obj.transform.scale.x > 0.02) out.add(g.obj);
    }
    for (final p in [..._pools, _applePool]) {
      if (p.obj.transform.scale.x > 0.02) out.add(p.obj);
    }
    for (final s in _shells) {
      if (s.lit) out.add(s.obj);
    }
  }

  /// Шар огонька. Форма одна на радиус и ОБЩАЯ у всех огоньков (плоская
  /// сетка): прежде каждый из семидесяти светлячков строил свою копию шара из
  /// объектов-треугольников.
  static GameObject3D _ball(double r, Material m) => GameObject3D(
    mesh: _ballMeshes[r] ??=
        Mesh.flat(Mesh(Primitives.sphere(r, sectors: 8, rings: 6)).gpuData),
    material: m,
    transform: Transform3D(),
    isStatic: false,
  );

  static final Map<double, Mesh> _ballMeshes = {};

  static final Map<int, Material> _poolMats = {};

  static GameObject3D _pool(Color c) =>
      Object3D.fromTriangles(
            Primitives.quad(
              Vector3(-1, 0, 1),
              Vector3(1, 0, 1),
              Vector3(1, 0, -1),
              Vector3(-1, 0, -1),
            ),
          )
          .material(
            _poolMats[c.toARGB32()] ??= Material(
              albedo: _radialGlow(c),
              unlit: true,
              glows: true,
              transparent: true,
              doubleSided: true,
              blend: MaterialBlend.add,
            ),
          )
          .dynamic()
          .build();

  static Color _flowerColor(String? name) => switch (name) {
    'pink' => const Color(0xFFFF8CC0),
    'yellow' => const Color(0xFFFFE066),
    'purple' => const Color(0xFFC49BFF),
    _ => const Color(0xFFE6F0FF),
  };

  /// Мягкое пятно света: яркий центр, к краю — в чёрное (при сложении
  /// чёрное не рисуется, прозрачность не нужна).
  static CpuTexture _radialGlow(Color c) {
    const n = 64;
    final px = Uint32List(n * n);
    final argb = c.toARGB32();
    final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final dx = (x + 0.5) / n * 2 - 1, dy = (y + 0.5) / n * 2 - 1;
        final d = math.sqrt(dx * dx + dy * dy);
        var k = (1 - d).clamp(0.0, 1.0);
        k = k * k * 0.75;
        px[y * n + x] =
            0xFF000000 |
            ((b * k).round() << 16) |
            ((g * k).round() << 8) |
            (r * k).round();
      }
    }
    return CpuTexture(n, n, px);
  }
}

class _Fly {
  _Fly(this.obj, this.base, math.Random rnd)
    : ax = 0.35 + rnd.nextDouble() * 0.5,
      ay = 0.15 + rnd.nextDouble() * 0.25,
      fx = 0.25 + rnd.nextDouble() * 0.35,
      fy = 0.4 + rnd.nextDouble() * 0.5,
      fz = 0.2 + rnd.nextDouble() * 0.35,
      blink = 0.6 + rnd.nextDouble() * 1.2,
      p = rnd.nextDouble() * 100;

  final GameObject3D obj;
  final Vector3 base;
  final double ax, ay, fx, fy, fz, blink, p;

  /// Светлячок плывёт по своей петле и «дышит»: разгорается и гаснет.
  void place(double t, double night) {
    obj.transform.position.setValues(
      base.x +
          math.sin(t * fx + p) * ax +
          math.sin(t * fx * 2.3 + p) * ax * 0.3,
      base.y + math.sin(t * fy + p * 1.7) * ay,
      base.z + math.cos(t * fz + p * 0.6) * ax,
    );
    final pulse = math.max(0.0, math.sin(t * blink + p));
    final s = night * (0.35 + 0.65 * pulse * pulse);
    obj.transform.scale.setValues(s, s, s);
  }
}

/// Огонёк на месте: свечение гриба или искра клумбы — «дышит» и чуть плывёт.
class _Glow {
  _Glow(
    this.obj,
    this.at,
    math.Random rnd, {
    required this.breath,
    required this.scale,
    this.drift = 0.0,
  }) : p = rnd.nextDouble() * 100;

  final GameObject3D obj;
  final Vector3 at;
  final double breath, scale, drift, p;

  void place(double t, double glow) {
    obj.transform.position.setValues(
      at.x + math.sin(t * 0.7 + p) * drift,
      at.y + math.sin(t * 1.1 + p) * drift,
      at.z + math.cos(t * 0.6 + p) * drift,
    );
    final s = glow * scale * (0.8 + 0.2 * math.sin(t * breath + p));
    obj.transform.scale.setValues(s, s, s);
  }
}

/// Пятно света на земле под огнём.
class _Pool {
  _Pool(this.obj, this.at, this.radius, math.Random rnd, {this.strength = 1.0})
    : p = rnd.nextDouble() * 100;

  final GameObject3D obj;
  final Vector3 at;
  final double radius, strength, p;

  void place(double t, double glow) {
    obj.transform.position.setFrom(at);
    final s = radius * glow * strength * (0.92 + 0.08 * math.sin(t * 1.3 + p));
    obj.transform.scale.setValues(s, 1, s);
  }
}

/// Светящиеся «оболочки» поверх запечённых шляпок и цветков: чуть больше
/// оригинала и рисуются вместо него. Все оболочки одного цвета — ОДНА сетка
/// (на большом острове цветков 260 — по объекту на каждый дали бы 260
/// отрисовок за кадр). Яркость — сменой материала из готовой лесенки: цвет
/// материала у сетки один, а пересобирать текстуру каждый кадр незачем.
class _Shell {
  _Shell(
    List<(Vector3, Vector3)> parts, {
    required Color top,
    required Color mid,
    required Color bottom,
    required int sectors,
    required int rings,
  }) : _levels = [
         for (var k = 0; k < _steps; k++)
           Material(
             albedo: _gradient(top, mid, bottom, 0.3 + 0.7 * k / (_steps - 1)),
             unlit: true,
             glows: true,
             castShadow: false,
           ),
       ] {
    final unit = Primitives.sphere(1, sectors: sectors, rings: rings);
    final tris = <MeshTriangle>[];
    for (final (at, r) in parts) {
      MeshVertex v(MeshVertex u) => MeshVertex(
        Vector3(
          at.x + u.position.x * r.x,
          at.y + u.position.y * r.y,
          at.z + u.position.z * r.z,
        ),
        u.uv,
      );
      for (final t in unit) {
        tris.add(MeshTriangle(v(t.a), v(t.b), v(t.c)));
      }
    }
    // Плоская сетка: объекты-треугольники нужны были только на сборку.
    obj = GameObject3D(
      mesh: Mesh.flat(Mesh(tris).gpuData),
      material: _levels.first,
      transform: Transform3D(),
      isStatic: false,
    );
  }

  static const int _steps = 8;
  final List<Material> _levels;
  late final GameObject3D obj;
  bool lit = false;

  void place(double glow) {
    lit = glow > 0.03 && _levels.isNotEmpty;
    if (!lit) return;
    obj.material = _levels[(glow * (_steps - 1)).round()];
  }

  /// Сверху светлее (там «горит»), к низу — темнее: у сферы v идёт от
  /// верхнего полюса (0) к нижнему (1).
  static CpuTexture _gradient(Color top, Color mid, Color bottom, double k) {
    const h = 16;
    final px = Uint32List(4 * h);
    for (var y = 0; y < h; y++) {
      final v = y / (h - 1);
      final c = v < 0.5
          ? Color.lerp(top, mid, v * 2)!
          : Color.lerp(mid, bottom, (v - 0.5) * 2)!;
      final argb = c.toARGB32();
      final r = (((argb >> 16) & 0xFF) * k).round();
      final g = (((argb >> 8) & 0xFF) * k).round();
      final b = ((argb & 0xFF) * k).round();
      for (var x = 0; x < 4; x++) {
        px[y * 4 + x] = 0xFF000000 | (b << 16) | (g << 8) | r;
      }
    }
    return CpuTexture(4, h, px);
  }
}
