import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/render/glb_loader.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3;

import '../game/season.dart';
import '../game/season_paint.dart';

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

Future<List<GlbPart>?> _loadIsland(int cells, {bool mips = true}) async {
  try {
    final parts = <GlbPart>[];
    for (final (name, size) in _chunks) {
      final glb = await GlbLoader.loadAssetParts(
          'assets/models/classic_island_${cells}_$name.glb',
          texSize: size);
      for (final p in glb.parts) {
        // Мипы — иначе мелкий декор вдали рябит: GLB-путь их не строит.
        if (mips) p.texture?.generateMips();
        parts.add(p);
      }
    }
    return parts;
  } catch (_) {
    return null;
  }
}

// ── Остров времени года ──────────────────────────────────────────────────────

/// Куски-трава (шапка, бока, поле): осенью желтеют соломой, а не рыжеют
/// листвой, зимой целиком уходят под снег.
const _grassChunks = {'ground', 'island', 'field'};

/// Перекрашенные острова: (размер, сезон) → обещание. Летний — это и есть
/// [loadClassicIsland].
final Map<(int, Season), Future<List<GlbPart>?>> _seasonal = {};

/// Остров для поля [cells]×[cells] в цветах времени года [season].
///
/// Текстуры перекрашиваются в отдельном изоляте ([paintSeason]); исходный
/// летний остров для этого грузится ЗАНОВО и не кэшируется — держать в памяти
/// обе копии восьми текстур незачем, а смена сезона в настройках редка.
Future<List<GlbPart>?> loadSeasonalIsland(int cells, Season season) {
  if (season == Season.summer) return loadClassicIsland(cells);
  return _seasonal[(cells, season)] ??= _paintIsland(cells, season);
}

Future<List<GlbPart>?> _paintIsland(int cells, Season season) async {
  final raw = await _loadIsland(cells, mips: false);
  if (raw == null) return null;
  final out = <GlbPart>[];
  for (final p in raw) {
    final tex = p.texture;
    if (tex == null) {
      out.add(p);
      continue;
    }
    final name = p.materialName ?? '';
    final grass = _grassChunks.any((c) => name == 'classic_${c}_baked');
    final px = await compute(
        paintSeason,
        SeasonPaintJob(tex.pixels, tex.width, tex.height,
            grass: grass,
            season: season,
            // Сид — от имени куска, а не hashCode: тот от запуска к запуску
            // не обязан совпадать, и рощи меняли бы цвета.
            seed: name.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0xFFFF)));
    final painted = CpuTexture(tex.width, tex.height, px)..generateMips();
    out.add(GlbPart(p.mesh, painted,
        materialName: p.materialName,
        roughness: p.roughness,
        metallic: p.metallic));
  }
  return out;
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
