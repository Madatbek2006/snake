import 'package:tiny3d/render/glb_loader.dart';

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
