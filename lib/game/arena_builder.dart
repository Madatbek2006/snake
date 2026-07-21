import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:tiny3d/build/object3d.dart';
import 'package:tiny3d/build/scene_builder.dart';

import '../models/level.dart';
import 'snake_geometry.dart';

/// ============================================================================
/// ARENA — геометрия сетки поля и построение статической сцены
/// ============================================================================

/// Геометрия арены: размеры сетки, форма (множество игровых клеток) и перевод
/// «клетка → мир». Общий контекст для игры (логика) и [ArenaBuilder] (сцена).
class ArenaGeometry {
  final int gw, gh;
  final double cell;

  /// Игровые клетки (ключ = [key]); вне множества — обрыв/стена.
  final Set<int> playable;

  const ArenaGeometry({
    required this.gw,
    required this.gh,
    required this.cell,
    required this.playable,
  });

  double get halfW => gw * cell / 2;
  double get halfD => gh * cell / 2;

  int key(int x, int z) => x * gh + z;

  bool isPlayable(int x, int z) =>
      x >= 0 && x < gw && z >= 0 && z < gh && playable.contains(key(x, z));
}

/// Строит статический мир уровня: пол по форме поля, стены по контуру, декор
/// препятствий, окружение за полем. Только визуал — игровой логики не касается.
class ArenaBuilder {
  ArenaBuilder(this.geo, this.level);
  final ArenaGeometry geo;
  final SnakeLevel? level;

  /// Собирает [World] со всей статической геометрией уровня.
  World build() {
    final b = SceneBuilder(halfExtent: math.max(geo.halfW, geo.halfD) + 8);
    // Ландшафт: палитра уровня либо классическая тёмно-бирюзовая.
    final lvl = level;
    final floorA = lvl?.floorA ?? const Color(0xFF14343A);
    final floorB = lvl?.floorB ?? const Color(0xFF1C4A4E);
    final wallColor = lvl?.wall ?? const Color(0xFF2E6C74);
    final accent = lvl?.accent ?? const Color(0xFF37E0C8);
    final offX = (geo.gw - 1) / 2.0, offZ = (geo.gh - 1) / 2.0;

    // Пол: по «комнатам» формы поля (или один прямоугольник целиком). Шахматка
    // каждой комнаты продолжает ГЛОБАЛЬНУЮ чётность клеток — швов не видно.
    final rooms = (lvl?.rooms.isNotEmpty ?? false)
        ? lvl!.rooms
        : [(0, 0, geo.gw, geo.gh)];
    for (final r in rooms) {
      final tex =
          checkerTexture(floorA, floorB, 256, r.$3, r.$4, (r.$1 + r.$2) & 1)
            ..generateMips();
      final cx = (r.$1 + r.$3 / 2.0 - 0.5 - offX) * geo.cell;
      final cz = (r.$2 + r.$4 / 2.0 - 0.5 - offZ) * geo.cell;
      b.add(Object3D.box(r.$3 * geo.cell, 0.5, r.$4 * geo.cell, uTile: 1, vTile: 1)
          .at(cx, -0.25, cz)
          .texture(tex));
    }

    // Стены: автоматически по КОНТУРУ формы поля (работает для любых фигур —
    // Г-образных, крестов, коридоров). Смежные сегменты склеиваются в длинные.
    _buildOutlineWalls(b, wallColor);

    // Светящиеся «неоновые» уголки — только у классической прямоугольной арены.
    if (lvl == null || lvl.rooms.isEmpty) {
      const wallH = 1.2;
      for (final sx in [-1, 1]) {
        for (final sz in [-1, 1]) {
          b.add(Object3D.box(0.6, wallH + 0.4, 0.6)
              .at(sx * (geo.halfW + 0.3), (wallH + 0.4) / 2, sz * (geo.halfD + 0.3))
              .emissive(accent));
        }
      }
    }

    // Свет: тёплая лампа над центром + цветная подсветка углов. Радиус растёт
    // с размером карты, чтобы края больших арен не тонули в темноте.
    final lightRange = math.max(40.0, math.max(geo.halfW, geo.halfD) * 3.2);
    b.lightAt(0, 12, 0,
        color: const Color(0xFFFFF1D6), intensity: 1.6, range: lightRange);
    b.lightAt(geo.halfW, 6, geo.halfD, color: accent, intensity: 1.0, range: 26);
    b.lightAt(-geo.halfW, 6, -geo.halfD,
        color: const Color(0xFF6C8CFF), intensity: 1.0, range: 26);

    // Препятствия уровня: деревья и камни разных форм/размеров в своих клетках.
    if (lvl != null) _buildObstacleDecor(b, lvl);

    // Окружение за полем: равнина + тематический декор (вода/лава/скалы/лес),
    // чтобы вокруг арены не было пустоты — только небо над горизонтом.
    _buildSurround(b, lvl);

    return b.build();
  }

