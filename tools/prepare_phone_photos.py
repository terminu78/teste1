"""Prepara as fotos da galeria do celular: foto (lado maior 900) e miniatura quadrada (256).

Uso: python3 tools/prepare_phone_photos.py pasta_de_origem   (requer pillow)
Lê os arquivos em ordem alfabética e grava art/phone/photo_NN.jpg e thumb_NN.jpg.
"""
import sys
from pathlib import Path

from PIL import Image, ImageOps

OUT = Path(__file__).resolve().parent.parent / "art/phone"
BACK = (32, 30, 46)


def flat(path):
    im = Image.open(path).convert("RGBA")
    base = Image.new("RGBA", im.size, BACK + (255,))
    return Image.alpha_composite(base, im).convert("RGB")


def main(folder):
    files = sorted(p for p in Path(folder).iterdir() if p.suffix.lower() in (".png", ".jpg", ".jpeg"))
    OUT.mkdir(parents=True, exist_ok=True)
    for i, path in enumerate(files, 1):
        im = flat(path)
        big = im.copy()
        big.thumbnail((900, 900), Image.LANCZOS)
        big.save(OUT / f"photo_{i:02d}.jpg", quality=82, optimize=True)
        ImageOps.fit(im, (256, 256), Image.LANCZOS).save(OUT / f"thumb_{i:02d}.jpg", quality=80, optimize=True)
    print(len(files), "fotos")


if __name__ == "__main__":
    main(sys.argv[1])
