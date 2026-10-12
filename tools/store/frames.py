"""Съёмка 3D-кадров игры видеокартой для материалов Google Play.

Готовит задание для integration_test/store_frames_test.dart (настоящее
приложение на macOS, Metal), запускает его и забирает результат:

  shots — PNG в build/store/frames/<имя>.png (+ .json: счёт, длина змейки);
  clips — ролики build/store/clips/<имя>.mp4 (+ .json: кто что съел и когда).

Песочница macOS пускает приложение только в его временную папку, поэтому
задание и кадры живут там (CONTAINER). Ролики идут не файлами, а сырыми
кадрами через именованный канал (FIFO): приложение пишет, ffmpeg читает и
сразу жмёт почти без потерь — на диске не копятся гигабайты кадров.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import threading
import time

ROOT = Path(__file__).resolve().parents[2]
BUILD = ROOT / 'build/store'
CONTAINER = Path.home() / 'Library/Containers/com.example.snake/Data/tmp/snake_store'
TEST = 'integration_test/store_frames_test.dart'


def _encode(name, out, stop):
    """Ждёт размер кадра и читает канал ролика [name] в [out]."""
    dims = CONTAINER / f'{name}.dims'
    while not dims.exists():
        if stop.is_set():
            return
        time.sleep(0.2)
    w, h = dims.read_text().split('x')
    spec = json.loads((CONTAINER / f'{name}.spec').read_text())
    fps = spec['fps']
    # Снято крупнее, чем нужно, — уменьшаем сразу: края ровнее, чем у кадра
    # в размер ролика.
    scale = (['-vf', 'scale=%d:%d:flags=lanczos' % tuple(spec['video'])]
             if 'video' in spec else [])
    out.parent.mkdir(parents=True, exist_ok=True)
    # Промежуточный файл: почти без потерь и с полным цветом (4:4:4) — поверх
    # него ещё рисуются счёт и надписи, и потом ролик жмётся второй раз.
    subprocess.run(
        ['ffmpeg', '-v', 'error', '-y',
         '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', f'{w}x{h}', '-r', str(fps),
         '-i', str(CONTAINER / f'{name}.fifo'), *scale,
         '-c:v', 'libx264', '-preset', 'medium', '-crf', '8',
         '-pix_fmt', 'yuv444p', str(out)],
        check=True)


def run(shots=(), clips=(), timeout=3600):
    """Снять [shots] и [clips] (списки словарей задания, см. тест)."""
    shutil.rmtree(CONTAINER, ignore_errors=True)
    CONTAINER.mkdir(parents=True)
    (CONTAINER / 'job.json').write_text(
        json.dumps({'shots': list(shots), 'clips': list(clips)}))
    stop = threading.Event()
    threads = []
    for c in clips:
        if c.get('dry'):
            continue
        os.mkfifo(CONTAINER / f"{c['name']}.fifo")
        (CONTAINER / f"{c['name']}.spec").write_text(json.dumps(c))
        t = threading.Thread(target=_encode, args=(
            c['name'], BUILD / 'clips' / f"{c['name']}.mp4", stop))
        t.start()
        threads.append(t)
    try:
        log = BUILD / 'frames.log'
        log.parent.mkdir(parents=True, exist_ok=True)
        with open(log, 'w') as f:
            p = subprocess.run(['flutter', 'test', TEST, '-d', 'macos'],
                               cwd=ROOT, stdout=f, stderr=subprocess.STDOUT,
                               timeout=timeout)
        # Ошибка в tearDown после готовых кадров (клавиатура, окно без
        # фокуса) кадров не портит — судим по метке «done».
        if not (CONTAINER / 'done').exists():
            tail = log.read_text().splitlines()[-40:]
            raise SystemExit('съёмка не дошла до конца (код %s):\n%s'
                             % (p.returncode, '\n'.join(tail)))
    finally:
        stop.set()
        for t in threads:
            t.join()
    out = BUILD / 'frames'
    out.mkdir(parents=True, exist_ok=True)
    for s in shots:
        for ext in ('png', 'json'):
            shutil.copy(CONTAINER / f"{s['name']}.{ext}", out)
    for c in clips:
        dst = BUILD / ('probe' if c.get('dry') else 'clips')
        dst.mkdir(parents=True, exist_ok=True)
        shutil.copy(CONTAINER / f"{c['name']}.json", dst)
    print('кадры ->', out)


def _rate(meta):
    """Насколько удачен отрывок: съеденные яблоки и подальше от края поля
    (у края камера упирается в кусты). Разбилась змейка — не годится."""
    heads, g = meta['heads'], meta['grid']
    if not heads or heads[-1] == [-1, -1]:
        return float('-inf')
    walls = [min(x, z, g - 1 - x, g - 1 - z) for x, z in heads]
    near = sum(1 for d in walls if d <= 1)
    return (3 * len(meta['events']) + 2 * sum(min(d, 4) for d in walls) / len(walls)
            - 0.02 * near)


def best_seeds(clips, tries=12):
    """Для каждого ролика — посев, при котором он выходит лучше всего."""
    probes = [dict(c, name=f"{c['name']}__{k}", seed=k, dry=True)
              for c in clips for k in range(1, tries + 1)]
    run([], probes, timeout=3000)
    out = {}
    for c in clips:
        scored = []
        for k in range(1, tries + 1):
            meta = json.loads((BUILD / 'probe' / f"{c['name']}__{k}.json").read_text())
            scored.append((_rate(meta), k, len(meta['events'])))
        r, k, eats = max(scored)
        print(f"{c['name']}: посев {k} (оценка {r:.2f}, яблок {eats})")
        out[c['name']] = k
    return out
