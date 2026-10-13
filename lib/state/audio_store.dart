import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:tiny3d/audio/audio3d.dart';
import 'package:tiny3d/audio/audioplayers_backend.dart';
import 'package:tiny3d/audio/haptics.dart';
import 'package:tiny3d/audio/haptics_system.dart';

/// ============================================================================
/// AUDIO STORE — общий на всё приложение бэкенд игровых SFX
/// ============================================================================
///
/// Плеер «хруста» создаётся и ПРОГРЕВАЕТСЯ один раз ПРИ ЗАПУСКЕ приложения
/// (см. `main()` → [warmUpAudio]). Благодаря этому первый (и любой) звук
/// поедания яблока НЕ даёт фриза кадра: `AudioPlayer` и сэмпл уже созданы и
/// загружены задолго до первой партии.
///
/// Бэкенд ОБЩИЙ и живёт всё время работы приложения:
///   • каждый экземпляр игры ([SnakeGame]) берёт его, а не создаёт свой —
///     значит плеер не пересоздаётся на каждую новую партию;
///   • его НЕ освобождают при выходе из игры, иначе следующая партия грелась бы
///     с нуля и фриз при первом поедании вернулся бы.
final AudioPlayersBackend gSfxBackend = AudioPlayersBackend();

/// Звуки игры (assets/sfx; все, кроме хруста, — из tools/gen_sfx.dart).
abstract final class Sfx {
  static const eat = 'sfx/eat.wav';
  static const crash = 'sfx/crash.wav';
  static const dizzy = 'sfx/dizzy.wav';
  static const lose = 'sfx/lose.wav';
  static const record = 'sfx/record.wav';
  static const click = 'sfx/click.wav';
  static const start = 'sfx/start.wav';
  static const pause = 'sfx/pause.wav';

  static const all = [eat, crash, dizzy, lose, record, click, start, pause];
}

/// Прогреть игровые SFX заранее (создать плеер + загрузить сэмпл). Зови из
/// `main()` при запуске приложения. Идемпотентно и безопасно на любой платформе
/// (на web/ошибке — тихо ничего не делает).
///
/// ВСЕ звуки, а не только хруст: непрогретый звук грузится из бандла в миг
/// первого проигрывания — щелчок кнопки и удар о стену опоздали бы ровно
/// тогда, когда они нужнее всего.
Future<void> warmUpAudio() async {
  for (final a in Sfx.all) {
    await gSfxBackend.prewarm(a);
  }
}

/// Звуки интерфейса — плоские, без места в мире: кнопки, окна, джинглы.
/// Выключенный в настройках звук ([FeedbackSettings.shared]) глушит и их.
final Audio3D gUiAudio = Audio3D(gSfxBackend);

/// Сыграть звук интерфейса [asset] (из [Sfx]).
Future<SpatialVoice?> playUi(String asset, {double volume = 1}) {
  debugUiSounds?.add(asset);
  return gUiAudio.playFlat(asset, volume: volume);
}

/// Проверкам: список, куда пишется каждый заказанный звук интерфейса
/// (null — не пишется). Услышать звук проверка не может, а вот спросить,
/// ЧТО заказано и когда, — может.
@visibleForTesting
List<String>? debugUiSounds;

/// Вибрация — общая с звуком настройка: выключил звук — молчит и она.
final Haptics gHaptics = Haptics(const SystemHaptics());
