import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart' show Vector2;

import 'package:snake/game/snake_game.dart';
import 'package:snake/state/model_store.dart';

/// В окошке цвета (витрина: змейка парит на прозрачном фоне) пятен-теней
/// нет: земли там нет, и пятна, сдвинутые по солнцу на невидимый пол,
/// висели над змейкой чёрными дырами (видно на планшете). В партии на
/// процессорном пути пятна остаются — без них змейка висит над полем.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Одной проверкой: игра грузит модели через rootBundle, а его кэш
  // обещаний следующей проверке не отвечает.
  test('пятна-тени: в витрине нет, в партии есть', () async {
    await loadSnakeModel();
    Future<int> shadows(SnakeGame g) async {
      g.size = Vector2(400, 200);
      await g.onLoad();
      for (var i = 0; i < 3; i++) {
        g.update(1 / 60);
      }
      final n = g.blobShadowsForTest;
      g.onRemove();
      return n;
    }

    expect(await shadows(SnakeGame(demo: true)), 0,
        reason: 'в витрине пятна висят в воздухе');
    // В проверке видеокарты нет — значит процессорный путь, пятна нужны.
    expect(await shadows(SnakeGame()), greaterThan(0),
        reason: 'в партии на процессорном пути пятен нет — замер вслепую');
  });
}
