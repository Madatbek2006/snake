import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/season.dart';
import 'package:snake/game/season_paint.dart';

/// Перекраска в фоновом потоке — та же картинка, что на месте: тот же
/// пиксель в пиксель, а не «похоже». И пиксели возвращаются в ТУ ЖЕ
/// текстуру, а не в копию, которую никто не рисует.
void main() {
  test('в фоне — пиксель в пиксель как на месте', () async {
    const w = 96, h = 64;
    Uint32List sample() {
      final px = Uint32List(w * h);
      for (var i = 0; i < px.length; i++) {
        // Пёстрая зелень и не только: тон бежит по всему кругу.
        final r = (i * 37) & 0xFF, g = (i * 11 + 90) & 0xFF, b = (i * 5) & 0xFF;
        px[i] = 0xFF000000 | (b << 16) | (g << 8) | r;
      }
      return px;
    }

    for (final season in [Season.autumn, Season.winter, Season.spring]) {
      for (final grass in [false, true]) {
        final a = sample(), b = sample();
        await paintSeasonInPlace(
          SeasonPaintJob(a, w, h, grass: grass, season: season, seed: 42),
        );
        await paintSeasonOffThread(
          SeasonPaintJob(b, w, h, grass: grass, season: season, seed: 42),
        );
        expect(b, a, reason: '$season, трава=$grass: в фоне вышло другое');
        expect(
          b,
          isNot(sample()),
          reason: '$season, трава=$grass: перекраска не дошла до пикселей',
        );
      }
    }
  });

  test('цвета острова не уехали: отпечатки перекраски', () async {
    // Отпечатки сняты с перекраски ДО её ускорения (2026-10-13: убраны
    // кортежи и вложенные функции на каждый пиксель). Ускорение обязано
    // давать ту же картинку пиксель в пиксель; поменяли цвета нарочно —
    // переснимите отпечатки и посмотрите остров глазами.
    const w = 512, h = 384;
    const gold = {
      ('spring', false): 0x7be40c58,
      ('spring', true): 0x6d0ad2b0,
      ('summer', false): 0x522c9dc5,
      ('summer', true): 0x522c9dc5,
      ('autumn', false): 0x8de6b162,
      ('autumn', true): 0x68d69316,
      ('winter', false): 0x5aa0032,
      ('winter', true): 0x208362ce,
    };
    for (final season in Season.values) {
      for (final grass in [false, true]) {
        final px = Uint32List(w * h);
        var r = 12345;
        for (var i = 0; i < px.length; i++) {
          r = (r * 1103515245 + 12345) & 0x7FFFFFFF;
          px[i] = 0xFF000000 | (r & 0xFFFFFF);
        }
        await paintSeasonInPlace(
          SeasonPaintJob(px, w, h, grass: grass, season: season, seed: 1234),
        );
        var f = 0x811C9DC5;
        for (final v in px) {
          f = ((f ^ v) * 0x01000193) & 0xFFFFFFFF;
        }
        expect(
          f,
          gold[(season.name, grass)],
          reason: '${season.name}, трава=$grass: перекраска дала другие цвета',
        );
      }
    }
  });
}
