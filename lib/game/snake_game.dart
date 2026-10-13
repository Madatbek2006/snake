import 'dart:math' as math;
import 'dart:typed_data' show Float32List, Uint32List;
import 'dart:ui' show Color, FilterQuality, Offset;

import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, visibleForTesting;
import 'package:flutter/painting.dart' show HSVColor;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, KeyEvent, KeyDownEvent;
import 'package:flutter/widgets.dart' show KeyEventResult;
import 'package:tiny3d/audio/audio3d.dart';
import 'package:tiny3d/audio/haptics.dart' show HapticKind;
import 'package:tiny3d/build/material.dart';
import 'package:tiny3d/build/object3d.dart';
import 'package:tiny3d/build/scene_builder.dart';
import 'package:tiny3d/camera3d.dart';
import 'package:tiny3d/engine3d.dart';
import 'package:tiny3d/math/transform3d.dart';
import 'package:tiny3d/render/blob_shadow.dart';
import 'package:tiny3d/render/cpu_texture.dart';
import 'package:tiny3d/render/glb_loader.dart';
import 'package:tiny3d/render/mesh.dart';
import 'package:tiny3d/render/post_process.dart';
import 'package:tiny3d/render/renderer3d.dart' show ShadingMode;
import 'package:tiny3d/settings/graphics_settings.dart';
import 'package:tiny3d/systems/particles3d.dart';
import 'package:tiny3d/world/game_object.dart';
import 'package:vector_math/vector_math_64.dart';

import '../models/cell.dart';
import '../models/controls.dart';
import '../models/level.dart';
import '../models/snake_skin.dart';
import '../models/snake_view.dart';
import '../state/audio_store.dart';
import '../state/classic_island_store.dart';
import '../state/sky_store.dart';
import '../state/model_store.dart';
import 'arena_builder.dart';
import 'night_magic.dart';
import 'season.dart';
import 'season_weather.dart';
import 'snake_geometry.dart';
import 'time_of_day.dart';
import 'wall_contact.dart';

/// ============================================================================
/// SNAKE 3D — классическая «змейка», построенная поверх движка tiny3d
/// ============================================================================
///
/// Змейка ползёт по клеткам арены (размер и ФОРМА поля — у уровня свои:
/// прямоугольники, Г-образные, кресты…), ест яблоки и растёт.
/// Проигрыш — удар в стену (край сетки) или в собственное тело.
///
/// Три камеры (клавиша **V**, см. [SnakeView]): 3-е лицо — позади и выше
/// головы; вся карта сверху — неподвижно над полем; сверху (2.5D) — над
/// головой, по ходу.
///
/// Управление пальцем — на выбор игрока ([ControlScheme]); клавиатура: на
/// карте стрелки и WASD — стороны поля, в остальных видах ←/A и →/D — руль.
///
/// Движение — дискретное по клеткам с шагом [_stepInterval], но визуально
/// каждый сегмент ПЛАВНО скользит из прошлой клетки в текущую (интерполяция по
/// `t`), поэтому змейка не «телепортируется», а ползёт.
/// Стороны поля для клавиш в виде «карта»: север (−Z) — вверх экрана.
final Map<LogicalKeyboardKey, Cell> _kKeyDirs = {
  LogicalKeyboardKey.arrowUp: const Cell(0, -1),
  LogicalKeyboardKey.keyW: const Cell(0, -1),
  LogicalKeyboardKey.arrowDown: const Cell(0, 1),
  LogicalKeyboardKey.keyS: const Cell(0, 1),
  LogicalKeyboardKey.arrowLeft: const Cell(-1, 0),
  LogicalKeyboardKey.keyA: const Cell(-1, 0),
  LogicalKeyboardKey.arrowRight: const Cell(1, 0),
  LogicalKeyboardKey.keyD: const Cell(1, 0),
};

/// Обо что ударилась змейка.
enum CrashKind {
  /// Край поля: кусты, валуны, брёвна кромки (у уровней — стены).
  wall,

  /// Камень или дерево уровня.
  obstacle,

  /// Собственное тело.
  self,
}

class SnakeGame extends Engine3D {
  SnakeGame({
    SnakeSkin? skin,
    SnakeView view = SnakeView.thirdPerson,
    this.level,
    this.demo = false,
    SnakeView demoView = SnakeView.topDown,
    this.demoArena = false,
    this.classicSize = 15,
    this.waitForStart = false,
    int initialBest = 0,
    int? randomSeed,
  })  : skin = skin ?? kSnakeSkins.first,
        best = ValueNotifier<int>(initialBest),
        _roundBest = initialBest,
        _initialView = view,
        _demoView = demoView,
        _rnd = math.Random(randomSeed),
        super(graphics: _graphicsFor(level, demo, demoArena));

  /// Выбранная в настройках расцветка змейки. Не final: превью и настройки
  /// меняют её на лету через [setSkin].
  SnakeSkin skin;

  /// Уровень режима «Уровни» (ландшафт/препятствия/цель). null — классика.
  final SnakeLevel? level;

  /// Сторона квадратного поля в классике (в уровнях размер берётся у уровня).
  /// Значение приходит из настроек; превью и демо оставляют 15 — их позы и
  /// маршрут-петля рассчитаны на эту сетку.
  final int classicSize;

  /// Начальный вид камеры (из настроек).
  final SnakeView _initialView;

  /// Демо-режим для превью (меню/настройки): змейка САМА бесконечно ползёт по
  /// маршруту-петле, рендерится ЖИВЫМ Engine3DView тем же конвейером, что и игра,
  /// — поэтому в превью и в партии модель выглядит идентично.
  final bool demo;

  /// Ракурс камеры демо-превью (для карточек «Вид камеры»).
  final SnakeView _demoView;

  /// Строить ли арену в демо: false — ТОЛЬКО змейка на чистом фоне (меню/цвет),
  /// true — с полем/стенами (карточки видов камеры показывают ракурс сцены).
  final bool demoArena;

  /// Отложенная смена расцветки (если пришла до готовности движка).
  SnakeSkin? _pendingSkin;

  /// Клетки-препятствия уровня (ключ = [_key]): след каждого препятствия
  /// развёрнут в отдельные клетки. У арок смертельны ТОЛЬКО опоры (крайние
  /// клетки пролёта) — под перекладиной можно проползать. Пусто в классике.
  late final Set<int> _obstacles = {
    for (final o in level?.obstacles ?? const <LevelObstacle>[])
      if (o.kind == ObstacleKind.arch) ...{
        _key(o.x, o.z),
        _key(o.x + o.w - 1, o.z + o.d - 1),
      } else
        for (var dx = 0; dx < o.w; dx++)
          for (var dz = 0; dz < o.d; dz++)
            _key(o.x + dx, o.z + dz),
  };

  /// ИГРОВЫЕ клетки поля. Форма задаётся «комнатами» уровня (объединение
  /// прямоугольников — Г-образные поля, кресты, коридоры…); пустой список
  /// комнат (и классика) — весь прямоугольник сетки. Выход за форму = смерть.
  late final Set<int> _playable = () {
    final rooms = level?.rooms ?? const <(int, int, int, int)>[];
    if (rooms.isEmpty) {
      return {
        for (var x = 0; x < _gw; x++)
          for (var z = 0; z < _gh; z++) _key(x, z),
      };
    }
    final s = <int>{};
    for (final r in rooms) {
      for (var x = r.$1; x < r.$1 + r.$3; x++) {
        for (var z = r.$2; z < r.$2 + r.$4; z++) {
          s.add(_key(x, z));
        }
      }
    }
    return s;
  }();

  static GraphicsSettings _snakeGraphics(SnakeLevel? level) => GraphicsSettings(
        // 720p вместо 600: кадр растягивается на экран, и при 600 грани модели
        // рассыпались в лесенку. Выше не идём НАМЕРЕННО — там, где GPU нет
        // (web, старые устройства), движок молча откатывается на софт-
        // растеризатор, а тот по бенчу [perf_bench_test] даёт 12.8 мс на 720p
        // (потолок 78 fps) против 20+ мс на 900p, то есть ниже 60.
        resolutionHeight: 720,
        // Аппаратный путь рисует В РАЗЫ дешевле — ему отдаём высоту сильно выше
        // софтовой: прежде кадр 720p растягивался на экран ~3.6× по стороне, и
        // модель рассыпалась «пикселями» независимо от её сетки.
        //
        // 1600 снова можно: постоянные рендер-цели похудели вдвое. Раньше
        // движок держал цели глубинных эффектов даже с выключенными контуром
        // и впадинами и вёл кольцо из трёх цветовых целей там, где наружу
        // уходит текстура поста, — вместе 11 из 20.7 МБ впустую. После правок
        // 1600p стоит те же ~20.7 МБ, что раньше стоили 1100p, то есть вдвое
        // больше пикселей достались по памяти бесплатно.
        //
        // Это прямо про «пиксельно»: на экране 1080×2400 кадр высотой 1100 —
        // это 495×1100 и растяжение в 2.18 раза по стороне, почти пять
        // экранных пикселей на каждый отрисованный. На 1600 растяжение 1.5.
        resolutionHeightGpu: 1600,
        // Сглаживание: у GPU-пути есть честный 4× MSAA, и он молча отключается
        // там, где железо не тянет (софт-путь его просто игнорирует — лишней
        // цены нет). Лесенка на гранях low-poly — главное, что выдавало
        // «дешёвую» картинку.
        //
        // Промежуточной ступени нет: [MsaaMode] знает только off и x4, потому
        // что flutter_gpu принимает лишь sampleCount 1 или 4. Оставляем x4 —
        // на tile-архитектуре (Metal/Impeller) фрагментный шейдер всё равно
        // считается раз на пиксель, а multisample-цель живёт в тайловой памяти
        // и наружу уходит только resolve. Экономию берём высотой кадра.
        msaa: MsaaMode.x4,
        shadingMode: ShadingMode.gouraud,
        // low, а не high: под Impeller это ОДНО И ТО ЖЕ. В skia_conversions
        // обе степени кладутся в один case с линейной фильтрацией, а у
        // текстуры из asImage() всего один мип — кубического ресэмплера в
        // Impeller нет вовсе. high здесь только создавал впечатление, что
        // резкость уже выкручена. (В пресетах движка high оставлен: на web
        // рисует Skia, и там бикубик настоящий.)
        filterQuality: FilterQuality.low,
        fovY: 70 * math.pi / 180,
        near: 0.1,
        // Дальняя плоскость обязана вмещать рельеф ЦЕЛИКОМ. Он квадратный,
        // ±120 по осям (build_landscape.py, SPAN), то есть 170 юнитов до
        // угла. При far 140/150 углы горного кольца отсекались, и в дырах
        // просвечивало небо — горы выглядели дырявыми.
        far: 190,
        // Свет клампится в 1.0, поэтому ambient + sunWeight > 1 выжигало ВСЕ
        // смотрящие вверх грани в один плоский тон (было 0.55+0.6=1.15) —
        // огранка модели пропадала. Сумма ровно 1.0: макушка выходит в полный
        // альбедо, борта живут на ambient.
        //
        // Числа подобраны по логотипу: там верхняя грань G≈175, борт G≈90,
        // то есть контраст ≈1.9×. Значит борт должен получать примерно
        // половину света макушки — это и даёт ambient 0.42 при sunWeight 0.58.
        // Сумма ambient + sunWeight НАМЕРЕННО меньше единицы: кадр не HDR,
        // свет умножается прямо в sRGB-байт и срезается при записи. Если
        // диффуз уже упирается в 1.0, блику некуда лечь — он и был невидим.
        // 0.24 + 0.56 = 0.80 оставляют ему пятую часть диапазона, а тени по
        // замеру референса как раз около 0.24.
        // Косое солнце даёт макушке N·L = 0.70 вместо прежних 0.94, поэтому
        // вес поднят: иначе вся сцена просто потемнела бы. Сумма по-прежнему
        // меньше единицы — под блик нужен запас (см. ниже про потолок).
        //
        // МУЛЬТЯШНЫЙ ДЕНЬ (2026-10-07). Остров классики запечён и рисуется
        // без света движка, ярко; змейку и еду освещает движок, и при 0.26 с
        // голубым фоном макушка набирала ~0.65 своего цвета — на сочном
        // острове змейка выглядела пыльной. Блика почти нет
        // (snake_tuning.json), запас под него больше не нужен: фон сильнее и
        // светлее, макушка выходит к ~0.85.
        ambient: 0.45,
        sunWeight: 0.62,
        // ЦВЕТ фона: сверху холодный отсвет неба, снизу тёплый от земли. На
        // референсе (assets/logo.jpg) тени не просто темнее света — они ХОЛОДНЕЕ
        // (hue 156 против 151 в свету). Со скалярным серым фоном этой разницы
        // не получить в принципе.
        ambientSky: Color(0xFFDCEBFF),
        ambientGround: Color(0xFFC2C79A),
        sunColor: Color(0xFFFFF6E2),
        // Потолок оставляем 1.0. Поднимать его без float-буфера кадра
        // БЕСПОЛЕЗНО: растеризатор пишет свет в sRGB-байт, и всё, что ярче
        // единицы, срезается ДО плёночной кривой — проверено, картинка просто
        // выцветает раньше. Запас под блик даёт сумма ambient+sun < 1 выше.
        // Солнце ПОД УГЛОМ (~44° над горизонтом), а не отвесное. Отвесное
        // светило одинаково на обе стенки паза между бусинами: сверху шов
        // пропадал, и цепочка снова читалась слипшейся. С косым светом одна
        // стенка насечки освещена, вторая уходит в тень — при «к солнцу»
        // (0.35, 0.70, 0.62) стенка с нормалью в +Z получает 0.92, встречная
        // ноль. Именно это рисует границу между звеньями сверху.
        sunDirection: Vector3(-0.35, -0.70, -0.62),
        // ТЕНИ ОТ СОЛНЦА — настоящие (на видеокарте). Раньше были выключены:
        // карта теней накрывала габариты ВСЕЙ геометрии (рельеф ±120) и
        // бусина тела выходила в 3.6 текселя — тень моргала и рвалась. Теперь
        // область карты строится от камеры (движок, shadowViewBounds), остров
        // в карту не пишет (castShadow: false) и принимает тень поверх
        // запечённого света (Material.bakedShadow). 40 юнитов от камеры
        // накрывают поле любого размера, 2048² дают бусине ~35 текселей.
        // Без видеокарты карты теней нет — там остаются пятна ([_putShadow]).
        sunShadows: true,
        shadowStrength: 0.5,
        shadowDistance: 40,
        shadowMapSize: 2048,
        // Запас против самозатенения — втрое меньше обычного: остров в карту
        // не пишет, рябить на нём нечему, а с полным запасом тень на низком
        // солнце отрывалась от змейки светлой полосой.
        shadowBias: 0.35,
        shadowCascades: 2,
        // Пост-обработка кадра: плёночная кривая даёт спад в светах вместо
        // жёсткого среза, свечение — ореолы вокруг неоновых кантов арены и
        // яблока. Ровно то, чем офлайн-рендер логотипа отличался от игры.
        //
        // БЕЗ контура и впадин (outline/cavity). Они разделяли одинаковые
        // бусины тела, но их цена — не проход по кадру, а [PostParams.needsDepth]:
        // движок гонит ПОЛНЫЙ префасс глубины, то есть рисует всю непрозрачную
        // геометрию второй раз за кадр в полном разрешении. Вместе с картой
        // теней сцена рисовалась трижды. Бусины теперь разделяет зазор между
        // звеньями (ov 0.96 / segPitch 0.98) и боковое затенение от солнца.
        post: const PostParams(
          filmic: true,
          exposure: 1.0,
          bloomStrength: 0.55,
          // Порог выше (0.8, было 0.62): при низком пороге свечение
          // подхватывало всю освещённую макушку тела и размывало ту самую
          // границу между звеньями, ради которой всё и делается.
          //
          // ВНИМАНИЕ: с переходом кадра в линейный свет порог сменил ЕДИНИЦЫ —
          // теперь это доля от «белой поверхности под полным освещением», а не
          // от белого пикселя (см. [PostParams.bloomThreshold]). При потолке
          // света 1.0 кадр до 0.8 просто не дотягивается, и свечение сейчас не
          // выбирает НИЧЕГО: замерено — кадр с порогом 0.8 байт-в-байт равен
          // кадру со свечением, выключенным вовсе.
          //
          // Это не регресс: до линейного кадра свечение при том же пороге
          // трогало 0.157% пикселей со средней разницей 0.005 из 255, то есть
          // его тоже не было.
          //
          // ЧТО НУЖНО, ЧТОБЫ ЗАРАБОТАЛО — замерено, а не прикинуто. Свет должен
          // получить запас над единицей, и приходит он от ЛАМП арены, а не от
          // солнца: ambient 0.26 + sun 0.62 = 0.88, выше единицы сами по себе
          // они не поднимаются. С `Lighting.ceiling = 1.8` и порогом:
          //
          //   порог 1.00 → кадр почти не отличается от кадра без свечения;
          //   порог 0.70 → 2.9% пикселей, ореол на неоновых кантах;
          //   порог 0.45 → 3.4% пикселей, ореол ярче, но лезет на освещённую
          //                макушку тела и мягчит границы звеньев — ровно то,
          //                от чего ушли, подняв порог с 0.62 до 0.8.
          //
          // Потолок выше 1.8 бесполезен: кадр с 2.6 совпал с кадром 1.8, свет
          // нигде выше не поднимается. Ручки для повторения — GS_CEILING и
          // GS_BLOOM_THR в integration_test/gpu_frame_shot_test.dart.
          bloomThreshold: 0.8,
        ),
        // АППАРАТНЫЙ рендер (flutter_gpu/Impeller): свет и туман в шейдерах,
        // глубина и фильтрация — железо. Требует флагов манифеста (Info.plist /
        // AndroidManifest — включены в этом проекте). Где GPU недоступен
        // (web, сбой подъёма) — тихий откат на CPU-растеризатор (wasm/FFI).
        //
        // ВКЛЮЧАЯ Impeller на OpenGL (слабые телефоны без Vulkan 1.1 и
        // эмуляторы). Раньше там рисовал процессор: кадр выходил зеркальным по
        // вертикали. Теперь движок сам меряет разворот кадра на первом кадре
        // (Renderer3D.gpuFrameFlipped) и учитывает его. Замер на эмуляторе
        // (OpenGL): 19 к/с процессором → 60 к/с видеокартой, кадр не
        // перевёрнут, вспышек нет (7 с записи, яркость ровная).
        renderBackend: RenderBackend.gpu,
        textureFilter: TextureFilter.bilinear,
        backgroundTop: level?.bgTop ?? const Color(0xFF2F8FF0),
        backgroundBottom: level?.bgBottom ?? const Color(0xFFCDEBFF),
        backgroundGlow: 0.35,
        backgroundVignette: 0.35,
        // Туман настроен ПОД ПРОФИЛЬ Blender-рельефа, а не наугад. Рельеф
        // плоский первые 60 юнитов (максимум 3 юнита ряби), а горный пояс
        // поднимается на 60..80 (до 16 юнитов). При прежних 34..90 туман на
        // этом поясе стоял уже 64%, а дальше 100% — горы тонули в белёсой
        // стене, и весь средний план читался как пустота.
        //
        // 50..110: рябь ближнего плана уходит в дымку не раньше 50, горный
        // пояс виден при 17..50% тумана, а край рельефа (120 по осям) сидит
        // в сплошном тумане и не выдаёт себя обрывом.
        fogStart: 50,
        fogEnd: 110,
        // Классика — день над облаками: туман сшит со светлым горизонтом неба.
        fogColor: level?.fog ?? const Color(0xFFCDEBFF),
        rasterThreads: 0,
      );

