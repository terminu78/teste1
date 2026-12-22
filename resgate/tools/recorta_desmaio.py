"""Cena de game over: separa a heroína do asfalto e calcula a malha com ossos.
Saída: art/cenas/desmaio_{fundo.jpg,ela.png,estrela.png,olho.png} e desmaio.json."""
import json, pathlib, heapq
import numpy as np
from PIL import Image
from scipy import ndimage as nd
ROOT = pathlib.Path(__file__).parent.parent; OUT = ROOT / 'art/cenas'
a = np.array(Image.open(ROOT / 'art_source/enviadas/game_over.png').convert('RGB')).astype(float); H, W = a.shape[:2]
hi, lo = a.max(-1), a.min(-1); sat = hi - lo
yellow = (a[..., 0] > 190) & (a[..., 1] > 140) & (a[..., 2] < 170)
# asfalto e sombra: cinza arroxeado, mais claro que o contorno preto
gray = (sat < 30) & (hi > 30) & (hi < 118)
bg, n = nd.label(nd.binary_erosion(gray, iterations=1))
size = nd.sum(gray, bg, range(n + 1)); size[0] = 0
bg = nd.binary_dilation(bg == size.argmax(), iterations=1) & gray

fig, n = nd.label(nd.binary_opening(~bg, iterations=3))
fig = fig == 1 + np.argmax(nd.sum(fig > 0, fig, range(1, n + 1)))
# o cinza preso entre cabelo, braços e pernas também é chão
holes, n = nd.label(nd.binary_erosion(gray & fig, iterations=3))
for i in range(1, n + 1):
    h = holes == i
    if h.sum() > 900 and abs(np.median(hi[h]) - 80) < 22: fig &= ~nd.binary_dilation(h, iterations=4)
