"""Recorta as poses extras (de costas e espacate) em art/leticia_poses.

Uso: python3 tools/cut_poses.py   (requer pillow, numpy e opencv-python)
Coordenadas em pixels de cada desenho. As cores são ajustadas às da arte principal.
"""
import json
from math import cos, pi, sin
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/leticia_poses"
SKIN, HAIR, DARK, INK = (254, 196, 178), (153, 79, 250), (42, 42, 44), (6, 5, 8)
SS = 4
positions = {}


def ellipse(cx, cy, rx, ry):
    return [(cx + rx * cos(i * pi / 40), cy + ry * sin(i * pi / 40)) for i in range(80)]


def grow(mask, radius):
    return cv2.dilate(mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (radius * 2 + 1,) * 2)) > 0


class Drawing:
    def __init__(self, name, skin_at, hair_at, holes, keep=()):
        self.name = name
        rgb = np.array(Image.open(ROOT / f"art_source/{name}.jpg").convert("RGB")).astype(np.float32)
        self.h, self.w = rgb.shape[:2]
        self.yy, self.xx = np.mgrid[0:self.h, 0:self.w]
        low, high = rgb.min(2), rgb.max(2)
        # Fundo branco e sombra clara: sem cor e ligados à borda (ou a um vão indicado).
        pale = (low > 165) & (high - low < 26)
        for area in keep:
            pale &= self.poly(area) < 0.5
        labels = cv2.connectedComponents(pale.astype(np.uint8), connectivity=4)[1]
        empty = np.zeros_like(pale)
        for x, y in [(2, 2)] + holes:
            assert labels[y, x] > 0, (name, x, y, rgb[y, x])
            empty |= labels == labels[y, x]
        # A borda mistura traço preto e branco: vira traço com transparência.
        edge = grow(empty, 2) & ~empty & (high - low < 40)
        self.alpha = np.where(empty, 0, np.where(edge, 1 - np.clip((low - 8) / 240, 0, 1), 1)).astype(np.float32)
        r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        self.skin = (r - b > 12) & (g >= b - 4) & (r > 90)
        self.hair = (b - g > 30)
        for mask, spot, target in ((self.skin, skin_at, SKIN), (self.hair, hair_at, HAIR)):
            x, y = spot
            tone = np.median(rgb[y - 4:y + 5, x - 4:x + 5].reshape(-1, 3), 0)
            rgb[mask] = np.clip(rgb[mask] * (np.float32(target) / tone), 0, 255)
        rgb[edge] = INK
        self.rgb = rgb

    def poly(self, points):
        image = Image.new("L", (self.w * SS, self.h * SS))
        ImageDraw.Draw(image).polygon([(x * SS, y * SS) for x, y in points], fill=255)
        return np.array(image.resize((self.w, self.h), Image.BOX)) / 255.0

    def part(self):
        return Part(self)


class Part:
    def __init__(self, drawing):
        self.d = drawing
        self.color = np.zeros_like(drawing.rgb)
        self.alpha = np.zeros_like(drawing.alpha)

    def over(self, color, alpha):
        total = alpha + self.alpha * (1 - alpha)
        self.color = (color * alpha[..., None] + self.color * (self.alpha * (1 - alpha))[..., None]) / np.maximum(total, 1e-6)[..., None]
        self.alpha = total
        return self

    def fill(self, points, color, opacity=1.0):
        return self.over(np.broadcast_to(np.float32(color), self.color.shape), self.d.poly(points) * opacity)

    def stroke(self, points, width=5):
        image = Image.new("L", (self.d.w * SS, self.d.h * SS))
        ImageDraw.Draw(image).line([(x * SS, y * SS) for x, y in points], fill=255, width=int(width * SS), joint="curve")
        return self.over(np.broadcast_to(np.float32(INK), self.color.shape), np.array(image.resize((self.d.w, self.d.h), Image.BOX)) / 255.0)

    def paste(self, mask):
        return self.over(self.d.rgb, self.d.alpha * mask)

    def largest(self):
        """Descarta farelos soltos do recorte."""
        _, labels, stats, _ = cv2.connectedComponentsWithStats((self.alpha > 0.05).astype(np.uint8))
        self.alpha = self.alpha * (labels == 1 + stats[1:, cv2.CC_STAT_AREA].argmax())
        return self

    def save(self, name):
        rows, cols = np.where(self.alpha > 0.004)
        x0, x1, y0, y1 = max(cols.min() - 2, 0), cols.max() + 3, max(rows.min() - 2, 0), rows.max() + 3
        pixels = np.dstack([self.color, self.alpha * 255])[y0:y1, x0:x1]
        Image.fromarray(np.clip(pixels + 0.5, 0, 255).astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)
        positions[name] = [int(x0), int(y0)]


