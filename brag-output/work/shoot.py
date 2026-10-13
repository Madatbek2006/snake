"""Пересъёмка отрывков для ролика текущей версией игры, в свою папку."""
import json, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/store'))
import frames, scenes
frames.BUILD = Path(__file__).resolve().parent / 'shoot'
c = scenes.clip
P, T = scenes._PLAY, scenes._TURN
CLIPS = [
    c('v_intro', P, (7, 3), 240, 10, cells=15, view='third'),
    c('v_views', T, (4, 6), 300, 3, cells=15, view='third',
      views=[dict(at=100, view='map'), dict(at=200, view='top')]),
    c('v_night', P, (7, 3), 210, 10, cells=15, view='third', tod=5),
    c('v_spring', P, (7, 3), 85, 1, cells=15, view='third', season='spring'),
    c('v_autumn', T, (4, 6), 85, 6, cells=15, view='third', season='autumn'),
    c('v_winter', P, (7, 3), 85, 1, cells=15, view='third', season='winter'),
]
if __name__ == '__main__':
    frames.run([], CLIPS, timeout=3000)
    for cl in CLIPS:
        m = json.loads((frames.BUILD / 'clips' / f"{cl['name']}.json").read_text())
        print(cl['name'], 'яблоки', [round(e['frame'] / 60, 3) for e in m['events']],
              'конец головы', (m.get('heads') or [None])[-1])
