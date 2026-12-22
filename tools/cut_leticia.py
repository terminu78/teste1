"""Recorta art_source/leticia.png em camadas para art/leticia.

Uso: python3 tools/cut_leticia.py   (requer pillow, numpy e opencv-python)
Coordenadas em pixels da imagem original. Partes escondidas pela pose são completadas
com as cores lisas do desenho. Grava também layers.json, com a posição de cada recorte.
"""
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/leticia"
SS = 4  # superamostragem dos desenhos completados
SKIN, HAIR, HAIR_DARK = (254, 196, 178), (153, 79, 250), (127, 55, 224)
DARK, INK, WHITE = (42, 42, 44), (6, 5, 8), (253, 253, 253)

src = np.array(Image.open(ROOT / "art_source/leticia.png").convert("RGB")).astype(np.float32)
H, W = src.shape[:2]
yy, xx = np.mgrid[0:H, 0:W]
R, G, B = src[..., 0], src[..., 1], src[..., 2]
layers = {}


def poly(points):
    """Máscara 0..1 de um polígono."""
    image = Image.new("L", (W * SS, H * SS))
    ImageDraw.Draw(image).polygon([(x * SS, y * SS) for x, y in points], fill=255)
    return np.array(image.resize((W, H), Image.BOX)) / 255.0


def curve(points, closed=False, steps=12):
    """Catmull-Rom pelos pontos dados."""
    p = np.array(points, float)
    n, result = len(p), []
    for i in range(n if closed else n - 1):
        a, b, c, d = (p[(i + k) % n] if closed else p[min(max(i + k, 0), n - 1)] for k in (-1, 0, 1, 2))
        for t in np.arange(steps) / steps:
            result.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    if not closed:
        result.append(p[-1])
    return [tuple(q) for q in result]


def dilate(mask, radius):
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (radius * 2 + 1,) * 2)
    return cv2.dilate(mask.astype(np.uint8), kernel) > 0


def component(mask, seed):
    labels = cv2.connectedComponents(mask.astype(np.uint8), connectivity=4)[1]
    assert labels[seed[1], seed[0]] > 0, seed
    return labels == labels[seed[1], seed[0]]


class Layer:
    """Cor e alfa acumulados: primeiro o que foi completado, depois os pixels originais."""

    def __init__(self):
        self.color = np.zeros((H, W, 3), np.float32)
        self.alpha = np.zeros((H, W), np.float32)

    def over(self, color, alpha):
        alpha = np.clip(alpha, 0, 1).astype(np.float32)
        total = alpha + self.alpha * (1 - alpha)
        safe = np.maximum(total, 1e-6)[..., None]
        self.color = (np.asarray(color, np.float32) * alpha[..., None] + self.color * (self.alpha * (1 - alpha))[..., None]) / safe
        self.alpha = total
        return self

    def fill(self, points, color, opacity=1.0):
        return self.over(np.full((H, W, 3), color, np.float32), poly(points) * opacity)

    def stroke(self, points, width, color=INK):
        image = Image.new("L", (W * SS, H * SS))
        draw = ImageDraw.Draw(image)
        scaled = [(x * SS, y * SS) for x, y in points]
        draw.line(scaled, fill=255, width=round(width * SS), joint="curve")
        r = width * SS / 2
        for x, y in (scaled[0], scaled[-1]):
            draw.ellipse((x - r, y - r, x + r, y + r), fill=255)
        return self.over(np.full((H, W, 3), color, np.float32), np.array(image.resize((W, H), Image.BOX)) / 255.0)

    def paste(self, mask):
        return self.over(art_color, mask.astype(np.float32) * art_alpha)

    def clip(self, mask):
        self.alpha = self.alpha * mask
        return self

    def save(self, name):
        layers[name] = self


def ellipse(cx, cy, rx, ry):
    a = np.linspace(0, 2 * np.pi, 64, endpoint=False)
    return [(cx + rx * np.cos(t), cy + ry * np.sin(t)) for t in a]


