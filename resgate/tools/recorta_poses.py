"""Limpa os desenhos de art_source/enviadas e gera art_source/poses/*.png + poses.json.

Tira fundo, brilho e destroços, iguala o azul do jeans ao da arte base e anota,
para cada pose, a escala e o ponto de apoio. Requer numpy, scipy e pillow.
"""
import json, pathlib
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

SRC = pathlib.Path(__file__).parent.parent / 'art_source'
OUT = SRC / 'poses'; OUT.mkdir(exist_ok=True)
JEANS = np.array([51, 85, 160.])
meta = {}

def load(name):
    a = np.array(Image.open(SRC / 'enviadas' / f'{name}.png').convert('RGBA')).astype(float)
    if a[..., 3].min() == 255: # sem transparência: remove o branco ligado à borda
        lab, _ = nd.label(a[..., :3].min(-1) > 225)
        edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
        a[..., 3] = np.where(np.isin(lab, edge[edge > 0]), 0, 255)
    return a

def cut(name, img, box, erase=()):
    """Recorta a figura principal dentro de box, com borda preta limpa."""
    x0, y0, x1, y1 = box
    a = img[y0:y1, x0:x1].copy()
    if erase:
        m = Image.new('L', (img.shape[1], img.shape[0])); d = ImageDraw.Draw(m)
        for p in erase: d.polygon(p, fill=255)
        a[np.array(m)[y0:y1, x0:x1] > 0, 3] = 0
    lab, n = nd.label(a[..., 3] >= 250)
    solid = lab == 1 + np.argmax(nd.sum(lab > 0, lab, range(1, n + 1)))
    solid = nd.binary_opening(solid, iterations=1) # tira fiapos
    solid = nd.gaussian_filter(solid.astype(float), 1.6) > .5 # alisa o serrilhado
    near = nd.binary_dilation(solid, iterations=2)
    a[near & ~solid, :3] = (8, 7, 10) # o halo colorido vira contorno
    alpha = nd.gaussian_filter(nd.binary_dilation(solid).astype(float), .7) * near
    a[..., 3] = alpha * 255
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    blue = (b > r + 35) & (g > r + 8) # jeans; a sombra roxa tem r > g
    lit = blue & (b > 140)
    a[blue, :3] *= JEANS / np.median(a[lit][:, :3], axis=0)
    ys, xs = np.where(a[..., 3] > 20); X0, Y0, X1, Y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    a = a[Y0:Y1, X0:X1].clip(0, 255).astype('uint8')
    Image.fromarray(a).save(OUT / f'{name}.png', optimize=True)
    return a, x0 + X0, y0 + Y0

def pose(name, img, box, scale, anchor, erase=()):
    """anchor: ponto (x, y) do desenho enviado que cai no apoio do quadro."""
    a, ox, oy = cut(name, img, box, erase)
    ay = a.shape[0] if anchor[1] is None else anchor[1] - oy # None: sola no chão
    meta[name] = dict(oy=int(oy), w=a.shape[1], h=a.shape[0], ax=anchor[0] - ox, ay=ay, s=scale)

pose('olhar', load('olhar'), (0, 0, 1214, 1296), .2365, (625, None))
a, b, c, d = (load(f'salto_{k}') for k in 'abcd')
pose('queda', a, (800, 100, 1450, 1024), .285, (1045, 610))
pose('salto_1', d, (150, 0, 740, 830), .295, (450, 490))
pose('salto_2', c, (120, 0, 700, 835), .300, (420, 465))
pose('salto_3', b, (90, 0, 720, 870), .275, (400, 520))
pose('pouso_1', c, (800, 260, 1450, 1000), .292, (1090, None))
pose('pouso_2', d, (800, 200, 1500, 960), .280, (1140, None), [
    [(800, 780), (925, 780), (927, 850), (926, 872), (936, 895), (955, 912), (990, 916), (1015, 912), (1025, 895), (1029, 874), (1095, 869), (1150, 871),
     (1200, 872), (1196, 900), (1171, 921), (1171, 960), (800, 960)],
    [(1500, 700), (1400, 730), (1345, 785), (1343, 825), (1345, 848), (1363, 857), (1375, 870), (1376, 884), (1369, 899), (1345, 907), (1332, 915), (1332, 960), (1500, 960)]])
pose('joelhos', b, (800, 260, 1536, 945), .270, (1100, None))

w = load('andar')
# ordem do ciclo na folha enviada (1 a 12); a 10 repete a 4
for i, k in enumerate([4, 7, 1, 8, 5, 9, 12, 6, 2, 3, 11], 1):
    lab_box = [(20, 0, 290, 505), (300, 0, 535, 505), (560, 0, 820, 505), (840, 0, 1150, 505), (1110, 0, 1345, 505), (1340, 0, 1536, 505),
               (20, 512, 312, 1010), (312, 512, 554, 1010), (554, 512, 805, 1010), (820, 512, 1150, 1010), (1080, 512, 1326, 1010), (1326, 512, 1536, 1010)][k - 1]
    n = f'andar_{i:02d}'
    crop, ox, oy = cut(n, w, lab_box)
    xs = np.where(crop[8:70, :, 3] > 200)[1] # alinha pelo topo da cabeça, igual em todos
    meta[n] = dict(w=crop.shape[1], h=crop.shape[0], ax=float(xs.mean()) - 2, ay=crop.shape[0], s=.628)
(OUT / 'poses.json').write_text(json.dumps(meta, indent=1, default=float))
