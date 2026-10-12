// Промо-ролики Google Play: телефон и ПК, русский и английский.
//
// 3D-отрывки снимает видеокарта (build/store/clips/, см. frames.py и
// scenes.py CLIPS) — змейку в них ведёт автопилот. Здесь каждый кадр
// отрывка проходит через виджеты игры: счёт и рекорд сверху (как в игре),
// подпись по центру, а для понятности управления — касания слева/справа на
// телефоне и клавиши ← → на ПК, ровно в те кадры, где автопилот повернул.
// Сцены пишутся по отдельности, склеивает их с переходами и звуком
// build_store.py.
//
// Запуск: python3 tools/store/build_store.py video

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snake/game/season.dart';
import 'package:snake/state/settings_store.dart';
import 'package:snake/theme.dart';
import 'package:snake/ui/widgets.dart';

import 'store_art.dart';
import 'store_banner.dart' show Logo, Tagline;
import 'store_screens.dart' show Hud, Swatches;

const kFps = 60;
const kSize = Size(1920, 1080);

/// Ролик под устройство: логический экран (по нему крупность интерфейса
/// игры, как на настоящем устройстве) — кадр всё равно 1920×1080.
class VideoForm {
  const VideoForm(this.name, this.logical);
  final String name;
  final Size logical;
  double get pixelRatio => kSize.width / logical.width;
}

const kForms = [
  VideoForm('phone', Size(832, 468)),
  VideoForm('pc', Size(1280, 720)),
];

/// Сцена ролика: отрывки подряд и подпись поверх.
class Scene {
  const Scene(this.id, this.clips, this.caption,
      {this.labels, this.swatch, this.hold = CenterCaption.hold});
  final String id;
  final List<String> clips;
  final String caption;

  /// Сколько секунд держится подпись.
  final double hold;

  /// Плашки внизу (вид камеры, время года): (номер отрывка, с какого его
  /// кадра, что написать). Вид меняется посреди отрывка — поэтому по кадрам.
  final List<(int, int, String)>? labels;

  String? labelAt(int clip, int frame) {
    String? out;
    for (final (c, f, key) in labels ?? const <(int, int, String)>[]) {
      if (c < clip || (c == clip && f <= frame)) out = key;
    }
    return out;
  }

  /// Выбранная расцветка — для ряда цветов под подписью.
  final int? swatch;
}

const kScenes = [
  Scene('01_intro', ['v_intro'], 'intro'),
  Scene('02_grow', ['v_grow'], 'grow'),
  // Кадры смены вида — как в scenes.py (v_views: views at 100, 200).
  // Подпись уходит до вида из глаз: там яблоко у горизонта, ровно под ней.
  Scene('03_views', ['v_views'], 'views',
      hold: 1.4,
      labels: [(0, 0, 'third'), (0, 100, 'first'), (0, 200, 'top')]),
  Scene('04_night', ['v_night'], 'night'),
  Scene('05_seasons', ['v_spring', 'v_autumn', 'v_winter'], 'seasons',
      labels: [(0, 0, 'spring'), (1, 0, 'autumn'), (2, 0, 'winter')]),
  Scene('06_skins', ['v_skins'], 'skins', swatch: 3),
];

const kWords = {
  'ru': {
    'intro': 'Классическая змейка в 3D',
    'intro.phone': 'Тап слева или справа — поворот',
    'intro.pc': 'Поворот — стрелками на клавиатуре',
    'grow': 'Ешь яблоки — расти!',
    'views': 'Три вида камеры',
    'night': 'Ночью остров светится',
    'seasons': 'Четыре времени года',
    'skins': 'Выбери свой цвет',
    'end': 'Классическая змейка в 3D',
    'third': 'От третьего лица',
    'first': 'Из глаз змейки',
    'top': 'Сверху',
    'spring': 'Весна',
    'autumn': 'Осень',
    'winter': 'Зима',
  },
  'en': {
    'intro': 'Classic snake in 3D',
    'intro.phone': 'Tap left or right to turn',
    'intro.pc': 'Turn with the arrow keys',
    'grow': 'Eat apples, grow longer',
    'views': 'Three camera views',
    'night': 'The island glows at night',
    'seasons': 'Four seasons',
    'skins': 'Pick your color',
    'end': 'The classic snake game in 3D',
    'third': 'Third person',
    'first': "Through the snake's eyes",
    'top': 'From above',
    'spring': 'Spring',
    'autumn': 'Autumn',
    'winter': 'Winter',
  },
};

/// Рекорд на экране во всех сценах — один и тот же, как в одной игре.
const kBest = 41;

// ── Наложения ─────────────────────────────────────────────────────────────────