  /// Мир ВОКРУГ арены: огромная равнина чуть ниже пола (поле — плато на ней)
  /// и рассеянный тематический декор до границы тумана. Только визуал.
  void _buildSurround(SceneBuilder b, SnakeLevel? lvl) {
    final kind = lvl?.surround ?? LevelSurround.water;
    final base = lvl?.surroundColor ?? const Color(0xFF0F2E36);
    Color shade(Color c, double f) => Color.fromARGB(
          255,
          (c.r * 255.0 * f).round().clamp(0, 255),
          (c.g * 255.0 * f).round().clamp(0, 255),
          (c.b * 255.0 * f).round().clamp(0, 255),
        );

    // Равнина: верх на −0.5 — пол арены (низ его плиты как раз на −0.5)
    // возвышается над ней плато. Размер с запасом за границу тумана.
    final plain = Object3D.box(240, 0.5, 240).at(0, -0.75, 0);
    b.add(kind == LevelSurround.lava
        ? plain.emissive(base) // лава светится сама
        : plain.color(base));

    // Рассеянный декор кольцом вокруг поля (детерминированный сид).
    final rnd = math.Random(555 + (lvl?.index ?? -1) * 77);
    final marginX = geo.halfW + 2.5, marginZ = geo.halfD + 2.5;
    const groundY = -0.5; // верх равнины
    var placed = 0, tries = 0;
    final want = kind == LevelSurround.water ? 0 : 34;
    while (placed < want && tries < 400) {
      tries++;
      final x = (rnd.nextDouble() * 2 - 1) * 52;
      final z = (rnd.nextDouble() * 2 - 1) * 52;
      if (x.abs() < marginX && z.abs() < marginZ) continue; // не на поле
      placed++;
      switch (kind) {
        case LevelSurround.forest:
          // Дремучие деревья вокруг просеки.
          final h = 2.0 + rnd.nextDouble() * 1.6;
          final trunk = lvl?.trunk ?? const Color(0xFF5C3F24);
          final fol = shade(lvl?.foliage ?? const Color(0xFF256B33),
              0.7 + rnd.nextDouble() * 0.4);
          b.add(Object3D.cylinder(radius: 0.22, height: h, sectors: 6)
              .at(x, groundY + h / 2, z)
              .color(trunk));
          if (rnd.nextBool()) {
            final r1 = 1.4 + rnd.nextDouble() * 0.7;
            b.add(Object3D.cone(radius: r1, height: r1 * 1.5, sectors: 8)
                .at(x, groundY + h + r1 * 0.6, z)
                .color(fol));
          } else {
            final r = 1.2 + rnd.nextDouble() * 0.6;
            b.add(Object3D.sphere(radius: r, sectors: 9, rings: 7)
                .at(x, groundY + h + r * 0.5, z)
                .color(fol));
          }
        case LevelSurround.rocks:
          // Столовые горы и валуны пустоши.
          final tone = shade(lvl?.rock ?? const Color(0xFF6E7680),
              0.55 + rnd.nextDouble() * 0.5);
          if (rnd.nextBool()) {
            final w = 2.0 + rnd.nextDouble() * 2.6;
            final h = 1.2 + rnd.nextDouble() * 2.2;
            b.add(Object3D.box(w, h, w * (0.7 + rnd.nextDouble() * 0.5))
                .at(x, groundY + h / 2, z)
                .rotation(yaw: rnd.nextDouble() * math.pi)
                .color(tone));
          } else {
            final r = 0.8 + rnd.nextDouble() * 1.0;
            b.add(Object3D.sphere(radius: r, sectors: 9, rings: 7)
                .at(x, groundY + r * 0.5, z)
                .scale(1, 0.7, 1)
                .color(tone));
          }
        case LevelSurround.lava:
          // Тёмные базальтовые шпили над светящимся морем + угольки.
          if (rnd.nextDouble() < 0.75) {
            final r = 0.8 + rnd.nextDouble() * 1.1;
            final h = 1.6 + rnd.nextDouble() * 2.6;
            b.add(Object3D.cone(radius: r, height: h, sectors: 7)
                .at(x, groundY + h / 2, z)
                .color(shade(lvl?.rock ?? const Color(0xFF4A3A38), 0.55)));
          } else {
            b.add(Object3D
                .sphere(radius: 0.3 + rnd.nextDouble() * 0.25,
                    sectors: 7, rings: 5)
                .at(x, groundY + 0.15, z)
                .emissive(const Color(0xFFFFB03C)));
          }
        case LevelSurround.ice:
          // Льдины на студёной воде.
          final w = 1.2 + rnd.nextDouble() * 1.8;
          b.add(Object3D.box(w, 0.18, w * (0.6 + rnd.nextDouble() * 0.7))
              .at(x, groundY + 0.1, z)
              .rotation(yaw: rnd.nextDouble() * math.pi)
              .color(const Color(0xFFDCEFF8)));
        case LevelSurround.water:
          break; // чистая гладь
      }
    }
  }