  /// Пост-обработка для СОФТ-растеризатора: только экспозиция и плёночная
  /// кривая, без свечения.
  ///
  /// Свечение на GPU — три полноэкранных прохода, два из них по половинной
  /// стороне, то есть почти даром. На софт-пути это отдельный проход по кадру:
  /// замерено +7.2 мс на 720p при 26.6 мс на всю сцену, то есть +27%. Кривая
  /// же стоит около миллисекунды и держит ту же картинку по тону.
  static const PostParams _softPost = PostParams(filmic: true, exposure: 1.12);

  /// Графика с учётом демо: «только змейка» (demo без арены) — ПРОЗРАЧНЫЙ фон
  /// (модель парит прямо на виджете, без карты и без прямоугольника) на
  /// софт-конвейере (там прозрачная очистка кадра гарантирована).
  static GraphicsSettings _graphicsFor(
      SnakeLevel? level, bool demo, bool arena) {
    final g = _snakeGraphics(level);
    if (demo && !arena) {
      return g.copyWith(
        transparentBackground: true,
        renderBackend: RenderBackend.cpu,
        // Витрина-превью — маленький виджет (~160px). Рендерить его в 900p
        // (как игру) — впустую: понижаем до 360p (в разы меньше пикселей на
        // софт-конвейере), на мелком виджете разница не видна. MSAA у софт-
        // растеризатора нет вовсе — снимаем, чтобы не вводить в заблуждение.
        resolutionHeight: 360,
        msaa: MsaaMode.off,
        // Бэкенд здесь ЗАДАН софтовым, поэтому свечение снимаем сразу, не
        // дожидаясь [_syncPostToBackend].
        post: _softPost,
        backgroundGlow: 0,
        backgroundVignette: 0,
        fogStart: 0,
        fogEnd: 0,
      );
    }
    return g;
  }

  /// Подгоняет пост-обработку под ФАКТИЧЕСКИЙ бэкенд прошлого кадра.
  ///
  /// В игре бэкенд не выбирается настройками: [RenderBackend.gpu] — это только
  /// просьба, и на web / старом железе / при неподошедшем шейдер-бандле движок
  /// молча остаётся на софт-растеризаторе. Узнать об этом заранее нельзя (GPU
  /// поднимается лениво, на первом кадре), поэтому смотрим на факт —
  /// `stats.gpuActive` — и снимаем свечение, если кадр рисовал CPU.
  ///
  /// [Renderer3D.post] мутабельно ровно для таких подстроек. Первый кадр
  /// пройдёт с софт-набором (GPU ещё не доказал себя) — на глаз это не ловится.
  void _syncPostToBackend() {
    if (!loaded) return;
    final gpu = renderer3d.stats.gpuActive;
    var want = gpu ? graphics.post : _softPost;
    // Свечение — по часу: ночью сильнее (светлячки и огни в ореолах).
    final look = _look;
    if (gpu && look != null && _timed) {
      want = want.copyWith(bloomStrength: look.bloom);
    }
    if (renderer3d.post != want) renderer3d.post = want;
  }

  // ── Параметры сетки/арены ──────────────────────────────────────────────────
  /// Размер сетки: у уровня свой (карты разных размеров и форм), в классике и
  /// превью — 15×15.
  late final int _gw = level?.gridW ?? classicSize;
  late final int _gh = level?.gridH ?? classicSize;

  /// Уникальный ключ клетки (x, z) для множеств.
  int _key(int x, int z) => x * _gh + z;

  /// Мировой размер одной клетки.
  static const double _cell = 1.5;

  /// Высота, на которой «плавает» центр сегмента над полом.
  static const double _snakeY = 0.55;

  // ── Волна «глотка» (при съедании яблока) ────────────────────────────────────
  /// За сколько секунд вздутие пробегает всё тело (голова → хвост).
  static const double _waveTravel = 0.62;

  /// Пик раздувания тела на волне (доля от радиуса).
  static const double _waveAmp = 0.5;

  /// Ширина волны в долях длины тела (сигма гауссианы).
  static const double _waveWidth = 0.085;

  // ── Состояние игры (для интерфейса) ─────────────────────────────────────────
  final ValueNotifier<int> score = ValueNotifier<int>(0);
  final ValueNotifier<bool> gameOver = ValueNotifier<bool>(false);
  /// Пауза как слушаемое значение (для интерфейса). Флаг движка
  /// [Engine3D.paused] переопределён на него же — состояние одно на двоих,
  /// поэтому на паузе замирает и игровое время движка ([effectiveTimeScale]).
  final ValueNotifier<bool> pausedListenable = ValueNotifier<bool>(false);

  @override
  bool get paused => pausedListenable.value;

  @override
  set paused(bool value) {
    // Снятие паузы в партии — не сразу ход, а снова «коснись — поехали»:
    // паузу ставят в опасный миг, и змейка, тронувшаяся сразу, врезалась
    // прежде, чем игрок вернул палец (поймано на эмуляторе).
    if (!value && pausedListenable.value && waitForStart && !gameOver.value) {
      waiting.value = true;
    }
    pausedListenable.value = value;
  }

  /// Победа: заполнено всё поле (змейка занимает все клетки).
  final ValueNotifier<bool> won = ValueNotifier<bool>(false);

  /// Внешняя заморозка (обучалка при первом запуске): змейка стоит, но без
  /// бейджа «ПАУЗА». Пока true — управление и шаг не работают.
  bool hold = false;

  /// Партия начинается не сама, а с первого касания или клавиши ([start]).
  ///
  /// Проверка «как человек»: змейка трогалась сразу, как загрузилось поле, и
  /// на большом поле, видном сверху, врезалась в стену за три секунды —
  /// прежде чем игрок успевал её найти глазами. Игра включает это для
  /// партии; демо, проверки и съёмка роликов едут сразу.
  final bool waitForStart;

  /// Ждём первого касания (см. [waitForStart]).
  final ValueNotifier<bool> waiting = ValueNotifier<bool>(false);

  /// Поехали: первое касание или клавиша.
  void start() => waiting.value = false;

  /// Игра «заморожена» (не шагает, кадр статичен): проигрыш, победа, пауза
  /// или внешняя заморозка ([hold]).
  bool get _frozen =>
      gameOver.value || won.value || paused || hold || waiting.value;

  /// Текущий режим камеры. Начальное значение — из настроек ([_initialView]);
  /// клавиша V меняет его вживую в партии.
  late final ValueNotifier<SnakeView> view =
      ValueNotifier<SnakeView>(_initialView);

  bool get _isMap => view.value == SnakeView.map;

  /// Рекорд: начальный — сохранённый (`initialBest`), дальше растёт со
  /// счётом.
  final ValueNotifier<int> best;

  /// Рекорд на начало партии: побит ли он — решает [newRecord].
  int _roundBest;

  /// Партия побила рекорд, бывший до её начала.
  bool get newRecord => score.value > _roundBest;

  /// Рекорд, бывший до начала партии.
  int get roundBest => _roundBest;

  /// Удар: обо что — в миг, когда нос КОСНУЛСЯ препятствия (позже
  /// [gameOver]: голова сперва доезжает). null — удара не было.
  final ValueNotifier<CrashKind?> crash = ValueNotifier<CrashKind?>(null);

  // ── Змейка ──────────────────────────────────────────────────────────────────
  /// Клетки тела, index 0 — голова. Хранит целочисленные координаты сетки.
  final List<Cell> _body = [];

  /// Снимок тела ДО последнего шага — для плавной интерполяции сегментов.
  List<Cell> _prevBody = [];

  /// Текущее направление движения (единичный шаг по сетке).
  Cell _dir = const Cell(0, -1);

  /// Направление, которое применится на СЛЕДУЮЩЕМ шаге (буфер поворота).
  Cell _nextDir = const Cell(0, -1);

  /// Второй поворот в очереди (только у направлений с экрана, [steer]):
  /// «вправо и сразу вниз» за один шаг — оба выполнятся по очереди, а не
  /// второй потеряется.
  Cell? _queued;

  /// Клетка яблока.
  Cell _apple = const Cell(0, 0);

  // ── Крючки для тестов ПРАВИЛ ────────────────────────────────────────────────
  //
  // Правила игры — смерть о стену, о препятствие и о себя, рост, разгон,
  // победа — жили без единого теста: снимки кадра показывают, как игра
  // ВЫГЛЯДИТ, но не как она СУДИТ. А судит она по состоянию, которое всё
  // приватное, и снаружи его не разложить.
  //
  // Эти члены НИЧЕГО НЕ МЕНЯЮТ В ИГРЕ: только показывают состояние и дают
  // выполнить ровно один шаг, минуя накопление времени. Без них проверка
  // правил свелась бы к «погоняем и посмотрим», где нужную ситуацию не
  // построить.

