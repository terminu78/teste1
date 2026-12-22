"""Corta a folha enviada (chefe, lixeira, namorado, rastro, vapor e cidade) nos quadros do jogo.
Fonte: art_source/inimigos_grande.png, a folha enviadas/inimigos.jpg ampliada 4x com o
Real-ESRGAN (modelo x4plus-anime) e reduzida para 2240 px, a escala exata dos quadros."""
import json, pathlib
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).parent.parent; ART = ROOT / 'art'
SRC = np.array(Image.open(ROOT / 'art_source/inimigos_grande.png').convert('RGB')).astype(float)
BG = np.array([34, 26, 65.]); INK = np.array([6, 5, 9.])
data = json.loads((ART / 'sprites.json').read_text())

def cells(y, w, h, n, cols):
    return [SRC[y + i // cols * h:y + (i // cols + 1) * h, i % cols * w:(i % cols + 1) * w] for i in range(n)]

def solid(c, rim=(255, 196, 214)):
    """Desenho com contorno preto: tira o fundo por fora e refaz a borda suave."""
    d = np.abs(c - BG).max(-1)
    lab, n = nd.label((d < 17) & (c[..., 2] - c[..., 0] > 20)) # fundo é azulado; o pelo escuro é neutro
    edge = np.unique(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]])
    out = np.isin(lab, edge[edge > 0])
    # vãos fechados (entre braço e corpo) também são fundo, se forem grandes
    size = nd.sum(lab > 0, lab, range(n + 1)); out |= np.isin(lab, np.flatnonzero(size > 260))
    obj = nd.binary_opening(~out, iterations=1); lab, n = nd.label(obj)
    size = nd.sum(obj, lab, range(n + 1)); obj = np.isin(lab, np.flatnonzero(size > 900))
    a = nd.gaussian_filter(obj.astype(float), .9)
    a = np.clip((a - .35) / .5, 0, 1)
    near = nd.binary_dilation(~obj, iterations=3) # a franja herda a cor do contorno
    c = np.where((near & (c.sum(-1) < 190))[..., None], INK, c)
    halo = np.clip(nd.gaussian_filter(nd.binary_dilation(obj, iterations=3).astype(float), .8) * 1.4 - .2, 0, 1)
    rgb = np.array(rim) * (1 - a[..., None]) + c * a[..., None]
    return np.dstack([rgb, np.maximum(a, halo) * 255]).clip(0, 255).astype(np.uint8)

def light(c):
    """Luz e vapor sobre fundo escuro: recupera cor e transparência."""
    a = ((c - BG) / (255 - BG)).max(-1); a = np.clip((a - .05) / .95, 0, 1)
    rgb = BG + (c - BG) / np.maximum(a, .02)[..., None]
    return np.dstack([rgb.clip(0, 255), a * 255]).astype(np.uint8)

def move(f, sx=1.0, sy=1.0, rot=0.0, foot=(270, 486), dy=0):
    """Estica e gira o quadro em torno dos pés."""
    im = Image.fromarray(f); r = np.radians(rot); c, s = np.cos(r), np.sin(r); x0, y0 = foot
    m = np.linalg.inv(np.array([[1, 0, x0], [0, 1, y0 + dy], [0, 0, 1]]) @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]]) @ np.diag([sx, sy, 1]) @ np.array([[1, 0, -x0], [0, 1, -y0], [0, 0, 1]]))
    return np.array(im.convert('RGBa').transform(im.size, Image.AFFINE, m[:2].ravel(), Image.BICUBIC).convert('RGBA'))

