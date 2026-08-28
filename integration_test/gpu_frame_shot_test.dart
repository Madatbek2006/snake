import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tiny3d/render/renderer3d.dart' show ShadingMode;
import 'package:tiny3d/world/game_object.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/level.dart';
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
///   GS_LEVEL=<0..15>          уровень (по умолчанию классика)
///   GS_TAG=<имя>              суффикс имени PNG — для парных сравнений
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
///   GS_SUN=x,y,z              направление солнца. Блик виден только там, где
///                             солнце и камера стоят зеркально к поверхности —
///                             без этой ручки не отличить «формула не умеет»
///                             от «постановка света не просит»
///
/// Приложение на macOS в песочнице, поэтому PNG ложится в её temp — путь тест
/// ПЕЧАТАЕТ, забирать файл оттуда.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('gpu frame shot', (tester) async {
    const viewName = String.fromEnvironment('GS_VIEW', defaultValue: 'third');
    const levelEnv = String.fromEnvironment('GS_LEVEL');
    const tag = String.fromEnvironment('GS_TAG', defaultValue: 'gpu');
    const specMul = String.fromEnvironment('GS_SPEC', defaultValue: '1');
    const ceilEnv = String.fromEnvironment('GS_CEILING');
    const expEnv = String.fromEnvironment('GS_EXPOSURE');
    const bloomEnv = String.fromEnvironment('GS_BLOOM_THR');
    const bloomStrEnv = String.fromEnvironment('GS_BLOOM_STR');
    const shadingEnv = String.fromEnvironment('GS_SHADING');
    const shinEnv = String.fromEnvironment('GS_SHIN');
    const specAllEnv = String.fromEnvironment('GS_SPEC_ALL');
    const sunEnv = String.fromEnvironment('GS_SUN'); // "x,y,z" — куда светит

    final view = switch (viewName) {
      'top' => SnakeView.topDown,
      'first' => SnakeView.firstPerson,
      _ => SnakeView.thirdPerson,
    };

    await loadSnakeModel();
    expect(gSnakeModel, isNotNull, reason: 'GLB змейки не загрузился');

    final lvlIdx = int.tryParse(levelEnv);
    final game = SnakeGame(
        view: view,
        level: lvlIdx != null && lvlIdx >= 0 && lvlIdx < kLevels.length
            ? kLevels[lvlIdx]
            : null,
        // Сид ОБЯЗАТЕЛЕН: без него яблоко встаёт в разную клетку, и парное
        // сравнение кадров мерит расклад еды, а не правку рендера.
        randomSeed: 20250828);
    await game.onLoad();
    for (var i = 0; i < 40; i++) {
      game.update(0.016);
    }

    final r = game.renderer3d;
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
    expect(r.post.bloomStrength, double.tryParse(bloomStrEnv) ??
        game.graphics.post.bloomStrength,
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
        '  срезано=${(100 * clipped / n).toStringAsFixed(3)}%  '
        'белых=${(100 * white / n).toStringAsFixed(3)}%'
        '${kDebugMode ? '' : '  (release)'}');

    expect(math.max(w, h), greaterThan(0));
  });
}