  /// Тело змейки: index 0 — голова.
  @visibleForTesting
  List<Cell> get bodyForTest => List.unmodifiable(_body);

  /// Клетка яблока.
  @visibleForTesting
  Cell get appleForTest => _apple;

  /// Текущее направление шага.
  @visibleForTesting
  Cell get dirForTest => _dir;

  /// Направление, которое примет следующий шаг.
  @visibleForTesting
  Cell get nextDirForTest => _nextDir;

  /// Размер поля (ширина, высота) в клетках.
  @visibleForTesting
  (int, int) get gridForTest => (_gw, _gh);

  /// Форма поля так, как её видит ИГРА — чтобы проверять по ней постройку
  /// сцены, а не по второй копии тех же правил в тесте.
  @visibleForTesting
  ArenaGeometry get geoForTest => _geo;

  /// Проходима ли клетка: внутри поля, в его форме и без препятствия.
  @visibleForTesting
  bool passableForTest(int x, int z) =>
      x >= 0 &&
      x < _gw &&
      z >= 0 &&
      z < _gh &&
      _playable.contains(_key(x, z)) &&
      !_obstacles.contains(_key(x, z));

  /// Разложить змейку и яблоко для проверки конкретного правила.
  @visibleForTesting
  void setupForTest({required List<Cell> body, Cell? apple, Cell? dir}) {
    _body
      ..clear()
      ..addAll(body);
    _prevBody = List.of(body);
    if (apple != null) _apple = apple;
    if (dir != null) {
      _dir = dir;
      _nextDir = dir;
      // Камера — сразу по курсу разложенной змейки, без доворота.
      _dispYaw = _yawForDir(dir);
    }
    _queued = null;
    _camInit = false;
  }

  /// Выполнить РОВНО ОДИН шаг игры (минуя накопление времени кадрами).
  @visibleForTesting
  void stepForTest() => _step();

  /// Текущий интервал шага в секундах — им задаётся ТЕМП игры, и он единственный
  /// растёт по мере съедания. Без этого крючка разгон нельзя было проверить
  /// вовсе: мутационный прогон отключал разгон целиком, и все 82 теста
  /// оставались зелёными.
  @visibleForTesting
  double get stepIntervalForTest => _stepInterval;

  /// Активные «волны глотка»: позиция вдоль тела (0 = голова … 1 = хвост).
  /// Появляются при съедании яблока и бегут к хвосту, раздувая тело.
  final List<double> _waves = [];

  // ── Тайминг шага ────────────────────────────────────────────────────────────
  double _stepAcc = 0;
  double _stepInterval = 0.20;

  /// Прогресс текущего шага в [0..1] (для плавной отрисовки).
  double get _stepT =>
      _stepInterval <= 0 ? 1 : (_stepAcc / _stepInterval).clamp(0.0, 1.0);

  /// Раскладка еды. По умолчанию БЕЗ СИДА — она разная в каждой партии (с
  /// фиксированным сидом маршрут заучивался наизусть).
  ///
  /// Сид задаётся только СНИМКАМ КАДРА: без него два прогона ставят яблоко в
  /// разные клетки, и парное сравнение картинок сравнивает не правку, а два
  /// разных расклада. Один раз на этом уже обожглись — кадр «после» отличался
  /// от «до» на 57% пикселей, и половина разницы была переехавшим яблоком.
  final math.Random _rnd;

  // ── Визуальная модель змейки ────────────────────────────────────────────────
  /// Тело — ЕДИНАЯ «труба», намотанная вдоль позвоночника каждый кадр: кольца
  /// приплюснутого сечения (брюхом на полу) с профилем радиуса [bodyRadius].
  /// Раньше тело собиралось из ~130 перекрывающихся сфер — труба даёт тот же
  /// вид, но в ~10× меньше треугольников, без overdraw и двумя объектами вместо
  /// сотни (замер ~1.8×). Полосы окраса — два подмеша (светлый/тёмный), поэтому
  /// объекта два; меш каждого перестраивается в [_buildBodyTube] (паттерн
  /// «новый Mesh каждый кадр» — как скелетная анимация, байт-кэп кэша это держит).
  // Не final: превью скинов меняет расцветку на лету через [setSkin].
  late Material _bodyMat; // светлый тон (чётные полосы)
  late Material _bodyMat2; // тёмный тон (нечётные) — «кольчатый» вид
  late final GameObject3D _tubeLo; // светлые полосы (материал _bodyMat)
  late final GameObject3D _tubeHi; // тёмные полосы (материал _bodyMat2)
  final Vector2 _zeroUv = Vector2.zero(); // общий UV (тело — сплошной цвет)

  // ── Робо-змея из Blender (если [gSnakeModel] загружена) ───────────────────────
  // Кэш материалов частей GLB, ПЕРЕКРАШЕННЫХ под расцветку ([skin]). Сбрасывается
  // в [setSkin] — иначе смена цвета в настройках не доезжала бы до модели.
  List<Material>? _segMats, _headMats, _tailMats;
  List<Material>? _neck1Mats, _neck2Mats, _tail1Mats;

  // Все детали красятся ОДНИМ тоном ([SnakeSkin.bodyLight]) — змейка
  // однотонная. Тёмный тон и тон головы из расцветки остаются только у
  // запасной процедурной змейки ([kUseRobotModel] == false).
  // Пул объектов — переиспользуем каждый кадр (как сегменты тела раньше).
  final List<GameObject3D> _robotPool = [];
  int _robotUsed = 0;

  /// Пул мягких теней-пятен под звеньями. Штатный [Engine3D.shadows] здесь не
  /// годится: он привязывает тень к ПОСТОЯННОМУ объекту, а звенья берутся из
  /// пула и их число меняется с длиной змейки — снятая тень зависла бы на
  /// старом месте. Поэтому ведём свой пул и ставим тени вручную.
  final List<BlobShadow> _shadowPool = [];
  int _shadowUsed = 0;

  /// Сколько пятен-теней в последнем кадре.
  @visibleForTesting
  int get blobShadowsForTest => _shadowUsed;

  /// Поставить тень радиуса [r] под точку [pos] и добавить её в кадр.
  /// Пятно печётся с радиусом 1, нужный размер даём масштабом — иначе на
  /// каждый радиус пришлось бы держать свой пул.
  void _putShadow(Vector3 pos, double r, List<GameObject3D> out) {
    final BlobShadow sh;
    if (_shadowUsed < _shadowPool.length) {
      sh = _shadowPool[_shadowUsed];
    } else {
      // hardness выше стандартного: у мягкого пятна (0.35) почти вся плотность
      // приходится на центр, который прячется ПОД звеном, и наружу выходит
      // едва заметная кайма. Плотный диск с короткой растушёвкой читается как
      // контактная тень с логотипа.
      sh = BlobShadow.create(radius: 1.0, peakOpacity: 0.9, hardness: 0.8);
      _shadowPool.add(sh);
    }
    _shadowUsed++;
    // Тень кладём ПО СОЛНЦУ: она съезжает от звена по лучу и вытягивается
    // вдоль него — как на логотипе, где пятно смещено от тела, а не сидит
    // ровно под ним.
    sh.follow(pos, groundY: 0, sunDirection: graphics.sunDirection);
    sh.object.transform.scale.scale(r);
    sh.object.updateWorldBounds();
    out.add(sh.object);
  }
  // Масштаб модели под КЛЕТКУ поля ([_cell] = 1.5). Бусина модели шириной
  // 0.975 при 1.2 даёт 1.17 мира = 0.78 клетки — ровно как змейка занимает
  // клетку на логотипе (assets/logo.jpg). При 0.8 она выходила вдвое уже
  // клетки и смотрелась худой ниткой.
  static const double _robotScale = 1.2;

  /// Голова-«капля» из трёх перекрывающихся эллипсоидов: широкий затылок →
  /// сужающаяся округлая морда (как у настоящей змеи сверху).
  late final GameObject3D _headBack, _headMid, _headSnout;
  late Material _headMat; // общий материал черепа (перекрашивается в setSkin)
  late final GameObject3D _eyeL, _eyeR; // белые глаза, утоплены в макушку
  late final GameObject3D _pupilL, _pupilR; // чёрные круглые зрачки
  late final GameObject3D _nostrilL, _nostrilR; // ноздри на кончике морды
  late final GameObject3D _tongue; // раздвоенный язык (мелькает)

  /// Все детали головы — одним списком для кадра.
  late final List<GameObject3D> _headParts;

  // ── Еда (яблоко/ягода/гриб — по уровню) ─────────────────────────────────────
  late final GameObject3D _appleObj;
  late final GameObject3D _appleStem;

  /// Смещение «детали» еды по Y от тела (стебель сверху / ножка гриба снизу).
  double _stemDy = 0.55;

  /// Базовая высота еды: подобрана так, чтобы на нижней точке покачивания
  /// (−0.12) ни тело, ни свисающая деталь (ножка гриба) не уходили под пол.
  double _foodBaseY = 0.63;

  /// Анимационное время тела: слизер, язык, покачивание еды. Идёт ТОЛЬКО в
  /// живой игре (в отличие от [elapsed] движка) — на паузе/проигрыше/победе
  /// тело замирает, а не продолжает волниться.
  double _animTime = 0;

  // ── Эффекты поедания ────────────────────────────────────────────────────────
  /// Позиционный звук (хруст в точке яблока: тише вдали, панорама по стерео).
  /// Бэкенд ОБЩИЙ на всё приложение ([gSfxBackend]): прогрет при запуске, не
  /// пересоздаётся на партию — поэтому первое поедание не даёт фриза. Свой
  /// listener у каждого экземпляра (синхронится со своей камерой каждый кадр).
  late final Audio3D _audio = Audio3D(gSfxBackend);

  /// Брызги-частицы цвета еды при поедании.
  late final Particles3D _fx;

  // ── Камера (сглаженная) ─────────────────────────────────────────────────────
  final Vector3 _camEye = Vector3.zero();
  final Vector3 _camLook = Vector3.zero();
  double _dispYaw = math.pi; // отображаемый (сглаженный) угол курса
  bool _camInit = false;

  bool _ready = false;

  // ── Построение сцены ────────────────────────────────────────────────────────


  /// Геометрия арены (размеры + форма поля) — общий контекст для построения
  /// сцены ([ArenaBuilder]) и игровой логики (столкновения, спавн еды).
  late final ArenaGeometry _geo =
      ArenaGeometry(gw: _gw, gh: _gh, cell: _cell, playable: _playable);

  @override
  Future<World> buildScene() async {
    allowThirdPerson = false; // видом управляем сами (свободная камера)
    // «Только змейка» (демо без арены): пустая освещённая сцена — ни пола, ни
    // стен, ни фоновой геометрии, лишь модель на чистом фоне.
    if (demo && !demoArena) {
      final b = SceneBuilder(halfExtent: 30);
      b.lightAt(0, 12, 2,
          color: const Color(0xFFFFF1D6), intensity: 1.7, range: 60);
      b.lightAt(-8, 6, -6,
          color: const Color(0xFF6C8CFF), intensity: 0.8, range: 40);
      return b.build();
    }
    // Небо 360° и парящий остров — у классики. Уровень (в игре их сейчас нет;
    // механика осталась для проверок правил) строится без них.
    if (level == null) {
      // Небо ЧАСА: панорама времени суток или смесь двух соседних.
      final look = _look = DayLook.current();
      _skyKey = look.skyKey;
      final sky = await skyFor(look);
      if (sky != null) environment = sky;
      // Где на острове грибы и клумбы — ночью над ними зажигаются огни.
      _glowSpots = await loadIslandGlow(_gw);
    }
    // Остров — в цветах времени года (осенью рыжий, зимой в снегу).
    final island = level == null
        ? await loadSeasonalIsland(_gw, _season = SeasonClock.current())
        : null;
    // Кромка поля — то, во что врезается нос (см. [_wallLunge]).
    _wallMeshes = [
      for (final p in island ?? const <GlbPart>[])
        if ((p.materialName ?? '').contains('border') ||
            (p.materialName ?? '').contains('near'))
          p.mesh.gpuData,
    ];
    return ArenaBuilder(_geo, level, classicIsland: island).build();
  }

  @override
  Camera3D createCamera(World scene) => Camera3D.free(
        eye: Vector3(0, 10, 16),
        lookAt: Vector3(0, 0, 0),
        fovY: graphics.fovY,
        near: graphics.near,
        far: graphics.far,
      );

