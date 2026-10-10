#!/usr/bin/env python3
"""
============================================================================
ИКОНКА ИГРЫ — все размеры для всех платформ из одного рендера
============================================================================

Вход — рендер мини-острова (вариант «Л», выбран владельцем 2026-10-11):
    tools/icon/L_mini_ring.png  (2048², прозрачный фон)
делает его tools/blender/icon_study.py:
    Blender --background ~/Blender/snacke_model.blend \\
        --python tools/blender/icon_study.py -- tools/icon L 2048

Здесь к острову добавляются небо игры (те же kSkyTop/kSkyMid/kSkyLow, что у
заставки), облака и плашка «3D» как у логотипа в игре, и всё раскладывается
по платформам:

  • Android 8+ — АДАПТИВНАЯ иконка: фон (небо) и передний план (остров с
    плашкой) отдельными слоями 108dp. Лаунчер вырезает из слоя видимые 72dp
    своей формой (круг, капля, скруглённый квадрат), а гарантированно видна
    только середина диаметром 66dp — поэтому остров и плашка лежат в ней.
  • Android 7 — обычная иконка со скруглёнными углами.
  • iOS — квадраты без прозрачности (система скругляет сама; альфа-канал
    App Store не принимает).
  • macOS — скруглённая плитка с полями и тенью, как у системных приложений.
  • Веб — favicon, иконки 192/512 и «маскируемые» (содержимое в центре).
  • Windows — app_icon.ico со всеми размерами.
  • Play Store — 512² без маски (маску накладывает магазин).

Запуск:  python3 tools/make_icons.py
"""
import json
import os
import random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "tools", "icon", "L_mini_ring.png")
FONT = os.path.join(ROOT, "assets", "fonts", "Rubik.ttf")
M = 1024  # сторона мастер-картинок

SKY_TOP, SKY_MID, SKY_LOW = (0x2F, 0x8F, 0xF0), (0x6C, 0xC0, 0xFF), (0xCD, 0xEB, 0xFF)
BADGE_HI, BADGE_LO, BADGE_INK = (0xA6, 0xEE, 0x64), (0x52, 0xBE, 0x31), (0x18, 0x45, 0x10)


def out(*p):
    return os.path.join(ROOT, *p)


# ── Слои ─────────────────────────────────────────────────────────────────────
def sky(n):
    """Небо игры: kSkyTop → kSkyMid (55%) → kSkyLow."""
    im = Image.new("RGB", (n, n))
    d = ImageDraw.Draw(im)
    for y in range(n):
        t = y / n
        a, b, u = (SKY_TOP, SKY_MID, t / 0.55) if t < 0.55 else \
            (SKY_MID, SKY_LOW, (t - 0.55) / 0.45)
        d.line([(0, y), (n, y)], fill=tuple(int(a[i] + (b[i] - a[i]) * u) for i in range(3)))
    return im.convert("RGBA")


def cloud(im, cx, cy, s):
    """Пухлое облако, как на заставке: белые круги с голубоватым низом."""
    n = im.size[0]
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    blobs = [(-1.1, 0.25, 0.65), (-0.4, -0.2, 0.85), (0.45, -0.1, 0.8),
             (1.15, 0.25, 0.6), (0, 0.35, 0.7)]
    pts = [(cx * n + dx * s * n, cy * n + dy * s * n, r * s * n) for dx, dy, r in blobs]
    for x, y, r in pts:
        d.ellipse([x - r, y - r + r * 0.18, x + r, y + r + r * 0.18], fill=(200, 226, 250, 255))
    for x, y, r in pts:
        d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 255))
    im.alpha_composite(layer)


def island():
    """Рендер острова, обрезанный по силуэту."""
    im = Image.open(SRC).convert("RGBA")
    return im.crop(im.split()[3].getbbox())


def paste_island(im, isl, width, cx, cy):
    """Остров шириной [width] (доля стороны) с центром в (cx, cy)."""
    n = im.size[0]
    w = int(n * width)
    h = int(isl.size[1] * w / isl.size[0])
    s = isl.resize((w, h), Image.LANCZOS)
    im.alpha_composite(s, (int(cx * n - w / 2), int(cy * n - h / 2)))


def badge(im, cx, cy, w, ang=-9):
    """Плашка «3D» как у логотипа в игре: зелёный градиент, тёмная кайма,
    белые буквы с обводкой. Размеры — доли стороны картинки."""
    n = im.size[0]
    cx, cy, w = cx * n, cy * n, w * n
    h = w * 0.68
    layer = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    pad = w * 0.04
    d.rounded_rectangle([cx - w / 2 - pad, cy - h / 2 - pad, cx + w / 2 + pad,
                         cy + h / 2 + pad * 1.8], radius=w * 0.19, fill=BADGE_INK + (255,))
    g = Image.new("RGBA", (int(w), int(h)))
    gd = ImageDraw.Draw(g)
    for y in range(int(h)):
        u = y / h
        gd.line([(0, y), (w, y)], fill=tuple(
            int(BADGE_HI[i] + (BADGE_LO[i] - BADGE_HI[i]) * u) for i in range(3)) + (255,))
    m = Image.new("L", (int(w), int(h)), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=w * 0.15, fill=255)
    layer.paste(g, (int(cx - w / 2), int(cy - h / 2)), m)
    f = ImageFont.truetype(FONT, int(w * 0.51))
    try:
        f.set_variation_by_axes([900])
    except Exception:
        pass
    d.text((cx, cy - h * 0.02), "3D", font=f, fill=(255, 255, 255, 255), anchor="mm",
           stroke_width=max(1, int(w * 0.04)), stroke_fill=BADGE_INK + (255,))
    layer = layer.rotate(ang, center=(cx, cy), resample=Image.BICUBIC)
    im.alpha_composite(layer)


