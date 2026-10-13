import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'season.dart';

/// ============================================================================
/// ПЕРЕКРАСКА ОСТРОВА ПОД ВРЕМЯ ГОДА — по пикселям запечённой текстуры
/// ============================================================================
///
/// Остров запечён летним: свет и тени уже в картинке. Перекраска меняет ТОН и
/// насыщенность зелени, а яркость (то есть запечённый свет) оставляет — поэтому
/// осенний лес выходит с теми же тенями и объёмом, что летний.
///
/// Зелень ищется по тону (55°–180°) и насыщенности. Каждая крона и каждый куст
/// лежат в атласе отдельным пятном, поэтому шум с ячейкой «в крону» красит
/// деревья по-разному: одно рыжее, соседнее красное, третье ещё жёлто-зелёное.
///
/// Чистая функция над пикселями — зовётся в отдельном изоляте (`compute`):
/// миллион пикселей на кусок не должен стоить кадров.

/// Задание перекраски одного куска острова.
class SeasonPaintJob {
  const SeasonPaintJob(
    this.pixels,
    this.width,
    this.height, {
    required this.grass,
    required this.season,
    this.seed = 7,
  });

  /// Пиксели 0xAABBGGRR (как у CpuTexture).
  final Uint32List pixels;
  final int width, height;

  /// Кусок — трава и поле (шапка острова, бока, поле), а не кроны и кусты:
  /// осенью трава желтеет соломой, а не рыжеет листвой.
  final bool grass;
  final Season season;
  final int seed;
}

/// Перекрасить кусок под сезон В ФОНОВОМ ПОТОКЕ (отдельный изолят): куски
/// острова красятся параллельно, на всех ядрах, а поток игры свободен —
/// заставка не замирает. Результат — в тех же пикселях [SeasonPaintJob.pixels].
///
/// ПАМЯТЬ. Прежде такой путь раздувал кучу игры на десятки мегабайт, которые
/// она потом не отдавала: кусок уезжал копией и возвращался новой картинкой
/// в куче. Здесь растр едет [TransferableTypedData] — это память ВНЕ кучи,
/// она освобождается сразу, как только копия больше не нужна. В куче — только
/// сама текстура, как и при перекраске на месте.
///
/// На вебе изолятов нет — там [paintSeasonInPlace].
Future<void> paintSeasonOffThread(SeasonPaintJob job) async {
  if (job.season == Season.summer) return;
  if (kIsWeb) return paintSeasonInPlace(job);
  final input = TransferableTypedData.fromList([job.pixels]);
  final w = job.width, h = job.height, grass = job.grass, season = job.season;
  final seed = job.seed;
  final out = await Isolate.run(() {
    final px = input.materialize().asUint32List();
    _paintAll(SeasonPaintJob(px, w, h, grass: grass, season: season, seed: seed));
    return TransferableTypedData.fromList([px]);
  });
  job.pixels.setAll(0, out.materialize().asUint32List());
}

/// Весь кусок разом — для фонового потока (ему уступать некому).
void _paintAll(SeasonPaintJob job) {
  final w = job.width, h = job.height;
  final px = job.pixels;
  final p = _Painter(job);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      px[i] = p.pixel(px[i], x, y);
    }
  }
}

/// Перекрасить кусок под сезон НА МЕСТЕ — в его же пикселях, полосами строк.
///
/// Без копий: прежде кусок уезжал в изолят копией и возвращался новой
/// картинкой — три растра на текстуру в пике загрузки, и куча игры
/// раздувалась на десятки мегабайт, которые потом не отдавала. Между полосами
/// — пауза в событийный цикл, чтобы заставка не застывала.
Future<void> paintSeasonInPlace(SeasonPaintJob job) async {
  if (job.season == Season.summer) return;
  final w = job.width, h = job.height;
  final px = job.pixels;
  final p = _Painter(job);
  const band = 64;
  for (var y0 = 0; y0 < h; y0 += band) {
    final y1 = y0 + band < h ? y0 + band : h;
    for (var y = y0; y < y1; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        px[i] = p.pixel(px[i], x, y);
      }
    }
    await Future<void>.delayed(Duration.zero);
  }
}

class _Painter {
  _Painter(this.job)
    : _leaf = _ValueNoise(job.width, job.height, 26, job.seed + 7),
      _straw = _ValueNoise(job.width, job.height, 60, job.seed + 3),
      _sakura = _ValueNoise(job.width, job.height, 26, job.seed + 11),
      _dots = _CellNoise(job.width, job.height, 3, job.seed + 5),
      _dotKind = _CellNoise(job.width, job.height, 3, job.seed + 6);

