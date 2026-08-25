# ============================================================================
# НЕБО 360° — эквиректангулярные панорамы для Environment.panoramaAsset
# ============================================================================
# По панораме НА УРОВЕНЬ (не на тип окружения): палитра неба обязана сшиваться
# с туманом и фоном конкретного уровня, а шестой уровень — ночная пустыня в
# палитре классики, дневному закату там делать нечего.
#
# Всё процедурно: вертикальный градиент в цветах уровня, солнце/луна, облака
# из тайлящегося по долготе value-шума, звёзды, у лавы — дымные клубы и
# багровое зарево от «моря» снизу.
#
# Запуск: python3 tools/make_skies.py  → assets/sky/*.png (1024×512)
import math
import random
import os

from PIL import Image

W, H = 1024, 512
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sky")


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
             glow_band=None, seed=1):
    """[top]→[mid]→[horizon] над горизонтом, [below] под ним (виден редко —
    почти всё закрывает равнина). sun=(lon01, lat01, размер) — светило;
    glow_band=(цвет, сила) — зарево у горизонта (лава)."""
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


# ── Панорамы: цвета — из палитр уровней (bgTop/bgBottom/fog) ────────────────
# Уровень 1 «Пруд» (вода, день): голубое небо, кучевые облака, солнце.
make_sky("sky_lvl0", top=hx(0x1E4A73), mid=hx(0x2B5F8A), horizon=hx(0x7FB6D9),
         below=hx(0x5E8FB0), sun=(0.68, 0.16, 0.05),
         sun_color=(255, 244, 214), clouds=0.42, seed=11)

# Уровень 2 «Лес» (сумерки): тёмная зелень, редкие облака, низкое солнце.
make_sky("sky_lvl1", top=hx(0x0E2233), mid=hx(0x16324A), horizon=hx(0x2E5D50),
         below=hx(0x1B3A2A), sun=(0.25, 0.30, 0.035),
         sun_color=(255, 214, 160), clouds=0.30,
         cloud_color=(184, 200, 196), seed=22)

# Уровень 3 «Каньон» (закат): фиолетовый зенит, оранжевый горизонт,
# большое низкое солнце.
make_sky("sky_lvl2", top=hx(0x3B2F4E), mid=hx(0x6E4468), horizon=hx(0xB77B4C),
         below=hx(0x6E4E3A), sun=(0.5, 0.40, 0.075),
         sun_color=(255, 208, 150), clouds=0.26,
         cloud_color=(226, 176, 142), seed=33)

# Уровень 4 «Льды»: бледное холодное небо, перистая дымка, гало солнца.
make_sky("sky_lvl3", top=hx(0x274C66), mid=hx(0x5E88A6), horizon=hx(0x9FC6DC),
         below=hx(0x9FC6DC), sun=(0.6, 0.14, 0.03),
         sun_color=(240, 248, 252), clouds=0.5,
         cloud_color=(226, 238, 246), seed=44)

# Уровень 5 «Лава»: пепельное небо, дымные клубы, багровое зарево от моря.
make_sky("sky_lvl4", top=hx(0x120A0E), mid=hx(0x1A0F14), horizon=hx(0x6E2A1C),
         below=hx(0x3A1A14), clouds=0.5, cloud_color=(52, 34, 34),
         glow_band=(hx(0xFF5A20), 0.65), seed=55)

# Уровень 6 «Ночная пустыня» (палитра классики): звёзды, луна, тонкие облака.
make_sky("sky_lvl5", top=hx(0x0A1830), mid=hx(0x10233B), horizon=hx(0x244B63),
         below=hx(0x16273B), stars=0.8, moon=(0.72, 0.18, 0.028),
         clouds=0.2, cloud_color=(58, 84, 104), seed=66)

# Классика: «неон в ночи» — глубокая ночь, звёзды, лёгкое бирюзовое свечение
# у горизонта (перекликается с уголками арены).
make_sky("sky_classic", top=hx(0x081422), mid=hx(0x0E1E31), horizon=hx(0x1B3A4A),
         below=hx(0x0F2E36), stars=1.0,
         glow_band=(hx(0x2BB8A8), 0.14), seed=77)
