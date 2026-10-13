import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tiny3d/ui/splash.dart';

import 'app.dart';
import 'game/season.dart';
import 'state/audio_store.dart';
import 'state/classic_island_store.dart';
import 'state/model_store.dart';
import 'state/settings_store.dart';
import 'state/sky_store.dart';
import 'ui/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Только горизонтально: экран запуска и система держат это сами
  // (AndroidManifest screenOrientation, Info.plist), здесь — на случай
  // платформ, где манифеста нет, и чтобы поворот не сбивал игру.
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  // Во весь экран, как в играх: без строки состояния и полоски жестов.
  // Иначе свайп или джойстик у края экрана срабатывал как системный жест —
  // «назад» или «домой» посреди партии. «Липкий» режим: свайп от края
  // сначала только показывает полоски, и они сами прячутся обратно.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // Остров выбранного размера — заранее, как только размер поменяли в
  // настройках: к «Играть» он уже прочитан, и партия открывается без загрузки.
  void preloadIsland() {
    unawaited(loadSeasonalIsland(gClassicSize.value, SeasonClock.current()));
    unawaited(loadIslandGlow(gClassicSize.value));
  }

  // Настройки ждут остров (его размер) и небо (выбранное время суток).
  // Хранилище настроек однажды уже висело — ждать его дольше секунд нельзя,
  // с дефолтами игра живёт.
  final settings =
      loadSettings().timeout(const Duration(seconds: 3), onTimeout: () {});
  // Подгрузка по смене — только ПОСЛЕ чтения настроек. Подписка до чтения
  // срабатывала посреди него: размер уже прочитан, время года ещё нет, и
  // рядом с нужным островом грузился второй, в цветах по дате, — вдвое
  // дольше заставка (замерено на эмуляторе: две загрузки шли разом).
  unawaited(settings.then((_) {
    gClassicSize.addListener(preloadIsland);
    // Сменили время года в настройках — перекрашиваем остров заранее.
    SeasonClock.changes.addListener(preloadIsland);
  }));
  // ВСЯ ЗАГРУЗКА — НА ЗАСТАВКЕ, как в обычных играх. Раньше её делал первый
  // экран: на месте живого окна в карту стояла полоса загрузки (замерено:
  // 0.9 с на macOS, 1.9 с на эмуляторе, и ещё кадр заливки острова). Заставка
  // грузит, прогревает видеокарту и открывает главный экран, когда его остров
  // уже нарисован (см. Tiny3dSplash).
  runApp(Tiny3dSplash(
    // Видеокарта — везде, и на OpenGL тоже (см. renderBackend в игре).
    warmUpGpu: true,
    // Логотипу дать прочитаться, а не мелькнуть.
    minDuration: const Duration(milliseconds: 900),
    tasks: [
      // Остров — того размера, что сохранён в настройках: поэтому после них.
      // С ним — его ночные огни (где грибы и цветы).
      SplashTask('Остров', () async {
        await settings;
        await Future.wait([
          loadSeasonalIsland(gClassicSize.value, SeasonClock.current()),
          loadIslandGlow(gClassicSize.value),
        ]);
      }, weight: 3),
      // Небо — того часа, что выбран в настройках (или по часам телефона).
      SplashTask('Небо', () async {
        await settings;
        await loadSky();
      }),
      // Модель робо-змеи (голова/сегменты/хвост из Blender).
      SplashTask('Змейка', loadSnakeModel, weight: 2),
      // Плеер и сэмпл «хруста»: иначе первое яблоко давало фриз кадра.
      SplashTask('Звук', warmUpAudio, weight: 0.5),
    ],
    builder: (context, p) => SnakeSplash(progress: p),
    child: const SnakeApp(),
  ));
}