  final SeasonPaintJob job;
  final _ValueNoise _leaf, _straw, _sakura;
  final _CellNoise _dots, _dotKind;

  // HSV разбираемого пикселя.
  double _h = 0, _s = 0, _v = 0;

  int pixel(int c, int x, int y) {
    final a = c & 0xFF000000;
    final r = (c & 0xFF) / 255, g = ((c >> 8) & 0xFF) / 255;
    final b = ((c >> 16) & 0xFF) / 255;
    _hsv(r, g, b);
    final h = _h, s = _s, v = _v;
    final green = _sm(55, 72, h) * (1 - _sm(165, 182, h)) * _sm(0.12, 0.26, s);
    // Хвоя — сине-зелёная (тон 140°–165°), лиственные кроны — 90°–130°: ели
    // осенью не рыжеют и весной не цветут.
    final leafy = green * (1 - _sm(133, 142, h));
    switch (job.season) {
      case Season.summer:
        return c;
      case Season.autumn:
        if (green <= 0) return c;
        if (job.grass) {
          // Трава — солома, олива и ещё зелёные пятна.
          return a |
              _mix(
                c,
                _rgb(42 + _straw.at(x, y) * 40, s * 0.8, v * 0.98),
                green,
              );
        }
        // Листва: красный → рыжий → жёлтый → жёлто-зелёный; хвоя — темнеет.
        final n = _leaf.at(x, y);
        final t = _rgb(
          _interp(n, _kLeafN, _kLeafH),
          math.min(0.95, s * 1.15 + 0.12),
          math.min(1.0, v * 1.08),
        );
        final pine = _rgb(h, s * 0.85, v * 0.88);
        return a | _mix(_mix(c, pine, green), t, leafy);
      case Season.winter:
        final snow = _rgb(
          214,
          0.05 + 0.16 * (1 - v),
          math.min(1.0, 0.62 + 0.42 * v),
        );
        if (job.grass) {
          // Трава и поле — под снегом; светлое поле тоже (по яркости, а не
          // по тону: тон песка рвал маску на пятна с контуром).
          final k = math.max(green, _sm(0.35, 0.55, v) * 0.9);
          return a | _mix(c, snow, k);
        }
        // Кроны: освещённый верх — снежная шапка, тень — тёмная хвоя.
        final top = _sm(0.40, 0.70, v);
        final pine = _rgb(168, math.min(1.0, s * 0.55), v * 0.7);
        final leaf = _mix(pine, snow, top);
        var res = _mix(c, leaf, green);
        // Остальное (камни, брёвна, цветы) блекнет и белеет сверху.
        final rest = 1 - green;
        final gv = _byte(v);
        final gray = _mix(c, gv | (gv << 8) | (gv << 16), 0.45);
        res = _mix(res, gray, rest * 0.6);
        res = _mix(res, snow, rest * top * 0.55);
        return a | res;
      case Season.spring:
        if (green <= 0) return c;
        // Свежая зелень: тон к жёлто-зелёному, чуть сочнее и светлее.
        var res = _mix(
          c,
          _rgb(
            h + (88 - h) * 0.35,
            math.min(1.0, s * 1.08),
            math.min(1.0, v * 1.05),
          ),
          green,
        );
        if (!job.grass) {
          // Часть крон — сакура.
          final tree = _sm(0.62, 0.75, _sakura.at(x, y));
          if (tree > 0) {
            res = _mix(
              res,
              _rgb(336, 0.32, math.min(1.0, 0.55 + 0.5 * v)),
              leafy * tree * 0.85,
            );
          }
          // По лиственным кронам — россыпь цветков.
          if (leafy > 0.5 && v > 0.3 && _dots.at(x, y) < 0.09) {
            res = _dotKind.at(x, y) < 0.5
                ? _rgb(340, 0.22, math.min(1.0, v + 0.35))
                : _rgb(50, 0.12, math.min(1.0, v + 0.4));
          }
        }
        return a | res;
    }
  }

  static const _kLeafN = [0.0, 0.25, 0.5, 0.72, 0.86, 1.0];
  static const _kLeafH = [6.0, 18.0, 32.0, 46.0, 62.0, 95.0];

  void _hsv(double r, double g, double b) {
    final mx = math.max(r, math.max(g, b));
    final mn = math.min(r, math.min(g, b));
    final d = mx - mn;
    var h = 0.0;
    if (d > 1e-6) {
      if (mx == r) {
        h = ((g - b) / d) % 6;
      } else if (mx == g) {
        h = (b - r) / d + 2;
      } else {
        h = (r - g) / d + 4;
      }
      h *= 60;
    }
    _h = h;
    _s = mx > 1e-6 ? d / mx : 0;
    _v = mx;
  }

