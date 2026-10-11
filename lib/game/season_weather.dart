import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tiny3d/build/material.dart';
import 'package:tiny3d/math/aabb3d.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/render/mesh.dart';
import 'package:tiny3d/world/game_object.dart';
import 'package:vector_math/vector_math_64.dart';

import 'season.dart';

/// ============================================================================
/// ПОГОДА ВРЕМЕНИ ГОДА — снег, листопад, лепестки, летний пух
/// ============================================================================
///
/// Все хлопья — ОДИН меш, пересобираемый каждый кадр (один вызов отрисовки,
/// как пачка частиц движка): три сотни снежинок отдельными объектами стоили
/// бы три сотни вызовов. Вырез по альфе вместо смешивания — сортировать
/// хлопья не нужно, и процессорный путь рисует их так же дёшево.
///
/// Хлопья живут в коробке вокруг камеры и заворачиваются по её краям: густо
/// там, куда смотрит игрок, на поле любого размера.
class SeasonWeather {
  SeasonWeather(this.season, {int seed = 5}) : _rnd = math.Random(seed) {
    final kind = _kinds[season]!;
    _kind = kind;
    for (var i = 0; i < kind.count; i++) {
      _flakes.add(
        _Flake(
          x: (_rnd.nextDouble() * 2 - 1) * _r,
          y: _rnd.nextDouble() * _top,
          z: (_rnd.nextDouble() * 2 - 1) * _r,
          size:
              kind.size.$1 + _rnd.nextDouble() * (kind.size.$2 - kind.size.$1),
          fall:
              kind.fall.$1 + _rnd.nextDouble() * (kind.fall.$2 - kind.fall.$1),
          sprite: kind.sprites[_rnd.nextInt(kind.sprites.length)],
          phase: _rnd.nextDouble() * 100,
          spin: (_rnd.nextDouble() * 2 - 1) * 2.2,
        ),
      );
    }
    _data = Float32List(kind.count * 6 * Mesh.floatsPerVertex);
    _mesh = Mesh.flat(Float32List(6 * Mesh.floatsPerVertex));
    object = GameObject3D(
      mesh: _mesh,
      material: Material(
        albedo: _atlas,
        unlit: true,
        doubleSided: true,
        alphaCutoff: 0.5,
        // Снежинка тенью поле не пятнает.
        castShadow: false,
      ),
      transform: Transform3D(),
      isStatic: false,
    );
  }

  final Season season;
  final math.Random _rnd;
  late final _Kind _kind;
  final List<_Flake> _flakes = [];
  late final Float32List _data;
  late final Mesh _mesh;
  late final GameObject3D object;
  final AABB3D _bounds = AABB3D(Vector3.zero(), Vector3.zero());
  double _t = 0;

  /// Полуширина коробки вокруг камеры и её высота.
  static const double _r = 13, _top = 8;

  static final Map<Season, _Kind> _kinds = {
    // Снег: густо, мелко, падает ровно и чуть покачивается.
    Season.winter: const _Kind(
      count: 320,
      size: (0.09, 0.16),
      fall: (0.7, 1.3),
      sway: 0.25,
      sprites: [0],
      billboard: true,
    ),
    // Листопад: крупные листья кружатся и качаются из стороны в сторону.
    Season.autumn: const _Kind(
      count: 80,
      size: (0.2, 0.3),
      fall: (0.45, 0.8),
      sway: 0.7,
      sprites: [1, 2, 3, 4],
      billboard: false,
    ),
    // Лепестки сакуры: мелкие, медленные, летят далеко вбок.
    Season.spring: const _Kind(
      count: 130,
      size: (0.09, 0.14),
      fall: (0.3, 0.55),
      sway: 0.9,
      sprites: [5, 6],
      billboard: false,
    ),
    // Летний пух: редкий, плывёт почти на месте.
    Season.summer: const _Kind(
      count: 45,
      size: (0.08, 0.12),
      fall: (0.05, 0.15),
      sway: 0.6,
      sprites: [7],
      billboard: true,
    ),
  };

