@Tags(['bench'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/render/renderer3d.dart';

import 'frame_checks.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/game/time_of_day.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';


/// Скриншот НАСТОЯЩЕГО игрового кадра: арена, змейка из GLB, еда — с ТЕМИ ЖЕ
/// [GraphicsSettings], что в игре (ambient/sun/туман/фон), а не с голым
/// Renderer3D по умолчанию. Нужен, чтобы судить о картинке по факту, а не по
/// синтетическому бенчу.
///
/// Это СОФТ-ЯРУС: кадр снимается с [Renderer3D.debugFrameColor], буфера
/// растеризатора. Аппаратный путь в `flutter test` не поднимается вовсе (нет
/// GPU-контекста), и судить по этому снимку о нём НЕЛЬЗЯ — у ярусов разные
/// модели света. Для GPU есть integration_test/gpu_frame_shot_test.dart.
///
/// Запуск: GS_OUT=/tmp/game.png flutter test --tags bench test/game_shot_test.dart
/// ENV: GS_VIEW=third|top|first, GS_STEPS=<кадров прогрева>, GS_RES=<высота>,
///      GS_SPEC=<множитель specular>, GS_SHIN=<резкость блика>,
///      GS_SPEC_ALL=1 — навесить блик на ВСЕ материалы (проверка «жива ли
///      формула вообще»), GS_DART=1 — чистый Dart-путь вместо нативного (C).
///
/// Всё это — ручки ПАРНОГО замера: два прогона отличаются РОВНО одним входом,
/// и разница (или её отсутствие) — ответ, а не догадка по цвету пикселей.
/// Ими выяснено, что «блик не доходит до кадра» — это не сбой передачи
/// параметров в C (C и Dart совпадают байт-в-байт), а слишком узкое пятно для
/// вершинного света (см. [Material.shininess]).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('game frame shot', () async {
    final view = switch (Platform.environment['GS_VIEW'] ?? 'third') {
      'top' => SnakeView.topDown,
      'first' => SnakeView.firstPerson,
      _ => SnakeView.thirdPerson,
    };
    // В приложении модель грузится ФОНОМ (main.dart), здесь ждём её явно —
    // иначе кадр снимется с запасной процедурной трубой, а не с моделью.
    await loadSnakeModel();
    expect(gSnakeModel, isNotNull, reason: 'GLB змейки не загрузился');

    final game = SnakeGame(
        view: view,
        // Сид: снимок обязан быть повторяемым. Раскладка еды в игре случайная,
        // и без сида два прогона дают РАЗНЫЕ кадры — сравнение «до/после»
        // тогда мерит переехавшее яблоко, а не правку.
        randomSeed: 20250828);
    await game.onLoad();
    final steps = int.parse(Platform.environment['GS_STEPS'] ?? '40');
    for (var i = 0; i < steps; i++) {
      game.update(0.016);
    }

    final g = game.graphics;
    final h = int.parse(Platform.environment['GS_RES'] ?? '720');
    final w = (h * 16 / 9).round();
    final r = Renderer3D(
      resolutionHeight: h,
      filterQuality: g.filterQuality,
      ambient: g.ambient,
      sunWeight: g.sunWeight,
      backgroundTop: g.backgroundTop,
      backgroundBottom: g.backgroundBottom,
      backgroundGlow: g.backgroundGlow,
      backgroundVignette: g.backgroundVignette,
      fogStart: g.fogStart,
      fogEnd: g.fogEnd,
      fogColor: g.fogColor,
      textureFilter: g.textureFilter,
      msaa: g.msaa,
      post: g.post,
    );
    // Небо 360°: тест рисует СВОИМ Renderer3D, а окружение движок кладёт в
    // свой — переносим кубмапу вручную, иначе кадр остаётся на градиенте.
    r.skybox = game.environment?.skybox;
    // Свет из РИГА — как это делает Engine3D перед каждым кадром. Без этого
    // снимок шёл с белым ambient и белым солнцем вместо настроенных игрой, то
    // есть показывал не ту постановку света, что видит игрок.
    final lg = game.lighting;
    r
      ..ambient = lg.ambient
      ..sunWeight = lg.sun
      ..lightCeiling = lg.ceiling
      ..setAmbientColors(lg.ambientSky, lg.ambientGround)
      ..setSunColor(lg.sunColor)
      // Время суток: тон мира и туман этого часа (SNAKE_CLOCK задаёт час).
      ..setSceneTint(lg.sceneTint, lg.sceneSaturation,
          shadow: lg.sceneShadowTint)
      ..setFog(color: DayLook.current().fog);
    // Чистый Dart-путь вместо нативного — половина парного замера «C == Dart?».
    r.debugForceDartRaster = Platform.environment['GS_DART'] == '1';

    final objects = [
      ...game.scene.statics,
      ...game.scene.dynamics,
      ...game.transientObjects,
    ];
    // Множитель блика: вторая половина парного замера. Правим сам ВХОД
    // формулы, а не ищем блик масками по цвету — маска однажды уже отсекла
    // ровно то, что искали.
    final specMul = double.tryParse(Platform.environment['GS_SPEC'] ?? '') ?? 1;
    var specObjs = 0;
    // GS_SPEC_ALL=1 — навесить блик на ВСЕ материалы, а не только на те, у
    // кого он уже есть: проверка «жива ли формула вообще», без предположений
    // о том, какие объекты попали в кадр.
    final specAll = Platform.environment['GS_SPEC_ALL'] == '1';
    for (final obj in objects) {
      final m = obj.material;
      if (m.specular > 0) specObjs++;
      if (specAll) {
        obj.material = m.copyWith(specular: specMul, shininess: 8);
      } else if (m.specular > 0) {
        obj.material = m.copyWith(
          specular: m.specular * specMul,
          // GS_SHIN — ширина блика. Отдельной ручкой, потому что «блика не
          // видно» и «блик уже светит, но лобе уже вершинной сетки» — это
          // разные диагнозы, и различает их именно она.
          shininess: double.tryParse(Platform.environment['GS_SHIN'] ?? ''),
        );
      }
    }

    // Кадр БЕЗ единого объекта — тем же растеризатором, той же камерой, тем же
    // светом. Дальше он вычитается из настоящего, и остаток — ровно то, что
    // нарисовала сцена. Без этой пары снимок утверждает лишь «объекты в списке
    // есть», а на PNG может быть пусто.
    r.renderFrame(w / h, game.camera3d, const [],
        pointLights: game.sceneLights, sunDirection: lg.sunDirection);
    final background = Uint32List.fromList(r.debugFrameColor);

    r.renderFrame(w / h, game.camera3d, objects,
        pointLights: game.sceneLights, sunDirection: lg.sunDirection);

    final color = r.debugFrameColor;
    final bytes = color.buffer.asUint8List(color.offsetInBytes, w * h * 4);
    final comp = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        bytes, w, h, ui.PixelFormat.rgba8888, comp.complete);
    final png =
        await (await comp.future).toByteData(format: ui.ImageByteFormat.png);
    final out = Platform.environment['GS_OUT'] ?? '/tmp/game_shot.png';
    File(out).writeAsBytesSync(png!.buffer.asUint8List());
    // ignore: avoid_print
    print('game shot -> $out (${w}x$h, ambient=${g.ambient}, '
        'sun=${g.sunWeight}, msaa=${g.msaa.name}, '
        'растеризатор=${r.debugForceDartRaster ? 'Dart' : (r.usesNative ? 'C' : 'Dart')}, '
        'spec×$specMul на $specObjs из ${objects.length} объектов, '
        'objs=${game.transientObjects.length}+${game.scene.statics.length})');
    expect(game.transientObjects, isNotEmpty);
    // Арена занимает почти весь кадр, но порог намеренно низкий: задача не
    // описать картинку, а поймать пустоту.
    expectModelVisible(color, background, reason: 'игровой кадр');
  }, tags: ['bench']);
}
