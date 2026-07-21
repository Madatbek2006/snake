import 'package:flutter/widgets.dart';

import 'app.dart';
import 'state/settings_store.dart';

void main() {
  runApp(const SnakeApp());
  // Загружаем сохранённые настройки В ФОНЕ — не блокируем первый кадр (иначе
  // зависший плагин мог бы оставить чёрный экран). Когда prefs готовы, значения
  // ValueNotifier обновятся и превью/игра подхватят их.
  loadSettings();
}
