import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/season.dart';
import 'package:snake/game/time_of_day.dart';
import 'package:snake/ui/widgets.dart';

/// Небо меню идёт за часами: днём голубое без звёзд, ночью тёмное с луной, и
/// выбор времени в настройках перекрашивает уже открытый экран — без
/// перехода между экранами.
///
/// SKY_OUT=<папка> — сохранить снимки (sky_<минута>.png) для глаза.
void main() {
  const size = Size(390, 844);

  tearDown(() {
    DayLook.overrideMinute = null;
    SeasonClock.override = null;
  });

  Future<ByteData> shoot(
    WidgetTester tester,
    GlobalKey key,
    String name,
  ) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = (await tester.runAsync(() => boundary.toImage()))!;
    final out = Platform.environment['SKY_OUT'];
    if (out != null) {
      final png = (await tester.runAsync(
        () => img.toByteData(format: ui.ImageByteFormat.png),
      ))!;
      File('$out/sky_$name.png').writeAsBytesSync(png.buffer.asUint8List());
    }
    return (await tester.runAsync(
      () => img.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
  }

  // Красный канал в точке (доли экрана).
  int red(ByteData px, double fx, double fy) {
    final x = (size.width * fx).round(), y = (size.height * fy).round();
    return px.getUint8((y * size.width.round() + x) * 4);
  }

  // Средняя яркость верхней полосы неба.
  double topLuma(ByteData px) {
    var sum = 0.0;
    final w = size.width.round();
    for (var x = 0; x < w; x++) {
      final o = (4 * w + x) * 4;
      sum += px.getUint8(o) + px.getUint8(o + 1) + px.getUint8(o + 2);
    }
    return sum / (3 * w);
  }

  Future<GlobalKey> pump(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: SkyBackdrop(seed: 3),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1)); // градиент доехал
    return key;
  }

  testWidgets('день — светлое небо без луны, ночь — тёмное с луной', (
    tester,
  ) async {
    DayLook.overrideMinute = 12 * 60;
    final key = await pump(tester);
    final day = await shoot(tester, key, '720');
    DayLook.overrideMinute = 23 * 60 + 30;
    // Первый кадр запускает перелив цвета, второй — доводит его до конца.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final night = await shoot(tester, key, '1410');

    // Луна стоит в (0.8, 0.11): ночью там почти белый диск, днём — небо.
    expect(red(night, 0.8, 0.11), greaterThan(200));
    expect(red(day, 0.8, 0.11), lessThan(120));
    // Верх неба: днём светлый, ночью — тёмный. Ориентир — тот же замер днём.
    expect(topLuma(night), lessThan(topLuma(day) * 0.35));
    // Смена часа в настройках перекрасила УЖЕ открытый экран (слушатель
    // DayLook.changes, а не следующий переход).
  });

  testWidgets('закат — тёплый низ неба, не голубой', (tester) async {
    DayLook.overrideMinute = 18 * 60 + 15;
    final key = await pump(tester);
    final px = await shoot(tester, key, '1095');
    final w = size.width.round(), y = size.height.round() - 3;
    var r = 0, b = 0;
    for (var x = 0; x < w; x += 7) {
      final o = (y * w + x) * 4;
      r += px.getUint8(o);
      b += px.getUint8(o + 2);
    }
    expect(r, greaterThan(b), reason: 'низ закатного неба остался голубым');
  });

  testWidgets('зимой в меню идёт снег, летом не падает ничего', (tester) async {
    int moved(ByteData a, ByteData b) {
      var n = 0;
      for (var i = 0; i < a.lengthInBytes; i += 4) {
        if (a.getUint32(i) != b.getUint32(i)) n++;
      }
      return n;
    }

    DayLook.overrideMinute = 12 * 60;
    SeasonClock.override = Season.winter;
    final key = await pump(tester);
    final w1 = await shoot(tester, key, 'winter1');
    await tester.pump(const Duration(milliseconds: 700));
    final w2 = await shoot(tester, key, 'winter2');
    // Снежинки сдвинулись — кадр через 0.7 с другой.
    expect(moved(w1, w2), greaterThan(200));

    SeasonClock.override = Season.summer;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final s1 = await shoot(tester, key, 'summer1');
    await tester.pump(const Duration(milliseconds: 700));
    final s2 = await shoot(tester, key, 'summer2');
    expect(moved(s1, s2), 0, reason: 'летом в меню что-то падает');
  });
}