  /// Сдвинуть хлопья на [dt] и развернуть к камере [eye]. [ground] — высота
  /// земли: ниже неё хлопок рождается заново сверху.
  void update(double dt, Vector3 eye, {double ground = 0}) {
    _t += dt;
    final k = _kind;
    for (final f in _flakes) {
      f.y -= f.fall * dt;
      // Ветер — общий снос плюс своё покачивание.
      f.x += (0.25 + math.sin(_t * 0.7 + f.phase) * k.sway) * dt;
      f.z += math.cos(_t * 0.9 + f.phase * 1.3) * k.sway * 0.6 * dt;
      if (f.y < ground) {
        f.y += _top;
        f.x = eye.x + (_rnd.nextDouble() * 2 - 1) * _r;
        f.z = eye.z + (_rnd.nextDouble() * 2 - 1) * _r;
      }
      // Заворот по краям коробки вокруг камеры.
      if (f.x < eye.x - _r) f.x += 2 * _r;
      if (f.x > eye.x + _r) f.x -= 2 * _r;
      if (f.z < eye.z - _r) f.z += 2 * _r;
      if (f.z > eye.z + _r) f.z -= 2 * _r;
    }
    _build(eye);
  }

  /// Хлопья кадра (один объект).
  void addVisuals(List<GameObject3D> out) => out.add(object);