/// Подпись по центру: крупно, игровым шрифтом, проявляется с лёгким
/// увеличением. [t] — секунды с начала сцены.
class CenterCaption extends StatelessWidget {
  const CenterCaption(this.text,
      {super.key, this.sub, required this.t, this.until = hold});
  final String text;
  final String? sub;
  final double t;

  /// Когда подпись начинает уходить, с.
  final double until;

  /// Подпись держится столько, сколько нужно прочесть, и уходит — дальше
  /// пусть видно игру.
  static const hold = 2.7;

  @override
  Widget build(BuildContext context) {
    final p = ((t - 0.15) / 0.3).clamp(0.0, 1.0);
    final out = 1 - ((t - until) / 0.3).clamp(0.0, 1.0);
    final e = Curves.easeOutBack.transform(p);
    return Opacity(
      opacity: p * out,
      child: Transform.scale(
        scale: 0.85 + 0.15 * e,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(text,
              style: gameText(104, letterSpacing: 0.5),
              textAlign: TextAlign.center),
          if (sub != null) ...[
            const SizedBox(height: 8),
            Text(sub!,
                style: gameText(48, color: kCream, weight: 800),
                textAlign: TextAlign.center),
          ],
        ]),
      ),
    );
  }
}

/// Плашка внизу: вид камеры, время года.
class Label extends StatelessWidget {
  const Label(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xF2FFF7E6),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: kOutline, width: 4),
          boxShadow: const [
            BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(0, 5)),
          ],
        ),
        child: Text(text, style: rubik(34, weight: 800, color: kInk)),
      );
}

/// Касание пальцем: круг расходится и гаснет — там, куда игрок тапнул
/// (левая половина — налево, правая — направо).
class TapRings extends CustomPainter {
  TapRings(this.taps);

  /// (сторона −1/1, возраст в секундах).
  final List<(int, double)> taps;
  static const life = 0.45;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (side, age) in taps) {
      final p = (age / life).clamp(0.0, 1.0);
      final c = Offset(size.width * (side < 0 ? 0.2 : 0.8), size.height * 0.64);
      final fade = 1 - p;
      final r = 52 + 110 * Curves.easeOut.transform(p);
      // Палец: светлый круг с тёмной каймой — виден и на песке, и на траве.
      canvas.drawCircle(c, 52,
          Paint()..color = kOutline.withValues(alpha: 0.35 * fade));
      canvas.drawCircle(c, 46,
          Paint()..color = Colors.white.withValues(alpha: 0.75 * fade));
      for (final (color, w) in [(kOutline, 15.0), (Colors.white, 9.0)]) {
        canvas.drawCircle(
            c,
            r,
            Paint()
              ..color = color.withValues(alpha: 0.9 * fade)
              ..style = PaintingStyle.stroke
              ..strokeWidth = w);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

/// Клавиши ← → внизу экрана: нажатая желтеет и уходит вниз.
class ArrowKeys extends StatelessWidget {
  const ArrowKeys({super.key, required this.left, required this.right});
  final bool left, right;

  Widget _key(IconData icon, bool down) => Container(
        width: 96,
        height: 88,
        margin: EdgeInsets.only(top: down ? 8 : 0, bottom: down ? 0 : 8),
        decoration: BoxDecoration(
          color: down ? const Color(0xFFFFE27A) : const Color(0xF2FFF7E6),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kOutline, width: 4),
          boxShadow: down
              ? null
              : const [BoxShadow(color: kOutline, offset: Offset(0, 8))],
        ),
        child: Icon(icon, size: 64, color: kInk),
      );

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _key(Icons.arrow_back_rounded, left),
          const SizedBox(width: 18),
          _key(Icons.arrow_forward_rounded, right),
        ],
      );
}

// ── Запись ────────────────────────────────────────────────────────────────────

/// Кадры отрывка из ffmpeg — сырыми RGBA, по одному.
class Decoder {
  Decoder._(this._p, this.w, this.h);
  final Process _p;
  final int w, h;
  final _buf = BytesBuilder(copy: false);
  final _waiters = <Completer<void>>[];
  bool _done = false;
  late final StreamSubscription<List<int>> _sub;

  static Future<Decoder> open(String path, int w, int h) async {
    final p = await Process.start('ffmpeg', [
      '-v', 'error', '-i', path, //
      '-f', 'rawvideo', '-pix_fmt', 'rgba', '-',
    ]);
    p.stderr.drain<void>();
    final d = Decoder._(p, w, h);
    d._sub = p.stdout.listen((chunk) {
      d._buf.add(chunk);
      for (final c in d._waiters) {
        c.complete();
      }
      d._waiters.clear();
    }, onDone: () {
      d._done = true;
      for (final c in d._waiters) {
        c.complete();
      }
      d._waiters.clear();
    });
    return d;
  }

