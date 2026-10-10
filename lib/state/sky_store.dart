import 'package:tiny3d/engine3d.dart' show Environment;

// ── Небо 360° ────────────────────────────────────────────────────────────────
// Панорама классики (tools/make_skies.py): день над облаками, горизонт сшит с
// туманом игры. Кубмапа строится один раз и кэшируется на сессию.
//
// В кэше — обещание: прежний флаг «уже пробовали» ставился ДО загрузки, и
// второй вызов, пришедший посреди неё, получал null — небо без неба.
Future<Environment?>? _sky;

/// Небо классики. Не загрузилось — null: движок остаётся на процедурном
/// градиенте фона, игра работает.
Future<Environment?> loadSky() => _sky ??= _loadSky();

Future<Environment?> _loadSky() async {
  try {
    // Грань 256 (дефолт 128): при 128 мелкие детали панорамы почти целиком
    // пропадают в nearest-пересборке кубмапы.
    return await Environment.panoramaAsset('assets/sky/sky_classic.png',
        faceSize: 256);
  } catch (_) {
    return null;
  }
}
