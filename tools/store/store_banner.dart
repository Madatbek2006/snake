// Графика Google Play из картинок игры:
//   • баннер 1024×500 — небо главного экрана с облаками, слева логотип
//     SNAKE 3D и подпись, справа парящий остров со змейкой (тот же, что на
//     иконке: tools/blender/store_keyart.py);
//   • баннер Google Play Игр на ПК 1920×1080 — то же без текста (Google
//     просит без надписей);
//   • логотип для ПК 600×400 на прозрачном — кладётся поверх баннера.
//
// Рисуется вдвое крупнее, build_store.py уменьшает: так ровнее края.
// Запуск: python3 tools/store/build_store.py banner

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snake/game/season.dart';
import 'package:snake/game/time_of_day.dart';
import 'package:snake/theme.dart';
import 'package:snake/ui/widgets.dart';

import 'store_art.dart';

/// Логотип игры (GameTitle с главного экрана), растянутый до [width].
class Logo extends StatelessWidget {
  const Logo({super.key, required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.contain,
          // Масштаб интерфейса — самый крупный: обводка и тень логотипа
          // считаются от него и при растяжении остаются в пропорции.
          child: MediaQuery(
            data: const MediaQueryData(size: Size(1600, 1000)),
            child: const GameTitle(),
          ),
        ),
      );
}

/// Подпись в кремовой плашке с тёмной обводкой — как подсказки в игре.
class Tagline extends StatelessWidget {
  const Tagline(this.text, {super.key, required this.size});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(
            horizontal: size * 0.9, vertical: size * 0.42),
        decoration: BoxDecoration(
          color: const Color(0xF2FFF7E6),
          borderRadius: BorderRadius.circular(size * 1.2),
          border: Border.all(color: kOutline, width: size * 0.14),
          boxShadow: [
            BoxShadow(
                color: const Color(0x33000000),
                blurRadius: size * 0.5,
                offset: Offset(0, size * 0.2)),
          ],
        ),
        child: Text(text, style: rubik(size, weight: 800, color: kInk)),
      );
}

/// Небо и облака главного экрана, ясный летний полдень.
Widget sky(int seed) => SkyBackdrop(seed: seed);

/// Остров со змейкой (прозрачный рендер) на небе.
Widget scene(ui.Image keyart, int seed) => Stack(children: [
      Positioned.fill(child: sky(seed)),
      Positioned.fill(
        child: RawImage(
            image: keyart, fit: BoxFit.cover, filterQuality: FilterQuality.high),
      ),
    ]);

const _taglines = {
  'ru': 'Классическая змейка в 3D',
  'en': 'The classic snake game in 3D',
};

void main() {
  testWidgets('banner', (t) async {
    await loadFonts(t);
    addTearDown(t.view.reset);
    // Ясный летний день: небо меню и погода берутся из времени суток и
    // года, а снимок не должен зависеть от того, когда его сделали.
    DayLook.overrideMinute = 12 * 60 + 30;
    SeasonClock.override = Season.summer;
    final env = Platform.environment;
    final dir = env['OUT'] ?? 'build/store';
    final seed = int.parse(env['SEED'] ?? '7');
    final keyart = await loadImage(t, 'build/store/keyart/banner/keyart.png');

    for (final MapEntry(key: lang, value: text) in _taglines.entries) {
      await render(
        t,
        const Size(1024, 500),
        Stack(children: [
          Positioned.fill(child: scene(keyart, seed)),
          Positioned(
            left: 40,
            top: 0,
            bottom: 0,
            width: 440,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Logo(width: 400),
                const SizedBox(height: 22),
                Tagline(text, size: 23),
              ],
            ),
          ),
        ]),
        '$dir/banner_$lang.png',
        pixelRatio: 2,
      );
    }

    // ПК: тот же остров на всю карточку, без единой надписи.
    final pc = await loadImage(t, 'build/store/keyart/pc/keyart.png');
    await render(t, const Size(960, 540), scene(pc, seed),
        '$dir/pc_feature_graphic.png', pixelRatio: 2);

    // Логотип для ПК: островок с иконки над надписью, фон прозрачный.
    final icon = await loadImage(t, 'tools/icon/L_mini_ring.png');
    await render(
      t,
      const Size(600, 400),
      Column(children: [
        const SizedBox(height: 4),
        SizedBox(
          width: 250,
          height: 230,
          child: RawImage(
              image: icon, fit: BoxFit.cover, filterQuality: FilterQuality.high),
        ),
        const SizedBox(height: 6),
        const Logo(width: 520),
      ]),
      '$dir/pc_logo.png',
      pixelRatio: 2,
    );
  });
}