  /// Строит стены по границе игровой формы: для каждой игровой клетки, у
  /// которой сосед не игровой (или за сеткой), ставится сегмент стены на этом
  /// ребре; смежные сегменты одной линии склеиваются в один длинный бокс.
  /// Высоты горизонтальных/вертикальных стен чуть различаются — на пересечениях
  /// в углах нет z-fighting совпадающих верхних граней.
  void _buildOutlineWalls(SceneBuilder b, Color wallColor) {
    bool playable(int x, int z) =>
        x >= 0 && x < geo.gw && z >= 0 && z < geo.gh && geo.playable.contains(geo.key(x, z));
    final offX = (geo.gw - 1) / 2.0, offZ = (geo.gh - 1) / 2.0;

    // Горизонтальные стены (рёбра вдоль X, сосед по Z не игровой).
    for (var z = 0; z < geo.gh; z++) {
      for (final side in const [-1, 1]) {
        var x = 0;
        while (x < geo.gw) {
          if (playable(x, z) && !playable(x, z + side)) {
            var x2 = x;
            while (x2 + 1 < geo.gw &&
                playable(x2 + 1, z) &&
                !playable(x2 + 1, z + side)) {
              x2++;
            }
            final len = (x2 - x + 1) * geo.cell + 0.6;
            final cx = ((x + x2) / 2 - offX) * geo.cell;
            final cz = (z - offZ) * geo.cell + side * (geo.cell / 2 + 0.3);
            b.add(Object3D.box(len, 1.2, 0.6)
                .at(cx, 0.6, cz)
                .color(wallColor));
            x = x2 + 1;
          } else {
            x++;
          }
        }
      }
    }
    // Вертикальные стены (рёбра вдоль Z, сосед по X не игровой).
    for (var x = 0; x < geo.gw; x++) {
      for (final side in const [-1, 1]) {
        var z = 0;
        while (z < geo.gh) {
          if (playable(x, z) && !playable(x + side, z)) {
            var z2 = z;
            while (z2 + 1 < geo.gh &&
                playable(x, z2 + 1) &&
                !playable(x + side, z2 + 1)) {
              z2++;
            }
            final len = (z2 - z + 1) * geo.cell + 0.6;
            final cz = ((z + z2) / 2 - offZ) * geo.cell;
            final cx = (x - offX) * geo.cell + side * (geo.cell / 2 + 0.3);
            b.add(Object3D.box(0.6, 1.16, len)
                .at(cx, 0.58, cz)
                .color(wallColor));
            z = z2 + 1;
          } else {
            z++;
          }
        }
      }
    }
  }

  /// Расставляет декор препятствий: детерминированный сид → у уровня всегда
  /// один и тот же «лес». Размер визуала следует следу препятствия (1×1, 1×2,
  /// 2×2): мегавалуны/плиты — по всей площади, деревья — великаны с огромной
  /// кроной (игрово блокирует только след ствола, крона высоко над змейкой).
  void _buildObstacleDecor(SceneBuilder b, SnakeLevel lvl) {
    final rnd = math.Random(97 + lvl.index * 131);
    Color shade(Color c, double f) => Color.fromARGB(
          255,
          (c.r * 255.0 * f).round().clamp(0, 255),
          (c.g * 255.0 * f).round().clamp(0, 255),
          (c.b * 255.0 * f).round().clamp(0, 255),
        );
    final offX = (geo.gw - 1) / 2.0, offZ = (geo.gh - 1) / 2.0;
    for (final o in lvl.obstacles) {
      // Центр СЛЕДА (w×d клеток от якоря) в мировых координатах.
      final cx = (o.x + (o.w - 1) / 2.0 - offX) * geo.cell;
      final cz = (o.z + (o.d - 1) / 2.0 - offZ) * geo.cell;
      final fw = o.w * geo.cell, fd = o.d * geo.cell; // мировой след
      switch (o.kind) {
        case ObstacleKind.tree:
          _addTree(b, rnd, shade, lvl, cx, cz, big: o.w > 1 || o.d > 1);
        case ObstacleKind.rock:
          _addRock(b, rnd, shade, lvl, cx, cz, fw, fd);
        case ObstacleKind.arch:
          _addArch(b, rnd, shade, lvl, o);
      }
    }
  }