# --- Fundo -------------------------------------------------------------------
low, high = src.min(2), src.max(2)
paper = low > 232
shade = (low > 150) & (high - low < 14) & (yy > 1312)
background = np.zeros((H, W), bool)
for seed in ((5, 5), (647, 588), (565, 985), (510, 1370), (456, 352)):
    background |= component(paper | shade, seed) if (paper | shade)[seed[1], seed[0]] else False
background |= paper & (xx > 446) & (xx < 480) & (yy > 347) & (yy < 367)
background |= paper & (xx > 533) & (xx < 566) & (yy > 350) & (yy < 368)
# A sombra encosta no contorno: separa por região para não vazar.
edge = dilate(background, 3) & ~background
# Contorno preto sobre papel ou sombra: converte a mistura em transparência.
paper_value = np.where(cv2.blur((shade & background).astype(np.float32), (9, 9)) > 0.05, 176.0, 254.0)
art_alpha = np.where(background, 0.0, 1.0)
soft = np.clip(1.0 - low / paper_value, 0, 1)
is_gray = (high - low) < 26
art_alpha = np.where(edge & is_gray, np.minimum(1.0, soft * 1.12), art_alpha)
art_color = np.where((edge & is_gray)[..., None], np.float32(INK), src)

purple = (B > 170) & (B - G > 90) & (R < 200)
skin = (R > 200) & (G > 120) & (G < 235) & (R - B > 30)

# --- Cabelo ------------------------------------------------------------------
face_core = component(skin & (yy < 336) & (xx > 440), (560, 300))
eyes_area = (poly([(469, 176), (494, 176), (494, 236), (462, 236)]) + poly([(526, 178), (624, 178), (624, 236), (526, 236)])) > 0
front = component(purple & ~((xx > 640) & (yy > 180)) & ~eyes_area, (600, 80))
front_mask = dilate(front, 7) & ~((xx > 646) & (yy > 181)) & ~((yy > 188) & (xx > 480))
panel_zone = (yy > 118) & (xx < 480)

hair_back = Layer()
hair_back.fill([(380, 130), (480, 60), (600, 80), (655, 150), (672, 230), (680, 350), (440, 344), (380, 300)], HAIR)
# Nuca, em parte escondida pelo pescoço.
hair_back.fill([(440, 320), (540, 320), (540, 352), (440, 349)], HAIR).stroke([(440, 350), (540, 354)], 5)
right = component(purple & (xx > 600) & (yy > 176), (665, 280)) \
    | (purple & (yy > 338) & (xx > 534))
right_mask = dilate(right, 7) & ~dilate(face_core, 2) & ((yy > 176) & ((xx > 624) | (yy > 336)) & (xx > 534))
hair_back.paste(right_mask)
# Apaga o contorno do rosto que ficou gravado no cabelo; ele pertence à camada do rosto.
hair_back.over(np.full((H, W, 3), HAIR, np.float32), (dilate(face_core, 11) & ~dilate(background, 9) & (yy < 345)).astype(np.float32))
hair_back.save("hair_back")

top = Layer()
top.paste(front_mask & ~(panel_zone & (yy > 126))).save("hair_top")

panel = Layer()
# Parte escondida atrás do braço.
hidden = [(330, 268), (322, 352), (445, 352), (452, 268)]
panel.fill(hidden, HAIR).fill([(330, 268), (322, 352), (352, 352), (360, 268)], HAIR_DARK)
panel.stroke([(330, 268), (322, 352), (445, 352)], 6)
arm_edge = poly([(300, 100), (480, 100), (480, 360), (452, 352), (432, 341), (420, 339), (385, 313), (332, 276), (300, 262)]) > 0.5
panel.paste(front_mask & panel_zone & arm_edge).save("hair_panel")

# --- Rosto -------------------------------------------------------------------
face = Layer()
face.fill([(430, 120), (480, 90), (560, 140), (630, 174), (646, 186), (640, 236), (626, 240), (628, 290),
           (600, 325), (540, 334), (430, 334)], SKIN)
