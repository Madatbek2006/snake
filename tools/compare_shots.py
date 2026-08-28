#!/usr/bin/env python3
"""Парное сравнение двух кадров: где и насколько они разошлись.

Инструмент, которым разобраны почти все находки по рендеру. Смысл его в одном:
отвечать на вопрос «правка дошла до кадра?» ЧИСЛОМ, а не впечатлением. Ноль
различающихся пикселей — это ответ «не дошла», и его ни с чем не спутать.

    python3 tools/compare_shots.py до.png после.png

Что печатает и зачем:

  различных пикселей  главный ответ. 0.000% при заведомо изменённом входе
                      означает, что правка до кадра НЕ ДОШЛА — так ловились
                      незаданный shadingMode и затёртый патч материалов;
  область различий    прямоугольник, куда попали все различия. Если правили
                      тело змейки, а разошёлся весь кадр — сравниваются разные
                      сцены (например, съехало яблоко: пользуйтесь randomSeed);
  верх / низ          проба ОРИЕНТАЦИИ. Гистограмма перевёрнутый кадр не ловит
                      в принципе — у зеркального отражения она та же. В этой
                      сцене верх тёмный, низ освещённый, поэтому отношение
                      заметно больше единицы; меньше — кадр перевёрнут;
  срез / белых        сколько пикселей упёрлось в потолок. «Срез» на исправной
                      картинке означает, что света не спадают, а обрезаются.

Зависимость одна — Pillow. numpy намеренно не используется: на этой машине он
в системный python не ставится, а ради сравнения кадров разводить venv незачем.
"""
import sys

from PIL import Image, ImageChops


def stats(img, name):
    n = img.width * img.height
    lum = img.convert('L')
    hist = lum.histogram()
    total = sum(i * c for i, c in enumerate(hist))

    def pct(q):
        acc = 0
        for v, c in enumerate(hist):
            acc += c
            if acc >= n * q:
                return v
        return 255

    r, g, b = img.split()
    # Срез: хоть один канал упёрся в 255 — берём максимум по каналам.
    mx = ImageChops.lighter(ImageChops.lighter(r, g), b)
    clipped = mx.histogram()[255]
    # Белые: ВСЕ каналы >= 250, то есть минимум по каналам уже там.
    mn = ImageChops.darker(ImageChops.darker(r, g), b)
    white = sum(mn.histogram()[250:])

    # Ориентация: верхняя треть против нижней.
    top = lum.crop((0, 0, img.width, img.height // 3))
    bot = lum.crop((0, 2 * img.height // 3, img.width, img.height))

    def mean(x):
        h = x.histogram()
        return sum(i * c for i, c in enumerate(h)) / max(1, sum(h))

    print(f'  {name:<7} сред={total / n:6.2f}  p50={pct(.5):3d} p90={pct(.9):3d} '
          f'p99={pct(.99):3d} макс={lum.getextrema()[1]:3d}  '
          f'срез={100 * clipped / n:.4f}%  белых={100 * white / n:.4f}%  '
          f'низ/верх={mean(bot) / max(1e-9, mean(top)):.2f}')


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    a = Image.open(sys.argv[1]).convert('RGB')
    b = Image.open(sys.argv[2]).convert('RGB')
    if a.size != b.size:
        print(f'✗ разные размеры: {a.size} и {b.size} — сравнивать нечего')
        return 1
    n = a.width * a.height

    print(f'{sys.argv[1]}  ->  {sys.argv[2]}   {a.width}x{a.height}')
    stats(a, 'до')
    stats(b, 'после')

    d = ImageChops.difference(a, b)
    dr, dg, db = d.split()
    dmax = ImageChops.lighter(ImageChops.lighter(dr, dg), db)
    hd = dmax.histogram()
    same = hd[0]
    print(f'  различных пикселей {100 * (n - same) / n:7.3f}%   '
          f'макс |Δ| канала {dmax.getextrema()[1]}   '
          f'сред |Δ| {sum(i * c for i, c in enumerate(hd)) / n:.3f}')
    print(f'  область различий   {dmax.getbbox()}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