  /// Каменная арка: две опоры-колонны с капителями по крайним клеткам пролёта
  /// и перекладина высоко над землёй — под ней змейка свободно проползает
  /// (низ перекладины ~1.5, верх змейки ~0.75). Смертельны только опоры.
  void _addArch(SceneBuilder b, math.Random rnd,
      Color Function(Color, double) shade, SnakeLevel lvl, LevelObstacle o) {
    final offX = (geo.gw - 1) / 2.0, offZ = (geo.gh - 1) / 2.0;
    final horizontal = o.w > 1;
    final tone = shade(lvl.rock, 0.9 + rnd.nextDouble() * 0.25);
    final capTone = shade(lvl.rock, 1.15);
    const pillarH = 1.5; // высота опоры = низ перекладины
    const pillarS = 0.8; // толщина опоры

    // Мировые центры двух опор (крайние клетки пролёта).
    final ax = (o.x - offX) * geo.cell, az = (o.z - offZ) * geo.cell;
    final bx = (o.x + o.w - 1 - offX) * geo.cell,
        bz = (o.z + o.d - 1 - offZ) * geo.cell;
    for (final p in [(ax, az), (bx, bz)]) {
      b.add(Object3D.box(pillarS, pillarH, pillarS)
          .at(p.$1, pillarH / 2, p.$2)
          .color(tone));
      // Капитель — шире опоры, поддерживает перекладину.
      b.add(Object3D.box(pillarS + 0.3, 0.22, pillarS + 0.3)
          .at(p.$1, pillarH - 0.11, p.$2)
          .color(capTone));
    }

    // Перекладина через весь пролёт (чуть шире опор по краям).
    final spanL = (horizontal ? (o.w - 1) : (o.d - 1)) * geo.cell + pillarS + 0.3;
    final mx = (ax + bx) / 2, mz = (az + bz) / 2;
    b.add(Object3D.box(
            horizontal ? spanL : 0.9, 0.5, horizontal ? 0.9 : spanL)
        .at(mx, pillarH + 0.25, mz)
        .color(tone));
    // Замковый камень по центру сверху — силуэт арки читается издалека.
    b.add(Object3D.box(0.6, 0.35, 0.6)
        .at(mx, pillarH + 0.5 + 0.17, mz)
        .color(capTone));
  }

  /// Дерево-великан: высокий ствол (обычный или исполинский 2×2) и огромная
  /// крона — ель в два яруса либо пышное лиственное из двух шаров. Крона
  /// нависает над соседними клетками, но её низ высоко над змейкой.
  void _addTree(SceneBuilder b, math.Random rnd,
      Color Function(Color, double) shade, SnakeLevel lvl, double cx, double cz,
      {required bool big}) {
    final trunkR = big ? 0.8 : 0.24 + rnd.nextDouble() * 0.06;
    final trunkH = big ? 3.6 : 2.1 + rnd.nextDouble() * 0.7;
    b.add(Object3D.cylinder(
            radius: trunkR, height: trunkH, sectors: big ? 12 : 8)
        .at(cx, trunkH / 2, cz)
        .color(shade(lvl.trunk, 0.9 + rnd.nextDouble() * 0.2)));
    final folColor = shade(lvl.foliage, 0.85 + rnd.nextDouble() * 0.3);
    if (rnd.nextDouble() < 0.6) {
      // Ель: два яруса конусов.
      final r1 = big ? 2.9 : 1.7 + rnd.nextDouble() * 0.4;
      final h1 = big ? 3.0 : 2.0 + rnd.nextDouble() * 0.5;
      b.add(Object3D.cone(radius: r1, height: h1, sectors: 12)
          .at(cx, trunkH + h1 / 2 - 0.25, cz)
          .color(folColor));
      b.add(Object3D.cone(radius: r1 * 0.62, height: h1 * 0.8, sectors: 12)
          .at(cx, trunkH + h1 * 0.95, cz)
          .color(shade(folColor, 1.08)));
    } else {
      // Лиственное: пышная крона из двух шаров.
      final r = big ? 2.5 : 1.5 + rnd.nextDouble() * 0.3;
      b.add(Object3D.sphere(radius: r, sectors: 14, rings: 10)
          .at(cx, trunkH + r * 0.5, cz)
          .color(folColor));
      b.add(Object3D.sphere(radius: r * 0.7, sectors: 12, rings: 9)
          .at(cx + r * 0.45, trunkH + r * 0.9, cz - r * 0.3)
          .color(shade(folColor, 1.1)));
    }
  }

