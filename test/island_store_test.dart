import 'package:flutter_test/flutter_test.dart';

import 'package:snake/game/season.dart';
import 'package:snake/state/classic_island_store.dart';

/// Остров читается кусками КОНВЕЙЕРОМ (следующий кусок — пока красится
/// текущий). Здесь — что конвейер ничего не потерял и не перепутал и что
/// отказ чтения даёт честный null, а не повисшую загрузку.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Одной проверкой: кэш rootBundle из зоны одной проверки следующей не
  // отвечает.
  test(
    'остров: все куски по порядку, зимой перекрашен; нет файла — null',
    () async {
      final summer = (await loadSeasonalIsland(11, Season.summer))!;
      final names = [for (final p in summer) p.materialName];
      expect(names, [
        for (final c in const [
          'ground',
          'island',
          'field',
          'border',
          'border2',
          'near',
          'groves',
          'far',
        ])
          'classic_${c}_baked',
      ], reason: 'конвейер потерял или переставил куски');
      // Летние пиксели снимаем ДО зимней загрузки: остров в памяти один, и
      // зимний — уже другие картинки.
      final summerGround = summer.first.texture!.pixels.toList();

      final winter = (await loadSeasonalIsland(11, Season.winter))!;
      expect(winter.length, summer.length);
      final winterGround = winter.first.texture!.pixels;
      var changed = 0;
      for (var i = 0; i < summerGround.length; i++) {
        if (summerGround[i] != winterGround[i]) changed++;
      }
      expect(
        changed / summerGround.length,
        greaterThan(0.3),
        reason: 'зимой трава не перекрашена',
      );

      // Поля такого размера нет — загрузка честно говорит «нет».
      expect(await loadSeasonalIsland(13, Season.winter), isNull);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
