import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tiny3d/render/glb_loader.dart';
import 'package:tiny3d/render/mesh.dart' show Mesh;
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

/// ОДИН ОСТРОВ В ПАМЯТИ — тот, что сейчас нужен (размер поля и время года).
///
/// Остров огромного поля — восемь текстур с мипами, около 35 МБ. Прежде кэш
/// держал каждый когда-либо открытый размер и каждый сезон, и пара переборов
/// в настройках добавляла к игре по сотне мегабайт. Сцены, что уже собраны из
/// прежнего острова, держат его сами, пока живы.
///
/// В кэше — ОБЕЩАНИЕ загрузки, а не её результат: второй вызов, пришедший,
/// пока первый ещё читает файлы (заставка и подгрузка по смене размера в
/// настройках), ждёт ту же загрузку, а не запускает вторую такую же.
(int, Season)? _islandKey;
Future<List<GlbPart>?>? _island;

/// Части летней диорамы для поля [cells]×[cells] (null — нет или не
/// загрузилась: классика остаётся на запасном острове из пропсов).
Future<List<GlbPart>?> loadClassicIsland(int cells) =>
    loadSeasonalIsland(cells, Season.summer);

/// Один кусок острова ([name], сторона текстуры [size]) — прочитан, сетки
/// плоские.
Future<List<GlbPart>> _loadChunk(int cells, String name, int size) async {
  final glb = await GlbLoader.loadAssetParts(
      'assets/models/classic_island_${cells}_$name.glb',
      texSize: size);
  // ПЛОСКИЕ сетки вместо объектов-треугольников: загрузчик GLB строит
  // меш из объекта на каждый треугольник (и семи на вершины с
  // векторами) — остров огромного поля держал так около 40 МБ ради
  // данных, у которых кроме координат и развёртки ничего нет. Плоский
  // массив — те же числа, что уходят в видеокарту, без потерь.
  return [
    for (final p in glb.parts)
      GlbPart(Mesh.flat(p.mesh.gpuData), p.texture,
          materialName: p.materialName,
          roughness: p.roughness,
          metallic: p.metallic),
  ];
}

// ── Остров времени года ──────────────────────────────────────────────────────

/// Куски-трава (шапка, бока, поле): осенью желтеют соломой, а не рыжеют
/// листвой, зимой целиком уходят под снег.
const _grassChunks = {'ground', 'island', 'field'};

/// Остров для поля [cells]×[cells] в цветах времени года [season].
///
/// Летний — как запечён; остальные перекрашиваются НА МЕСТЕ сразу после
/// загрузки ([paintSeasonInPlace]), до мипов.
Future<List<GlbPart>?> loadSeasonalIsland(int cells, Season season) {
  final key = (cells, season);
  if (_islandKey == key && _island != null) return _island!;
  _islandKey = key;
  return _island = _paintIsland(cells, season);
}

/// КОНВЕЙЕР: пока кусок перекрашивается, следующий уже читается. Чтение —
/// в основном распаковка картинок вне потока игры, перекраска — в нём, и
/// по очереди они шли вдвое дольше (эмулятор, огромное поле зимой: 3,7 с
/// чтения + 3,7 с перекраски). Больше ДВУХ кусков разом не держим: каждый
/// до плоской сетки — десятки мегабайт объектов-треугольников.
Future<List<GlbPart>?> _paintIsland(int cells, Season season) async {
  Future<List<GlbPart>> load(int i) {
    final f = _loadChunk(cells, _chunks[i].$1, _chunks[i].$2);
    // Отказ заранее прочитанного куска — не «необработанная ошибка», пока
    // красится текущий: его поймает свой await ниже.
    f.ignore();
    return f;
  }

  Future<List<GlbPart>>? next = load(0);
  try {
    final parts = <GlbPart>[];
    for (var i = 0; i < _chunks.length; i++) {
      final chunk = await next!;
      next = i + 1 < _chunks.length ? load(i + 1) : null;
      for (final p in chunk) {
        await _paintPart(p, season);
      }
      parts.addAll(chunk);
    }
    return parts;
  } catch (_) {
    return null;
  }
}

Future<void> _paintPart(GlbPart p, Season season) async {
  final tex = p.texture;
  if (tex == null) return;
  final name = p.materialName ?? '';
  final grass = _grassChunks.any((c) => name == 'classic_${c}_baked');
  await paintSeasonInPlace(
      SeasonPaintJob(tex.pixels, tex.width, tex.height,
          grass: grass,
          season: season,
          // Сид — от имени куска, а не hashCode: тот от запуска к запуску
          // не обязан совпадать, и рощи меняли бы цвета.
          seed: name.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0xFFFF)));
  // Мипы — иначе мелкий декор вдали рябит: GLB-путь их не строит.
  tex.generateMips();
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
