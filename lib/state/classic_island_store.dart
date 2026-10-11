import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tiny3d/render/glb_loader.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

/// ============================================================================
/// ПАРЯЩИЙ ОСТРОВ КЛАССИКИ — запечённая диорама из Blender
/// ============================================================================
///
/// tools/blender/build_classic_island.py собирает остров с рощами, каймой
/// из кустов и цветов, облаками и островками и ЗАПЕКАЕТ свет (Cycles) в
/// текстуры. Игра рисует куски без освещения движка: свет, мягкие тени и
/// затенение в складках уже в картинке.
///
/// Диорама своя на каждый размер поля ([kClassicSizes]): декор обнимает
/// арену, растягивать его нельзя. Куски и стороны их текстур:
const _chunks = <(String, int)>[
  ('ground', 1024), // травяная шапка — видна с любой камеры
  ('island', 512), // бока, капли травы, днище
  ('field', 1024), // само поле — поляна, переходящая в луг
  ('border', 1024), // естественная кромка поля: изгородь, валуны, брёвна…
  ('border2', 1024), // …две другие стороны (своя текстура — своя плотность)
  ('near', 1024), // кайма у стен: кусты, цветы, грибы
  ('groves', 1024), // рощи и камни по кромке
  ('far', 512), // островки и облака
];

/// В кэше — ОБЕЩАНИЕ загрузки, а не её результат: второй вызов, пришедший,
/// пока первый ещё читает файлы (заставка и подгрузка по смене размера в
/// настройках), ждёт ту же загрузку, а не запускает вторую такую же.
final Map<int, Future<List<GlbPart>?>> _cache = {};

/// Части диорамы для поля [cells]×[cells] (null — нет или не загрузилась:
/// классика остаётся на запасном острове из пропсов).
Future<List<GlbPart>?> loadClassicIsland(int cells) =>
    _cache[cells] ??= _loadIsland(cells);

Future<List<GlbPart>?> _loadIsland(int cells) async {
  try {
    final parts = <GlbPart>[];
    for (final (name, size) in _chunks) {
      final glb = await GlbLoader.loadAssetParts(
          'assets/models/classic_island_${cells}_$name.glb',
          texSize: size);
      for (final p in glb.parts) {
        // Мипы — иначе мелкий декор вдали рябит: GLB-путь их не строит.
        p.texture?.generateMips();
        parts.add(p);
      }
    }
    return parts;
  } catch (_) {
    return null;
  }
}

/// Двусторонние куски: травинки в кромке и кайме — одна грань (пара граней
/// при запекании чернела), обратную сторону показывает рендер.
bool classicIslandDoubleSided(GlbPart part) {
  final n = part.materialName ?? '';
  return n.contains('border') || n.contains('near');
}


// ── Огни ночи острова ────────────────────────────────────────────────────────
// Где стоят грибы и клумбы — их выгружает сборка острова
// (build_classic_island.py --glow-json): в запечённых текстурах они есть, а
// светиться сами не умеют. Ночью над ними зажигается свечение (night_magic).

/// Одно место огня: гриб (шляпка, [size] — его размер) или клумба ([color]).
class GlowSpot {
  GlowSpot(this.kind, this.pos, this.size, this.color);
  final String kind;
  final Vector3 pos;
  final double size;
  final String? color;

  bool get isMushroom => kind == 'mushroom';
}

final Map<int, Future<List<GlowSpot>>> _glow = {};

/// Огни острова для поля [cells]×[cells]; пусто — если файла нет.
Future<List<GlowSpot>> loadIslandGlow(int cells) =>
    _glow[cells] ??= _loadGlow(cells);

Future<List<GlowSpot>> _loadGlow(int cells) async {
  try {
    final raw = await rootBundle
        .loadString('assets/models/classic_island_${cells}_glow.json');
    return [
      for (final g in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
        GlowSpot(
          g['kind'] as String,
          Vector3((g['pos'][0] as num).toDouble(), (g['pos'][1] as num).toDouble(),
              (g['pos'][2] as num).toDouble()),
          (g['size'] as num?)?.toDouble() ?? 1.0,
          g['color'] as String?,
        ),
    ];
  } catch (_) {
    return const [];
  }
}
