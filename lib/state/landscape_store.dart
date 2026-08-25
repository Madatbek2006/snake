import 'dart:convert' show jsonDecode;
import 'dart:ui' show Color;

import 'package:flutter/services.dart' show rootBundle;
import 'package:tiny3d/engine3d.dart' show Environment;
import 'package:tiny3d/render/glb_loader.dart';

import '../models/level.dart';

/// ============================================================================
/// LANDSCAPE STORE — рельеф вокруг арены, сгенерированный в Blender
/// ============================================================================
///
/// Пять тематических ландшафтов (tools/blender/build_landscape.py): настоящий
/// низкополигональный рельеф с плоским центром под игровую карту. Грузятся
/// лениво по типу окружения и кэшируются на всю сессию — уровни одного типа
/// делят один меш.
///
/// На ошибке загрузки кэшируется null: игра молча остаётся на примитивном
/// рельефе из [ArenaBuilder] (конусы-горы) — уровень играется в любом случае.
final Map<LevelSurround, GlbParts?> _cache = {};

/// Материал пояса: сплошной цвет и флаг самосвета (лавовые озёра).
class LandBand {
  const LandBand(this.color, this.unlit);
  final Color color;
  final bool unlit;
}

Map<String, LandBand>? _bands;

/// Ландшафт для типа окружения [kind] (null — не загрузился).
Future<GlbParts?> loadLandscape(LevelSurround kind) async {
  if (_cache.containsKey(kind)) return _cache[kind];
  try {
    // Манифест свой, БЕЗ запекания (см. build_landscape.py): пояса рельефа
    // однотонные, цвет каждого лежит прямо здесь.
    if (_bands == null) {
      final raw = jsonDecode(await rootBundle
          .loadString('assets/models/landscape_materials.json'));
      final mats = (raw['materials'] as Map).cast<String, dynamic>();
      _bands = {
        for (final e in mats.entries)
          e.key: LandBand(
            _rgb((e.value['baseColor'] as List).cast<num>()),
            (e.value['unlit'] as bool?) ?? false,
          ),
      };
    }
    final parts = await GlbLoader.loadAssetParts(
        'assets/models/landscape_${kind.name}.glb');
    _cache[kind] = parts;
  } catch (_) {
    _cache[kind] = null;
  }
  return _cache[kind];
}

Color _rgb(List<num> c) => Color.fromARGB(
    255,
    (c[0] * 255).round().clamp(0, 255),
    (c[1] * 255).round().clamp(0, 255),
    (c[2] * 255).round().clamp(0, 255));

/// Пояса рельефа по имени материала GLB (null — манифест не загрузился).
Map<String, LandBand>? get landscapeBands => _bands;


// ── Небо 360° ────────────────────────────────────────────────────────────────
// Панорамы (tools/make_skies.py) — по одной на уровень в ЕГО палитре плюс
// звёздная ночь классики. Кубмапа строится один раз и кэшируется на сессию.
final Map<String, Environment?> _skies = {};

/// Небо уровня [index] (null — классика). Не загрузилось — null: движок
/// остаётся на процедурном градиенте фона, игра работает.
Future<Environment?> loadSky(int? index) async {
  final key = index == null ? 'classic' : 'lvl$index';
  if (_skies.containsKey(key)) return _skies[key];
  try {
    // Грань 256 (дефолт 128): при 128 звёзды ночных панорам — одиночные
    // пиксели — почти целиком пропадают в nearest-пересборке кубмапы.
    _skies[key] = await Environment.panoramaAsset('assets/sky/sky_$key.png',
        faceSize: 256);
  } catch (_) {
    _skies[key] = null;
  }
  return _skies[key];
}