face.stroke([(430, 336), (474, 337)], 5)
outline = dilate(face_core, 7) & ~front_mask & ~dilate(eyes_area, 2) & (yy < 342)
face.paste(outline)
face.fill(ellipse(519, 253, 16, 17), SKIN).fill(ellipse(491, 287, 24, 15), SKIN)
face.fill([(452, 172), (497, 172), (497, 239), (440, 239)], SKIN)
face.fill([(526, 176), (618, 176), (626, 214), (604, 238), (526, 239)], SKIN)
face.save("head")

nose = Layer()
nose.paste(poly(ellipse(518, 253, 14, 15))).save("nose")

# Olho direito: branco completo por baixo da pálpebra.
eye_r = Layer()
eye_r.fill(curve([(533, 214), (538, 192), (560, 184), (600, 184), (613, 190), (611, 208), (597, 229), (565, 234), (534, 231)], True), WHITE)
eye_r.stroke(curve([(614, 186), (611, 208), (598, 228)]), 3.5)
eye_r.save("eye_r")
eye_l = Layer()
eye_l.fill(curve([(432, 214), (436, 192), (456, 184), (474, 188), (487, 206), (491, 229), (460, 233), (434, 232)], True), WHITE).save("eye_l")
Layer().fill(ellipse(548, 207, 14, 15), DARK).save("iris_r")
Layer().fill(ellipse(462, 207, 11, 15), DARK).save("iris_l")

lid_r = Layer()
lid_r.paste(poly([(531, 212), (534, 196), (545, 184), (560, 178), (618, 178), (619, 203), (624, 206), (623, 211), (611, 212), (609, 211), (531, 213)]) * ~(skin | (low > 190))).save("eyelid_r")
lid_l = Layer()
shape = curve([(434, 207), (438, 190), (452, 181), (466, 181), (478, 190), (487, 208)])
lid_l.fill(shape, HAIR).stroke(shape, 3.5).stroke([(432, 209), (487, 209)], 4.5).save("eyelid_l")

# Olhos fechados: cobrem o branco por inteiro.
closed_r = curve([(531, 226), (533, 205), (543, 189), (562, 181), (600, 180), (615, 186), (614, 208), (601, 228)])
Layer().fill(closed_r + curve([(601, 228), (566, 236), (531, 231)]), HAIR).stroke(closed_r, 3.5) \
    .stroke(curve([(529, 230), (547, 235), (570, 235), (598, 229), (616, 220)]), 5).save("eyelid_closed_r")
closed_l = curve([(430, 226), (436, 192), (454, 180), (470, 181), (485, 196), (493, 228)])
Layer().fill(closed_l + curve([(493, 230), (462, 236), (430, 233)]), HAIR).stroke(closed_l, 3.5) \
    .stroke(curve([(430, 233), (462, 236), (494, 229)]), 5).save("eyelid_closed_l")

cheeks = Layer()
cheeks.fill(ellipse(476, 262, 17, 9), (242, 105, 120), 0.75).fill(ellipse(588, 262, 23, 11), (242, 105, 120), 0.75).save("cheeks")

# Bocas: a original e variações no mesmo traço.
mouth = Layer()
box = poly([(472, 274), (511, 274), (511, 300), (472, 300)])
mouth.over(np.full((H, W, 3), INK, np.float32), box * np.clip((1 - R / 254.0) * 1.05 - 0.03, 0, 1)).save("mouth")
Layer().stroke(curve([(474, 281), (485, 289), (499, 289), (510, 279)]), 3.6).save("mouth_smile")
Layer().stroke(curve([(476, 288), (490, 290), (504, 285), (511, 277)]), 3.6).save("mouth_smirk")
for name, depth in (("mouth_happy", 300), ("mouth_laugh", 308)):
    lips = curve([(470, 277), (492, 281), (515, 275)]) + curve([(515, 275), (508, depth - 7), (492, depth), (476, depth - 7), (470, 277)])
    open_mouth = Layer().fill(lips, (96, 28, 48))
    open_mouth.fill([(474, 279), (492, 283), (511, 277), (509, 283), (492, 288), (476, 285)], WHITE)
    open_mouth.stroke(lips, 3.6).save(name)
