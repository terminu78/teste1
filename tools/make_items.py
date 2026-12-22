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

# --- Banho, sono e necessidades ----------------------------------------------
def foam_blob(art, blobs, line=4):
    for x, y, r in blobs:
        art.oval(x, y, r, r, (250, 250, 255), line)
    for x, y, r in blobs:
        art.oval(x, y, r - line / 2, r - line / 2, (250, 250, 255), 0)
        art.oval(x - r * 0.3, y - r * 0.3, r * 0.22, r * 0.22, (214, 226, 250), 0)
    return art


foam_blob(Art(120, 100), [(36, 60, 26), (82, 62, 28), (58, 38, 28)]).save("foam")
a = Art()
a.shape([(24, 50), (44, 38), (122, 38), (138, 52), (138, 112), (120, 124), (38, 124), (24, 110)], (255, 214, 76))
for x, y, r in ((48, 60, 7), (84, 56, 5), (112, 72, 8), (62, 92, 9), (98, 104, 6), (40, 106, 4)):
    a.oval(x, y, r, r * 0.8, (226, 172, 40), 0)
foam_blob(a, [(46, 34, 15), (72, 26, 18), (100, 32, 15)], 3).save("sponge")
a = Art()
a.line([(128, 18), (110, 40), (92, 52)], 16).line([(128, 18), (110, 40), (92, 52)], 8, (190, 194, 206))
a.shape([(52, 44), (92, 30), (112, 64), (60, 92), (40, 70)], (214, 218, 228))
for x, y in ((40, 104), (60, 116), (82, 104), (28, 126), (52, 140), (78, 132)):
    a.line([(x, y), (x - 5, y + 10)], 5, (104, 194, 244))
a.save("shower")
Art(32, 32).shape([(16, 4), (25, 18), (22, 26), (16, 29), (10, 26), (7, 18)], (104, 194, 244), 2).save("drop")
a = Art(64, 64)
a.line([(14, 14), (48, 14), (16, 50), (50, 50)], 13).line([(14, 14), (48, 14), (16, 50), (50, 50)], 7, (203, 176, 252)).save("zzz")
a = Art()
a.shape([(22, 84), (138, 84), (128, 122), (110, 134), (50, 134), (32, 122)], (240, 240, 245))
foam_blob(a, [(44, 74, 19), (78, 64, 23), (112, 74, 19)]).save("bath")
a = Art()
a.shape([(96, 22), (72, 44), (66, 78), (82, 112), (118, 126), (92, 142), (52, 134), (26, 100), (30, 56), (58, 28)], (255, 224, 120))
a.shape(star(118, 52, 17), (255, 255, 255), 3).save("sleep")
a = Art()
a.oval(80, 80, 34, 34, (255, 214, 76))
for i in range(8):
    a.line([(80 + 48 * cos(i * pi / 4), 80 + 48 * sin(i * pi / 4)), (80 + 62 * cos(i * pi / 4), 80 + 62 * sin(i * pi / 4))], 7)
a.save("wake")
a = Art(64, 64)
a.oval(26, 26, 17, 17, (206, 116, 60), 4).line([(38, 38), (52, 52)], 11).line([(38, 38), (52, 52)], 5, (250, 244, 236)).save("need_hunger")
Art(64, 64).shape([(32, 6), (50, 34), (45, 50), (32, 57), (19, 50), (14, 34)], (104, 194, 244), 4).save("need_hygiene")
Art(64, 64).shape([(38, 5), (13, 36), (29, 36), (24, 59), (51, 25), (35, 25)], (255, 214, 76), 4).save("need_energy")
Art(64, 64).shape(heart(32, 30, 1.6), (255, 92, 150), 4).save("need_care")

# Banheira com espuma na borda.
a = Art(960, 600)
a.oval(190, 566, 42, 26, (170, 174, 190), 7).oval(770, 566, 42, 26, (170, 174, 190), 7)
a.shape([(44, 84), (916, 84), (884, 400), (822, 520), (720, 560), (240, 560), (138, 520), (76, 400)], (238, 236, 246), 7)
a.shape([(96, 150), (128, 150), (152, 392), (196, 486), (160, 470), (118, 392)], (255, 255, 255), 0)
a.shape(heart(480, 330, 4.2), (153, 79, 250), 6)
a.shape([(20, 74), (940, 74), (948, 96), (940, 122), (20, 122), (12, 96)], (250, 250, 255), 7)
foam_blob(a, [(70 + i * 55, 62 + 13 * sin(i * 2.1), 38 + 7 * cos(i * 1.7)) for i in range(16)], 5).save("bathtub")
a = Art(128, 128)
a.shape([(0, 0), (128, 0), (128, 128), (0, 128)], (112, 168, 184), 0).line([(0, 0), (128, 0)], 5, (84, 136, 154)).line([(0, 0), (0, 128)], 5, (84, 136, 154))
a.save("tile")

# --- Poses --------------------------------------------------------------------
def figure(art, head, limbs):
    for color, width in ((INK, 17), ((203, 176, 252), 9)):
        for limb in limbs:
            art.line(limb, width, color)
    return art.oval(*head, 15, 16, (153, 79, 250))


figure(Art(), (80, 32), [[(80, 60), (80, 100)], [(80, 100), (62, 142)], [(80, 100), (98, 142)], [(80, 66), (50, 92)], [(80, 66), (110, 92)]]).save("pose")
a = Art()
for flip in (0, pi):
    arc = [(80 + 48 * cos(flip + t * 0.13), 80 + 48 * sin(flip + t * 0.13)) for t in range(19)]
    x, y = arc[-1]
    a.line(arc, 17).line(arc, 9, (203, 176, 252))
    a.shape([(x + dx, y + dy) for dx, dy in (((-2, -26), (-26, 8), (16, 14)) if flip == 0 else ((2, 26), (26, -8), (-16, -14)))], (153, 79, 250))
a.save("turn")
figure(Art(), (112, 48), [[(70, 100), (78, 78), (96, 66)], [(70, 100), (52, 142)], [(70, 100), (92, 142)], [(92, 68), (120, 82), (138, 70)], [(92, 66), (92, 34), (122, 20)]]).save("stretch")
figure(Art(), (80, 46), [[(80, 72), (80, 112)], [(80, 114), (16, 120)], [(80, 114), (144, 120)], [(80, 78), (56, 104)], [(80, 78), (104, 104)]]).save("split")