  /// Следующий кадр или null, когда отрывок кончился.
  Future<Uint8List?> next() async {
    final n = w * h * 4;
    while (_buf.length < n) {
      if (_done) return null;
      // Чтобы не держать в памяти весь отрывок, ffmpeg притормаживаем.
      if (_buf.length > n * 3) _sub.pause();
      final c = Completer<void>();
      _waiters.add(c);
      _sub.resume();
      await c.future;
    }
    final all = _buf.takeBytes();
    final frame = Uint8List.sublistView(all, 0, n);
    if (all.length > n) _buf.add(Uint8List.sublistView(all, n));
    return frame;
  }

  Future<void> close() async {
    await _sub.cancel();
    _p.kill();
  }
}

class Recorder {
  Recorder(this.t, this.key);
  final WidgetTester t;
  final GlobalKey key;
  Process? _enc;
  final _log = StringBuffer();
  int frames = 0;
  final events = <Map<String, Object>>[];

  Future<void> begin(String path) async {
    frames = 0;
    events.clear();
    File(path).parent.createSync(recursive: true);
    _log.clear();
    _enc = (await t.runAsync(() async {
      final p = await Process.start('ffmpeg', [
        '-y', '-hide_banner', '-loglevel', 'error', //
        '-f', 'rawvideo', '-pix_fmt', 'rgba',
        '-s', '${kSize.width.round()}x${kSize.height.round()}',
        '-r', '$kFps', '-i', '-',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '10',
        '-pix_fmt', 'yuv420p', path,
      ]);
      p.stdout.drain<void>();
      p.stderr.transform(utf8.decoder).listen(_log.write);
      return p;
    }))!;
  }

  Future<void> frame(Widget w, double pixelRatio) async {
    await t.pumpWidget(w);
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      _enc!.stdin.add(rgba!.buffer.asUint8List());
      await _enc!.stdin.flush();
    });
    frames++;
  }

  Future<void> end(String json) async {
    final code = await t.runAsync(() async {
      await _enc!.stdin.close();
      return _enc!.exitCode;
    });
    if (code != 0) throw StateError('ffmpeg: $_log');
    File(json).writeAsStringSync(
        jsonEncode({'duration': frames / kFps, 'events': events}));
  }
}

Widget _host(GlobalKey key, VideoForm form, Widget child) => MediaQuery(
      data: MediaQueryData(size: form.logical),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: SizedBox.fromSize(size: form.logical, child: child),
        ),
      ),
    );