Layer().stroke(curve([(478, 286), (485, 282), (492, 287), (499, 282), (506, 286)]), 3.6).save("mouth_shy")
Layer().stroke(curve([(470, 294), (482, 281), (497, 280), (510, 292)]), 4.2).save("mouth_annoyed")
Layer().fill(ellipse(493, 287, 7, 6), (96, 28, 48)).stroke(ellipse(493, 287, 7, 6) + [(500, 287)], 3.4).save("mouth_sleepy")

# Boca aberta para comer, mastigando e fazendo biquinho.
wide = curve([(470, 286), (476, 274), (492, 270), (508, 274), (514, 286), (508, 302), (492, 308), (476, 302)], True)
Layer().fill(wide, (96, 28, 48)).fill(curve([(478, 299), (492, 293), (506, 299), (492, 306)], True), (226, 110, 124)) \
    .fill([(478, 275), (492, 272), (506, 275), (504, 280), (480, 280)], WHITE).stroke(wide + wide[:1], 3.6).save("mouth_open")
Layer().stroke(curve([(476, 287), (484, 291), (492, 286), (500, 291), (508, 287)]), 4).save("mouth_chew")
Layer().fill(ellipse(492, 287, 12, 7), (96, 28, 48)).stroke(ellipse(492, 287, 12, 7) + [(504, 287)], 3.6).save("mouth_chew_open")
pucker = curve([(484, 280), (491, 283), (498, 280), (502, 287), (491, 296), (481, 287)], True)
Layer().fill(pucker, (226, 92, 120)).stroke(pucker + pucker[:1], 3.2).stroke([(485, 288), (498, 288)], 2.4).save("mouth_kiss")

# --- Tronco ------------------------------------------------------------------
torso = Layer()
torso.fill([(478, 300), (531, 300), (531, 350), (478, 350)], SKIN)
torso.stroke([(531, 300), (531, 352)], 5)
torso.fill([(486, 572), (626, 600), (632, 640), (632, 690), (474, 690)], SKIN)
torso_zone = poly([(474, 339), (534, 341), (537, 366), (565, 358), (592, 368), (604, 380), (660, 388), (724, 430), (724, 500),
                   (702, 529), (664, 550), (644, 554), (628, 592), (640, 640), (560, 634), (476, 578), (494, 562), (488, 540),
                   (448, 505), (440, 455), (430, 440), (450, 380), (430, 348), (452, 350), (472, 361)]) > 0.5
torso.paste(torso_zone & ~right_mask & ~((yy < 357) & purple)).save("torso")

# Maiô fechado para o banho: mesma silhueta, sem pele no colo e na barriga.
bath = Layer()
bath.color, bath.alpha = torso.color.copy(), torso.alpha.copy()
fabric = np.full((H, W, 3), DARK, np.float32)
warm = (bath.color[..., 0] - bath.color[..., 2] > 16) & (yy > 383) & (bath.alpha > 0)
neck_chain = (xx > 508) & (xx < 545) & (yy > 383) & (yy < 404)
inside = dilate(warm | neck_chain, 3) & (yy > 383) & (bath.alpha > 0.99) & ~dilate(bath.alpha < 0.5, 7)
bath.color = np.where(inside[..., None], fabric, bath.color)
bath.color = np.where((warm & ~inside)[..., None], np.float32(INK), bath.color)
bath.save("torso_bath")

# --- Braço levantado ---------------------------------------------------------
crease = [(308, 268), (330, 283), (419, 344)]
upper_l = Layer()
upper_l.paste(poly([(236, 268), (306, 264), (331, 277), (420, 339), (446, 344), (474, 360), (488, 384), (474, 404), (456, 430),
                    (447, 464), (374, 420), (290, 350), (250, 306), (236, 285)])).save("arm_l")
fore_l = Layer()
hidden = [(300, 212), (380, 176), (420, 230), (400, 290), (300, 285)]
fore_l.fill(hidden, SKIN).stroke([(338, 194), (380, 174)], 6)
fore_l.paste((poly([(236, 290), (236, 255), (270, 220), (334, 190), (338, 200), (326, 282), (300, 290)]) > 0.5) & ~dilate(front, 7)).save("forearm_l")

