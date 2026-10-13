// Скриншоты Google Play: телефон, планшеты 7" и 10", ПК — в одном стиле.
// Сверху крупная подпись, под ней экран устройства с настоящим кадром игры
// (снят видеокартой: build/store/frames/<сцена>_<экран>.png) и интерфейсом
// игры поверх; фон — небо главного экрана в тот же час и сезон, что кадр.
//
// Интерфейс на экране — виджеты самой игры (кнопки, счёт, рекорд) в той же
// раскладке, что lib/ui/game_page.dart. Строку-подсказку внизу не рисуем:
// она по-русски, а у английских скриншотов экран должен быть без чужого
// языка.
//
// Запуск: python3 tools/store/build_store.py screens

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snake/game/season.dart';
import 'package:snake/models/snake_skin.dart';
import 'package:snake/state/settings_store.dart';
import 'package:snake/theme.dart';
import 'package:snake/ui/responsive.dart';
import 'package:snake/ui/widgets.dart';

import 'store_art.dart';

/// Экран устройства: логический размер (по нему раскладывается интерфейс
/// игры, как на настоящем устройстве) и толщина рамки, скругление.
class Screen {
  const Screen(this.name, this.logical, {required this.bezel, required this.radius});
  final String name;
  final Size logical;
  final double bezel, radius;
  double get aspect => logical.width / logical.height;
}

const kPhone = Screen('phone', Size(844, 390), bezel: 0.045, radius: 0.13);
const kTablet = Screen('tablet', Size(1280, 800), bezel: 0.05, radius: 0.06);
const kPc = Screen('pc', Size(1280, 720), bezel: 0.035, radius: 0.03);

/// Формат постера: экран и во сколько раз крупнее логических 960×540
/// рисуется картинка.
class Form {
  const Form(this.dir, this.screen, this.pixelRatio);
  final String dir;
  final Screen screen;
  final double pixelRatio;
}

const kForms = [
  Form('phone', kPhone, 2), // 1920×1080
  Form('tablet7', kTablet, 2.4), // 2304×1296
  Form('tablet10', kTablet, 3), // 2880×1620
  Form('pc', kPc, 2), // 1920×1080
];

/// Подпись: [title] — с выделенным словом [hi], [sub] — строка помельче.
class Words {
  const Words(this.title, this.hi, [this.sub]);
  final String title, hi;
  final String? sub;
}

class Poster {
  const Poster(this.id, this.scene,
      {required this.ru, required this.en, this.tod = 2, this.season = 'summer',
      this.ruPhone, this.enPhone, this.ruPc, this.enPc, this.hud = true,
      this.best = 0});
  final String id, scene;

  /// Рекорд на экране; счёт — по длине змейки в кадре.
  final int best;
  final Words ru, en;
  final Words? ruPhone, enPhone, ruPc, enPc;
  final int tod;
  final String season;
  final bool hud;

  Words words(String lang, Screen s) => switch ((lang, s.name)) {
        ('ru', 'pc') => ruPc ?? ru,
        ('en', 'pc') => enPc ?? en,
        ('ru', _) => ruPhone ?? ru,
        _ => enPhone ?? en,
      };
}

const kPosters = [
  Poster('01_play', 'play',
      best: 27,
      ru: Words('Классическая змейка в 3D', 'в 3D', 'Ешь яблоки и не врезайся'),
      en: Words('Classic snake in 3D', 'in 3D', "Eat apples, don't crash"),
      ruPhone: Words('Классическая змейка в 3D', 'в 3D',
          'Тап слева или справа — поворот'),
      enPhone: Words('Classic snake in 3D', 'in 3D', 'Tap left or right to turn'),
      // Без значков ← →: в шрифте игры их нет, вышли бы квадраты.
      ruPc: Words('Классическая змейка в 3D', 'в 3D',
          'Поворот — стрелками на клавиатуре'),
      enPc: Words('Classic snake in 3D', 'in 3D', 'Turn with the arrow keys')),
  Poster('02_long', 'long',
      best: 0,
      ru: Words('Расти всё длиннее', 'длиннее', 'С каждым яблоком'),
      en: Words('Grow longer and longer', 'longer', 'With every apple')),
  Poster('03_map', 'map',
      best: 56,
      ru: Words('Вся карта сверху, как в классике', 'Вся карта',
          'Три камеры на выбор'),
      en: Words('The whole map, like the classic', 'whole map',
          'Three camera views')),
  Poster('04_top', 'top',
      best: 56,
      ru: Words('Или сверху, за головой', 'сверху'),
      en: Words('Or from above, behind the head', 'from above')),
  Poster('05_night', 'night',
      best: 27,
      tod: 5,
      ru: Words('Ночью остров светится', 'светится',
          'День и ночь — по твоим часам'),
      en: Words('The island glows at night', 'glows',
          'Day and night follow your clock')),
  Poster('06_seasons', 'seasons',
      season: 'winter',
      hud: false,
      ru: Words('Четыре времени года', 'времени года',
          'Весна, лето, осень и зима — по календарю'),
      en: Words('Four seasons', 'seasons',
          'Spring, summer, autumn and winter — by the calendar')),
  Poster('07_skins', 'skins',
      best: 41,
      ru: Words('Выбери цвет змейки', 'цвет', 'Восемь расцветок и свой цвет'),
      en: Words("Pick your snake's color", 'color', 'Eight colors or your own')),
  Poster('08_huge', 'huge',
      hud: false,
      ru: Words('Поле на выбор', 'на выбор', 'От маленького до огромного'),
      en: Words('Choose your field', 'your field', 'From small to huge')),
];

