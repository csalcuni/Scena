#!/usr/bin/env python3
"""Rigenera le icone di Scena per Android, iOS e web dal master del logo.

Il master (tool/scena-icon-master.png) e' il nuovo marchio: pellicola a forma
di S su fondo oro, senza lo sfondo scuro e senza angoli arrotondati "cotti"
nell'immagine. I sistemi operativi applicano le proprie maschere.

Uso:
    python3 tool/generate_icons.py

Dipendenze: Pillow (pip install Pillow)
"""

from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
MASTER = Path(__file__).resolve().parent / "scena-icon-master.png"

GOLD = (231, 189, 77)
DARK = (20, 23, 28)
GOLD_LUM = sum(GOLD) / 3
DARK_LUM = sum(DARK) / 3

# Frazione dell'altezza della tela occupata dalla S nelle varianti "safe zone".
ADAPTIVE_SCALE = 0.52   # Android: cerchio di sicurezza 72/108 dp (66,7%)
MASKABLE_SCALE = 0.62   # Web maskable: cerchio di sicurezza 80%


def s_layer(master: Image.Image) -> Image.Image:
    """Estrae la S come RGBA trasparente, separandola dall'oro di fondo."""
    gray = ImageOps.grayscale(master)
    lut = [
        max(0, min(255, round((GOLD_LUM - value) / (GOLD_LUM - DARK_LUM) * 255)))
        for value in range(256)
    ]
    alpha = gray.point(lut).point(lambda value: 0 if value < 10 else value)
    layer = Image.new("RGBA", master.size, DARK + (0,))
    layer.putalpha(alpha)
    return layer


def place_s(layer: Image.Image, canvas: int, scale: float) -> Image.Image:
    """Ridimensiona la S e la centra in una tela trasparente."""
    film = layer.crop(layer.getchannel("A").getbbox())
    width, height = film.size
    target_height = round(canvas * scale)
    target_width = round(width * target_height / height)
    film = film.resize((target_width, target_height), Image.LANCZOS)
    out = Image.new("RGBA", (canvas, canvas), (0, 0, 0, 0))
    out.alpha_composite(film, ((canvas - target_width) // 2, (canvas - target_height) // 2))
    return out


def on_gold(size: int, layer: Image.Image | None = None) -> Image.Image:
    """Fondo oro pieno, con il livello dato eventualmente sovrapposto."""
    out = Image.new("RGBA", (size, size), GOLD + (255,))
    if layer is not None:
        if layer.size != (size, size):
            layer = layer.resize((size, size), Image.LANCZOS)
        out.alpha_composite(layer.convert("RGBA"))
    return out.convert("RGB")


def save_rgb(image: Image.Image, path: Path, size: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.LANCZOS).convert("RGB").save(path, optimize=True)


def save_rgba(image: Image.Image, path: Path, size: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.LANCZOS).save(path, optimize=True)


def main() -> None:
    master = Image.open(MASTER).convert("RGB")
    if master.size != (1024, 1024):
        raise SystemExit(f"Master non valido: atteso 1024x1024, trovato {master.size}")
    film = s_layer(master)
    full = on_gold(1024, master)

    android_res = ROOT / "android/app/src/main/res"
    ios_icons = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    web = ROOT / "web"

    # Android: icone legacy (il launcher applica la maschera) ...
    for density, size in [("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                          ("xxhdpi", 144), ("xxxhdpi", 192)]:
        save_rgb(full, android_res / f"mipmap-{density}/ic_launcher.png", size)
        save_rgb(full, android_res / f"mipmap-{density}/ic_launcher_round.png", size)

    # ... e icone adattive (foreground trasparente + sfondo oro).
    for density, size in [("mdpi", 108), ("hdpi", 144), ("xhdpi", 216),
                          ("xxhdpi", 288), ("xxxhdpi", 432)]:
        save_rgba(
            place_s(film, 432, ADAPTIVE_SCALE),
            android_res / f"mipmap-{density}/ic_launcher_foreground.png",
            size,
        )

    # iOS: icona quadra piena, senza angoli arrotondati ne' trasparenza.
    for name, size in [
        ("Icon-App-20x20@1x.png", 20), ("Icon-App-20x20@2x.png", 40),
        ("Icon-App-20x20@3x.png", 60), ("Icon-App-29x29@1x.png", 29),
        ("Icon-App-29x29@2x.png", 58), ("Icon-App-29x29@3x.png", 87),
        ("Icon-App-40x40@1x.png", 40), ("Icon-App-40x40@2x.png", 80),
        ("Icon-App-40x40@3x.png", 120), ("Icon-App-60x60@2x.png", 120),
        ("Icon-App-60x60@3x.png", 180), ("Icon-App-76x76@1x.png", 76),
        ("Icon-App-76x76@2x.png", 152), ("Icon-App-83.5x83.5@2x.png", 167),
        ("Icon-App-1024x1024@1x.png", 1024),
    ]:
        save_rgb(full, ios_icons / name, size)

    # Web: favicon, apple-touch-icon e PWA "any" usano il marchio intero.
    save_rgb(full, web / "favicon.png", 32)
    for name, size in [("Icon-180.png", 180), ("Icon-192.png", 192), ("Icon-512.png", 512)]:
        save_rgb(full, web / "icons" / name, size)

    # PWA maskable: la S rientra nel cerchio di sicurezza (80%).
    for size in (192, 512):
        save_rgb(on_gold(size, place_s(film, size, MASKABLE_SCALE)),
                 web / "icons" / f"Icon-maskable-{size}.png", size)

    print("Icone Android, iOS e web rigenerate.")


if __name__ == "__main__":
    main()