OUT.mkdir(parents=True, exist_ok=True)

# --- De costas ---------------------------------------------------------------
back = Drawing("leticia_back", (370, 520), (540, 180), [(430, 560), (500, 349), (607, 345), (735, 252)],
               # Corrente e fios do joelho: claros, mas fazem parte dela.
               [[(590, 578), (742, 648), (754, 680), (700, 680), (590, 612)], [(448, 965), (530, 960), (530, 1040), (472, 1045)]])
hair = grow(back.hair & (back.yy < 362), 4) & ~grow(back.skin & (back.xx > 726), 1)
back.part().fill(ellipse(576, 1402, 200, 37), (20, 12, 30), 0.32).save("back_shadow")
body = back.part().fill([(520, 290), (590, 290), (590, 345), (520, 345)], SKIN)
body.fill([(690, 168), (712, 164), (740, 246), (722, 262), (690, 240)], SKIN).paste(~hair).save("back_body")
back.part().paste(hair).save("back_hair")

# --- Espacate ----------------------------------------------------------------
split = Drawing("leticia_split", (880, 300), (800, 90), [(780, 373)])
xx, yy = split.xx, split.yy
arms = split.skin & (yy > 470) & (xx > 718) & (xx < 1092) & ~((xx > 822) & (xx < 925) & (yy < 640))
arms = grow(arms, 7)
trunk = split.poly([(560, 0), (1060, 0), (1060, 560), (985, 632), (905, 612), (822, 604), (756, 574), (700, 480), (560, 400)]) > 0.5
pelvis = split.poly([(790, 580), (985, 610), (975, 800), (850, 806), (800, 780)]) > 0.5
# Ponta do cós atrás do braço: acompanha o tronco, não a perna.
waist = (split.poly([(716, 565), (800, 565), (800, 614), (752, 612), (716, 598)]) > 0.5) & ~arms
light = split.rgb.min(2) > 95
chain = grow(light & (split.rgb.max(2) - split.rgb.min(2) < 30) & (xx > 645) & (xx < 800) & (yy > 578) & (yy < 742) & ~arms & ((yy > 592) | (xx < 668)), 3)
head = trunk & (split.poly([(560, 0), (1060, 0), (1060, 350), (850, 358), (800, 346), (778, 346), (765, 378), (560, 382)]) > 0.5)
split.part().fill(ellipse(800, 806, 770, 34), (20, 12, 30), 0.28).save("split_shadow")
left_hip, right_hip = ellipse(752, 704, 104, 104), ellipse(958, 712, 92, 92)
leg = split.part().fill(left_hip, INK).fill(ellipse(752, 704, 99, 99), DARK)
leg.paste((xx < 800) & (yy > 572) & ~arms & ~trunk & ~waist)
for spot, color in ((grow(chain, 2) & (yy > 592), DARK), (grow(chain, 2) & (yy <= 592), INK)):
    leg.color = np.where((spot & (leg.alpha > 0.5))[..., None], np.float32(color), leg.color)
leg.largest().save("split_leg_l")
split.part().fill(right_hip, INK).fill(ellipse(958, 712, 87, 87), DARK).paste((xx > 968) & (yy > 600) & ~arms & ~trunk).largest().save("split_leg_r")
split.part().stroke([(797, 768), (822, 792), (850, 803), (972, 797)]).paste(((trunk | pelvis | waist) & ~head) | arms).save("split_body")
split.part().paste(chain).save("split_chain")
split.part().paste(head).save("split_head")
lids = split.part()
for shape, lash in (([(822, 214), (832, 190), (850, 180), (880, 177), (912, 180), (908, 206), (896, 226), (862, 237), (832, 232)], [(822, 216), (834, 232), (862, 238), (896, 227), (915, 204)]),
                    ([(748, 192), (764, 199), (774, 216), (779, 238), (748, 244)], [(748, 244), (781, 238)])):
    lids.fill(shape, (118, 50, 205)).stroke(shape + shape[:1], 2.5).stroke(lash, 5)
lids.save("split_lids")
(OUT / "layers.json").write_text(json.dumps(positions, indent=1) + "\n")
print(positions)