const _kSeasonNames = {
  'ru': ['Весна', 'Лето', 'Осень', 'Зима'],
  'en': ['Spring', 'Summer', 'Autumn', 'Winter'],
};

/// Жёлтый для выделенного слова: ярко на небе любого часа, но не
/// красный — красное в игре значит яблоко.
const _kHi = Color(0xFFFFE066);

/// Надпись игровым шрифтом: белая с тёмной обводкой, слово [hi] — жёлтое.
class Caption extends StatelessWidget {
  const Caption(this.words, {super.key});
  final Words words;

  @override
  Widget build(BuildContext context) {
    final w = words;
    final i = w.title.indexOf(w.hi);
    final big = gameText(46, letterSpacing: 0.3);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(style: big, children: [
            TextSpan(text: w.title.substring(0, i)),
            TextSpan(text: w.hi, style: big.copyWith(color: _kHi)),
            TextSpan(text: w.title.substring(i + w.hi.length)),
          ]),
          textAlign: TextAlign.center,
          maxLines: 1,
        ),
        if (w.sub != null) ...[
          const SizedBox(height: 4),
          Text(w.sub!,
              style: gameText(21, color: kCream, weight: 800),
              textAlign: TextAlign.center,
              maxLines: 1),
        ],
      ],
    );
  }
}

/// Интерфейс игры поверх кадра — как в GamePage: слева сверху «домой», счёт
/// и рекорд, справа сверху пауза.
class Hud extends StatelessWidget {
  const Hud({super.key, required this.score, required this.best});
  final int score, best;

  @override
  Widget build(BuildContext context) {
    final k = context.ui.s;
    void none() {}
    return Stack(children: [
      Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: EdgeInsets.all(14 * k),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ChunkyIconButton(icon: Icons.home_rounded, onTap: none, size: 50 * k),
            SizedBox(width: 10 * k),
            CounterPill(
                icon: Icons.eco_rounded,
                iconColor: const Color(0xFFE8463C),
                value: '$score'),
            SizedBox(width: 8 * k),
            CounterPill(
                icon: Icons.emoji_events_rounded,
                iconColor: const Color(0xFFFFB524),
                value: '$best'),
          ]),
        ),
      ),
      Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: EdgeInsets.all(14 * k),
          child: ChunkyIconButton(
              icon: Icons.pause_rounded, tone: Tone.gold, onTap: none, size: 50 * k),
        ),
      ),
    ]);
  }
}

/// Экран игры в логических точках устройства: кадр и (если надо) интерфейс.
Widget gameScreen(Screen s, ui.Image frame, {int? score, int best = 0}) {
  return SizedBox.fromSize(
    size: s.logical,
    child: MediaQuery(
      data: MediaQueryData(size: s.logical),
      child: Stack(children: [
        Positioned.fill(child: Frame(frame)),
        if (score != null)
          Positioned.fill(
              child: Hud(score: score, best: best < score ? score : best)),
      ]),
    ),
  );
}

/// Устройство: тёмная рамка со скруглением, экран внутри.
class Device extends StatelessWidget {
  const Device({super.key, required this.screen, required this.height, required this.child});
  final Screen screen;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final b = height * screen.bezel;
    final inner = height - 2 * b;
    final r = height * screen.radius;
    return Container(
      width: inner * screen.aspect + 2 * b,
      height: height,
      padding: EdgeInsets.all(b),
      decoration: BoxDecoration(
        color: const Color(0xFF1F2430),
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: kOutline, width: 2.5),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r - b * 0.8),
        child: FittedBox(fit: BoxFit.fill, child: child),
      ),
    );
  }
}

