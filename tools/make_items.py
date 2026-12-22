"""Desenha os itens e efeitos em art/items, no mesmo traço da personagem.

Uso: python3 tools/make_items.py   (requer pillow)
"""
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "art/items"
SS, INK = 4, (6, 5, 8)


class Art:
    def __init__(self, w=160, h=160):
        self.size = (w, h)
        self.image = Image.new("RGBA", (w * SS, h * SS))
        self.draw = ImageDraw.Draw(self.image)

    def shape(self, points, fill, line=5):
        p = [(x * SS, y * SS) for x, y in points]
        self.draw.polygon(p, fill=fill)
        return self.line(points + points[:2], line) if line else self

    def line(self, points, width=5, color=INK):
        p = [(x * SS, y * SS) for x, y in points]
        self.draw.line(p, fill=color, width=int(width * SS), joint="curve")
        r = width * SS / 2
        for x, y in (p[0], p[-1]):
            self.draw.ellipse((x - r, y - r, x + r, y + r), fill=color)
        return self

    def oval(self, cx, cy, rx, ry, fill, line=5):
        return self.shape([(cx + rx * cos(i * pi / 32), cy + ry * sin(i * pi / 32)) for i in range(64)], fill, line)

    def save(self, name):
        self.image.resize(self.size, Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)


def heart(cx, cy, s):
    return [(cx + s * 16 * sin(t) ** 3, cy - s * (13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)))
            for t in (i * pi / 40 for i in range(80))]


def star(cx, cy, r, inner=0.45, n=5):
    return [(cx + (r if i % 2 == 0 else r * inner) * sin(i * pi / n), cy - (r if i % 2 == 0 else r * inner) * cos(i * pi / n)) for i in range(2 * n)]


a = Art()
a.oval(118, 84, 24, 24, (240, 240, 245)).oval(118, 84, 11, 11, (0, 0, 0, 0))
a.shape([(32, 52), (118, 52), (110, 132), (98, 142), (52, 142), (40, 132)], (240, 240, 245)).oval(75, 52, 43, 13, (92, 52, 34))
a.shape(heart(75, 98, 1.3), (153, 79, 250), 0).line([(58, 32), (64, 22), (58, 12)], 4, (200, 200, 210)).line([(88, 32), (94, 22), (88, 12)], 4, (200, 200, 210))
a.save("coffee")
a = Art()
for x, y in ((52, 96), (108, 96), (80, 62)):
    a.oval(x, y, 34, 31, (244, 196, 98)).oval(x - 8, y - 9, 13, 9, (253, 224, 150), 0)
    for dx, dy in ((10, 4), (-2, 14), (16, -9)):
        a.oval(x + dx, y + dy, 3.5, 3, (205, 140, 58), 0)
a.save("cheese_bread")
a = Art()
for x, y, r, c in ((48, 66, 24, (92, 178, 74)), (80, 54, 28, (122, 206, 92)), (113, 67, 23, (92, 178, 74))):
    a.oval(x, y, r, r, c)
a.oval(62, 76, 13, 13, (232, 70, 66)).oval(100, 74, 12, 12, (232, 70, 66)).oval(82, 72, 10, 10, (250, 214, 90))
a.shape([(20, 84), (140, 84), (124, 128), (102, 142), (58, 142), (36, 128)], (153, 79, 250))
a.save("salad")
a = Art()
a.oval(80, 78, 50, 28, (250, 212, 110))
for i in range(5):
    a.line([(42 + i * 13, 84), (52 + i * 12, 58), (66 + i * 11, 84)], 3, (214, 160, 60))
a.oval(80, 60, 27, 15, (212, 56, 46)).oval(70, 54, 9, 9, (128, 66, 44), 4).oval(90, 56, 9, 9, (128, 66, 44), 4)
a.shape([(18, 86), (142, 86), (120, 130), (40, 130)], (240, 240, 245))
a.save("pasta")
a = Art()
a.shape([(38, 96), (122, 96), (112, 138), (48, 138)], (153, 79, 250))
for i in range(5):
    a.line([(52 + i * 14, 100), (56 + i * 12, 136)], 3)
a.oval(80, 74, 41, 38, (98, 54, 38))
for i in range(16):
    x, y = 80 + 30 * cos(i * 2.4) * (0.4 + i / 26), 72 + 27 * sin(i * 2.4) * (0.4 + i / 26)
    a.line([(x - 3, y - 2), (x + 3, y + 2)], 3.5, ((236, 190, 150), (60, 30, 22))[i % 2])
a.save("brigadeiro")
a = Art()
a.shape([(44, 26), (116, 26), (106, 140), (54, 140)], (226, 244, 252)).shape([(49, 60), (111, 60), (104, 136), (56, 136)], (104, 194, 244), 0)
a.line([(49, 60), (111, 60)], 3, (70, 150, 210)).line([(60, 72), (63, 118)], 5, (226, 244, 252))
a.save("water")
a = Art(240, 190)
a.shape([(18, 26), (60, 34), (120, 24), (180, 34), (222, 24), (214, 95), (224, 166), (180, 156), (120, 168), (60, 156), (16, 166), (26, 95)], (203, 176, 252), 6)
a.shape(heart(120, 94, 2.0), (153, 79, 250), 0).line([(40, 48), (58, 56)], 4).line([(200, 48), (182, 56)], 4).line([(40, 144), (58, 136)], 4).line([(200, 144), (182, 136)], 4)
a.save("pillow")
a = Art(160, 120)
a.shape([(14, 58), (40, 34), (62, 22), (80, 32), (98, 22), (120, 34), (146, 58), (118, 88), (80, 100), (42, 88)], (226, 62, 104))
a.line([(20, 58), (56, 54), (80, 60), (104, 54), (140, 58)], 5).line([(52, 38), (62, 33)], 5, (250, 160, 185))
a.save("lips")
a = Art(80, 60)
a.shape([(7, 29), (20, 17), (31, 11), (40, 16), (49, 11), (60, 17), (73, 29), (59, 44), (40, 50), (21, 44)], (214, 40, 86, 190), 0).line([(12, 29), (28, 27), (40, 30), (52, 27), (68, 29)], 3, (254, 196, 178))
a.save("kiss_mark")
a = Art()
a.oval(80, 82, 50, 46, (254, 196, 178))
for x in (54, 80, 106):
    a.line([(x, 42), (x, 74)], 4)
a.line([(34, 88), (62, 96), (86, 88)], 5)
a.save("fist")
Art(48, 48).shape(heart(24, 23, 1.25), (255, 92, 150), 3).save("heart")
Art(48, 48).shape(star(24, 25, 21), (255, 214, 76), 3).save("star")
Art(48, 48).shape([(8, 40), (12, 20), (28, 7), (42, 6), (38, 22), (24, 35)], (250, 248, 255), 2).line([(8, 42), (34, 14)], 2, (170, 160, 190)).save("feather")
Art(24, 24).oval(12, 12, 8, 7, (226, 170, 84), 2).save("crumb")
