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
from array import array
import json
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


# --- ролики ---------------------------------------------------------------------

RATE = 48000
FADE = 0.3   # плавный переход между сценами, с
SFX = 0.9    # громкость хруста


def decode(path):
    """Звук как 48 кГц моно (через ffmpeg)."""
    raw = subprocess.run(
        ['ffmpeg', '-v', 'error', '-i', str(path), '-f', 's16le', '-ac', '1',
         '-ar', str(RATE), '-'], check=True, capture_output=True).stdout
    a = array('h')
    a.frombytes(raw)
    if sys.byteorder != 'little':
        a.byteswap()
    return a


def mix(events, total, out):
    """Хруст яблока там, где змейка его съела. Музыки в игре нет — и в
    ролике только её звук."""
    n = round(total * RATE)
    track = [0.0] * n
    eat = decode(ROOT / 'assets/sfx/eat.wav')
    for e in events:
        start = round(e['time'] * RATE)
        for j, v in enumerate(eat):
            if start + j >= n:
                break
            track[start + j] += v * SFX
    peak = max(1.0, max(abs(v) for v in track))
    k = 0.89 * 32767 / peak
    pcm = array('h', (max(-32768, min(32767, round(v * k))) for v in track))
    if sys.byteorder != 'little':
        pcm.byteswap()
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar',
                    str(RATE), '-ac', '1', '-i', '-', str(out)],
                   input=pcm.tobytes(), check=True)


def loudnorm(wav, target=-15.0):
    """Громкость как у обычных роликов YouTube: сначала замер, потом ровный
    подъём всего звука (однопроходный сжимал бы его на лету)."""
    probe = subprocess.run(
        ['ffmpeg', '-hide_banner', '-i', str(wav), '-af',
         f'loudnorm=I={target}:TP=-1.5:LRA=11:print_format=json', '-f', 'null',
         '-'], check=True, capture_output=True, text=True).stderr
    m = json.loads(probe[probe.rindex('{'):probe.rindex('}') + 1])
    return (f'loudnorm=I={target}:TP=-1.5:LRA=11:linear=true:'
            f"measured_I={m['input_i']}:measured_TP={m['input_tp']}:"
            f"measured_LRA={m['input_lra']}:measured_thresh={m['input_thresh']}:"
            f"offset={m['target_offset']}")


def video(capture=True):
    import scenes
    if capture:
        # Посев каждого отрывка — пробой: где змейка ест чаще и держится
        # дальше от края поля. Потом сами отрывки — видеокартой.
        seeds = frames.best_seeds(scenes.CLIPS)
        frames.run([], [dict(c, seed=seeds[c['name']]) for c in scenes.CLIPS],
                   timeout=3600)
        if not (BUILD / 'keyart/pc/keyart.png').exists():
            blender('tools/blender/store_keyart.py', BUILD / 'keyart/pc',
                    '3840x2160', -0.17, 'pc')
        flutter_test('tools/store/store_video.dart')
    out_dir = PLAY / 'video'
    out_dir.mkdir(parents=True, exist_ok=True)
    yt = BUILD / 'youtube'
    yt.mkdir(parents=True, exist_ok=True)
    for form, lang in [(f, l) for f in ('phone', 'pc') for l in ('ru', 'en')]:
        src = BUILD / f'video/{form}/{lang}'
        clips = sorted(src.glob('[0-9][0-9]_*.mp4'))
        metas = [json.loads(c.with_suffix('.json').read_text()) for c in clips]
        # Где начинается каждая сцена, когда переходы их перекрывают.
        starts, t = [], 0.0
        for m in metas:
            starts.append(t)
            t += m['duration'] - FADE
        total = t + FADE
        events = [{**e, 'time': s + e['time']}
                  for s, m in zip(starts, metas) for e in m['events']]
        wav = BUILD / f'video/{form}_{lang}_audio.wav'
        mix(events, total, wav)

        inputs = []
        for c in clips:
            inputs += ['-i', str(c)]
        chain, last = [], '0:v'
        for i in range(1, len(clips)):
            chain.append(f'[{last}][{i}:v]xfade=transition=fade:'
                         f'duration={FADE}:offset={starts[i]:.4f}[x{i}]')
            last = f'x{i}'
        name = 'snake3d_promo' + ('_pc' if form == 'pc' else '')
        out = out_dir / f'{name}_{lang}.mp4'
        subprocess.run([
            'ffmpeg', '-y', '-hide_banner', '-loglevel', 'error', *inputs,
            '-i', str(wav), '-filter_complex', ';'.join(chain),
            '-map', f'[{last}]', '-map', f'{len(clips)}:a',
            '-c:v', 'libx264', '-preset', 'slow', '-crf', '17',
            '-profile:v', 'high', '-pix_fmt', 'yuv420p', '-r', str(60),
            '-af', loudnorm(wav),
            '-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-ac', '2',
            '-shortest', '-movflags', '+faststart', str(out),
        ], check=True)
        # Копия для загрузки на YouTube через браузер (предел — 10 МБ):
        # два прохода на заданный поток, чтобы точно влезть.
        light = yt / out.name
        kbps = int(9.3 * 8192 / total) - 160
        for npass in (1, 2):
            subprocess.run([
                'ffmpeg', '-y', '-hide_banner', '-loglevel', 'error', '-i',
                str(out), '-c:v', 'libx264', '-preset', 'slow', '-b:v',
                f'{kbps}k', '-pass', str(npass), '-passlogfile',
                str(yt / 'pass'), '-pix_fmt', 'yuv420p',
                *(['-an', '-f', 'mp4', os.devnull] if npass == 1 else
                  ['-c:a', 'aac', '-b:a', '128k', '-movflags', '+faststart',
                   str(light)])], check=True)
        subprocess.run([
            'ffmpeg', '-y', '-hide_banner', '-loglevel', 'error', '-i',
            str(out), '-vf', 'fps=1/2.5,scale=-2:216,tile=5x2', '-frames:v',
            '1', str(BUILD / f'video/{form}_{lang}_sheet.jpg'),
        ], check=True)
        print(f'ролик -> {out} ({total:.1f} с), для YouTube -> {light} '
              f'({light.stat().st_size / 1e6:.1f} МБ)')


def main():
    steps = {'banner': banner, 'screens': screens, 'video': video}
    if sys.argv[1:] == ['video', '--join-only']:
        return video(capture=False)
    todo = sys.argv[1:] or list(steps)
    for s in todo:
        steps[s]()


if __name__ == '__main__':
    main()