def master_square():
    """Полная иконка-квадрат: небо, облака, остров, плашка."""
    im = sky(M)
    for c in [(0.15, 0.15, 0.06), (0.86, 0.91, 0.07), (0.12, 0.88, 0.055)]:
        cloud(im, *c)
    paste_island(im, island(), 0.80, 0.50, 0.54)
    badge(im, 0.78, 0.19, 0.245)
    return im


# Адаптивная иконка Android: слой 108dp, видно 72dp (2/3), гарантированно —
# круг 66dp (0.61). Содержимое переднего плана держим внутри этого круга.
def adaptive_background():
    im = sky(M)
    for c in [(0.30, 0.30, 0.045), (0.72, 0.76, 0.05)]:
        cloud(im, *c)
    return im


def adaptive_foreground():
    im = Image.new("RGBA", (M, M), (0, 0, 0, 0))
    paste_island(im, island(), 0.58, 0.50, 0.535)
    badge(im, 0.645, 0.345, 0.15)
    return im


def rounded(im, radius=0.2237):
    n = im.size[0]
    m = Image.new("L", im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, n - 1, n - 1], radius=int(n * radius), fill=255)
    o = Image.new("RGBA", im.size, (0, 0, 0, 0))
    o.paste(im, (0, 0), m)
    return o


def mac_tile(sq):
    """macOS (Big Sur и новее): плитка 824/1024 со скруглением и тенью."""
    tile = 824
    t = rounded(sq.resize((tile, tile), Image.LANCZOS), radius=0.2237)
    canvas = Image.new("RGBA", (M, M), (0, 0, 0, 0))
    sh = Image.new("RGBA", (M, M), (0, 0, 0, 0))
    a = t.split()[3].point(lambda v: int(v * 0.35))
    sh.paste((0, 0, 0, 255), ((M - tile) // 2, (M - tile) // 2 + 12), a)
    sh = sh.filter(ImageFilter.GaussianBlur(14))
    canvas.alpha_composite(sh)
    canvas.alpha_composite(t, ((M - tile) // 2, (M - tile) // 2))
    return canvas


def save(im, path, size, rgb=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    s = im.resize((size, size), Image.LANCZOS)
    (s.convert("RGB") if rgb else s).save(path)


def main():
    sq = master_square()
    bg, fg = adaptive_background(), adaptive_foreground()

    # ── Android ──
    dens = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    res = out("android", "app", "src", "main", "res")
    legacy = rounded(sq, radius=0.18)
    for name, k in dens.items():
        save(legacy, os.path.join(res, f"mipmap-{name}", "ic_launcher.png"), int(48 * k))
        save(bg, os.path.join(res, f"mipmap-{name}", "ic_launcher_background.png"), int(108 * k))
        save(fg, os.path.join(res, f"mipmap-{name}", "ic_launcher_foreground.png"), int(108 * k))
    os.makedirs(os.path.join(res, "mipmap-anydpi-v26"), exist_ok=True)
    with open(os.path.join(res, "mipmap-anydpi-v26", "ic_launcher.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<!-- Адаптивная иконка: небо фоном, остров с плашкой «3D» —\n'
                '     передним планом (tools/make_icons.py). -->\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
                '</adaptive-icon>\n')
    save(sq, out("tools", "icon", "play_store_512.png"), 512, rgb=True)

    # ── iOS ──
    ios = out("ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    for img in json.load(open(os.path.join(ios, "Contents.json")))["images"]:
        if "filename" not in img:
            continue
        px = int(round(float(img["size"].split("x")[0]) * int(img["scale"][0])))
        save(sq, os.path.join(ios, img["filename"]), px, rgb=True)

    # ── macOS ──
    mac = out("macos", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    tile = mac_tile(sq)
    for img in json.load(open(os.path.join(mac, "Contents.json")))["images"]:
        if "filename" not in img:
            continue
        px = int(round(float(img["size"].split("x")[0]) * int(img["scale"][0])))
        save(tile, os.path.join(mac, img["filename"]), px)

    # ── Веб ──
    web = out("web")
    save(rounded(sq), os.path.join(web, "favicon.png"), 32)
    save(sq, os.path.join(web, "icons", "Icon-192.png"), 192)
    save(sq, os.path.join(web, "icons", "Icon-512.png"), 512)
    mask = bg.copy()
    mask.alpha_composite(fg)
    save(mask, os.path.join(web, "icons", "Icon-maskable-192.png"), 192)
    save(mask, os.path.join(web, "icons", "Icon-maskable-512.png"), 512)

    # ── Windows ──
    ico = out("windows", "runner", "resources", "app_icon.ico")
    rounded(sq, radius=0.18).save(ico, sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])

    # Мастеры — для проверки и магазинов.
    sq.convert("RGB").save(out("tools", "icon", "icon_master_1024.png"))
    a = bg.copy()
    a.alpha_composite(fg)
    a.save(out("tools", "icon", "android_adaptive_preview_1024.png"))
    print("готово")


if __name__ == "__main__":
    main()
