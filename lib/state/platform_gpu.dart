import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;

/// ============================================================================
/// БЭКЕНД РЕНДЕРА: не просить GPU там, где он рисует кадр вверх ногами
/// ============================================================================
///
/// Аппаратный путь движка (tiny3d) написан под конвенцию Metal/Vulkan: начало
/// кадрового буфера в левом ВЕРХНЕМ углу. У OpenGL оно в левом НИЖНЕМ, и на
/// Impeller-GLES сцена выходит зеркальной по вертикали — проверено на
/// Android-эмуляторе, где Impeller уходит на OpenGLES.
///
/// Само по себе это не отсекается: flutter_gpu на GLES ПОДНИМАЕТСЯ и об ошибке
/// не сообщает, а спросить бэкенд из Dart нельзя — в `GpuContext` только
/// форматы и выравнивания. Пробы тоже не годятся: чтение готовой текстуры
/// (`toByteData`) отдаёт ПРАВИЛЬНЫЕ байты, переворачивается уже показ, так что
/// измерить разворот изнутри Dart нечем.
///
/// Поэтому спрашиваем натив (см. MainActivity.kt). На не-Android платформах
/// вопрос не стоит: Metal на Apple, а на web GPU-пути нет вовсе.
bool gForceCpuRender = false;

const MethodChannel _channel = MethodChannel('snake/platform');

/// Выясняет бэкенд и выставляет [gForceCpuRender]. Зовётся ОДИН раз из [main]
/// и обязательно ДО первого кадра: [GraphicsSettings] выбираются в конструкторе
/// игры, поменять их потом нельзя.
Future<void> detectRenderBackend() async {
  if (kIsWeb || !Platform.isAndroid) return;
  try {
    final gles = await _channel.invokeMethod<bool>('impellerUsesGles');
    gForceCpuRender = gles ?? false;
    if (gForceCpuRender) {
      debugPrint('[snake] Impeller на OpenGLES — аппаратный путь выключен, '
          'иначе кадр зеркалит по вертикали');
    }
  } catch (e) {
    // Канала нет (старая сборка, тесты) — оставляем как было: просим GPU.
    // Ошибиться в эту сторону безопаснее: на Vulkan и Metal всё правильно.
    debugPrint('[snake] бэкенд рендера не определён ($e) — просим GPU');
  }
}