# --- Braço direito: cotovelo articulado --------------------------------------
upper_r = Layer()
limb = [(612, 440), (668, 562), (674, 590), (696, 604), (722, 594), (726, 566), (700, 530), (668, 430), (640, 416)]
upper_r.fill(limb, SKIN)
upper_r.fill([(612, 440), (636, 492), (690, 486), (668, 430), (640, 416)], DARK).stroke([(636, 492), (690, 486)], 5)
upper_r.stroke(curve(limb, True) + [limb[0]], 6)
upper_r.paste(poly([(636, 548), (712, 520), (742, 566), (742, 590), (690, 575), (663, 580), (640, 562)])).save("arm_r")
fore_r = Layer()
fore_r.fill(ellipse(696, 577, 26, 26), SKIN)
arm_zone = poly([(664, 568), (680, 560), (700, 556), (742, 560), (742, 600), (684, 672), (684, 696), (662, 712), (636, 708),
                 (608, 680), (612, 646), (634, 632), (640, 600)]) > 0.5
fore_r.paste(arm_zone & (dilate(component(skin & (yy > 560), (690, 620)) | component(skin, (646, 672)), 7))).save("forearm_r")

# --- Calça -------------------------------------------------------------------
chain_zone = poly([(364, 618), (380, 618), (420, 652), (478, 652), (524, 622), (540, 626), (532, 648), (508, 668), (508, 742),
                   (470, 742), (470, 676), (400, 672), (362, 640)]) > 0.5
chain_zone &= ~dilate(background, 5)
chain_mask = chain_zone & (low > 56)
clean = cv2.inpaint(src.astype(np.uint8), (dilate(chain_mask, 3) & chain_zone).astype(np.uint8), 4, cv2.INPAINT_TELEA).astype(np.float32)
chain = Layer()
chain.over(np.full((H, W, 3), (196, 194, 202), np.float32), np.where(chain_zone, np.clip((low - 50) / 120.0, 0, 1), 0)).save("chain")

original, art_color = art_color, np.where((edge & is_gray)[..., None], np.float32(INK), clean)
jeans = Layer()
jeans.fill([(600, 640), (636, 628), (650, 665), (672, 702), (690, 740), (600, 740)], DARK)
jeans.stroke(curve([(634, 618), (640, 645), (654, 676), (674, 706)]), 6)
jeans_zone = poly([(478, 572), (510, 594), (560, 612), (610, 622), (634, 621), (640, 640), (640, 700), (668, 694), (730, 780), (730, 1000), (640, 1130),
                   (569, 1206), (569, 1252), (536, 1262), (500, 1254), (474, 1200), (414, 1080), (430, 980), (310, 800), (310, 680),
                   (380, 600), (455, 582)]) > 0.5
fist = dilate(component(skin, (646, 672)), 8) & (xx < 690) & (xx > 606) & (yy > 632) & (yy < 712)
jeans.paste(jeans_zone & ~fist).save("jeans")
art_color = original

feet = Layer()
feet.paste(poly([(375, 1190), (478, 1190), (500, 1240), (568, 1240), (640, 1330), (640, 1412), (375, 1412)]) > 0.5).save("feet")

ground = Layer()
ground.fill(ellipse(535, 1366, 216, 48), (20, 12, 30), 0.32).save("shadow")

# --- Gravação ----------------------------------------------------------------
for old in OUT.glob("*.png*"):
    old.unlink()
positions = {}
for name, layer in layers.items():
    rows, cols = np.where(layer.alpha > 0.004)
    x0, x1, y0, y1 = max(cols.min() - 2, 0), cols.max() + 3, max(rows.min() - 2, 0), rows.max() + 3
    pixels = np.dstack([layer.color, layer.alpha * 255])[y0:y1, x0:x1]
    Image.fromarray(np.clip(pixels + 0.5, 0, 255).astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)
    positions[name] = [int(x0), int(y0)]
(OUT / "layers.json").write_text(json.dumps(positions, indent=1) + "\n")
print(len(layers), "camadas")