  void _build(Vector3 eye) {
    final d = _data;
    var o = 0;
    var x0 = double.infinity, y0 = double.infinity, z0 = double.infinity;
    var x1 = double.negativeInfinity,
        y1 = double.negativeInfinity,
        z1 = double.negativeInfinity;
    const fw = 1.0 / _sprites;
    for (final f in _flakes) {
      double ax, ay, az, bx, by, bz;
      final h = f.size * 0.5;
      if (_kind.billboard) {
        // Лицом к камере: «вправо» = верх × на-камеру, «вверх» = на-камеру ×
        // вправо.
        var cx = eye.x - f.x, cy = eye.y - f.y, cz = eye.z - f.z;
        final cl = math.sqrt(cx * cx + cy * cy + cz * cz);
        if (cl < 1e-6) continue;
        cx /= cl;
        cy /= cl;
        cz /= cl;
        var rx = cz, rz = -cx; // (0,1,0) × c
        final rl = math.sqrt(rx * rx + rz * rz);
        if (rl < 1e-6) {
          rx = 1;
          rz = 0;
        } else {
          rx /= rl;
          rz /= rl;
        }
        ax = rx * h;
        ay = 0;
        az = rz * h;
        // c × r
        bx = (cy * rz) * h;
        by = (cz * rx - cx * rz) * h;
        bz = (-cy * rx) * h;
      } else {
        // Кружение: лист вертится вокруг вертикали и переворачивается.
        final phi = f.phase + _t * f.spin;
        final th = math.sin(_t * 2.1 + f.phase) * 1.2 + f.phase;
        final cp = math.cos(phi), sp = math.sin(phi);
        final ct = math.cos(th), st = math.sin(th);
        ax = cp * h;
        ay = 0;
        az = sp * h;
        // Y = (0,1,0)·cosθ + (−sinφ, 0, cosφ)·sinθ
        bx = -sp * st * h;
        by = ct * h;
        bz = cp * st * h;
      }
      final u0 = f.sprite * fw, u1 = u0 + fw;
      final blx = f.x - ax - bx, bly = f.y - ay - by, blz = f.z - az - bz;
      final brx = f.x + ax - bx, bry = f.y + ay - by, brz = f.z + az - bz;
      final trx = f.x + ax + bx, try_ = f.y + ay + by, trz = f.z + az + bz;
      final tlx = f.x - ax + bx, tly = f.y - ay + by, tlz = f.z - az + bz;
      // Нормаль — A × B (свет хлопьям не нужен, но формат её просит).
      var nx = ay * bz - az * by,
          ny = az * bx - ax * bz,
          nz = ax * by - ay * bx;
      final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nl > 1e-12) {
        nx /= nl;
        ny /= nl;
        nz /= nl;
      } else {
        ny = 1;
      }
      o = _vert(d, o, blx, bly, blz, u0, 1, nx, ny, nz, f.x, f.y, f.z);
      o = _vert(d, o, brx, bry, brz, u1, 1, nx, ny, nz, f.x, f.y, f.z);
      o = _vert(d, o, trx, try_, trz, u1, 0, nx, ny, nz, f.x, f.y, f.z);
      o = _vert(d, o, blx, bly, blz, u0, 1, nx, ny, nz, f.x, f.y, f.z);
      o = _vert(d, o, trx, try_, trz, u1, 0, nx, ny, nz, f.x, f.y, f.z);
      o = _vert(d, o, tlx, tly, tlz, u0, 0, nx, ny, nz, f.x, f.y, f.z);
      final s = f.size;
      if (f.x - s < x0) x0 = f.x - s;
      if (f.y - s < y0) y0 = f.y - s;
      if (f.z - s < z0) z0 = f.z - s;
      if (f.x + s > x1) x1 = f.x + s;
      if (f.y + s > y1) y1 = f.y + s;
      if (f.z + s > z1) z1 = f.z + s;
    }
    if (o == 0) return;
    _bounds.min.setValues(x0, y0, z0);
    _bounds.max.setValues(x1, y1, z1);
    _mesh.setFlat(Float32List.sublistView(d, 0, o), bounds: _bounds);
    object.updateWorldBounds();
  }

  static int _vert(
    Float32List d,
    int o,
    double x,
    double y,
    double z,
    double u,
    double v,
    double nx,
    double ny,
    double nz,
    double cx,
    double cy,
    double cz,
  ) {
    d[o] = x;
    d[o + 1] = y;
    d[o + 2] = z;
    d[o + 3] = u;
    d[o + 4] = v;
    d[o + 5] = 1;
    d[o + 6] = nx;
    d[o + 7] = ny;
    d[o + 8] = nz;
    d[o + 9] = cx;
    d[o + 10] = cy;
    d[o + 11] = cz;
    return o + Mesh.floatsPerVertex;
  }

  // ── Атлас хлопьев: 8 картинок 32×32 в строку ─────────────────────────────
  static const int _sprites = 8, _px = 32;

  /// 0 — снежинка, 1–4 — листья (рыжий, красный, жёлтый, бурый), 5–6 —
  /// лепестки (розовый, белый), 7 — пух.
  static final CpuTexture _atlas = _bakeAtlas();

  static CpuTexture _bakeAtlas() {
    const w = _sprites * _px, h = _px;
    final px = Uint32List(w * h);
    void put(int sprite, int x, int y, int rgb) {
      px[y * w + sprite * _px + x] =
          0xFF000000 |
          ((rgb & 0xFF) << 16) |
          (rgb & 0xFF00) |
          ((rgb >> 16) & 0xFF);
    }

    const c = (_px - 1) / 2;
    for (var y = 0; y < _px; y++) {
      for (var x = 0; x < _px; x++) {
        final dx = (x - c) / c, dy = (y - c) / c;
        final r = math.sqrt(dx * dx + dy * dy);
        // Снежинка — круг, к краю чуть голубее.
        if (r < 0.9) put(0, x, y, r < 0.55 ? 0xFFFFFF : 0xE6F0FF);
        // Лист — заострённый овал с прожилкой посередине.
        final leaf = (dx * dx) / 0.16 + math.pow(dy.abs(), 1.6) / 0.9;
        if (leaf < 1) {
          final vein = dx.abs() < 0.07;
          const colors = [0xF27A1A, 0xD8342A, 0xF6C21E, 0xA8642E];
          const veins = [0xC4560E, 0xA8221C, 0xC99412, 0x7C4620];
          for (var k = 0; k < 4; k++) {
            put(1 + k, x, y, vein ? veins[k] : colors[k]);
          }
        }
        // Лепесток — капля: круг, вытянутый к одному концу.
        final pet = dx * dx / (0.5 * (1.15 - dy * 0.45)) + dy * dy / 0.95;
        if (pet < 1) {
          put(5, x, y, r < 0.35 ? 0xFFD2E4 : 0xFFB3CF);
          put(6, x, y, r < 0.35 ? 0xFFFFFF : 0xF6EEF2);
        }
        // Пух — светлое ядро и тонкие лучи.
        final ang = math.atan2(dy, dx);
        final ray = (math.cos(ang * 6).abs() > 0.93) && r < 0.95;
        if (r < 0.3 || ray) put(7, x, y, r < 0.3 ? 0xFFFFF4 : 0xF2F2E8);
      }
    }
    return CpuTexture(w, h, px);
  }
}

class _Kind {
  const _Kind({
    required this.count,
    required this.size,
    required this.fall,
    required this.sway,
    required this.sprites,
    required this.billboard,
  });

  final int count;
  final (double, double) size, fall;
  final double sway;
  final List<int> sprites;

  /// Лицом к камере (снег, пух) или кружится сам (листья, лепестки).
  final bool billboard;
}

class _Flake {
  _Flake({
    required this.x,
    required this.y,
    required this.z,
    required this.size,
    required this.fall,
    required this.sprite,
    required this.phase,
    required this.spin,
  });

  double x, y, z;
  final double size, fall, phase, spin;
  final int sprite;
}