  /// Камень по следу [fw]×[fd] мира: 1×1 — три мелких формы; крупнее — мега-
  /// валун-эллипсоид или угловатая плита на всю площадь (выше с ростом следа).
  void _addRock(SceneBuilder b, math.Random rnd,
      Color Function(Color, double) shade, SnakeLevel lvl, double cx, double cz,
      double fw, double fd) {
    final tone = shade(lvl.rock, 0.8 + rnd.nextDouble() * 0.45);
    final area = (fw / geo.cell) * (fd / geo.cell); // клеток в следе: 1, 2 или 4
    if (area <= 1) {
      final jx = (rnd.nextDouble() - 0.5) * 0.3;
      final jz = (rnd.nextDouble() - 0.5) * 0.3;
      switch (rnd.nextInt(3)) {
        case 0: // приплюснутый валун
          final r = 0.36 + rnd.nextDouble() * 0.2;
          b.add(Object3D.sphere(radius: r, sectors: 9, rings: 7)
              .at(cx + jx, r * 0.55, cz + jz)
              .scale(1, 0.72, 1)
              .rotation(yaw: rnd.nextDouble() * math.pi)
              .color(tone));
        case 1: // угловатая глыба
          final s = 0.55 + rnd.nextDouble() * 0.3;
          final gh = s * (0.7 + rnd.nextDouble() * 0.5);
          b.add(Object3D.box(s, gh, s)
              .at(cx + jx, gh / 2, cz + jz)
              .rotation(yaw: rnd.nextDouble() * math.pi)
              .color(tone));
        default: // пара валунов
          final r1 = 0.3 + rnd.nextDouble() * 0.14;
          final r2 = 0.2 + rnd.nextDouble() * 0.12;
          b.add(Object3D.sphere(radius: r1, sectors: 8, rings: 6)
              .at(cx + jx - 0.18, r1 * 0.6, cz + jz)
              .color(tone));
          b.add(Object3D.sphere(radius: r2, sectors: 8, rings: 6)
              .at(cx + jx + 0.22, r2 * 0.6, cz + jz + 0.12)
              .color(shade(tone, 0.85)));
      }
      return;
    }
    // Крупный камень: визуал строго в пределах следа (без поворотов наружу —
    // игрок должен точно читать смертельные клетки). Поворот лишь символический.
    if (rnd.nextBool()) {
      // Мегавалун: приплюснутый эллипсоид по всему следу + валун-довесок.
      final hy = 0.55 + 0.28 * area; // выше с ростом следа
      b.add(Object3D.sphere(radius: 1, sectors: 12, rings: 9)
          .at(cx, hy * 0.62, cz)
          .scale(fw * 0.46, hy, fd * 0.46)
          .rotation(yaw: (rnd.nextDouble() - 0.5) * 0.2)
          .color(tone));
      final r2 = 0.28 + rnd.nextDouble() * 0.18;
      b.add(Object3D.sphere(radius: r2, sectors: 8, rings: 6)
          .at(cx + fw * 0.26, r2 * 0.6, cz + fd * 0.26)
          .color(shade(tone, 0.85)));
    } else {
      // Угловатая плита по следу + меньший блок сверху.
      final gh = 0.8 + 0.25 * area + rnd.nextDouble() * 0.2;
      b.add(Object3D.box(fw * 0.88, gh, fd * 0.88)
          .at(cx, gh / 2, cz)
          .rotation(yaw: (rnd.nextDouble() - 0.5) * 0.12)
          .color(tone));
      b.add(Object3D.box(fw * 0.48, gh * 0.45, fd * 0.48)
          .at(cx + fw * 0.08, gh + gh * 0.22, cz - fd * 0.06)
          .rotation(yaw: (rnd.nextDouble() - 0.5) * 0.5)
          .color(shade(tone, 1.12)));
    }
  }
}
