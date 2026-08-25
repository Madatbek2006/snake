import 'package:flutter/widgets.dart';

import 'app.dart';
import 'state/audio_store.dart';
import 'state/model_store.dart';
import 'state/platform_gpu.dart';
import 'state/settings_store.dart';

Future<void> main() async {
  // Бэкенд рендера выясняем ДО первого кадра и это ЕДИНСТВЕННОЕ, чего ждём:
  // GraphicsSettings фиксируются в конструкторе игры, задним числом их не
  // поменять. Один вызов канала — доли миллисекунды.
  WidgetsFlutterBinding.ensureInitialized();
  await detectRenderBackend();
  runApp(const SnakeApp());
  // Загружаем сохранённые настройки В ФОНЕ — не блокируем первый кадр (иначе
  // зависший плагин мог бы оставить чёрный экран). Когда prefs готовы, значения
  // ValueNotifier обновятся и превью/игра подхватят их.
  loadSettings();
  // Модель робо-змеи (голова/сегмент/хвост из Blender) — грузим в фоне. Пока
  // не готова, игра рисует запасную процедурную трубу.
  loadSnakeModel();
  // Создаём и ПРОГРЕВАЕМ аудио-плеер сразу на старте приложения (в фоне): к
  // моменту первой партии плеер и сэмпл «хруста» уже готовы, поэтому первое
  // поедание яблока не даёт фриза кадра. Плеер общий и живёт всё время работы.
  warmUpAudio();
}