yy, xx = np.mgrid[:H, :W]
fig = nd.gaussian_filter(nd.binary_fill_holes(fig).astype(float), 1.4) > .5
a_cut = a * nd.binary_dilation(fig, iterations=4)[..., None]
Image.fromarray(np.dstack([a_cut, nd.gaussian_filter(fig.astype(float), .7) * 255]).clip(0, 255).astype('uint8')).save(OUT / 'desmaio_ela.png', optimize=True)
# asfalto sem ela nem a sombra: cor suave dos arredores + grão de um trecho limpo
stars = nd.binary_dilation(yellow, iterations=9); stars[230:] = False
hole = nd.binary_dilation(fig, iterations=46) | nd.binary_dilation((hi < 66) & (hi > 25) & nd.binary_dilation(fig, iterations=120), iterations=4) & nd.binary_dilation(fig, iterations=120) | stars
w = (~hole).astype(float); num = np.dstack([nd.gaussian_filter(a[..., c] * w, 60) for c in range(3)]); den = nd.gaussian_filter(w, 60)
base = np.where(den[..., None] > 1e-4, num / np.maximum(den, 1e-4)[..., None], np.median(a[~hole], axis=0))
patch = a[1085:1190, 490:690]; grain = patch - np.dstack([nd.gaussian_filter(patch[..., c], 12) for c in range(3)])
tile = np.block([[[grain], [grain[:, ::-1]]], [[grain[::-1]], [grain[::-1, ::-1]]]]); reps = (H // tile.shape[0] + 1, W // tile.shape[1] + 1, 1)
fill = base + np.tile(tile, reps)[:H, :W]
soft = nd.gaussian_filter(hole.astype(float), 5)[..., None]; soft[hole] = 1
Image.fromarray((a * (1 - soft) + fill * soft).clip(0, 255).astype('uint8')).save(OUT / 'desmaio_fundo.jpg', quality=88)
# uma estrela dela e o disco do olho, para girar
x0, y0, x1, y1 = 308, 12, 382, 86; s = nd.binary_dilation(nd.binary_opening(yellow[y0:y1, x0:x1], iterations=2), iterations=3)
Image.fromarray(np.dstack([a[y0:y1, x0:x1], nd.gaussian_filter(s.astype(float), .7) * 255]).clip(0, 255).astype('uint8')).save(OUT / 'desmaio_estrela.png')
cx, cy, r = 444, 186, 27; d = np.hypot(yy - cy, xx - cx)[cy - r:cy + r, cx - r:cx + r]
Image.fromarray(np.dstack([a[cy - r:cy + r, cx - r:cx + r], np.clip(r - 1 - d, 0, 1) * 255]).astype('uint8')).save(OUT / 'desmaio_olho.png')

J = dict(topo=(440, 110), pescoco=(520, 310), quadril=(645, 575), ombro_e=(400, 405), cotovelo_e=(270, 482), mao_e=(75, 585), ombro_d=(735, 335), cotovelo_d=(825, 345), mao_d=(795, 160),
         coxa_e=(575, 650), joelho_e=(640, 895), pe_e=(320, 1080), coxa_d=(810, 610), joelho_d=(850, 795), pe_d=(1205, 930))
BONES = [('pescoco', 'topo'), ('quadril', 'pescoco'), ('coxa_e', 'coxa_d'), ('ombro_e', 'cotovelo_e'), ('cotovelo_e', 'mao_e'), ('ombro_d', 'cotovelo_d'), ('cotovelo_d', 'mao_d'),
         ('coxa_e', 'joelho_e'), ('joelho_e', 'pe_e'), ('coxa_d', 'joelho_d'), ('joelho_d', 'pe_d')]
names = list(J); Q = 8; small = nd.zoom(fig.astype(float), 1 / Q, order=1) > .3; sh, sw = small.shape
def geo(p, q):
    """distância por dentro do corpo até o osso: braço encostado no cabelo não se mistura"""
    dist = np.full(small.shape, 1e9); heap = []
    for t in np.linspace(0, 1, 60):
        x = int((p[0] + (q[0] - p[0]) * t) / Q); y = int((p[1] + (q[1] - p[1]) * t) / Q)
        if 0 <= y < sh and 0 <= x < sw and dist[y, x] > 0: dist[y, x] = 0; heapq.heappush(heap, (0., y, x))
    while heap:
        d, y, x = heapq.heappop(heap)
        if d > dist[y, x]: continue
        for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            v, u = y + dy, x + dx
            if 0 <= v < sh and 0 <= u < sw:
                e = d + Q * np.hypot(dy, dx) * (1 if small[v, u] else 6)
                if e < dist[v, u]: dist[v, u] = e; heapq.heappush(heap, (e, v, u))
    return dist
D = np.array([geo(J[p], J[q]) for p, q in BONES])
D[0] -= 45 # o cabelo todo segue a cabeça
STEP = 34; near = nd.binary_dilation(fig, iterations=2); ids = {}; verts = []; tris = []
def vert(i, j):
    if (i, j) not in ids:
        x, y = min(i * STEP, W - 1), min(j * STEP, H - 1); d = D[:, min(y // Q, sh - 1), min(x // Q, sw - 1)]
        k = np.argsort(d)[:3]; v = np.exp(-(d[k] - d[k[0]]) / 24.); v /= v.sum()
        ids[i, j] = len(verts); verts.append([x, y] + [int(b) for b in k] + [round(float(b), 3) for b in v])
    return ids[i, j]
for j in range(H // STEP + 1):
    for i in range(W // STEP + 1):
        if near[j * STEP:(j + 1) * STEP, i * STEP:(i + 1) * STEP].any():
            p, q, r, s = vert(i, j), vert(i + 1, j), vert(i + 1, j + 1), vert(i, j + 1); tris += [p, q, r, p, r, s]
(OUT / 'desmaio.json').write_text(json.dumps(dict(size=[W, H], joints=[J[n] for n in names], names=names, bones=[[names.index(p), names.index(q)] for p, q in BONES], verts=verts, tris=tris)))
print(len(verts), 'vértices')
