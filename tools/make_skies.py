# ============================================================================
# НЕБО 360° — эквиректангулярные панорамы для Environment.panoramaAsset
# ============================================================================
# Всё процедурно: вертикальный градиент в цветах уровня, солнце/луна, облака
# из тайлящегося по долготе value-шума, звёзды, у лавы — дымные клубы и
# багровое зарево от «моря» снизу.
#
# Запуск: python3 tools/make_skies.py  → assets/sky/*.png (1024×512)
import math
import random
import os
import sys

from PIL import Image

W, H = 1024, 512
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sky")
# Имена панорам из командной строки — пересобрать только их:
#   python3 tools/make_skies.py sky_classic
ONLY = set(sys.argv[1:])


def lerp(a, b, t):
    return a + (b - a) * t


def mix(c1, c2, t):
    return tuple(round(lerp(c1[i], c2[i], t)) for i in range(3))


def hx(v):
    return ((v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF)


class Noise:
    """Value-шум, ТАЙЛЯЩИЙСЯ по X (долгота циклична — шов панорамы невидим)."""

    def __init__(self, seed, cells_x, cells_y):
        rnd = random.Random(seed)
        self.cx, self.cy = cells_x, cells_y
        self.g = [[rnd.random() for _ in range(cells_x)]
                  for _ in range(cells_y + 1)]

    def at(self, u, v):
        # u ∈ [0,1) по долготе (wrap), v ∈ [0,1] по широте (кламп).
        x = (u % 1.0) * self.cx
        y = min(max(v, 0.0), 1.0) * self.cy
        xi, yi = int(x), min(int(y), self.cy - 1)
        fx, fy = x - xi, y - yi
        fx = fx * fx * (3 - 2 * fx)
        fy = fy * fy * (3 - 2 * fy)
        g = self.g
        a = g[yi][xi % self.cx]
        b = g[yi][(xi + 1) % self.cx]
        c = g[yi + 1][xi % self.cx]
        d = g[yi + 1][(xi + 1) % self.cx]
        return lerp(lerp(a, b, fx), lerp(c, d, fx), fy)


def fbm(noises, u, v):
    s, amp, total = 0.0, 1.0, 0.0
    for n in noises:
        s += n.at(u, v) * amp
        total += amp
        amp *= 0.55
    return s / total


def make_sky(name, *, top, mid, horizon, below, sun=None, sun_color=None,
             clouds=0.0, cloud_color=(255, 255, 255), stars=0.0, moon=None,
             glow_band=None, abyss=None, seed=1):
    """[top]→[mid]→[horizon] над горизонтом, [below] под ним (виден редко —
    почти всё закрывает равнина). sun=(lon01, lat01, размер) — светило;
    glow_band=(цвет, сила) — зарево у горизонта (лава).
    abyss=(цвет облаков, густота) — что ПОД горизонтом: звёзды (если есть) и
    внизу, а под самым горизонтом море облаков. Для парящего острова
    классики: под ним видно небо, а не пол."""
    if ONLY and name not in ONLY:
        return
    rnd = random.Random(seed)
    cloud_noise = [Noise(seed + i, 12 * (2 ** i), 6 * (2 ** i))
                   for i in range(3)]
    img = Image.new("RGB", (W, H))
    px = img.load()

    star_field = []
    if stars > 0:
        for _ in range(int(stars * 900)):
            star_field.append((rnd.randrange(W), rnd.randrange(int(H * 0.46)),
                               0.35 + rnd.random() * 0.65))
    if abyss is not None:
        # Под горизонтом звёзды реже и тусклее: смотрим сквозь дымку облаков.
        for _ in range(int(stars * 520)):
            star_field.append((rnd.randrange(W),
                               rnd.randrange(int(H * 0.64), H - 2),
                               0.25 + rnd.random() * 0.4))
    sea_noise = [Noise(seed + 10 + i, 10 * (2 ** i), 4 * (2 ** i))
                 for i in range(3)]

    for y in range(H):
        v = y / (H - 1)          # 0 — зенит, 0.5 — горизонт, 1 — надир
        for x in range(W):
            u = x / W
            if v < 0.5:
                t = v / 0.5
                c = mix(top, mid, t * t) if t < 1 else mid
                c = mix(c, horizon, max(0.0, (t - 0.55) / 0.45) ** 1.5)
            else:
                c = mix(horizon, below, min(1.0, (v - 0.5) / 0.18))

            if glow_band is not None and 0.34 < v:
                gcol, gpow = glow_band
                k = math.exp(-abs(v - 0.52) * 9.0) * gpow
                c = mix(c, gcol, min(1.0, k))

            if sun is not None and v < 0.62:
                slon, slat, size = sun
                du = min(abs(u - slon), 1 - abs(u - slon)) * 2  # wrap
                dv = (v - slat) * 1.0
                d = math.hypot(du, dv)
                k = math.exp(-(d * d) / (size * size))
                halo = math.exp(-d / (size * 3.5)) * 0.35
                c = mix(c, sun_color, min(1.0, k + halo))

            if clouds > 0 and 0.16 < v < 0.55:
                n = fbm(cloud_noise, u, v * 2.0)
                den = max(0.0, n - (1.0 - clouds)) / clouds
                # У горизонта облака тают (перспективная дымка).
                den *= min(1.0, (0.55 - v) / 0.12)
                if den > 0:
                    shade = mix(cloud_color,
                                tuple(int(cc * 0.75) for cc in cloud_color),
                                n)
                    c = mix(c, shade, min(0.85, den * 1.3))

            if abyss is not None and 0.5 < v < 0.86:
                scol, sden = abyss
                n = fbm(sea_noise, u, (v - 0.5) * 3.0)
                # Гуще всего чуть ниже горизонта, к надиру рассеивается.
                band = math.exp(-((v - 0.58) / 0.09) ** 2)
                den = max(0.0, n - (1.0 - sden)) / sden * band
                if den > 0:
                    c = mix(c, scol, min(0.8, den * 1.4))

            px[x, y] = c

    if moon is not None:
        mlon, mlat, mr = moon
        cx0, cy0 = int(mlon * W), int(mlat * H)
        r = int(mr * H)
        for dy in range(-3 * r, 3 * r):
            for dx in range(-3 * r, 3 * r):
                x, y = (cx0 + dx) % W, cy0 + dy
                if not 0 <= y < H:
                    continue
                d = math.hypot(dx, dy) / r
                if d < 1.0:
                    px[x, y] = mix(px[x, y], (232, 238, 244),
                                   min(1.0, 1.6 - d))
                elif d < 3.0:
                    px[x, y] = mix(px[x, y], (200, 214, 226),
                                   0.25 * math.exp(-(d - 1) * 1.6))

    for (sx, sy, br) in star_field:
        # Звезда — блоб 2×2 (не одиночный пиксель: тот пропадает при пересборке
        # панорамы в кубмапу) + крестик-блик у ярких.
        for ox in (0, 1):
            for oy in (0, 1):
                x, y = (sx + ox) % W, sy + oy
                if 0 <= y < H:
                    px[x, y] = mix(px[x, y], (255, 255, 255),
                                   br * (1.0 if ox == oy == 0 else 0.7))
        if br > 0.7:
            for ox, oy in ((2, 0), (-1, 0), (0, 2), (0, -1)):
                x, y = (sx + ox) % W, sy + oy
                if 0 <= y < H:
                    px[x, y] = mix(px[x, y], (255, 255, 255), br * 0.45)

    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, f"{name}.png"), optimize=True)
    print(f"[sky] {name}.png")


# ── Панорама классики ───────────────────────────────────────────────────────
# Классика — ДЕНЬ над облаками: арена стоит на мультяшном парящем острове
# (tools/blender/build_classic_island.py). Сочный голубой сверху, светлый
# горизонт (с ним сшит туман игры), под горизонтом — море облаков.
make_sky("sky_classic", top=hx(0x2F8FF0), mid=hx(0x5DB4FF), horizon=hx(0xCDEBFF),
         below=hx(0xA9D6FA), clouds=0.32, cloud_color=(255, 255, 255),
         abyss=((255, 255, 255), 0.75), seed=77)
