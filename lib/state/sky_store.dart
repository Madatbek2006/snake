import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:tiny3d/engine3d.dart' show Environment;
import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/render/skybox.dart';

import '../game/time_of_day.dart';

// ── Небо 360° по времени суток ───────────────────────────────────────────────
// Панорамы tools/make_time_skies.py: рассвет, день, закат, сумерки, ночь —
// 2048×1024, грань кубмапы 512 (при 256 звёзды и луна на телефоне выходили
// квадратами). Между соседними по часам небо СМЕШИВАЕТСЯ: смесь считается в
// фоновом изоляте (полоса 6×512² — полтора миллиона пикселей) и приходит
// готовым небом — так переход работает на любом ярусе рендера одинаково.
//
// В кэше — обещания: второй вызов посреди загрузки ждёт ту же загрузку
// (прежний флаг «уже пробовали» отдавал второму вызову null — небо без неба).
const int kSkyFace = 512;

final Map<String, Future<Skybox?>> _base = {};

/// Панорама одного времени суток ([name] — dawn/day/sunset/dusk/night).
Future<Skybox?> loadTimeSky(String name) => _base[name] ??= _loadBase(name);

Future<Skybox?> _loadBase(String name) async {
  try {
    final env = await Environment.panoramaAsset('assets/sky/sky_$name.png',
        faceSize: kSkyFace);
    return env.skybox;
  } catch (_) {
    return null;
  }
}

/// Небо на вид [look]: одна панорама или смесь двух соседних. null — неба нет
/// (не загрузилось): движок остаётся на градиенте фона, игра работает.
Future<Environment?> skyFor(DayLook look) {
  // В памяти — только панорамы этого часа (одна или две соседние): каждая
  // ~6 МБ, и за сутки их набиралось пять.
  _base.removeWhere((k, _) => k != look.skyA && k != look.skyB);
  // СМЕСЬ — ТОЖЕ ОДНА В ПАМЯТИ. Без этого её пересчитывали при каждой сборке
  // мира: окно на главной, партия, снова окно — и каждый раз полтора
  // миллиона пикселей, а сборка дольше 0,2 с показывает экран загрузки.
  // Ключ — [DayLook.skyKey]: доля смеси в нём округлена до 1/50, тем же
  // шагом игра обновляет небо на ходу, — глазом разница не видна.
  final key = look.skyKey;
  if (_mixKey == key && _mixed != null) return _mixed!;
  _mixKey = key;
  return _mixed = _mix(look.skyA, look.skyB, (look.skyMix * 50).round() / 50);
}

String? _mixKey;
Future<Environment?>? _mixed;

Future<Environment?> _mix(String skyA, String skyB, double t) async {
  final a = await loadTimeSky(skyA);
  if (a == null) return null;
  if (t <= 0.004) return Environment.skybox(a);
  final b = await loadTimeSky(skyB);
  if (b == null) return Environment.skybox(a);
  if (t >= 0.996) return Environment.skybox(b);
  final mixed =
      await compute(_blendStrips, (a.strip.pixels, b.strip.pixels, t));
  return Environment.skybox(_fromStrip(mixed, a.faceSize));
}

/// Небо на текущий час — для заставки: прогреть то, что игра покажет первым.
Future<Environment?> loadSky() => skyFor(DayLook.current());

Skybox _fromStrip(Uint32List strip, int size) {
  final n = size * size;
  return Skybox([
    for (var i = 0; i < 6; i++)
      CpuTexture(size, size, Uint32List.sublistView(strip, i * n, (i + 1) * n)),
  ]);
}

/// Смесь двух полос кубмапы (пиксели 0xAABBGGRR) с долей [t] второй.
Uint32List _blendStrips((Uint32List, Uint32List, double) job) {
  final (a, b, t) = job;
  final k = (t * 256).round().clamp(0, 256);
  final ik = 256 - k;
  final out = Uint32List(a.length);
  for (var i = 0; i < a.length; i++) {
    final pa = a[i], pb = b[i];
    final r = ((pa & 0xFF) * ik + (pb & 0xFF) * k) >> 8;
    final g = (((pa >> 8) & 0xFF) * ik + ((pb >> 8) & 0xFF) * k) >> 8;
    final bl = (((pa >> 16) & 0xFF) * ik + ((pb >> 16) & 0xFF) * k) >> 8;
    out[i] = 0xFF000000 | (bl << 16) | (g << 8) | r;
  }
  return out;
}