/// Сцена из отрывков: кадр игры, счёт, подпись, управление.
Future<void> recordScene(Recorder r, VideoForm form, String lang, Scene s,
    String out) async {
  final words = kWords[lang]!;
  await r.begin('$out/${s.id}.mp4');
  var sceneFrame = 0;
  for (final (ci, clip) in s.clips.indexed) {
    final meta = jsonDecode(
        File('build/store/clips/$clip.json').readAsStringSync()) as Map;
    final events = (meta['events'] as List).cast<Map>();
    final turns = (meta['turns'] as List).cast<Map>();
    final start = meta['startScore'] as int;
    final dec = (await r.t.runAsync(() => Decoder.open(
        'build/store/clips/$clip.mp4', kSize.width.round(),
        kSize.height.round())))!;
    for (var f = 0;; f++) {
      final px = await r.t.runAsync(dec.next);
      if (px == null) break;
      final img = (await r.t.runAsync(() {
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(px, kSize.width.round(),
            kSize.height.round(), ui.PixelFormat.rgba8888, c.complete);
        return c.future;
      }))!;
      final eaten = events.where((e) => (e['frame'] as int) <= f).length;
      for (final e in events) {
        if (e['frame'] == f) {
          r.events.add({'time': r.frames / kFps, 'sound': 'eat'});
        }
      }
      final score = start + eaten;
      final now = f / kFps;
      final recent = [
        for (final tr in turns)
          if ((tr['frame'] as int) <= f &&
              now - (tr['frame'] as int) / kFps < TapRings.life)
            (tr['turn'] as int, now - (tr['frame'] as int) / kFps),
      ];
      final t = sceneFrame / kFps;
      final sub = s.caption == 'intro' ? words['intro.${form.name}'] : null;
      final label = s.labelAt(ci, f);
      await r.frame(
        _host(
          r.key,
          form,
          Stack(children: [
            Positioned.fill(child: Frame(img)),
            // Интерфейс — в точках устройства, как в игре.
            Positioned.fill(
                child: Hud(score: score, best: math.max(score, kBest))),
            // Наложения ролика — в пикселях кадра 1920×1080.
            Positioned.fill(
              child: FittedBox(
                child: SizedBox.fromSize(
                  size: kSize,
                  child: Stack(children: [
                    if (form.name == 'phone')
                      Positioned.fill(
                          child: CustomPaint(painter: TapRings(recent))),
                    if (form.name == 'pc')
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 40,
                        child: Center(
                          child: ArrowKeys(
                            left: recent.any((x) => x.$1 < 0 && x.$2 < 0.22),
                            right: recent.any((x) => x.$1 > 0 && x.$2 < 0.22),
                          ),
                        ),
                      ),
                    // Подпись — над полем, в небе: середина кадра — это
                    // змейка и яблоко (в виде из глаз яблоко ровно там).
                    Positioned(
                      left: 40,
                      right: 40,
                      top: kSize.height * 0.19,
                      child: Center(
                          child: CenterCaption(words[s.caption]!,
                              sub: sub, t: t, until: s.hold)),
                    ),
                    if (s.swatch != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: kSize.height * 0.40,
                        child: Center(
                          child: Opacity(
                            opacity: ((t - 0.3) / 0.3).clamp(0.0, 1.0),
                            child: Transform.scale(
                                scale: 1.9,
                                child: Swatches(selected: s.swatch!)),
                          ),
                        ),
                      ),
                    if (label != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: form.name == 'pc' ? 170 : 60,
                        child: Center(child: Label(words[label]!)),
                      ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
        form.pixelRatio,
      );
      img.dispose();
      sceneFrame++;
    }
    await r.t.runAsync(dec.close);
  }
  await r.end('$out/${s.id}.json');
}

/// Концовка: остров со змейкой, логотип и подпись — как на баннере.
Future<void> recordEnd(Recorder r, VideoForm form, String lang, ui.Image keyart,
    String out) async {
  final words = kWords[lang]!;
  await r.begin('$out/07_end.mp4');
  const n = 3 * kFps;
  for (var f = 0; f < n; f++) {
    final t = f / kFps;
    final pop = Curves.easeOutBack.transform(((t - 0.1) / 0.45).clamp(0.0, 1.0));
    final tag = ((t - 0.5) / 0.35).clamp(0.0, 1.0);
    await r.frame(
      _host(
        r.key,
        form,
        FittedBox(
          child: SizedBox.fromSize(
            size: kSize,
            child: Stack(children: [
              Positioned.fill(
                // Приближение — к низу острова: так он не уходит за край.
                child: Transform.scale(
                  scale: 1 + 0.04 * t / 3,
                  alignment: const Alignment(0.25, 0.75),
                  child: Stack(children: [
                    // Облака главного экрана крупнее вдвое: небо рисуется
                    // в точках, а здесь пиксели кадра.
                    Positioned.fill(
                      child: FittedBox(
                        child: SizedBox(
                          width: kSize.width / 2,
                          height: kSize.height / 2,
                          child: const SkyBackdrop(seed: 3),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: RawImage(
                          image: keyart,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high),
                    ),
                  ]),
                ),
              ),
              Positioned(
                left: 110,
                top: 0,
                bottom: 0,
                width: 820,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Opacity(
                      opacity: pop.clamp(0.0, 1.0),
                      child: Transform.scale(
                          scale: 0.7 + 0.3 * pop,
                          child: const Logo(width: 760)),
                    ),
                    const SizedBox(height: 40),
                    Opacity(
                      opacity: tag,
                      child: Transform.translate(
                        offset: Offset(0, 20 * (1 - tag)),
                        child: Tagline(words['end']!, size: 44),
                      ),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
      form.pixelRatio,
    );
  }
  await r.end('$out/07_end.json');
}

void main() {
  testWidgets('store videos', (t) async {
    await loadFonts(t);
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    gTimeOfDay.value = 2;
    SeasonClock.override = Season.summer;
    final env = Platform.environment;
    final forms = env['FORMS']?.split(',');
    final langs = env['LANGS']?.split(',') ?? const ['ru', 'en'];
    final only = env['ONLY'];
    final keyart = await loadImage(t, 'build/store/keyart/pc/keyart.png');
    final key = GlobalKey();
    final r = Recorder(t, key);
    for (final form in kForms) {
      if (forms != null && !forms.contains(form.name)) continue;
      t.view.physicalSize = form.logical;
      for (final lang in langs) {
        final out = 'build/store/video/${form.name}/$lang';
        for (final s in kScenes) {
          if (only != null && !s.id.startsWith(only)) continue;
          await recordScene(r, form, lang, s, out);
          // ignore: avoid_print
          print('WROTE $out/${s.id}.mp4 (${r.frames} кадров)');
        }
        if (only == null || '07_end'.startsWith(only)) {
          await recordEnd(r, form, lang, keyart, out);
          // ignore: avoid_print
          print('WROTE $out/07_end.mp4');
        }
      }
    }
    await t.pumpWidget(const SizedBox());
  }, timeout: Timeout.none);
}