  // ГОРЯЧИЙ ПУТЬ: всё ниже зовётся по нескольку раз на КАЖДЫЙ пиксель (кусок
  // острова — миллион пикселей). Ни кортежей, ни вложенных функций, ни
  // `clamp` (он возвращает num): каждое такое — объект в куче на вызов,
  // миллионы на кусок, и сборка мусора останавливала разом все потоки
  // перекраски — параллельная перекраска на эмуляторе выходила МЕДЛЕННЕЕ
  // последовательной. Результат — пиксель в пиксель прежний (проверка
  // season_paint_test сверяет отпечатки).

  /// HSV → 0x00BBGGRR.
  static int _rgb(double h, double s, double v) {
    h = (h % 360) / 60;
    final hf = h.floorToDouble();
    final i = hf.toInt() % 6;
    final f = h - hf;
    final p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
    double r, g, b;
    switch (i) {
      case 0:
        r = v;
        g = t;
        b = p;
      case 1:
        r = q;
        g = v;
        b = p;
      case 2:
        r = p;
        g = v;
        b = t;
      case 3:
        r = p;
        g = q;
        b = v;
      case 4:
        r = t;
        g = p;
        b = v;
      default:
        r = v;
        g = p;
        b = q;
    }
    return _byte(r) | (_byte(g) << 8) | (_byte(b) << 16);
  }

  /// Доля 0..1 → байт 0..255.
  static int _byte(double x) {
    final k = (x * 255).round();
    return k < 0 ? 0 : (k > 255 ? 255 : k);
  }

  /// Смешать цвета (младшие 24 бита) с долей [t] второго.
  static int _mix(int a, int b, double t) {
    if (t <= 0) return a & 0xFFFFFF;
    if (t >= 1) return b & 0xFFFFFF;
    return _ch(a, b, 0, t) | (_ch(a, b, 8, t) << 8) | (_ch(a, b, 16, t) << 16);
  }

  /// Один канал смеси [_mix].
  static int _ch(int a, int b, int sh, double t) {
    final x = (a >> sh) & 0xFF, y = (b >> sh) & 0xFF;
    final k = (x + (y - x) * t).round();
    return k < 0 ? 0 : (k > 255 ? 255 : k);
  }

  static double _sm(double e0, double e1, double x) {
    var t = (x - e0) / (e1 - e0);
    t = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return t * t * (3 - 2 * t);
  }

  static double _interp(double x, List<double> xs, List<double> ys) {
    if (x <= xs.first) return ys.first;
    for (var i = 1; i < xs.length; i++) {
      if (x <= xs[i]) {
        final t = (x - xs[i - 1]) / (xs[i] - xs[i - 1]);
        return ys[i - 1] + (ys[i] - ys[i - 1]) * t;
      }
    }
    return ys.last;
  }
}

/// Плавный шум значений с ячейкой [cell] пикселей.
class _ValueNoise {
  _ValueNoise(int w, int h, this.cell, int seed)
    : gw = w ~/ cell + 2,
      grid = Float32List((w ~/ cell + 2) * (h ~/ cell + 2)) {
    final rnd = math.Random(seed);
    for (var i = 0; i < grid.length; i++) {
      grid[i] = rnd.nextDouble();
    }
  }

  final int cell, gw;
  final Float32List grid;

  double at(int x, int y) {
    final fx0 = x / cell, fy0 = y / cell;
    final x0 = fx0.floor(), y0 = fy0.floor();
    var fx = fx0 - x0, fy = fy0 - y0;
    fx = fx * fx * (3 - 2 * fx);
    fy = fy * fy * (3 - 2 * fy);
    final o = y0 * gw + x0;
    final a = grid[o], b = grid[o + 1], c = grid[o + gw], d = grid[o + gw + 1];
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy;
  }
}

/// Ступенчатый шум: одно случайное число на клетку [cell]×[cell].
class _CellNoise {
  _CellNoise(int w, int h, this.cell, int seed)
    : gw = w ~/ cell + 1,
      grid = Float32List((w ~/ cell + 1) * (h ~/ cell + 1)) {
    final rnd = math.Random(seed);
    for (var i = 0; i < grid.length; i++) {
      grid[i] = rnd.nextDouble();
    }
  }

  final int cell, gw;
  final Float32List grid;

  double at(int x, int y) => grid[(y ~/ cell) * gw + x ~/ cell];
}