  @override
  void onEngineReady() {
    // Тело — ЕДИНАЯ «труба» (см. [_buildBodyTube]): её меш перестраивается
    // каждый кадр. Раньше тело было цепочкой сфер с общим статичным мешем именно
    // из-за старого бага — постоянное пересоздание меша забивало нативный кэш
    // геометрии и тело пропадало. Теперь кэш байт-ограничен (LRU-вытеснение),
    // поэтому пересоздание безопасно — это тот же паттерн, что скелетная
    // анимация (новый Mesh на кадр).
    _bodyMat = Material.color(skin.bodyLight);
    _bodyMat2 = Material.color(skin.bodyDark);
    // Тело — две «трубы» (светлые/тёмные полосы). Меш перестраивается каждый
    // кадр в [_buildBodyTube]; на старте — пустой заглушечный меш.
    final emptyBody = Mesh(const <MeshTriangle>[]);
    _tubeLo = GameObject3D(
        mesh: emptyBody,
        material: _bodyMat,
        transform: Transform3D(),
        isStatic: false);
    _tubeHi = GameObject3D(
        mesh: emptyBody,
        material: _bodyMat2,
        transform: Transform3D(),
        isStatic: false);

    // ── Голова ────────────────────────────────────────────────────────────────
    _headMat = Material.color(skin.head); // тон головы из расцветки
    final eyeMat = Material.color(const Color(0xFFFFFFFF)); // белый белок
    final pupilMat = Material.color(const Color(0xFF0A0A0A), unlit: true);
    final darkMat = Material.color(const Color(0xFF14301E), unlit: true);
    final tongueMat =
        Material(albedo: CpuTexture.solid(const Color(0xFFD8263C)),
            unlit: true, doubleSided: true);

    GameObject3D sphere(double r, Material m, {int sec = 12, int ring = 9}) =>
        Object3D.sphere(radius: r, sectors: sec, rings: ring)
            .material(m)
            .dynamic()
            .build();

    // Три эллипсоида «капли» (масштабы ставит _placeHead каждый кадр).
    GameObject3D headPiece() => Object3D.sphere(radius: 1, sectors: 12, rings: 9)
        .material(_headMat)
        .dynamic()
        .build();
    _headBack = headPiece();
    _headMid = headPiece();
    _headSnout = headPiece();

    _eyeL = sphere(0.14, eyeMat);
    _eyeR = sphere(0.14, eyeMat);
    // Крупные круглые чёрные зрачки на белом белке — видны с любого расстояния.
    _pupilL = sphere(0.10, pupilMat, sec: 8, ring: 6);
    _pupilR = sphere(0.10, pupilMat, sec: 8, ring: 6);
    _nostrilL = sphere(0.032, darkMat, sec: 6, ring: 5);
    _nostrilR = sphere(0.032, darkMat, sec: 6, ring: 5);
    _tongue = Object3D.fromTriangles(forkedTongueMesh())
        .material(tongueMat)
        .dynamic()
        .build();

    _headParts = [
      _headBack,
      _headMid,
      _headSnout,
      _eyeL,
      _eyeR,
      _pupilL,
      _pupilR,
      _nostrilL,
      _nostrilR,
    ];

    // Еда по типу уровня (в классике — яблоко). Два объекта: «тело» + деталь
    // (стебель/шляпка-ножка); их взаимный сдвиг по Y задаёт _stemDy.
    switch (level?.food ?? LevelFood.apple) {
      case LevelFood.apple:
        // Красный шар + коричневый стебель сверху.
        _appleObj = Object3D.sphere(radius: 0.5, sectors: 14, rings: 10)
            .color(const Color(0xFFF0463C))
            .dynamic()
            .build();
        _appleStem = Object3D.cylinder(radius: 0.06, height: 0.35, sectors: 6)
            .color(const Color(0xFF6B4A2A))
            .dynamic()
            .build();
        _stemDy = 0.55;
      case LevelFood.berry:
        // Сине-фиолетовая ягода с зелёным хвостиком.
        _appleObj = Object3D.sphere(radius: 0.44, sectors: 14, rings: 10)
            .color(const Color(0xFF6C5CE0))
            .dynamic()
            .build();
        _appleStem = Object3D.cylinder(radius: 0.05, height: 0.26, sectors: 6)
            .color(const Color(0xFF3E8E4A))
            .dynamic()
            .build();
        _stemDy = 0.5;
      case LevelFood.mushroom:
        // Гриб: красная приплюснутая шляпка НАД белой ножкой.
        _appleObj = Object3D.sphere(radius: 0.5, sectors: 14, rings: 10)
            .color(const Color(0xFFD8483C))
            .dynamic()
            .build();
        _appleObj.transform.scale.setValues(1, 0.58, 1);
        _appleStem = Object3D.cylinder(radius: 0.16, height: 0.6, sectors: 8)
            .color(const Color(0xFFE8E2D4))
            .dynamic()
            .build();
        _stemDy = -0.32; // ножка НИЖЕ шляпки
        // Ножка свисает на 0.62 ниже центра шляпки — поднимаем базу, чтобы на
        // нижней точке покачивания её торец не пробивал пол.
        _foodBaseY = 0.75;
    }

    // Брызги при поедании: «сок» цветом еды.
    final fxColor = switch (level?.food ?? LevelFood.apple) {
      LevelFood.apple => const Color(0xFFFF7A5A),
      LevelFood.berry => const Color(0xFF9B8BFF),
      LevelFood.mushroom => const Color(0xFFFF8A6A),
    };
    _fx = Particles3D(
        capacity: 96,
        sprite: Particles3D.makeSpriteTexture(size: 32, color: fxColor),
        seed: 7);

    _resetGame();
    if (demo) {
      _previewMode = true;
      view.value = _demoView;
      // С ареной (карточки видов) — автопилот по петле; без арены (витрина
      // модели) — прямая горизонтальная поза, только слизер оживляет.
      if (demoArena) {
        _setPreviewLoopPose();
      } else {
        _setModelPose();
      }
    }
    if (_pendingSkin != null) setSkin(_pendingSkin!);
    // ВРЕМЯ СУТОК — у острова классики (и в окне карты на главной); витрина
    // модели (демо без арены) живёт на прозрачном фоне и вне часов.
    if (_timed) {
      final magic = _magic = NightMagic(
          halfW: _gw * _cell / 2,
          halfD: _gh * _cell / 2,
          spots: _glowSpots,
          // Светлячков зимой не бывает — ночь светят грибы и цветы под снегом.
          fireflies: _season == Season.winter ? 0 : 72);
      sceneLights.add(magic.appleLight);
      _weather = SeasonWeather(_season);
      _applyLook(_look ?? DayLook.current());
    }
    _ready = true;
  }

  // ── Управление жизненным циклом партии ──────────────────────────────────────

  void _resetGame() {
    // Точка появления: у уровня своя (форма поля может не иметь центра),
    // в классике — центр сетки. Тело тянется на +Z (курс на −Z).
    final sx = level?.spawnX ?? _gw ~/ 2;
    final sz = level?.spawnZ ?? _gh ~/ 2;
    // Стартовая длина 5 клеток (голова + 4 хвоста): у робо-модели концевые
    // звенья (голова/шея/переход/шип) длинные — на 3 клетках они сжимались
    // в кашу. Хвост за пределами формы не страшен: курс на −Z, лишние клетки
    // втягиваются за первые шаги, а смерть проверяется только по голове.
    _body.clear();
    for (var i = 0; i <= 4; i++) {
      _body.add(Cell(sx, sz + i));
    }
    _prevBody = List.of(_body);
    _dir = const Cell(0, -1);
    _nextDir = _dir;
    _queued = null;
    _waves.clear();
    _stepAcc = 0;
    _stepInterval = 0.20;
    score.value = 0;
    _roundBest = best.value;
    crash.value = null;
    _deathKind = null;
    _deathAge = 0;
    final dz = _dizzy;
    _dizzy = null;
    _dizzyAt = null;
    dz?.stop();
    gameOver.value = false;
    paused = false;
    won.value = false;
    waiting.value = waitForStart; // новая партия — снова ждём касания
    _camInit = false; // камера «прилипнет» к новой голове без рывка
    _dispYaw = _yawForDir(_dir);
    _spawnApple();
  }

  /// Публичный сброс (кнопка/клавиша R после проигрыша).
  void restart() => _resetGame();

  void togglePause() {
    if (gameOver.value || won.value) return;
    paused = !paused;
  }

  /// Циклическое переключение вида: 3-е лицо → карта → сверху → …
  void toggleView() {
    final next = (view.value.index + 1) % SnakeView.values.length;
    view.value = SnakeView.values[next];
    _camInit = false; // камера мгновенно «прилипает» к новому режиму
  }

  /// Установить конкретный вид (диалог паузы): камера сразу «прилипает».
  void setView(SnakeView v) {
    if (view.value == v) return;
    view.value = v;
    _camInit = false;
  }

  // ── Касания по экрану → стороны поля ──────────────────────────────────────
  //
  // Экран и поле связывает камера: на карте «вверх» — север, в виде от
  // третьего лица — вперёд по ходу. Поэтому направление касания переводится
  // не формулой для каждого вида, а самой камерой: какая из сторон поля,
  // нарисованная от головы, на экране смотрит туда же, куда палец. Так любой
  // способ управления одинаково работает в любом виде.

  /// Точка мира на экране (в точках вида движка) или null, если она позади
  /// камеры или вида ещё нет.
  Offset? _toScreen(Vector3 p) {
    // Камеры нет, пока мир грузится: касание в это время — мимо.
    if (!(loaded || _testCamera) || size.x < 1 || size.y < 1) return null;
    final v = Vector4(p.x, p.y, p.z, 1)
      ..applyMatrix4(camera3d.viewProjection(size.x / size.y));
    if (v.w <= 1e-6) return null;
    return Offset((v.x / v.w + 1) / 2 * size.x, (1 - v.y / v.w) / 2 * size.y);
  }

  /// Голова змейки на экране.
  Offset? headOnScreen() => _toScreen(_headWorld());

  /// Из сторон [dirs] — та, что от головы на экране ближе всего к [v].
  Cell? _closestOnScreen(Offset v, List<Cell> dirs) {
    final base = _headWorld();
    final h = _toScreen(base);
    if (h == null || v.distance == 0) return null;
    Cell? best;
    var bestDot = -2.0;
    for (final d in dirs) {
      final p = _toScreen(base + Vector3(d.x * _cell, 0, d.z * _cell));
      if (p == null) continue;
      final s = p - h;
      if (s.distance == 0) continue;
      final dot = (s.dx * v.dx + s.dy * v.dy) / (s.distance * v.distance);
      if (dot > bestDot) {
        bestDot = dot;
        best = d;
      }
    }
    return best;
  }

  /// Свайп или стрелка на экране: ползти в ту сторону поля, что на экране
  /// смотрит туда же, куда [v] (вниз — +y).
  void steerScreen(Offset v) {
    final d = _closestOnScreen(
        v, const [Cell(0, -1), Cell(1, 0), Cell(0, 1), Cell(-1, 0)]);
    if (d != null) steer(d);
  }

  /// Тап у головы: с какой стороны от головы тапнули — туда и ползти.
  /// Левее головы — влево на экране, правее — вправо, выше — вверх, ниже —
  /// вниз: «моё лево — лево и для змеи». Сторона берётся ближайшая из
  /// четырёх, а не только поперёк курса: иначе змейка, ползущая влево, на
  /// тап левее головы сворачивала вверх или вниз — и было непонятно почему.
  /// Тап по ходу ничего не меняет, назад — нельзя (как всегда).
  void tapBeside(Offset at) {
    final h = headOnScreen();
    if (h == null) return;
    final d = _closestOnScreen(
        at - h, const [Cell(0, -1), Cell(1, 0), Cell(0, 1), Cell(-1, 0)]);
    if (d != null) steer(d);
  }

  /// Поставить камеру [cam] по текущей раскладке, без хода игры — для
  /// проверок управления: им нужна камера, но не загрузка мира.
  @visibleForTesting
  void placeCameraForTest(Camera3D cam) {
    camera3d = cam;
    _testCamera = true;
    _updateCamera(0);
  }

  bool _testCamera = false;

  /// Курс по сторонам поля — для вида «карта», где экран неподвижен и
  /// «вверх» на экране всегда север (−Z): свайп или стрелка задают, куда
  /// ползти, а не куда повернуть. Разворот на 180° запрещён, как и у руля.
  void steer(Cell dir) {
    if (_frozen) return;
    if (_nextDir == _dir) {
      // Поворота в ожидании нет — этот станет следующим шагом.
      if (dir == _dir || (dir.x == -_dir.x && dir.z == -_dir.z)) return;
      _nextDir = dir;
      _queued = null;
    } else {
      // Поворот уже ждёт шага — этот встанет за ним.
      if (dir == _nextDir || (dir.x == -_nextDir.x && dir.z == -_nextDir.z)) {
        return;
      }
      _queued = dir;
    }
  }

  /// Повороты для экранных кнопок (тач/клик).
  void turnLeft() => _turn(-1);
  void turnRight() => _turn(1);

  void _spawnApple() {
    // Случайная свободная ИГРОВАЯ клетка формы: не под телом и не в препятствии.
    final occupied = _body.map((c) => _key(c.x, c.z)).toSet();
    final free = <Cell>[];
    for (final k in _playable) {
      if (!occupied.contains(k) && !_obstacles.contains(k)) {
        free.add(Cell(k ~/ _gh, k % _gh));
      }
    }
    if (free.isEmpty) {
      // Победа: поле заполнено. Оставляем яблоко на месте головы (не важно).
      _apple = _body.first;
      return;
    }
    _apple = free[_rnd.nextInt(free.length)];
  }

  // ── Ввод ────────────────────────────────────────────────────────────────────

