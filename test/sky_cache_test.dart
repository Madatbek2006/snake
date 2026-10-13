import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/time_of_day.dart';
import 'package:snake/state/sky_store.dart';

/// Смешанное небо (час между двумя ключевыми моментами суток) считается
/// один раз, а не при каждой сборке мира: окно на главной, партия и снова
/// окно просят его подряд, а пересчёт — полтора миллиона пикселей, после
/// которых сборка дольше 0,2 с и показывает экран загрузки.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('смешанное небо считается один раз на одно время', () async {
    final day = DateTime(2026, 10, 13);
    DayLook? mixed, other;
    for (var m = 0.0; m < 24 * 60; m += 5) {
      final l = DayLook.at(m, day);
      if (l.skyA != l.skyB && l.skyMix > 0.2 && l.skyMix < 0.8) {
        if (mixed == null) {
          mixed = l;
        } else if (l.skyKey != mixed.skyKey && l.skyA != mixed.skyA) {
          other = l;
          break;
        }
      }
    }
    expect(mixed, isNotNull, reason: 'нет часа со смесью двух небес');
    expect(other, isNotNull);

    final a = await skyFor(mixed!);
    expect(a, isNotNull, reason: 'небо не загрузилось — проверять нечего');
    final again = await skyFor(DayLook.at(
        // Та же минута — тот же ключ.
        _minuteOf(mixed, day),
        day));
    expect(identical(again, a), isTrue, reason: 'смесь посчитана заново');

    // Другое время — другое небо, а не залежавшееся.
    final b = await skyFor(other!);
    expect(identical(b, a), isFalse, reason: 'новому часу отдано старое небо');
  }, timeout: const Timeout(Duration(minutes: 2)));
}

double _minuteOf(DayLook look, DateTime day) {
  for (var m = 0.0; m < 24 * 60; m += 5) {
    if (DayLook.at(m, day).skyKey == look.skyKey) return m;
  }
  throw StateError('нет минуты');
}
