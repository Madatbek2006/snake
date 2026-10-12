#!/usr/bin/env python3
"""Материалы Google Play для Snake 3D — из настоящей игры.

    python3 tools/store/build_store.py            # всё
    python3 tools/store/build_store.py banner     # баннер, картинка и логотип ПК
    python3 tools/store/build_store.py screens    # скриншоты: телефон, планшеты, ПК
    python3 tools/store/build_store.py video      # ролики: телефон и ПК, ru и en

Как устроено:
  • 3D-кадры игры снимает видеокарта: integration_test/store_frames_test.dart
    (настоящее приложение на macOS) — см. frames.py;
  • главную картинку (остров со змейкой, как на иконке) рисует Blender:
    tools/blender/store_keyart.py;
  • надписи, счёт, кнопки, небо и рамки — виджеты самой игры в flutter test:
    tools/store/store_*.dart;
  • этот скрипт превращает всё в то, что берёт Play Console: PNG без
    прозрачности (кроме логотипа ПК), MP4 H.264 + AAC — в store/play/.

Нужны Flutter, Blender, ffmpeg и Pillow.
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import frames  # noqa: E402

ROOT = frames.ROOT
BUILD = frames.BUILD
PLAY = ROOT / 'store/play'
BLENDER = '/Applications/Blender.app/Contents/MacOS/Blender'
# Модель головы — работа автора; скрипты её только читают и не сохраняют.
BLEND = Path.home() / 'Blender/snacke_model.blend'


def flutter_test(path, **env):
    subprocess.run(['flutter', 'test', '--reporter', 'expanded', path],
                   cwd=ROOT, env={**os.environ, **env}, check=True)


def blender(script, *args):
    subprocess.run([BLENDER, '--background', str(BLEND), '--python',
                    str(ROOT / script), '--', *map(str, args)],
                   cwd=ROOT, check=True, stdout=subprocess.DEVNULL)


def png(src, dst, size=None, alpha=False):
    """PNG для Play Console: без прозрачности (кроме логотипа ПК) и, если
    задано, уменьшенный до [size] — рисуется крупнее, чтобы края были ровнее."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    im = Image.open(src)
    if size and im.size != size:
        im = im.resize(size, Image.LANCZOS)
    (im if alpha else im.convert('RGB')).save(dst, optimize=True)


def banner():
    keyart = BUILD / 'keyart'
    blender('tools/blender/store_keyart.py', keyart / 'banner', '2048x1000', -0.27)
    blender('tools/blender/store_keyart.py', keyart / 'pc', '3840x2160', -0.17, 'pc')
    flutter_test('tools/store/store_banner.dart', SEED='3')
    for lang in ('ru', 'en'):
        png(BUILD / f'banner_{lang}.png',
            PLAY / f'feature_graphic_1024x500_{lang}.png', (1024, 500))
    png(BUILD / 'pc_feature_graphic.png',
        PLAY / 'pc_feature_graphic_1920x1080.png', (1920, 1080))
    png(BUILD / 'pc_logo.png', PLAY / 'pc_logo_600x400.png', (600, 400),
        alpha=True)
    shutil.copy(ROOT / 'tools/icon/play_store_512.png',
                PLAY / 'play_store_icon_512.png')
    print('баннер, картинка и логотип ПК ->', PLAY)


def screens():
    import scenes
    frames.run(list(scenes.shots()), [], timeout=1800)
    flutter_test('tools/store/store_screens.dart')
    out = PLAY / 'screenshots'
    # Набор рисуется заново целиком: что больше не рисуется — уходит.
    shutil.rmtree(out, ignore_errors=True)
    src = BUILD / 'screens'
    for f in sorted(src.rglob('*.png')):
        png(f, out / f.relative_to(src))
    print('скриншоты ->', out)


def main():
    steps = {'banner': banner, 'screens': screens}
    todo = sys.argv[1:] or list(steps)
    for s in todo:
        steps[s]()


if __name__ == '__main__':
    main()
