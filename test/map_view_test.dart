import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math_64.dart';

import 'package:snake/game/snake_game.dart';
import 'package:snake/models/snake_view.dart';
import 'package:snake/state/model_store.dart';

/// ============================================================================
/// ВИД «ВСЯ КАРТА СВЕРХУ» — КАК 2D-ЗМЕЙКА, ТОЛЬКО В 3D
/// ============================================================================
///
/// Обещание игроку: камера НЕ ДВИГАЕТСЯ, смотрит строго вниз, север поля
/// сверху экрана, всё поле с кромкой видно целиком — на любом размере поля и
/// любой форме экрана, и сверху остаётся место под счёт, снизу — под
/// подсказку.
///
/// Проверяется настоящей камерой игры после её же update, а не формулой
/// высоты: формула могла бы быть верной, а камера — всё равно ходить за
/// головой.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Всё — одной проверкой: игра грузит модели через rootBundle, а его кэш
  // обещаний из зоны одной проверки следующей не отвечает (повисла бы).
  test('карта сверху: стоит на месте, смотрит вниз, поле целиком', () async {
    await loadSnakeModel();

    Vector3 ndc(SnakeGame g, Vector3 p) {
      final v = Vector4(p.x, p.y, p.z, 1)
        ..applyMatrix4(g.camera3d.viewProjection(g.size.x / g.size.y));
      return Vector3(v.x / v.w, v.y / v.w, v.z / v.w);
    }

    // Экраны — альбомные: телефон 20:9 и планшет 16:10.
    for (final screen in [Vector2(844, 390), Vector2(1280, 800)]) {
      for (final cells in const [11, 27]) {
        final why = 'поле $cells, экран ${screen.x}×${screen.y}';
        final g = SnakeGame(
            view: SnakeView.map, classicSize: cells, randomSeed: 1);
        g.size = screen;
        await g.onLoad();
        g.update(1 / 60);

        final eye = g.camera3d.eye.clone(), look = g.camera3d.lookAt.clone();
        // Строго вниз.
        expect(eye.x, closeTo(look.x, 1e-9), reason: why);
        expect(eye.z, closeTo(look.z, 1e-9), reason: why);
        expect(eye.y, greaterThan(look.y + 5), reason: why);

        // Север (−Z) — вверх экрана, восток (+X) — вправо.
        final c = ndc(g, Vector3(0, 0, 0));
        expect(ndc(g, Vector3(0, 0, -3)).y, greaterThan(c.y + 0.01),
            reason: '$why: север не сверху');
        expect(ndc(g, Vector3(3, 0, 0)).x, greaterThan(c.x + 0.01),
            reason: '$why: восток не справа');

        // Поле с кромкой — целиком в кадре, крупное и не под счётом и
        // кнопками в верхних углах (подсказка снизу через несколько секунд
        // после старта уходит — низ экрана поле может занимать).
        final geo = g.geoForTest;
        final hw = geo.halfW + 1.6, hd = geo.halfD + 1.6;
        var left = double.infinity, right = -double.infinity;
        var top = double.infinity, bottom = -double.infinity;
        for (final (x, z) in [(-hw, -hd), (hw, -hd), (-hw, hd), (hw, hd)]) {
          final p = ndc(g, Vector3(x, 0, z));
          // В точки экрана: y вниз.
          final sx = (p.x + 1) / 2 * screen.x, sy = (1 - p.y) / 2 * screen.y;
          if (sx < left) left = sx;
          if (sx > right) right = sx;
          if (sy < top) top = sy;
          if (sy > bottom) bottom = sy;
        }
        expect(left, greaterThan(0), reason: '$why: поле за левым краем');
        expect(right, lessThan(screen.x), reason: '$why: поле за правым краем');
        expect(top, greaterThan(0), reason: '$why: поле за верхним краем');
        expect(bottom, lessThan(screen.y), reason: '$why: поле за нижним краем');
        expect((bottom - top) / screen.y, greaterThan(0.75),
            reason: '$why: поле мелкое');
        // Счёт и кнопки — как в GamePage: отступ 14, кнопка 50, счёт и
        // рекорд (~75 каждый) — в масштабе интерфейса.
        final k = (screen.y / 400).clamp(0.9, 1.6);
        final hudBottom = (14 + 50 + 4) * k;
        final hudLeft = (14 + 50 + 10 + 75 + 8 + 75) * k;
        final hudRight = screen.x - (14 + 50) * k;
        final underHud = top < hudBottom && (left < hudLeft || right > hudRight);
        expect(underHud, isFalse,
            reason: '$why: поле легло под счёт или кнопку паузы '
                '(поле ${left.round()}…${right.round()} × сверху ${top.round()}, '
                'счёт до ${hudLeft.round()}, низ углов ${hudBottom.round()})');

        // Туман отодвинут за поле: иначе с высоты всё было бы в дымке.
        expect(g.renderer3d.fogStart, greaterThan(eye.y + 10), reason: why);

        // Змейка ползёт — камера стоит. 50 кадров — четыре шага: от центра
        // малого поля до стены их пять, змейка жива всё время.
        final head = g.bodyForTest.first;
        for (var i = 0; i < 50; i++) {
          g.update(1 / 60);
        }
        expect(g.bodyForTest.first, isNot(head),
            reason: '$why: змейка не сдвинулась — проверять нечего');
        expect(g.gameOver.value, isFalse, reason: why);
        expect(g.camera3d.eye, eye, reason: '$why: камера сдвинулась');
        expect(g.camera3d.lookAt, look, reason: '$why: камера повернулась');

        // Экран сменил размер (поворот планшета, окно на ПК) — камера сразу
        // на новом месте, а не плывёт к нему.
        // Уже квадрата: поле упирается в ширину, камера обязана подняться.
        g.size = Vector2(screen.y * 0.9, screen.y);
        g.update(1 / 60);
        final moved = g.camera3d.eye.clone();
        expect(moved, isNot(eye), reason: '$why: размер экрана не учтён');
        for (var i = 0; i < 10; i++) {
          g.update(1 / 60);
        }
        expect(g.camera3d.eye, moved, reason: '$why: камера плывёт');
        g.size = screen;
        g.update(1 / 60);

        if (cells == 11 && screen.x == 844) {
          // Уход с карты возвращает туман, и камера снова
          // ходит за головой (новая партия — чтобы змейке было куда ползти).
          g.restart();
          g.setView(SnakeView.thirdPerson);
          g.update(1 / 60);
          expect(g.renderer3d.fogStart, g.graphics.fogStart);
          final e3 = g.camera3d.eye.clone();
          for (var i = 0; i < 30; i++) {
            g.update(1 / 60);
          }
          expect(g.camera3d.eye, isNot(e3),
              reason: 'третье лицо перестало следовать за змейкой');
        }
        g.onRemove();
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
