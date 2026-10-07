import 'package:tiny3d/engine3d.dart' show Environment;

// ── Небо 360° ────────────────────────────────────────────────────────────────
// Панорама классики (tools/make_skies.py): день над облаками, горизонт сшит с
// туманом игры. Кубмапа строится один раз и кэшируется на сессию.
Environment? _sky;
bool _tried = false;

/// Небо классики. Не загрузилось — null: движок остаётся на процедурном
/// градиенте фона, игра работает.
Future<Environment?> loadSky() async {
  if (_tried) return _sky;
  _tried = true;
  try {
    // Грань 256 (дефолт 128): при 128 мелкие детали панорамы почти целиком
    // пропадают в nearest-пересборке кубмапы.
    _sky = await Environment.panoramaAsset('assets/sky/sky_classic.png',
        faceSize: 256);
  } catch (_) {
    _sky = null;
  }
  return _sky;
}