def save(group, anim, fr, cols, fps, loop):
    h, w = fr[0].shape[:2]; cols = min(cols, len(fr)); out = Image.new('RGBA', (w * cols, h * -(-len(fr) // cols)))
    for i, f in enumerate(fr): out.paste(Image.fromarray(f), (i % cols * w, i // cols * h))
    p = ART / group; out.save(p / f'{anim}.png', optimize=True)
    data[group][anim] = dict(cw=w, ch=h, cols=cols, n=len(fr), fps=fps, loop=loop)

wave = lambda i, n: np.sin(i / n * 2 * np.pi)
run = [solid(c) for c in cells(0, 560, 510, 6, 4)]
throw = [solid(c) for c in cells(1020, 560, 510, 4, 4)]
jump = [solid(c) for c in cells(1530, 560, 510, 1, 4)]
up = run[0]

def dizzy(f, i):
    """Tonto: X nos olhos e estrelas girando."""
    r, g, b, al = (f[..., k].astype(int) for k in range(4))
    y = nd.binary_closing((al > 200) & (r > 185) & (g > 165) & (b < 125) & (np.indices(r.shape)[0] < 215), iterations=4)
    lab, n = nd.label(y); size = nd.sum(y, lab, range(n + 1)); size[0] = 0
    im = Image.fromarray(f); k = 4; big = im.resize((im.width * k, im.height * k)); d = ImageDraw.Draw(big)
    for q in np.argsort(size)[-2:]:
        cy, cx = nd.center_of_mass(lab == q); P = lambda x, y: ((cx + x) * k, (cy + y) * k)
        d.ellipse([*P(-22, -18), *P(22, 18)], fill=(43, 39, 51, 255))
        for s in (-1, 1): d.line([P(-11 * s, -11), P(11 * s, 11)], fill=(255, 255, 255, 255), width=8 * k)
    for j in range(3):
        t = (i / 4 / 3 + j / 3) * 2 * np.pi; cx, cy = 285 + np.cos(t) * 120, 74 + np.sin(t) * 26
        pts = [((cx + np.cos(a * np.pi / 5 - 1.57) * (18 if a % 2 == 0 else 8)) * k, (cy + np.sin(a * np.pi / 5 - 1.57) * (18 if a % 2 == 0 else 8)) * k) for a in range(10)]
        d.polygon(pts, fill=(255, 226, 77, 255)); d.line(pts + pts[:2], fill=(8, 7, 10, 255), width=4 * k, joint='curve')
    return np.array(big.resize(im.size, Image.LANCZOS))

save('chefe', 'idle', [move(up, 1 - wave(i, 6) * .008, 1 + wave(i, 6) * .014) for i in range(6)], 4, 9, True)
save('chefe', 'run', run, 4, 14, True)
save('chefe', 'windup', [move(run[4], 1.03, .95, -6), move(run[5], 1.06, .9, -9)], 2, 8, True)
save('chefe', 'jump', jump, 1, 8, False)
save('chefe', 'slam', [move(run[1], 1.1, .82), move(run[1], 1.05, .91)], 2, 8, False)
save('chefe', 'throw', throw, 4, 8, False)
save('chefe', 'stun', [dizzy(move(run[0], 1.02, .92 + wave(i, 4) * .015, -4 + wave(i, 4) * 3), i) for i in range(4)], 4, 8, True)

lix = [solid(c) for c in cells(2040, 220, 240, 4, 6)]
save('lixeira', 'throw', lix, 6, 9, False)
foot = (110, 226)
save('lixeira', 'idle', [move(lix[k], sx, sy, foot=foot) for k, sx, sy in [(1, 1, 1), (1, 1.02, .97), (1, 1, 1), (0, 1, 1), (0, .99, 1.02), (0, 1, 1)]], 6, 6, True)
nam = [solid(c, (185, 200, 255)) for c in cells(2280, 240, 340, 4, 6)]
save('namorado', 'livre', nam, 4, 9, True)

def tie(f):
    im = Image.fromarray(f); k = 4; big = im.resize((im.width * k, im.height * k)); d = ImageDraw.Draw(big)
    for y in (196, 214, 232):
        pts = [((80 + t * 8) * k, (y + np.sin(t / 10 * np.pi) * 7) * k) for t in range(11)]
        d.line(pts, fill=(8, 7, 10, 255), width=15 * k, joint='curve'); d.line(pts, fill=(232, 194, 122, 255), width=8 * k, joint='curve')
        for t in range(1, 10): d.line([(pts[t][0] - 2 * k, pts[t][1] - 4 * k), (pts[t][0] + 2 * k, pts[t][1] + 4 * k)], fill=(160, 118, 58, 255), width=2 * k)
    return np.array(big.resize(im.size, Image.LANCZOS))
save('namorado', 'preso', [tie(f) for f in nam], 4, 6, True)
save('fx', 'slash', [light(c) for c in cells(2620, 240, 260, 4, 6)], 4, 20, False)
save('fx', 'vapor', [light(c) for c in cells(2880, 128, 400, 6, 6)], 6, 12, True)

c = SRC[3280:3900, :1600]; d = np.abs(c - BG).max(-1) > 14
sky = np.cumsum(nd.binary_opening(d, iterations=2), 0) == 0 # acima do primeiro telhado
thin = d & sky; a = nd.gaussian_filter((~sky | thin).astype(float), .7)
a[-4:] = 0 # a textura se repete: última linha vazia para não vazar no topo
Image.fromarray(np.dstack([np.where((a < .9)[..., None], [77, 32, 128], c), a * 255]).clip(0, 255).astype(np.uint8)).save(ART / 'fundo/longe.png', optimize=True)
(ART / 'sprites.json').write_text(json.dumps(data, indent=1))