/// Сетка 2×2 из четырёх времён года с подписями.
Widget seasonsGrid(Screen s, Map<String, ui.Image> frames, String lang) {
  final names = _kSeasonNames[lang]!;
  final half = Size(s.logical.width / 2, s.logical.height / 2);
  Widget tile(String key, String label) => SizedBox.fromSize(
        size: half,
        child: Stack(children: [
          Positioned.fill(child: Frame(frames[key]!)),
          Positioned(
            left: 0,
            right: 0,
            bottom: half.height * 0.07,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(
                    horizontal: half.height * 0.06, vertical: half.height * 0.02),
                decoration: BoxDecoration(
                  color: const Color(0xEEFFF7E6),
                  borderRadius: BorderRadius.circular(half.height),
                  border: Border.all(color: kOutline, width: half.height * 0.012),
                ),
                child: Text(label,
                    style: rubik(half.height * 0.09, weight: 800, color: kInk)),
              ),
            ),
          ),
        ]),
      );
  return SizedBox.fromSize(
    size: s.logical,
    child: Stack(children: [
      Column(children: [
        Row(children: [tile('spring', names[0]), tile('summer', names[1])]),
        Row(children: [tile('autumn', names[2]), tile('winter', names[3])]),
      ]),
      // Шов между четвертями — светлый, как стыки миров на баннере.
      Positioned(
        left: half.width - 1.5, top: 0, bottom: 0, width: 3,
        child: const ColoredBox(color: Color(0xE6FFFFFF)),
      ),
      Positioned(
        top: half.height - 1.5, left: 0, right: 0, height: 3,
        child: const ColoredBox(color: Color(0xE6FFFFFF)),
      ),
    ]),
  );
}

/// Ряд из всех расцветок змейки — под экраном постера «цвет».
class Swatches extends StatelessWidget {
  const Swatches({super.key, required this.selected});
  final int selected;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xF2FFF7E6),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: kOutline, width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 4)),
          ],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, s) in kSnakeSkins.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Container(
                width: i == selected ? 34 : 28,
                height: i == selected ? 34 : 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [s.bodyLight, s.bodyLight, s.bodyDark, s.bodyDark],
                    stops: const [0, 0.5, 0.5, 1],
                  ),
                  border: Border.all(
                      color: i == selected ? Colors.white : kOutline,
                      width: i == selected ? 3.5 : 2.5),
                  boxShadow: i == selected
                      ? const [BoxShadow(color: kOutline, spreadRadius: 2.5)]
                      : null,
                ),
              ),
            ),
        ]),
      );
}

void main() {
  testWidgets('store screenshots', (t) async {
    await loadFonts(t);
    addTearDown(t.view.reset);
    final env = Platform.environment;
    final out = env['OUT'] ?? 'build/store/screens';
    final only = env['ONLY'];
    final forms = env['FORMS']?.split(',');

    final cache = <String, ui.Image>{};
    Future<ui.Image> frame(String name) async =>
        cache[name] ??= await loadImage(t, 'build/store/frames/$name.png');
    Map<String, dynamic> info(String name) =>
        jsonDecode(File('build/store/frames/$name.json').readAsStringSync());

    for (final f in kForms) {
      if (forms != null && !forms.contains(f.dir)) continue;
      final s = f.screen;
      for (final p in kPosters) {
        if (only != null && !p.id.startsWith(only)) continue;
        // Небо постера — тот же час и сезон, что в кадре.
        gTimeOfDay.value = p.tod;
        SeasonClock.override = Season.values.byName(p.season);

        for (final lang in const ['ru', 'en']) {
          final name = '${p.scene}_${s.name}';
          final shown = p.scene == 'seasons'
              ? seasonsGrid(s, {
                  for (final k in ['spring', 'summer', 'autumn', 'winter'])
                    k: await frame('${k}_${s.name}'),
                }, lang)
              // Змейка начинает с пяти звеньев и растёт на одно с яблоком.
              : gameScreen(s, await frame(name),
                  score: p.hud ? (info(name)['length'] as int) - 5 : null,
                  best: p.best);
          final deviceH = s.name == 'phone' ? 372.0 : 392.0;
          await render(
            t,
            const Size(960, 540),
            Stack(children: [
              Positioned.fill(child: SkyBackdrop(seed: 3 + p.id.hashCode % 5)),
              Positioned(
                left: 20, right: 20, top: 18,
                child: Caption(p.words(lang, s)),
              ),
              Positioned(
                left: 0, right: 0, bottom: p.scene == 'skins' ? 34 : 22,
                child: Center(
                  child: Device(screen: s, height: deviceH, child: shown),
                ),
              ),
              if (p.scene == 'skins')
                const Positioned(
                  left: 0, right: 0, bottom: 12,
                  child: Center(child: Swatches(selected: 2)),
                ),
            ]),
            '$out/${f.dir}/$lang/${p.id}.png',
            pixelRatio: f.pixelRatio,
          );
        }
      }
    }
  }, timeout: Timeout.none);
}