  @override
  KeyEventResult onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    // База: обновляет input.pressed и отладочные клавиши (G/B/F1/F2).
    final result = super.onKeyEvent(event, keysPressed);
    if (event is KeyDownEvent) {
      final k = event.logicalKey;
      // Партия ждёт старта: стрелка запускает и сразу задаёт ход (как в
      // змейке Google), пробел — просто запускает.
      if (waiting.value && !paused) {
        final move = _kKeyDirs.containsKey(k);
        if (move || k == LogicalKeyboardKey.space) start();
        if (!move) return result;
      }
      // На карте стрелки и WASD — стороны поля (как свайп), в остальных
      // видах ←/→ и A/D — руль.
      final abs = _isMap ? _kKeyDirs[k] : null;
      if (abs != null) {
        steer(abs);
      } else if (k == LogicalKeyboardKey.arrowLeft ||
          k == LogicalKeyboardKey.keyA) {
        _turn(-1);
      } else if (k == LogicalKeyboardKey.arrowRight ||
          k == LogicalKeyboardKey.keyD) {
        _turn(1);
      } else if (k == LogicalKeyboardKey.keyV) {
        toggleView();
      } else if (k == LogicalKeyboardKey.keyP) {
        togglePause();
      } else if (k == LogicalKeyboardKey.keyR ||
          k == LogicalKeyboardKey.space) {
        if (gameOver.value || won.value) {
          _resetGame();
        } else if (k == LogicalKeyboardKey.space) {
          togglePause();
        }
      }
    }
    return result;
  }

  /// Поворот руля: sign −1 налево, +1 направо — от курса после уже ждущих
  /// поворотов, и в ту же очередь, что у [steer].
  ///
  /// Раньше повороты СКЛАДЫВАЛИСЬ в один: два быстрых тапа «налево и сразу
  /// направо» (сдвинуться на соседнюю полосу) давали «прямо» — первый
  /// поворот пропадал, и игрок не понимал почему. Теперь каждый тап — свой
  /// поворот, по шагу на каждый; разворота в себя за один шаг по-прежнему
  /// нет (два «налево» — это петля через клетку).
  void _turn(int sign) {
    if (_frozen) return;
    final c = _queued ?? _nextDir;
    // Лево:  (dx,dz) → (dz, −dx);  Право: (dx,dz) → (−dz, dx).
    steer(sign < 0 ? Cell(c.z, -c.x) : Cell(-c.z, c.x));
  }

  // ── Игровой цикл ────────────────────────────────────────────────────────────

  // ── Время суток ─────────────────────────────────────────────────────────────
  /// Идёт ли здесь время суток: классика (и её окно на главной), не витрина.
  bool get _timed => level == null && !(demo && !demoArena);

  DayLook? _look;
  List<GlowSpot> _glowSpots = const [];
  String? _skyKey;

  /// Яблоко ночью светится само (иначе в синеве его не видно — а это цель).
  Material? _appleDayMat;
  bool _skyBusy = false;
  double _lookClock = 0;

  /// Доля тона времени суток у змейки ([Material.sceneTintAmount]).
  double _heroTint = 1;
  NightMagic? _magic;

  /// Время года этой сцены (остров перекрашен под него при сборке) и его
  /// погода: снег, листопад, лепестки, пух.
  Season _season = Season.summer;
  SeasonWeather? _weather;

  /// Свет, тон мира, туман и ночная магия — на вид [l]. Небо — отдельно
  /// ([_tickTimeOfDay]): его смесь считается в фоне.
  void _applyLook(DayLook l) {
    _look = l;
    lighting
      ..ambient = l.ambient
      ..sun = l.sun
      ..ambientSky = l.ambientSky
      ..ambientGround = l.ambientGround
      ..sunColor = l.sunColor
      ..sceneTint = l.tint
      ..sceneShadowTint = l.shadowTint
      ..sceneSaturation = l.saturation;
    lighting.sunDirection.setFrom(l.sunDirection);
    renderer3d
      ..setFog(color: l.fog)
      // Тень по часу: днём плотная, ночью от луны — бледная.
      ..shadowStrength = l.shadowStrength;
    _magic?.night = l.night;
    // Змейка — герой: ночью берёт только половину тона, иначе тёмно-синяя
    // змейка тонет в тёмно-синем поле; на закате — чуть меньше тёмного тона
    // (по яркости тона). Шаг 0.05 — материалы пересобираются лишь несколько
    // раз за сумерки, а не каждую секунду.
    final t = l.tint;
    final dim = 1 - (0.2126 * t.r + 0.7152 * t.g + 0.0722 * t.b);
    final hero =
        ((1 - math.max(0.5 * l.night, 0.6 * dim)) * 20).round() / 20;
    if (hero != _heroTint) {
      _heroTint = hero;
      _dropModelMats();
    }
    if (_magic != null && level?.food == null) {
      _appleDayMat ??= _appleObj.material;
      _appleObj.material = l.night > 0.45 ? NightMagic.appleMaterial : _appleDayMat!;
    }
  }

  /// Раз в секунду — свежий вид по часам; небо пересобирается, только когда
  /// заметно сменилось (смесь шагами по 2%), и не чаще одной сборки разом.
  void _tickTimeOfDay(double dt) {
    if (!_timed) return;
    _lookClock += dt;
    if (_lookClock < 1.0) return;
    _lookClock = 0;
    final l = DayLook.current();
    _applyLook(l);
    if (l.skyKey == _skyKey || _skyBusy) return;
    _skyBusy = true;
    final key = l.skyKey;
    skyFor(l).then((sky) {
      _skyBusy = false;
      if (removed || sky == null) return;
      _skyKey = key;
      environment = sky;
    }, onError: (Object _) => _skyBusy = false);
  }

  /// Мир уже на экране: собран и нарисован (кадр рисуется ПОСЛЕ хода, при
  /// отрисовке, — поэтому ждём третьего хода: два кадра уже показаны).
  /// Пока false, интерфейс держит поверх мира занавес в цвет неба меню.
  final ValueNotifier<bool> shown = ValueNotifier<bool>(false);
  int _updates = 0;

  @override
  void update(double dt) {
    if (!shown.value && ++_updates >= 3) shown.value = true;
    if (_kFpsLog) _logFps(dt);
    _syncPostToBackend();
    if (_ready) _tickTimeOfDay(dt);
    if (_ready && dt > 0) {
      final d = math.min(dt, 1 / 15);
      if (demo) {
        _updateDemo(d);
      } else {
        _updateSnake(d);
      }
    }
    super.update(dt);
  }

  /// Замер частоты кадров на устройстве: `--dart-define=SNAKE_FPS_LOG=true`
  /// — раз в 2 с в журнал (adb logcat -s flutter) уходят кадры в секунду,
  /// путь (видеокарта/процессор) и высота кадра. Для сравнения путей на
  /// слабых телефонах; в обычной сборке выключено и ничего не стоит.
  static const bool _kFpsLog = bool.fromEnvironment('SNAKE_FPS_LOG');
  int _fpsFrames = 0;
  double _fpsTime = 0;
  void _logFps(double dt) {
    if (demo) return;
    _fpsFrames++;
    _fpsTime += dt;
    if (_fpsTime < 2) return;
    final r = renderer3d;
    debugPrint('[snake/fps] ${(_fpsFrames / _fpsTime).toStringAsFixed(1)} к/с '
        'путь=${r.usesGpu ? 'видеокарта' : 'процессор'} '
        'вид=${view.value.name} поле=$classicSize');
    _fpsFrames = 0;
    _fpsTime = 0;
  }

  /// Демо-цикл. С ареной (карточки видов) — автопилот по петле + ракурс сцены.
  /// Без арены (витрина модели) — тело стоит прямо горизонтально, живёт за счёт
  /// слизера и языка; фиксированная надголовная камера кадрирует его.
  void _updateDemo(double dt) {
    _animTime += dt; // демо всегда живое: язык/волна/слизер — по времени
    if (demoArena) {
      const interval = 0.18;
      _stepAcc += dt;
      while (_stepAcc >= interval) {
        _stepAcc -= interval;
        _previewSteer();
        _previewStep();
      }
      _stepInterval = interval;
      _advanceWaves(dt);
      _updateCamera(dt);
    } else {
      // Витрина: без шага — тело статично вдоль X, слизер даёт лёгкую волну.
      // Камеру ОТДАЛЯЕМ ровно настолько, чтобы змейка целиком влезла при ЛЮБОМ
      // соотношении сторон бокса (узкий экран → камера выше → не обрезается).
      _stepAcc = 0;
      final aspect =
          (size.x > 1 && size.y > 1) ? size.x / size.y : 1.7;
      final tanHalf = math.tan(graphics.fovY / 2); // вертикальный полу-FOV
      // Полуразмеры змейки в мире (X — длина тела, Z — толщина+слизер).
      const fitHalfX = 7.2, fitHalfZ = 2.2;
      final distX = fitHalfX / (tanHalf * aspect); // чтобы влезла по ширине
      final distZ = fitHalfZ / tanHalf; // чтобы влезла по высоте
      final h = math.max(distX, distZ).clamp(4.5, 18.0);
      camera3d.freeEye.setValues(0, h + 0.4, h * 0.28);
      camera3d.freeLookAt.setValues(0, 0.1, -0.05);
    }
    _buildFrame(dt);
  }

  void _updateSnake(double dt) {
    if (!_frozen) {
      // Анимационное время тела (слизер/язык/покачивание еды) идёт ТОЛЬКО в
      // живой игре — на паузе, проигрыше и победе тело замирает.
      _animTime += dt;
      _stepAcc += dt;
      while (_stepAcc >= _stepInterval) {
        _stepAcc -= _stepInterval;
        _step();
        if (gameOver.value) {
          _stepAcc = 0;
          break;
        }
      }
      _advanceWaves(dt);
      // Частицы стареют только в живой игре (на паузе брызги замирают).
      _fx.update(dt, camera3d.eye);
    } else if (gameOver.value) {
      _advanceDeath(dt);
    }

    _updateCamera(dt);
    // «Уши» — к камере (громкость/панорама хруста в точке еды).
    _audio.listener.syncFromCamera(camera3d);
    _buildFrame(dt);
  }

  /// Двигает волны «глотка» к хвосту и снимает добежавшие.
  void _advanceWaves(double dt) {
    if (_waves.isEmpty) return;
    final step = dt.isFinite ? dt / _waveTravel : 0.0;
    for (var i = 0; i < _waves.length; i++) {
      _waves[i] += step;
    }
    // Снимаем и добежавшие, и любые нечисловые значения (иначе NaN-волна жила бы
    // вечно и отравляла бы вздутие тела).
    _waves.removeWhere((u) => !u.isFinite || u > 1.0 + 3 * _waveWidth);
  }

  void _step() {
    _prevBody = List.of(_body);
    _dir = _nextDir;
    final q = _queued;
    if (q != null) {
      _nextDir = q;
      _queued = null;
    }
    final head = _body.first;
    final nx = head.x + _dir.x;
    final nz = head.z + _dir.z;

    // Удар в стену: за сеткой ИЛИ вне формы поля (стены стоят по её контуру).
    if (nx < 0 ||
        nx >= _gw ||
        nz < 0 ||
        nz >= _gh ||
        !_playable.contains(_key(nx, nz))) {
      _dieLunge(nx, nz, _wallLunge(), CrashKind.wall);
      return;
    }
    // Удар в препятствие уровня (камень/дерево в ЦЕНТРЕ соседней клетки):
    // доезд глубже, чтобы нос дотянулся до камня.
    if (_obstacles.contains(_key(nx, nz))) {
      _dieLunge(nx, nz, 0.35, CrashKind.obstacle);
      return;
    }
    final newHead = Cell(nx, nz);
    final eating = newHead == _apple;

    // Удар в себя: хвост (последний) в этот шаг освобождается, если НЕ едим.
    for (var i = 0; i < _body.length; i++) {
      if (i == _body.length - 1 && !eating) continue;
      if (_body[i] == newHead) {
        _dieLunge(nx, nz, 0.4, CrashKind.self);
        return;
      }
    }

    _body.insert(0, newHead);
    if (eating) {
      score.value += 1;
      if (score.value > best.value) best.value = score.value;
      // Волна «глотка» побежит от головы к хвосту.
      _waves.add(0.0);
      // Эффект поедания: брызги «сока» + позиционный хруст в точке еды
      // (координаты берём ДО респауна яблока).
      final fxPos = _cellToWorld(_apple, _foodBaseY);
      _fx.burst(fxPos,
          count: 26, speed: 3.0, spread: 1.4, life: 0.55, size: 0.22,
          gravity: -7);
      _audio.playAt(Sfx.eat, fxPos, maxDistance: 60);
      // Ускоряемся с ростом, но только до 4-го яблока — дальше скорость
      // фиксируется (счётчик разгона ограничен четвёркой).
      final speedSteps = math.min(score.value, 4);
      _stepInterval = math.max(0.085, 0.20 - speedSteps * 0.006);
      // Победа: в режиме уровней — достигнута цель по еде; в классике —
      // заполнены ВСЕ свободные клетки (без препятствий).
      final freeTotal = _playable.length - _obstacles.length;
      if ((level != null && score.value >= level!.targetScore) ||
          _body.length >= freeTotal) {
        won.value = true;
      } else {
        _spawnApple();
      }
    } else {
      _body.removeLast();
    }
  }

  /// Смерть с «доездом»: тело визуально въезжает в роковую клетку на долю
  /// пути [t], так что нос КАСАЕТСЯ того, обо что ударился. Раньше змейка
  /// замирала на целую клетку раньше препятствия (проверка делается ДО входа
  /// в клетку), и казалось, что игра закончилась «ни обо что».
  ///
  /// Доезд не мгновенный: голова едет дальше с прежней скоростью, касается,
  /// и тогда — удар ([crash], звук, вибрация) и отскок назад.
  void _dieLunge(int nx, int nz, double t, CrashKind kind) {
    // _prevBody уже снят в начале шага — двигаем всё тело в роковую позицию
    // (голова может быть и за границей сетки — для рендера это не проблема).
    _body.insert(0, Cell(nx, nz));
    _body.removeLast();
    _deathT = t;
    _deathKind = kind;
    _deathAge = 0;
    gameOver.value = true;
  }

  /// Глубина «доезда» при смерти (доля пути до роковой клетки).
  double _deathT = 1.0;

  /// Обо что смерть (до касания [crash] ещё null).
  CrashKind? _deathKind;

  /// Секунд с начала доезда.
  double _deathAge = 0;

  /// Отскок после удара: на сколько клеток назад и за сколько секунд.
  static const double _recoil = 0.16;
  static const double _recoilTime = 0.14;

  /// Сколько секунд голова едет до касания.
  double get _lungeTime => _deathT * _stepInterval;

  /// Доля пути до роковой клетки, где голова СЕЙЧАС: едет → касается →
  /// отскакивает и замирает.
  double get _deathShown {
    final travel = _lungeTime;
    if (_deathAge < travel) return travel <= 0 ? _deathT : _deathAge / travel * _deathT;
    final u = ((_deathAge - travel) / _recoilTime).clamp(0.0, 1.0);
    return _deathT - _recoil * (1 - (1 - u) * (1 - u));
  }

  /// Звёздочки звенят чуть позже удара — после «бума».
  static const double _dizzyDelay = 0.22;
  SpatialVoice? _dizzy;
  double? _dizzyAt;

  void _advanceDeath(double dt) {
    final kind = _deathKind;
    if (kind == null || !dt.isFinite) return;
    _deathAge += dt;
    if (crash.value == null && _deathAge >= _lungeTime) {
      crash.value = kind;
      _audio.playFlat(Sfx.crash);
      gHaptics.pulse(HapticKind.heavy);
      _dizzyAt = _deathAge + _dizzyDelay;
    }
    final at = _dizzyAt;
    if (at != null && _deathAge >= at) {
      _dizzyAt = null;
      _audio.playFlat(Sfx.dizzy).then((v) {
        // Новая партия началась, пока звук заводился, — гасим сразу.
        if (crash.value == null) {
          v?.stop();
        } else {
          _dizzy = v;
        }
      });
    }
  }

  /// Ушли с экрана посреди звона звёздочек — звон обрывается с ними.
  @override
  void onRemove() {
    _dizzyAt = null;
    _dizzy?.stop();
    _dizzy = null;
    super.onRemove();
  }

  /// Сетки кромки поля (кусты, валуны, брёвна) — по ним меряется доезд.
  List<Float32List> _wallMeshes = const [];

  /// Доезд до кромки поля: ровно до первого касания носом, чуть вдавливаясь
  /// (удар СИЛЬНЫЙ). Кромка стоит за краем поля на разном удалении — у
  /// каждого куста своё, поэтому меряется по геометрии, а не числом.
  ///
  /// У уровней стены — коробки по контуру поля, им хватает прежнего числа.
  double _wallLunge() {
    if (level != null || _wallMeshes.isEmpty) return 0.12;
    final from = _cellToWorld(_prevBody.first, 0);
    final dir = Vector3(_dir.x.toDouble(), 0, _dir.z.toDouble());
    final (halfW, height) = _headSize;
    // Дальше всего кромка у огромного поля: 1.36 клетки (замер по всем
    // клеткам края всех размеров — от 0.63 до 1.36, просветов нет нигде).
    const maxCells = 1.6;
    final d = headClearance(_wallMeshes, from, dir,
        halfWidth: halfW, height: height, maxDist: maxCells * _cell);
    // Пусто (просвет в кромке) — едет, сколько позволено: остановиться в
    // пустоте значило бы снова умереть «ни обо что».
    if (d == null) return maxCells;
    return (d / _cell + _press).clamp(0.25, maxCells);
  }

  /// Полуширина и высота головы в мире.
  (double, double) get _headSize {
    final head = kUseRobotModel ? gSnakeModel?.head : null;
    if (head == null) return (0.45, 0.9);
    return (
      (head.boundsMax.x - head.boundsMin.x) * _robotScale / 2,
      (head.boundsMax.y - head.boundsMin.y) * _robotScale,
    );
  }

  @visibleForTesting
  (double, double) get headSizeForTest => _headSize;

  @visibleForTesting
  Vector3 get headWorldForTest => _headWorld();

  /// На сколько клеток нос вдавливается в куст при ударе.
  static const double _press = 0.05;

  @visibleForTesting
  double get deathTForTest => _deathT;

  @visibleForTesting
  double get deathShownForTest => _deathShown;

  // ── Камера (1-е / 3-е лицо) ──────────────────────────────────────────────────

  double _yawForDir(Cell d) => math.atan2(d.x.toDouble(), -d.z.toDouble());

  /// Плавная интерполяция головы между прошлой и текущей клеткой.
  Vector3 _headWorld() {
    final cur = _cellToWorld(_body.first, _snakeY);
    final prev = _prevBody.isNotEmpty
        ? _cellToWorld(_prevBody.first, _snakeY)
        : cur;
    // При смерти — частичный «доезд» до роковой клетки (нос касается
    // препятствия); при паузе/победе — полный кадр; иначе — ход шага.
    final t = gameOver.value ? _deathShown : (_frozen ? 1.0 : _stepT);
    return prev + (cur - prev) * t;
  }

  void _updateCamera(double dt) {
    final headPos = _headWorld();

    // Сглаживаем курс к целевому (кратчайшим путём по углу).
    final targetYaw = _yawForDir(_dir);
    _dispYaw = lerpAngle(_dispYaw, targetYaw, 1 - math.exp(-dt * 9));

    final fwd = Vector3(math.sin(_dispYaw), 0, -math.cos(_dispYaw));

    Vector3 targetEye;
    Vector3 targetLook;
    if (_previewMode) {
      // В превью ВСЕ виды — фиксированные обзорные камеры (не следят за головой),
      // чтобы змейка явно проезжала по кадру. Ракурсы разные, чтобы виды
      // отличались: сверху — надголовный, 3-е лицо — приподнятый 3/4,
      // карта — строго сверху над всем полем.
      switch (view.value) {
        case SnakeView.topDown:
          targetEye = Vector3(0, 15.5, 4.0);
          targetLook = Vector3(0, 0, -0.3);
        case SnakeView.thirdPerson:
          targetEye = Vector3(5.0, 8.0, 12.0);
          targetLook = Vector3(0, 0.5, -0.5);
        case SnakeView.map:
          (targetEye, targetLook) = _mapCamera();
      }
    } else {
      switch (view.value) {
        case SnakeView.map:
          (targetEye, targetLook) = _mapCamera();
        case SnakeView.topDown:
          // Вид сверху (2.5D): высоко и круто над головой, курс — «вверх»
          // экрана; относительное управление остаётся интуитивным.
          targetEye = headPos + Vector3(0, 16.0, 0) - fwd * 3.0;
          targetLook = headPos + fwd * 1.0 + Vector3(0, 0.2, 0);
        case SnakeView.thirdPerson:
          // 3-е лицо: камера позади, выше и чуть сбоку — видно арену, тело
          // целиком и профиль головы. Небольшой боковой снос — «киношно».
          const sideYaw = 0.22;
          final back = Vector3(
              math.sin(_dispYaw + sideYaw), 0, -math.cos(_dispYaw + sideYaw));
          targetEye = headPos + Vector3(0, 5.6, 0) - back * 8.0;
          targetLook = headPos + fwd * 1.6 + Vector3(0, 0.35, 0);
      }
    }

    // Карта стоит на месте: никакого догоняющего хода, ни при смене вида,
    // ни при смене размера экрана (поворот планшета, окно на ПК) — сразу
    // на новое место, не плывя.
    if (!_camInit || _isMap) {
      _camEye.setFrom(targetEye);
      _camLook.setFrom(targetLook);
      _camInit = true;
    } else {
      // Экспоненциальное сглаживание позиции камеры (мягкий «догоняющий» ход).
      final aEye = 1 - math.exp(-dt * 9.0);
      final aLook = 1 - math.exp(-dt * 12.0);
      _camEye.setFrom(_camEye + (targetEye - _camEye) * aEye);
      _camLook.setFrom(_camLook + (targetLook - _camLook) * aLook);
    }

    camera3d.freeEye.setFrom(_camEye);
    camera3d.freeLookAt.setFrom(_camLook);
    // Верх кадра у карты ставит сам движок: при взгляде строго вниз это
    // север поля (−Z), как на карте (Camera3D.viewUp).
    _fogForView();
  }

  /// Камера карты: строго над полем, высота — чтобы всё поле с кромкой
  /// влезло в экран при любом размере поля и любой форме экрана. Сверху
  /// кадра остаётся место под счёт и кнопки, снизу — под подсказку.
  (Vector3, Vector3) _mapCamera() {
    // Полуразмер поля с кромкой (кусты, валуны вдоль края).
    final half = math.max(_geo.halfW, _geo.halfD) + 1.6;
    final aspect = (size.x > 1 && size.y > 1) ? size.x / size.y : 16 / 9;
    final tanY = math.tan(graphics.fovY / 2);
    // Поле — как можно крупнее: подсказка снизу уходит через несколько
    // секунд после старта, а счёт и кнопки — в углах, мимо поля. На широком
    // телефоне поле занимает 84% высоты кадра; на планшете (экран ближе к
    // квадрату) счёт в углу шире — там 78%, чтобы он не лёг на поле.
    final fill = aspect >= 1.9 ? 0.84 : 0.78;
    final tanFit = tanY * math.min(1.0, aspect) * fill;
    final h = half / tanFit;
    // Счёт сверху выше, чем что-либо снизу, — поле чуть ниже середины.
    final shift = 0.03 * 2 * h * tanY;
    _mapHeight = h;
    return (Vector3(0, h, -shift), Vector3(0, 0, -shift));
  }

  double _mapHeight = 0;

  /// Туман — даль сцены. Над картой «даль» — это высота камеры: со
  /// стандартным туманом всё поле подёрнулось бы дымкой. Отодвигаем его за
  /// поле, остальным видам возвращаем свой.
  void _fogForView() {
    // До загрузки рендерера нет — и тумана тоже.
    if (!loaded) return;
    final r = renderer3d;
    if (_isMap) {
      final start = math.max(graphics.fogStart, _mapHeight + 30);
      r.setFog(start: start, end: math.max(graphics.fogEnd, start + 60));
    } else if (r.fogStart != graphics.fogStart) {
      r.setFog(start: graphics.fogStart, end: graphics.fogEnd);
    }
  }

  // ── Сборка кадра (визуальные объекты) ────────────────────────────────────────

  void _buildFrame(double dt) {
    final out = <GameObject3D>[];

    // 1) Тело — ЕДИНОЙ «трубой» вдоль позвоночника (см. [_buildBodyTube]): тот
    // же вид (приплюснутое сечение брюхом на полу, профиль радиуса, «глоток»,
    // полосы), но в разы меньше треугольников и объектов, чем цепочка сфер.
    // Дедуп совпавших точек убирает нулевые сегменты (иначе NaN при перевыборке).
    final smooth = chaikin(dedupePoints(_spinePoints()), 2);
    final headPos = smooth.first;
    // Длина дуги по XZ (позвоночник плоский, y=const → вклад Y ровно 0).
    var arc = 0.0;
    for (var i = 1; i < smooth.length; i++) {
      final dx = smooth[i].x - smooth[i - 1].x;
      final dz = smooth[i].z - smooth[i - 1].z;
      arc += math.sqrt(dx * dx + dz * dz);
    }
    // Тело: робо-модель из Blender (если включена и загружена) — цепочкой
    // звеньев; иначе — процедурная змейка (труба + голова, красится по скину).
    final model = kUseRobotModel ? gSnakeModel : null;
    if (model != null) {
      _buildRobotSnake(model, smooth, arc, headPos, out);
    } else {
      _buildBodyTube(smooth, arc, out);
      // 2) Голова.
      _placeHead(headPos, out);
    }

    // 3) Яблоко: слегка покачивается и вращается.
    final ap = _cellToWorld(_apple, _foodBaseY);
    final bob = math.sin(_animTime * 3.0) * 0.12;
    _appleObj.transform.position
      ..setFrom(ap)
      ..y += bob;
    _appleObj.transform.yaw += dt * 1.5;
    _appleStem.transform.position
      ..setFrom(ap)
      ..y += _stemDy + bob;
    out.add(_appleObj);
    out.add(_appleStem);

    // Брызги поедания (прозрачные билборды — рендер сам их смешает).
    out.addAll(_fx.visuals);

    // Ночная магия: светлячки и свет яблока (днём их нет вовсе).
    final magic = _magic;
    if (magic != null) {
      magic.update(dt, _appleObj.transform.position);
      magic.addVisuals(out);
    }
    final weather = _weather;
    if (weather != null) {
      weather.update(dt, camera3d.eye);
      weather.addVisuals(out);
    }

    transientObjects = out;
  }

  /// Строит тело ЕДИНОЙ трубой вдоль сглаженного позвоночника [smooth] (длина
  /// дуги [arc]) и кладёт в [out] два подмеша: светлые и тёмные полосы окраса.
  /// Сечение — приплюснутый эллипс (ширина r, высота ry = r·0.72), брюхом на
  /// полу (центр кольца на высоте ry); радиус — [bodyRadius] с локальным
  /// вздутием от «глотка» ([_waves]); в превью добавляется боковое «извивание».
  void _buildBodyTube(
      List<Vector3> smooth, double arc, List<GameObject3D> out) {
    // Колец меньше, чем сфер (труба — сплошная поверхность): шаг ~0.34 против
    // 0.26. Сторон 10 — при плоских (гранных) нормалях движка читается круглым.
    const ringStep = 0.34;
    const sides = 10;
    final rings = (arc / ringStep).round().clamp(6, 90);
    if (rings < 2 || smooth.length < 2) return;
    final path = resamplePolyline(smooth, rings);
    // Полосы ФИКСИРОВАННОЙ длины (0.78 ≈ 3 старых сегмента), привязанные к
    // расстоянию ОТ ГОЛОВЫ. Нельзя делить текущую длину на «число полос»:
    // длина дуги дрожит кадр к кадру, и при перескоке числа полос вся
    // раскраска мгновенно передёргивалась (цвета «мигали» при движении).
    // С фиксированной длиной узор непрерывно едет вместе со змейкой, а новые
    // полосы появляются с хвоста по мере роста.
    const bandLen = 0.78;
    int bandAt(double s) => (s / bandLen).floor() & 1;

    // Кольца: центр осевой линии + вершины сечения. Сечение лежит в плоскости,
    // перпендикулярной курсу: горизонтальный перпендикуляр h и вертикаль Y.
    final ringPts =
        List<List<Vector3>>.filled(rings, const <Vector3>[], growable: false);
    final centers = List<Vector3>.filled(rings, Vector3.zero(), growable: false);
    for (var i = 0; i < rings; i++) {
      final u = rings > 1 ? i / (rings - 1) : 0.0;
      double tanX, tanZ;
      if (i == 0) {
        tanX = path[1].x - path[0].x;
        tanZ = path[1].z - path[0].z;
      } else if (i == rings - 1) {
        tanX = path[i].x - path[i - 1].x;
        tanZ = path[i].z - path[i - 1].z;
      } else {
        tanX = path[i + 1].x - path[i - 1].x;
        tanZ = path[i + 1].z - path[i - 1].z;
      }
      var tl = math.sqrt(tanX * tanX + tanZ * tanZ);
      if (tl < 1e-6) {
        tanX = 0;
        tanZ = 1;
        tl = 1;
      }
      // Горизонтальный перпендикуляр к курсу (как в старом слизере: (tanZ,−tanX)).
      final hx = tanZ / tl, hz = -tanX / tl;
      // «Глоток»: локальное вздутие радиуса (защита от нечисловых значений).
      var bulge = 0.0;
      for (final w in _waves) {
        if (!w.isFinite) continue;
        final d = (u - w) / _waveWidth;
        bulge += _waveAmp * math.exp(-d * d);
      }
      if (!bulge.isFinite) bulge = 0.0;
      final r = math.max(0.05, bodyRadius(u) * (1.0 + bulge.clamp(0.0, 3.0)));
      final ry = r * 0.72; // приплюснутое сечение
      // Центр кольца (+ извивание в превью). Брюхо на полу → центр на высоте ry.
      var px = path[i].x, pz = path[i].z;
      if (_slitherAmp > 0) {
        final env = math.min(1.0, u * 3.0);
        final s =
            _slitherAmp * env * math.sin(_animTime * 6.0 - u * 3.2 * math.pi);
        px += hx * s;
        pz += hz * s;
      }
      centers[i] = Vector3(px, ry, pz);
      ringPts[i] = List<Vector3>.generate(sides, (k) {
        final ang = k / sides * 2 * math.pi;
        final ca = math.cos(ang), sa = math.sin(ang);
        // Горизонталь по перпендикуляру ×r, вертикаль по Y ×ry.
        return Vector3(px + hx * ca * r, ry + sa * ry, pz + hz * ca * r);
      });
    }

    final loTris = <MeshTriangle>[];
    final hiTris = <MeshTriangle>[];
    for (var i = 0; i < rings - 1; i++) {
      // Полоса по дуговой позиции СЕРЕДИНЫ сегмента (кольца ресемплированы
      // равномерно: s_i = arc·i/(rings−1)).
      final sMid = arc * (i + 0.5) / (rings - 1);
      final dst = bandAt(sMid) == 0 ? loTris : hiTris;
      final a = ringPts[i], b = ringPts[i + 1];
      final mx = (centers[i].x + centers[i + 1].x) * 0.5;
      final my = (centers[i].y + centers[i + 1].y) * 0.5;
      final mz = (centers[i].z + centers[i + 1].z) * 0.5;
      for (var k = 0; k < sides; k++) {
        final k2 = (k + 1) % sides;
        _addOutwardTri(dst, a[k], a[k2], b[k2], mx, my, mz);
        _addOutwardTri(dst, a[k], b[k2], b[k], mx, my, mz);
      }
    }
    // Донышко хвоста: веер к осевому кончику, чтобы не зияла дыра (радиус мал).
    final last = rings - 1;
    if (last > 0) {
      final dst = bandAt(arc) == 0 ? loTris : hiTris;
      final ring = ringPts[last];
      final tip = centers[last];
      final m = centers[last - 1]; // опора ориентации → нормали смотрят в хвост
      for (var k = 0; k < sides; k++) {
        _addOutwardTri(dst, ring[k], ring[(k + 1) % sides], tip, m.x, m.y, m.z);
      }
    }

    _addTube(_tubeLo, _bodyMat, loTris, out);
    _addTube(_tubeHi, _bodyMat2, hiTris, out);
  }

  /// Ставит подмеш [tris] в объект [obj] (материал [mat]) и добавляет в [out],
  /// если он не пуст. Меш пересоздаётся каждый кадр (динамическое тело).
  void _addTube(GameObject3D obj, Material mat, List<MeshTriangle> tris,
      List<GameObject3D> out) {
    if (tris.isEmpty) return;
    // Геометрию МЕНЯЕМ НА МЕСТЕ, а не создаём новый Mesh. Ключ кэша вершинных
    // буферов GPU — сам объект меша, поэтому новый меш каждый кадр означает
    // новую запись каждый кадр: замерено, за 300 кадров кэш рос с 25 записей и
    // 354 КБ до 623 записей и 15 МБ видеопамяти. С заменой на месте ревизия
    // подсказывает рендереру перезалить тот же слот (см. [Mesh.revision]).
    final mesh = obj.mesh;
    if (mesh.smoothAngle == _kBodySmoothAngle) {
      mesh.setTriangles(tris);
    } else {
      // Первый кадр: у объекта ещё меш-заглушка без сглаживания.
      obj.mesh = Mesh(tris, smoothAngle: _kBodySmoothAngle);
    }
    obj
      ..material = mat
      // Нормали СГЛАЖЕНЫ: труба перестаёт быть гранёной по окружности, но
      // ступеньки между звеньями остаются острыми — они расходятся сильнее
      // порога (см. [Mesh.smoothAngle]). Без этого все три вершины грани
      // несут одну нормаль, свет по треугольнику постоянен, и никакой отклик
      // поверхности на теле показать нельзя в принципе.
      //
      // Цена — сотни микросекунд на подмеш КАЖДЫЙ кадр: тело динамическое и
      // пересобирается целиком. Замер лежит в документации smoothAngle.
      ..updateWorldBounds();
    out.add(obj);
  }

  /// Добавляет треугольник (a,b,c) в [dst], развернув намотку так, чтобы нормаль
  /// смотрела НАРУЖУ от осевой точки (mx,my,mz) — иначе backface culling срежет
  /// грань, а свет посчитается с изнанки (движок берёт нормаль из намотки).
  void _addOutwardTri(List<MeshTriangle> dst, Vector3 a, Vector3 b, Vector3 c,
      double mx, double my, double mz) {
    final e1x = b.x - a.x, e1y = b.y - a.y, e1z = b.z - a.z;
    final e2x = c.x - a.x, e2y = c.y - a.y, e2z = c.z - a.z;
    final nx = e1y * e2z - e1z * e2y;
    final ny = e1z * e2x - e1x * e2z;
    final nz = e1x * e2y - e1y * e2x;
    final ox = (a.x + b.x + c.x) / 3.0 - mx;
    final oy = (a.y + b.y + c.y) / 3.0 - my;
    final oz = (a.z + b.z + c.z) / 3.0 - mz;
    final z = _zeroUv;
    if (nx * ox + ny * oy + nz * oz >= 0) {
      dst.add(
          MeshTriangle(MeshVertex(a, z), MeshVertex(b, z), MeshVertex(c, z)));
    } else {
      dst.add(
          MeshTriangle(MeshVertex(a, z), MeshVertex(c, z), MeshVertex(b, z)));
    }
  }

  // ── Робо-змея: голова + цепочка сегментов + хвост из GLB ─────────────────────

  /// Порог сглаживания нормалей тела. 40° разделяет два вида рёбер трубы:
  /// грани ПО ОКРУЖНОСТИ расходятся примерно на 30° и сливаются в гладкую
  /// поверхность, а ступенька МЕЖДУ ЗВЕНЬЯМИ — почти на 90° и остаётся
  /// острой. Ради этой ступеньки всё и затевалось: она отделяет звенья друг
  /// от друга, и размыть её значило бы получить сосиску.
  static const double _kBodySmoothAngle = 40;

  /// Имя материала ТЕЛА в GLB змейки — единственное, что красится расцветкой.
  /// Глаза (`EyeWhite`/`EyePupil`) обязаны остаться контрастными при любом
  /// выбранном цвете, иначе на тёмной змейке пропадает взгляд.
  static const String _kBodyMaterial = 'SnakeGreen__baked';

  /// Материалы частей GLB под цвет тела [tint]. Строим по разу на расцветку
  /// и кэшируем в полях `_*Mats`.
  List<Material> _matsFor(GlbParts parts, Color tint) => [
        for (final p in parts.parts)
          _materialFor(p, tint).copyWith(sceneTintAmount: _heroTint),
      ];

  /// Материал части — через манифест движка ([BlenderSceneManifest]):
  /// запечённая текстура (точный вид Blender) либо сплошной самосвет для
  /// светящихся материалов. Без манифеста — текстура GLB / серый.
  ///
  /// Часть ТЕЛА получает ту же текстуру, ПЕРЕКРАШЕННУЮ в [tint] (см.
  /// [_tinted]). Красить сплошным цветом нельзя: в запечённую текстуру уложены
  /// затенение и переход брюха, сплошная заливка съела бы всю проработку.
  Material _materialFor(GlbPart p, Color tint) {
    final man = gSnakeManifest;
    // ТЕЛО красится выбранной расцветкой: текстуру подменяем, всё остальное —
    // блеск, силуэт, unlit-флаги — берём из манифеста. Раньше эти числа стояли
    // тут же в конструкторе, и каждая проба блеска стоила пересборки; теперь
    // они в assets/models/snake_tuning.json (см. пояснение в самом файле).
    final isBody = p.materialName == _kBodyMaterial && p.texture != null;
    if (man != null) {
      return man.materialFor(p,
          fallback: const Color(0xFF505050),
          albedo: isBody ? _tinted(p.texture!, tint) : null);
    }
    // Без манифеста — только текстура: подставлять сюда числа значило бы
    // завести им второй источник правды, ровно от которого и уходим.
    if (isBody) return Material.textured(_tinted(p.texture!, tint));
    return p.texture != null
        ? Material.textured(p.texture!)
        : Material.color(const Color(0xFF505050));
  }


  /// Кэш перекрашенных текстур: ключ — исходная текстура и целевой цвет.
  /// Без него каждая смена ползунка в настройках пересчитывала бы 512×512
  /// текселей на каждую из шести деталей.
  static final Map<(CpuTexture, int), CpuTexture> _tintCache = {};

  /// Перекрашивает запечённую текстуру в [tint], СОХРАНЯЯ её светотень.
  ///
  /// Работаем в HSV: тон и насыщенность берём у целевого цвета целиком, а от
  /// текселя оставляем только ЯРКОСТЬ — в ней и лежит вся запечённая
  /// проработка (затенение боков, брюхо, кромки).
  ///
  /// Яркость нормируем по МАКСИМУМУ текстуры, а не по среднему: при нормировке
  /// по среднему половина текселей вылезала за единицу и зажималась, цвет
  /// упирался в границу гаммы, а плёночная кривая на клипнутых каналах уводила
  /// тон — фиолетовый «Аметист» выходил малиновым. С максимумом самый светлый
  /// тексель попадает ровно в выбранный цвет, остальные пропорционально
  /// темнее: ничего не зажимается, и цвет на змейке тот же, что в кружке
  /// настроек.
  static CpuTexture _tinted(CpuTexture src, Color tint) {
    final key = (src, tint.toARGB32());
    final hit = _tintCache[key];
    if (hit != null) return hit;

    final target = HSVColor.fromColor(tint);
    final n = src.pixels.length;
    var maxV = 0;
    for (var i = 0; i < n; i++) {
      final p = src.pixels[i];
      final mx = math.max((p >> 16) & 0xFF,
          math.max((p >> 8) & 0xFF, p & 0xFF));
      if (mx > maxV) maxV = mx;
    }
    final inv = 1.0 / math.max(maxV, 1);

    final out = Uint32List(n);
    for (var i = 0; i < n; i++) {
      final p = src.pixels[i];
      final a = p & 0xFF000000;
      final mx = math.max((p >> 16) & 0xFF,
          math.max((p >> 8) & 0xFF, p & 0xFF));
      final v = (mx * inv * target.value).clamp(0.0, 1.0);
      final c = HSVColor.fromAHSV(1, target.hue, target.saturation, v)
          .toColor();
      // [CpuTexture] хранит пиксель как 0xAABBGGRR (RGBA в памяти), а НЕ ARGB —
      // см. CpuTexture.solid. Записанный в порядке ARGB фиолетовый выходил
      // розовым: R и B менялись местами.
      out[i] = a |
          (c.b * 255).round() << 16 |
          (c.g * 255).round() << 8 |
          (c.r * 255).round();
    }
    final tex = CpuTexture(src.width, src.height, out)..generateMips();
    // Кэш общий на процесс и растёт только при новых сочетаниях «текстура ×
    // цвет»; ползунок цвета в настройках даёт их много — держим потолок.
    if (_tintCache.length > 64) _tintCache.clear();
    _tintCache[key] = tex;
    return tex;
  }

  /// Пуловый объект робо-змеи с заданными мешем/материалом (без аллокаций).
  GameObject3D _robotObj(Mesh mesh, Material mat) {
    final GameObject3D g;
    if (_robotUsed < _robotPool.length) {
      g = _robotPool[_robotUsed];
    } else {
      g = GameObject3D(
          mesh: mesh, material: mat, transform: Transform3D(), isStatic: false);
      _robotPool.add(g);
    }
    _robotUsed++;
    g.mesh = mesh;
    g.material = mat;
    return g;
  }

  /// Ставит ВСЕ части детали (головы/сегмента/хвоста) в точку [pos] с курсом
  /// [yaw] и масштабом [scale].
  void _placeParts(GlbParts parts, List<Material> mats, Vector3 pos, double yaw,
      double scale, List<GameObject3D> out) {
    // Брюхом на пол по СОБСТВЕННОЙ высоте детали: голова у логотипной модели
    // ниже бусины тела, а хвост ещё ниже — общего уровня у них нет. Узел GLB
    // центрирован на своих bounds, поэтому пол = половина высоты.
    final y = (parts.boundsMax.y - parts.boundsMin.y) * 0.5 * scale;
    for (var i = 0; i < parts.parts.length; i++) {
      final g = _robotObj(parts.parts[i].mesh, mats[i]);
      g.transform
        ..position.setValues(pos.x, y, pos.z)
        ..yaw = yaw
        ..pitch = 0
        ..roll = 0
        ..scale.setValues(scale, scale, scale);
      g.updateWorldBounds();
      out.add(g);
    }
  }

  /// Тело из модели — цепочка звеньев ПО ДЛИНЕ ДУГИ позвоночника:
  /// голова → переходы шеи (2) → сегменты (заполняют середину, растут с
  /// длиной) → переход хвоста → шип. Каждое звено занимает свою РЕАЛЬНУЮ длину
  /// (из bounds GLB), поэтому стыки сужаются плавно, как в Blender.
  void _buildRobotSnake(SnakeModel model, List<Vector3> smooth, double arc,
      Vector3 headPos, List<GameObject3D> out) {
    _robotUsed = 0;
    _shadowUsed = 0;
    // Один тон на всю змейку — от головы до кончика хвоста. Кэш сбрасывает
    // [setSkin], поэтому ??= достаточно.
    final tone = skin.bodyLight;
    _segMats ??= _matsFor(model.segment, tone);
    _headMats ??= _matsFor(model.head, tone);
    _neck1Mats ??= _matsFor(model.neck1, tone);
    _neck2Mats ??= _matsFor(model.neck2, tone);
    _tail1Mats ??= _matsFor(model.tail1, tone);
    _tailMats ??= _matsFor(model.tail, tone);

    const scale = _robotScale;
    // Высота осевой линии — по бусине тела; каждая деталь всё равно садится
    // брюхом на пол по своим bounds (см. [_placeParts]).
    final bodyY =
        (model.segment.boundsMax.y - model.segment.boundsMin.y) * scale * 0.5;

    // Длина звена в игровых юнитах — из bounds его GLB (ось длины — Z).
    double lenOf(GlbParts p) => (p.boundsMax.z - p.boundsMin.z) * scale;
    // Звенья стоят ПОЧТИ встык (перекрытие всего 4%). При прежних 14% голова,
    // шея и хвост наезжали друг на друга и короткая змейка читалась одной
    // гладкой сосиской без бусин. На логотипе звенья разделены — на изгибах
    // они расходятся веером, и это часть образа, а не дефект.
    const ov = 0.96;
    final endSpans = [
      lenOf(model.head) * ov,
      lenOf(model.neck1) * ov,
      lenOf(model.neck2) * ov,
      lenOf(model.tail1) * ov,
      lenOf(model.tail) * ov,
    ];
    var endTotal = endSpans.fold(0.0, (a, b) => a + b);
    // Змейка короче суммы концевых звеньев (старт) — ужимаем их пропорционально.
    final squeeze = endTotal > arc * 0.98 ? (arc * 0.98) / endTotal : 1.0;
    for (var i = 0; i < endSpans.length; i++) {
      endSpans[i] *= squeeze;
    }
    endTotal = endSpans.fold(0.0, (a, b) => a + b);

    // Середина — сегменты тела: сколько влезает, растёт с длиной змейки.
    final midArc = math.max(0.0, arc - endTotal);
    // Шаг чуть больше длины звена: бусины стоят ВСТЫК, но не вдвигаются друг
    // в друга. При 0.98 они перекрывались на 2% и паз пропадал совсем; 1.05
    // разводило их слишком широко — между звеньями зияла щель. 1.01 оставляет
    // ровно стык, а границу рисует углублённый торец бусины (end=0.66 в
    // tools/blender/export_logo_snake.py).
    final segPitch = lenOf(model.segment) * 1.01;
    final segCount = midArc <= 1e-6
        ? 0
        : (midArc / segPitch).round().clamp(1, 130);

    // ── Обход позвоночника по длине дуги (курсор монотонный) ────────────────
    var ci = 0; // индекс отрезка smooth
    var cAcc = 0.0; // длина дуги до начала отрезка ci
    void sampleAt(double s, Vector3 outPos, List<double> outTan) {
      while (ci < smooth.length - 2) {
        final dx = smooth[ci + 1].x - smooth[ci].x;
        final dz = smooth[ci + 1].z - smooth[ci].z;
        final segL = math.sqrt(dx * dx + dz * dz);
        if (cAcc + segL >= s || segL <= 1e-9) break;
        cAcc += segL;
        ci++;
      }
      final a = smooth[ci], b = smooth[ci + 1];
      final dx = b.x - a.x, dz = b.z - a.z;
      final segL = math.sqrt(dx * dx + dz * dz);
      final f = segL > 1e-9 ? ((s - cAcc) / segL).clamp(0.0, 1.0) : 0.0;
      outPos.setValues(a.x + dx * f, bodyY, a.z + dz * f);
      if (segL > 1e-9) {
        outTan[0] = dx / segL;
        outTan[1] = dz / segL;
      }
    }

    final pos = Vector3.zero();
    final tan = [0.0, 1.0];
    // Модель ориентируем ПРОТИВ касательной (она идёт от головы к хвосту) —
    // иначе вся змейка едет задом наперёд.
    double yawOf() => math.atan2(-tan[0], -tan[1]);

    void put(GlbParts parts, List<Material> mats, double sCenter) {
      sampleAt(sCenter.clamp(0.0, arc), pos, tan);
      _placeParts(parts, mats, pos, yawOf(), scale, out);
      // Контактная тень под звеном: на логотипе змейка «прибита» к полу мягким
      // пятном, без него модель висит в воздухе. Пятно чуть шире звена —
      // ровно по телу оно целиком пряталось бы под ним. На видеокарте тень
      // настоящая (карта теней солнца) — пятно рядом с ней было бы второй
      // тенью, как и у штатной системы пятен движка.
      //
      // В витрине (окошко цвета в настройках) земли нет — змейка парит на
      // прозрачном фоне, и пятна, сдвинутые по солнцу на невидимый пол,
      // висели над ней чёрными дырами (видно на планшете). Там без пятен.
      final floating = demo && !demoArena;
      if (!floating && !(renderer3d.sunShadows && renderer3d.usesGpu)) {
        _putShadow(pos, (parts.boundsMax.x - parts.boundsMin.x) * 0.57 * scale,
            out);
      }
    }

    // Голова + шея.
    var s = 0.0;
    put(model.head, _headMats!, s + endSpans[0] * 0.5);
    s += endSpans[0];
    put(model.neck1, _neck1Mats!, s + endSpans[1] * 0.5);
    s += endSpans[1];
    put(model.neck2, _neck2Mats!, s + endSpans[2] * 0.5);
    s += endSpans[2];
    // Сегменты тела равномерно по середине.
    if (segCount > 0) {
      final step = midArc / segCount;
      for (var k = 0; k < segCount; k++) {
        put(model.segment, _segMats!, s + (k + 0.5) * step);
      }
      s += midArc;
    }
    // Переход хвоста + шип.
    put(model.tail1, _tail1Mats!, s + endSpans[3] * 0.5);
    s += endSpans[3];
    put(model.tail, _tailMats!, s + endSpans[4] * 0.5);
  }

  /// Расставляет детали головы в системе координат «головы» (курс = _dispYaw).
  /// Голова-«капля»: широкий затылок → сужающаяся округлая морда; глаза
  /// УТОПЛЕНЫ в макушку по бокам (видны и сверху, и в 3-м лице); ноздри на
  /// кончике морды. Всё стоит НА полу, как и заземлённое тело.
  void _placeHead(Vector3 headPos, List<GameObject3D> out) {
    final fwd = Vector3(math.sin(_dispYaw), 0, -math.cos(_dispYaw));
    final right = Vector3(fwd.z, 0, -fwd.x);
    final up = Vector3(0, 1, 0);
    // Поворот, отображающий ЛОКАЛЬНУЮ ось +Z эллипсоида в направление курса
    // (та же конвенция, что у сегментов тела).
    final hyaw = math.atan2(fwd.x, fwd.z);
    final base = Vector3(headPos.x, 0, headPos.z);

    void put(GameObject3D o, double f, double y, double sx, double sy,
        double sz) {
      o.transform
        ..position.setFrom(base + fwd * f)
        ..yaw = hyaw
        ..scale.setValues(sx, sy, sz);
      o.transform.position.y = y;
    }

    // «Капля»: затылок (широкий) → середина → морда (узкая, ниже).
    put(_headBack, -0.10, 0.36, 0.55, 0.36, 0.50);
    put(_headMid, 0.18, 0.33, 0.46, 0.33, 0.46);
    put(_headSnout, 0.48, 0.27, 0.33, 0.27, 0.38);

    // [_eyeBoost] укрупняет глаз В ПРОПОРЦИИ (смещение зрачка масштабируется
    // вместе с белком, иначе зрачок «тонет» внутри увеличенного глаза).
    final eb = _eyeBoost;
    for (final side in const [1.0, -1.0]) {
      final isL = side > 0;
      // Глаз — белый купол, выглядывающий из макушки сбоку.
      final eyePos = base + fwd * 0.06 + right * (0.30 * side) + up * 0.60;
      (isL ? _eyeL : _eyeR).transform
        ..position.setFrom(eyePos)
        ..scale.setValues(eb, eb, eb);
      // Чёрный круглый зрачок на передне-верхней стороне купола.
      (isL ? _pupilL : _pupilR).transform
        ..position.setFrom(eyePos + fwd * (0.07 * eb) + up * (0.085 * eb))
        ..scale.setValues(eb, eb, eb);
      // Ноздря — тёмная точка на верху кончика морды.
      (isL ? _nostrilL : _nostrilR).transform.position
          .setFrom(base + fwd * 0.70 + right * (0.09 * side) + up * 0.47);
    }
    out.addAll(_headParts);

    // Язык мелькает: периодически высовывается раздвоенным изо рта.
    const period = 1.7;
    final ph = _animTime % period;
    if (ph < 0.26) {
      final f = 0.85 + 0.25 * math.sin(ph / 0.26 * math.pi);
      _tongue.transform
        ..position.setFrom(base + up * 0.30)
        // Меш языка смотрит в ЛОКАЛЬНУЮ −Z: доворачиваем на пол-оборота от
        // конвенции головы, чтобы язык глядел ВПЕРЁД на любом курсе (раньше
        // на курсах вдоль ±X он был развёрнут назад).
        ..yaw = hyaw + math.pi
        ..scale.setValues(1, 1, f);
      out.add(_tongue);
    }
  }

  // ── Демо-превью (меню/настройки): общие параметры отображения ───────────────

  /// Амплитуда бокового «извивания» тела. В ИГРЕ выключено (0) — тело идёт
  /// ПРЯМО по своему пути, без бегущей боковой волны. В превью меню/настроек
  /// оставляем лёгкую волну, чтобы витринная модель не выглядела замороженной.
  double get _slitherAmp => _previewMode ? 0.18 : 0.0;

  /// Превью-режим: голова рисуется всегда (даже в «1-м лице»), плюс демо-камеры.
  bool _previewMode = false;

  /// Множитель размера глаз (превью укрупняет их, чтобы голова читалась).
  static const double _eyeBoost = 1.45;

  /// Сменить расцветку на лету. Безопасно до готовности движка: пока материалы
  /// головы не созданы — запоминаем и применим в [onEngineReady].
  void applySkin(SnakeSkin s) {
    if (_ready) {
      setSkin(s);
    } else {
      _pendingSkin = s;
    }
  }

  /// Сменить расцветку на лету (для превью — без пересоздания игры/сцены).
  void setSkin(SnakeSkin s) {
    skin = s;
    // Процедурная змейка (запасной путь при [kUseRobotModel] == false).
    _bodyMat = Material.color(s.bodyLight);
    _bodyMat2 = Material.color(s.bodyDark);
    _headMat = Material.color(s.head);
    _headBack.material = _headMat;
    _headMid.material = _headMat;
    _headSnout.material = _headMat;
    // GLB-модель: материалы перекрашены под расцветку и закэшированы — роняем
    // кэш, следующий кадр соберёт их заново уже в новом цвете. Без этого
    // выбранный в настройках цвет до модели не доезжал вовсе.
    _dropModelMats();
  }

  void _dropModelMats() {
    _segMats = null;
    _headMats = null;
    _neck1Mats = null;
    _neck2Mats = null;
    _tail1Mats = null;
    _tailMats = null;
  }

  /// Змейка стартует в верхнем-правом углу маршрута-прямоугольника.
  void _setPreviewLoopPose() {
    final c = _gw ~/ 2; // превью всегда без уровня → сетка 15×15
    const r = 4;
    final x1 = c + r, z0 = c - r;
    _body
      ..clear()
      ..addAll([for (var i = 0; i < 7; i++) Cell(x1 - i, z0)]);
    _prevBody = List.of(_body);
    _dir = const Cell(1, 0); // шла вдоль верхней грани; на углу повернёт вниз
    _nextDir = _dir;
    _dispYaw = _yawForDir(_dir);
    _stepAcc = 0;
    _stepInterval = 0.18;
    _waves.clear();
    _apple = Cell(c, z0 + 3);
    gameOver.value = false;
    paused = false;
    won.value = false;
  }

  /// Руление по прямоугольнику по часовой стрелке — змейка не может умереть.
  void _previewSteer() {
    final c = _gw ~/ 2; // превью всегда без уровня → сетка 15×15
    const r = 4;
    final x0 = c - r, x1 = c + r, z0 = c - r, z1 = c + r;
    final h = _body.first;
    var dx = _dir.x, dz = _dir.z;
    if (h.z <= z0 && h.x < x1) {
      dx = 1;
      dz = 0;
    } else if (h.x >= x1 && h.z < z1) {
      dx = 0;
      dz = 1;
    } else if (h.z >= z1 && h.x > x0) {
      dx = -1;
      dz = 0;
    } else if (h.x <= x0 && h.z > z0) {
      dx = 0;
      dz = -1;
    }
    _nextDir = Cell(dx, dz);
  }

  void _previewStep() {
    _prevBody = List.of(_body);
    _dir = _nextDir;
    final h = _body.first;
    _body.insert(0, Cell(h.x + _dir.x, h.z + _dir.z));
    _body.removeLast(); // фиксированная длина
  }

  /// Витрина модели: тело лежит ПРЯМО вдоль X (голова справа), в центре ряда.
  /// Не шагает — оживает за счёт слизера/языка. Еда убрана за кадр.
  void _setModelPose() {
    final c = _gw ~/ 2;
    const n = 9; // длина «эталонной» змейки
    _body
      ..clear()
      ..addAll([for (var i = 0; i < n; i++) Cell(c + 4 - i, c)]); // голова справа
    _prevBody = List.of(_body);
    _dir = const Cell(1, 0);
    _nextDir = _dir;
    _dispYaw = _yawForDir(_dir);
    _stepAcc = 0;
    _waves.clear();
    _apple = const Cell(-99, -99); // еда вне кадра — только змейка
    gameOver.value = false;
    paused = false;
    won.value = false;
  }

  // ── Утилиты ──────────────────────────────────────────────────────────────────

  /// Клетка → мир. Формула ОДНА на игру и сцену: живёт в [ArenaGeometry],
  /// потому что расхождение копий поставило бы камень не там, где он убивает.
  Vector3 _cellToWorld(Cell c, double y) => Vector3(
      _geo.worldX(c.x.toDouble()), y, _geo.worldZ(c.z.toDouble()));

  // ── Построение модели тела ───────────────────────────────────────────────────

  /// Мировые точки позвоночника (голова → хвост) с плавной интерполяцией шага.
  List<Vector3> _spinePoints() {
    // При смерти — частичный «доезд» до роковой клетки (нос касается
    // препятствия); при паузе/победе — полный кадр; иначе — ход шага.
    final t = gameOver.value ? _deathShown : (_frozen ? 1.0 : _stepT);
    final n = _body.length;
    final pts = <Vector3>[];
    for (var i = 0; i < n; i++) {
      final cur = _cellToWorld(_body[i], _snakeY);
      final prevCell = i < _prevBody.length ? _prevBody[i] : _body[i];
      final prev = _cellToWorld(prevCell, _snakeY);
      pts.add(prev + (cur - prev) * t);
    }
    return pts;
  }
}
