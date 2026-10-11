import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/render/dynamic_resolution.dart';
import 'package:tiny3d/render/renderer3d.dart' show ShadingMode;
import 'package:tiny3d/world/game_object.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/game/time_of_day.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';

/// ============================================================================
/// СНИМОК КАДРА АППАРАТНОГО ЯРУСА
/// ============================================================================
///
/// `test/game_shot_test.dart` снимает кадр через [Renderer3D.debugFrameColor] —
/// это буфер СОФТ-растеризатора. Обычный `flutter test` живёт без GPU-контекста,
/// поэтому GPU-путь там не поднимается в принципе, и судить по тому снимку об
/// аппаратном ярусе нельзя: у него другая модель света и своя пост-обработка.
///
/// Здесь кадр рисует НАСТОЯЩЕЕ приложение на устройстве (macOS = Metal +
/// Impeller), и тест ПАДАЕТ, если рендер уехал на CPU: замер, который тихо
/// померил не тот конвейер, хуже отсутствующего.
///
/// Запуск:
/// ```
/// flutter test integration_test/gpu_frame_shot_test.dart -d macos
/// ```
/// Ключи (`--dart-define`):
///   GS_VIEW=third|top|first   ракурс камеры
///   GS_TAG=<имя>              суффикс имени PNG — для парных сравнений
///   GS_CELLS=<11|15|21|27>    сторона поля классики (своя диорама острова)
///   GS_SPEC=<множитель>       умножить specular ВСЕХ материалов перед кадром;
///                             прогон с 0 и 1 отвечает на вопрос «доходит ли
///                             блик до кадра» без масок и догадок
///   GS_CEILING=<потолок>      Lighting.ceiling — сколько света пускать выше
///                             единицы. Прогон 1.0 / 1.7 показывает, ПОЯВИЛСЯ
///                             ли спад в светах или картинка просто выцвела
///   GS_EXPOSURE=<множитель>   PostParams.exposure
///   GS_BLOOM_THR=<порог>      PostParams.bloomThreshold (в линейном свете)
///   GS_SHADING=phong|gouraud|flat  где считать свет
///   GS_SHIN=<резкость>        Material.shininess — ширина пятна блика
///   GS_FRAMES=<число>         прогнать n кадров и замерить темп (мс/кадр)
///   GS_STEPS=<число>          кадров прогрева: длиннее змейка — больше сцена
///   GS_CHURN=<число>          гонять update+кадр и следить за ростом кэша
///   GS_DUMP=<ширина>          вывести кадр в stdout как base64 (см. ниже)
///   GS_RESSCALE=<0..1>        закрепить множитель внутреннего разрешения
///                             (шкала из одной ступени). Для парного замера
///                             «сколько стоит заполнение»
///   GS_SUN=x,y,z              направление солнца. Блик виден только там, где
///                             солнце и камера стоят зеркально к поверхности —
///                             без этой ручки не отличить «формула не умеет»
///                             от «постановка света не просит»
///
/// КАК ЗАБРАТЬ КАРТИНКУ С ТЕЛЕФОНА. Никак — через файл: `flutter test` сносит
/// пакет после прогона, и `adb run-as` его уже не находит, а писать в общее
/// хранилище Android без разрешений нельзя. Поэтому кадр выводится В STDOUT
/// как base64 (`GS_DUMP=<ширина>`), уменьшенный до указанной ширины, чтобы не
/// топить лог: 711 px весят около 50 КБ вместо 350. Достаёт его
/// `tools/pull_shot.sh`.
///
/// НА ТЕЛЕФОНЕ (`-d RZCW11N3PFJ`) проверяется главное, чего macOS показать не
/// может: поднялась ли float-цель кадра на Vulkan. Откат на восьмибитный кадр
/// написан, но молчаливый, поэтому строка «[gpu-shot/конвейер]» печатается ДО
/// проверок — упавший expect иначе скроет ровно те факты, ради которых
/// прогон и затевался.
///
/// На macOS приложение в песочнице, поэтому PNG ложится в её temp — путь тест
/// ПЕЧАТАЕТ, файл забирать оттуда. На телефоне файл забрать нельзя (см. выше),
/// там работает только GS_DUMP.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('gpu frame shot', (tester) async {
    const viewName = String.fromEnvironment('GS_VIEW', defaultValue: 'third');
    const tag = String.fromEnvironment('GS_TAG', defaultValue: 'gpu');
    const specMul = String.fromEnvironment('GS_SPEC', defaultValue: '1');
    const ceilEnv = String.fromEnvironment('GS_CEILING');
    const expEnv = String.fromEnvironment('GS_EXPOSURE');
    const bloomEnv = String.fromEnvironment('GS_BLOOM_THR');
    const bloomStrEnv = String.fromEnvironment('GS_BLOOM_STR');
    const shadingEnv = String.fromEnvironment('GS_SHADING');
    const shinEnv = String.fromEnvironment('GS_SHIN');
    const specAllEnv = String.fromEnvironment('GS_SPEC_ALL');
    const resScaleEnv = String.fromEnvironment('GS_RESSCALE');
    const sunEnv = String.fromEnvironment('GS_SUN'); // "x,y,z" — куда светит
    // Ширина кадра, выводимого в stdout base64. 0 — не выводить.
    const dumpW = int.fromEnvironment('GS_DUMP');
    // Сторона поля классики (11/15/21/27) — у каждой своя диорама острова.
    const cells = int.fromEnvironment('GS_CELLS', defaultValue: 15);

    final view = switch (viewName) {
      'top' => SnakeView.topDown,
      'first' => SnakeView.firstPerson,
      _ => SnakeView.thirdPerson,
    };

    await loadSnakeModel();
    expect(gSnakeModel, isNotNull, reason: 'GLB змейки не загрузился');

    final game = SnakeGame(
        view: view,
        // Сид ОБЯЗАТЕЛЕН: без него яблоко встаёт в разную клетку, и парное
        // сравнение кадров мерит расклад еды, а не правку рендера.
        classicSize: cells,
        randomSeed: 20250828);
    await game.onLoad();
    // Кадров прогрева: змейка растёт, съедая яблоки, а с ней растёт и число
    // объектов в кадре — на длинном теле видно то, чего не видно на коротком.
    const steps = int.fromEnvironment('GS_STEPS', defaultValue: 40);
    for (var i = 0; i < steps; i++) {
      game.update(0.016);
    }

    final r = game.renderer3d;
    // Закрепляем внутреннее разрешение шкалой из ОДНОЙ ступени: регулятор при
    // этом никуда не двинется, и кадр гарантированно снят в заданном масштабе.
    if (resScaleEnv.isNotEmpty) {
      r.dynamicResolution =
          DynamicResolution(ladder: [double.parse(resScaleEnv)]);
    }
    // Свет — из рига, ровно как это делает Engine3D перед каждым кадром.
    final lg = game.lighting;
    // Ручка света: правим РИГ, а не подменяем рендерер — так кадр остаётся
    // тем же самым, отличаясь ровно одним числом. Ручки поста — ниже, после
    // прогревочного кадра.
    lg.ceiling = double.tryParse(ceilEnv) ?? lg.ceiling;
    if (sunEnv.isNotEmpty) {
      final p = sunEnv.split(',').map(double.parse).toList();
      lg.sunDirection.setValues(p[0], p[1], p[2]);
    }
    // Режим освещения — на ДВИЖКЕ: он шлёт его в рендерер каждый кадр, и
    // выставить поле рендерера напрямую было бы бесполезно (затрётся).
    game.shadingMode = switch (shadingEnv) {
      'phong' => ShadingMode.phong,
      'flat' => ShadingMode.flat,
      'gouraud' => ShadingMode.gouraud,
      _ => game.shadingMode,
    };
    r
      ..ambient = lg.ambient
      ..sunWeight = lg.sun
      ..lightCeiling = lg.ceiling
      ..setAmbientColors(lg.ambientSky, lg.ambientGround)
      ..setSunColor(lg.sunColor)
      // Тон сцены — время суток (SNAKE_CLOCK задаёт час снимка).
      ..setSceneTint(lg.sceneTint, lg.sceneSaturation, shadow: lg.sceneShadowTint)
      ..skybox = game.environment?.skybox;

    final objects = <GameObject3D>[
      ...game.scene.statics,
      ...game.scene.dynamics,
      ...game.transientObjects,
    ];

    // 16:9 — пропорции игрового окна; высоту кадра выбирает сам движок
    // (resolutionHeightGpu из GraphicsSettings), её не подменяем.
    //
    // ПЕРВЫЙ кадр — ПРОГРЕВОЧНЫЙ, и он тут обязателен. GPU поднимается лениво,
    // поэтому до первого кадра игра держит СОФТОВЫЙ набор пост-обработки (см.
    // SnakeGame._syncPostToBackend: свечение на софт-пути стоит +27% кадра).
    // Снимок без прогрева мерил бы кадр с bloomStrength = 0 — то есть совсем
    // не ту пост-обработку, что видит игрок. Один раз на этом уже обожглись.
    // shadingMode передаём ЯВНО: снимок зовёт renderFrame напрямую, минуя
    // рендер-компонент движка, а у параметра есть значение по умолчанию —
    // забыв его, попросили бы phong и молча сняли вершинный свет.
    void shoot() => r.renderFrame(16 / 9, game.camera3d, objects,
        pointLights: game.sceneLights,
        sunDirection: lg.sunDirection,
        shadingMode: game.shadingMode);
    shoot();
    game.update(0.016); // здесь пост и переключается на аппаратный набор
    // Ручки применяем ПОСЛЕ последнего update — иначе он их затрёт, и затрёт
    // МОЛЧА. Тело змейки перестраивается каждый кадр ([_buildBodyTube]) и
    // заново назначает материалы своим объектам, поэтому правка specular,
    // сделанная до update, до кадра не доживает. На этом уже обожглись:
    // «блик не появился даже при specular ×100» означало не узкое пятно, а
    // патч, которого в кадре не было.
    final mul = double.tryParse(specMul) ?? 1.0;
    final shin = double.tryParse(shinEnv);
    // GS_SPEC_ALL=1 — навесить блик на ВСЕ материалы. Отделяет «шейдер не
    // считает блик» от «материалы его не просят»: без этого разделения нулевая
    // разница в кадре читается как поломка, хотя может значить обратное.
    final specAll = specAllEnv == '1';
    var specObjs = 0;
    for (final obj in objects) {
      final m = obj.material;
      if (m.specular > 0) specObjs++;
      if (specAll) {
        obj.material = m.copyWith(specular: mul, shininess: shin ?? 16);
      } else if (m.specular > 0 && (mul != 1.0 || shin != null)) {
        obj.material =
            m.copyWith(specular: m.specular * mul, shininess: shin);
      }
    }
    r.post = r.post.copyWith(
      exposure: double.tryParse(expEnv),
      bloomThreshold: double.tryParse(bloomEnv),
      bloomStrength: double.tryParse(bloomStrEnv),
    );
    shoot();

    // ── ЧТО ЗА КОНВЕЙЕР ПОЛУЧИЛСЯ — ПЕЧАТАЕМ ДО ПРОВЕРОК ───────────────────
    // Порядок здесь принципиален, и особенно на устройстве. Если float-цель
    // или MSAA не выделились, ниже упадёт expect — а упавший тест печатает
    // только «ожидали true, получили false». Именно в этот момент и нужны
    // ФАКТЫ: какой бэкенд, какой ярус точности, сколько сэмплов. Иначе про
    // откат узнаёшь по тому, что картинка «какая-то не такая».
    // ignore: avoid_print
    print('[gpu-shot/конвейер] gpu=${r.usesGpu} '
        '${r.usesGpu ? '' : '(${r.gpuUnavailableReason}) '}'
        'кадр=${r.gpuHdrFrame ? 'линейный HDR' : '8 бит'} '
        'msaa=${r.gpuSampleCount}x '
        'свет=${r.gpuPerPixelLight ? 'попиксельный' : 'вершинный'} '
        'бандл=${r.gpuShaderBundle}\n'
        '[gpu-shot/состав] объектов=${objects.length} '
        'из них пятна-тени=${objects.where((o) => o.mesh.triangleCount <= 2).length} '
        '(${objects.where((o) => o.mesh.triangleCount <= 2).fold<int>(0, (a, o) => a + o.mesh.triangleCount)} тр.)\n'
        '[gpu-shot/кадр] дро-коллов=${r.stats.drawCalls} '
        'треугольников=${r.stats.triangles} '
        'кэш мешей=${r.stats.meshCacheEntries} записей / '
        '${(r.stats.meshCacheBytes / 1024).round()} КБ');

    // ── Рост кэша мешей (GS_CHURN=n) ───────────────────────────────────────
    // У Mesh НЕТ ревизии: ключ кэша вершинных буферов — сам объект меша.
    // Значит геометрия, пересобираемая каждый кадр, оставляет за собой новую
    // запись на кадр, и они копятся до вытеснения по возрасту (300 кадров).
    // Прежде чем сливать динамику в общий меш, надо знать, есть ли это здесь:
    // гоняем полный цикл update + кадр и смотрим, растёт ли занятость.
    // ОБЯЗАТЕЛЬНО const: int.fromEnvironment читает --dart-define только в
    // константном контексте, а в обычном молча отдаёт значение по умолчанию.
    const churn = int.fromEnvironment('GS_CHURN');
    if (churn > 0) {
      final e0 = r.stats.meshCacheEntries, b0 = r.stats.meshCacheBytes;
      for (var i = 0; i < churn; i++) {
        game.update(0.016);
        shoot();
      }
      // ignore: avoid_print
      print('[gpu-shot/кэш] за $churn кадров: записей $e0 → '
          '${r.stats.meshCacheEntries}, '
          '${(b0 / 1024).round()} → ${(r.stats.meshCacheBytes / 1024).round()} КБ');
    }

    // ── Пропускная способность (GS_FRAMES=n) ──────────────────────────────
    // Меряем ПАЧКОЙ, а не по одному кадру: renderFrame только ставит работу в
    // очередь GPU и возвращается, поэтому время одного вызова — это стоимость
    // отправки, а не рисования. На длинной пачке очередь насыщается, и
    // wall-time / n выходит на реальную пропускную способность.
    final frames = int.tryParse(
        const String.fromEnvironment('GS_FRAMES', defaultValue: '0')) ?? 0;
    if (frames > 0) {
      final sw = Stopwatch()..start();
      for (var i = 0; i < frames; i++) {
        shoot();
      }
      // Читаем кадр обратно — это синхронизация с GPU, без неё замерили бы
      // только глубину очереди.
      await r.debugFrameImage?.toByteData(format: ui.ImageByteFormat.rawRgba);
      sw.stop();
      // ignore: avoid_print
      print('[gpu-shot/темп] $frames кадров за ${sw.elapsedMilliseconds} мс = '
          '${(sw.elapsedMilliseconds / frames).toStringAsFixed(2)} мс/кадр '
          '(${(frames * 1000 / sw.elapsedMilliseconds).toStringAsFixed(0)} fps) '
          '— свет=${r.gpuPerPixelLight ? 'попиксельный' : 'вершинный'}, '
          'разрешение ×${r.stats.resolutionScale} (высота ${r.stats.gpuHeight}), '
          'отправка ${r.stats.sceneMs.toStringAsFixed(2)} мс');
    }

    // ── Кадр ОБЯЗАН быть аппаратным и настроенным КАК В ИГРЕ ───────────────
    expect(r.wantsGpu, isTrue, reason: 'игра не просила GPU-путь');
    expect(r.usesGpu, isTrue,
        reason: 'GPU-путь не поднялся: ${r.gpuUnavailableReason}');
    // Откат на восьмибитный кадр молчаливый, а картинку меняет заметно —
    // без этой проверки снимок однажды окажется не из того конвейера.
    expect(r.gpuHdrFrame, isTrue,
        reason: 'кадр не линейный HDR — float-цель не выделилась');
    // Так же молча вырождается и попиксельный свет: попросили phong, а
    // получили вершинный — и замер «блик появился» померил бы не то.
    if (shadingEnv == 'phong') {
      expect(r.gpuPerPixelLight, isTrue,
          reason: 'просили phong, но свет остался вершинным');
    }
    // Свечение классики — по часу (время суток; SNAKE_CLOCK задаёт час).
    expect(r.post.bloomStrength, double.tryParse(bloomStrEnv) ??
        DayLook.current().bloom,
        reason: 'снимок снят не с игровым набором поста — мерили бы не то, '
            'что видит игрок');

    final img = r.debugFrameImage;
    expect(img, isNotNull, reason: 'кадр не дошёл до ui.Image');
    final w = img!.width, h = img.height;

    final raw = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    expect(raw, isNotNull, reason: 'кадр не читается обратно');
    final px = raw!.buffer.asUint8List();

    // ── Замеры ─────────────────────────────────────────────────────────────
    // Что мерим и зачем: срез в светах — это ровно та болезнь, ради которой
    // делается линейный HDR-кадр, а «белизна ярчайших» показывает, может ли
    // блик уйти В БЕЛЫЙ или упирается в альбедо тела.
    // Яркость ВЕРХНЕЙ и НИЖНЕЙ трети — проба на ОРИЕНТАЦИЮ кадра. Гистограмма
    // перевёрнутый кадр не ловит в принципе: у зеркального отражения она ровно
    // та же. А движок такое уже ловил на Impeller-GLES, где начало буфера в
    // левом нижнем углу и сцена приходит вверх ногами. В этой сцене верх —
    // тёмное небо, низ — освещённый пол, поэтому отношение низ/верх заметно
    // больше единицы, и переворот виден числом, а не «на глаз».
    var topSum = 0.0, botSum = 0.0;
    var topN = 0, botN = 0;
    var clipped = 0; // пикселей, где хоть один канал уже 255
    var white = 0; // пикселей, где ВСЕ каналы >= 250 (блик ушёл в белый)
    var lumSum = 0.0, lumMax = 0.0;
    final hist = List<int>.filled(256, 0);
    for (var i = 0; i < w * h; i++) {
      final o = i * 4;
      final rr = px[o], gg = px[o + 1], bb = px[o + 2];
      if (rr == 255 || gg == 255 || bb == 255) clipped++;
      if (rr >= 250 && gg >= 250 && bb >= 250) white++;
      final lum = 0.2126 * rr + 0.7152 * gg + 0.0722 * bb;
      lumSum += lum;
      final y = i ~/ w;
      if (y < h ~/ 3) {
        topSum += lum;
        topN++;
      } else if (y >= 2 * h ~/ 3) {
        botSum += lum;
        botN++;
      }
      if (lum > lumMax) lumMax = lum;
      hist[(lum + 0.5).clamp(0, 255).toInt()]++;
    }
    final n = w * h;
    int pct(double q) {
      var acc = 0;
      for (var v = 0; v < 256; v++) {
        acc += hist[v];
        if (acc >= n * q) return v;
      }
      return 255;
    }

    final topMean = topSum / topN, botMean = botSum / botN;
    // Кадр в stdout — единственный способ забрать картинку с устройства,
    // где приложение сносят сразу после прогона. Уменьшаем: полный кадр
    // весит 350 КБ, а в base64 это почти полмегабайта лога.
    if (dumpW > 0) {
      final codec = await ui.instantiateImageCodec(
          (await img.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List(),
          targetWidth: dumpW);
      final small = (await codec.getNextFrame()).image;
      final bytes =
          (await small.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
      // ignore: avoid_print
      print('[gpu-shot/png:begin ${small.width}x${small.height}]');
      // Режем на строки: очень длинные строки теряются в буферах adb logcat.
      const chunk = 480;
      final b64 = base64Encode(bytes);
      for (var i = 0; i < b64.length; i += chunk) {
        // ignore: avoid_print
        print(b64.substring(i, math.min(i + chunk, b64.length)));
      }
      // ignore: avoid_print
      print('[gpu-shot/png:end]');
    }

    final dir = Directory.systemTemp.path;
    final out = '$dir/snake_${tag}_${w}x$h.png';
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File(out).writeAsBytesSync(png!.buffer.asUint8List());

    // ignore: avoid_print
    print('[gpu-shot] $out\n'
        '  ${w}x$h  msaa=${r.gpuSampleCount}x  '
        'кадр=${r.gpuHdrFrame ? 'линейный HDR' : '8 бит'}  '
        'свет=${r.gpuPerPixelLight ? 'попиксельный' : 'вершинный'}  '
        'bundle=${r.gpuShaderBundle}\n'
        '  spec×$mul на $specObjs объектах, shininess=${shin ?? 'как есть'}  ambient=${lg.ambient} sun=${lg.sun} '
        'ceiling=${lg.ceiling}\n'
        '  exposure=${r.post.exposure} filmic=${r.post.filmic} '
        'bloom=${r.post.bloomStrength}@${r.post.bloomThreshold}\n'
        '  яркость: сред=${(lumSum / n).toStringAsFixed(1)} '
        'p50=${pct(0.50)} p90=${pct(0.90)} p99=${pct(0.99)} '
        'макс=${lumMax.toStringAsFixed(1)}\n'
        '  верх=${topMean.toStringAsFixed(1)} низ=${botMean.toStringAsFixed(1)} '
        'низ/верх=${(botMean / topMean).toStringAsFixed(2)}'
        ' (перевёрнутый кадр дал бы < 1)\n'
        '  срезано=${(100 * clipped / n).toStringAsFixed(3)}%  '
        'белых=${(100 * white / n).toStringAsFixed(3)}%'
        '${kDebugMode ? '' : '  (release)'}');

    expect(math.max(w, h), greaterThan(0));
  });
}
