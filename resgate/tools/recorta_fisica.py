"""Corta a segunda folha enviada: gato cestinha e peças de física.
Fonte: art_source/fisica_grande.png (enviadas/fisica.jpg ampliada 4x, reduzida a 1320 px)."""
import json, pathlib
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).parent.parent; ART = ROOT / 'art'
SRC = np.array(Image.open(ROOT / 'art_source/fisica_grande.png').convert('RGB')).astype(float)
H, W = SRC.shape[:2]
BG = np.median(SRC[:, 1000:1300].reshape(-1, 3), 0); INK = np.array([6, 5, 9.])
d = np.abs(SRC - BG).max(-1)
lab, n = nd.label((d < 17) & (SRC[..., 2] - SRC[..., 0] > 18))
size = nd.sum(lab > 0, lab, range(n + 1)); edge = np.unique(np.r_[lab[:, -1], lab[-1], lab[0], lab[:, 0]])
out = np.isin(lab, edge[edge > 0]) | np.isin(lab, np.flatnonzero(size > 200)) & (lab > 0)
out[:, :3] = True # sujeira da borda da folha
obj = ~out; parts, n = nd.label(nd.binary_dilation(obj)); size = nd.sum(obj, parts, range(n + 1))
tall = np.zeros(n + 1); boxes = nd.find_objects(parts)
for k, b in enumerate(boxes, 1): tall[k] = b[0].stop - b[0].start
obj &= np.isin(parts, np.flatnonzero((size > 300) & (tall > 12)))
# objetos: abre a máscara para tirar fiapos; o gato mantém os bigodes
obj[490:] = (obj & nd.binary_dilation(nd.binary_opening(obj, iterations=2), iterations=2))[490:]
parts, n = nd.label(obj)
a = np.clip((nd.gaussian_filter(obj.astype(float), .8) - .35) / .5, 0, 1)
near = nd.binary_dilation(~obj, iterations=3)
col = np.where((near & (SRC.sum(-1) < 190))[..., None], INK, SRC)
halo = np.clip(nd.gaussian_filter(nd.binary_dilation(obj, iterations=2).astype(float), .7) * 1.4 - .2, 0, 1)

def rgba(rim=(255, 196, 214)):
    if rim is None: return np.dstack([col, a * 255]).clip(0, 255).astype(np.uint8)
    return np.dstack([np.array(rim) * (1 - a[..., None]) + col * a[..., None], np.maximum(a, halo) * 255]).clip(0, 255).astype(np.uint8)
ROSA, LISO = Image.fromarray(rgba()), Image.fromarray(rgba(None))

def sheet(name, y, n, top):
    """top: folga acima da linha; orelhas do arremesso passam do quadro."""
    im = Image.new('RGBA', (220 * n, 240 + top))
    for i in range(n): im.paste(ROSA.crop((i * 220, max(0, y - top), (i + 1) * 220, y + 240)), (i * 220, max(0, top - y)))
    im.save(ART / 'gato' / f'{name}.png', optimize=True); return dict(cw=220, ch=240 + top, cols=n, n=n)
data = json.loads((ART / 'sprites.json').read_text())
data['gato'] = {'idle': {**sheet('idle', 0, 6, 10), 'fps': 11, 'loop': True}, 'throw': {**sheet('throw', 240, 4, 10), 'fps': 9, 'loop': False}}
(ART / 'sprites.json').write_text(json.dumps(data, indent=1))

def item(name, box, size, center, scale=1.0, rim=False):
    """center: ponto da folha que cai no meio da imagem final."""
    im = (ROSA if rim else LISO).copy()
    # só o que está inteiro dentro da caixa pertence a este objeto
    x0, y0, x1, y1 = box; ids = np.unique(parts[y0:y1, x0:x1])
    own = [k for k in ids if k and (parts[y0:y1, x0:x1] == k).sum() > .93 * (parts == k).sum()]
    keep = nd.binary_dilation(np.isin(parts, own), iterations=4) & ~nd.binary_dilation((parts > 0) & ~np.isin(parts, own), iterations=2)
    arr = np.array(im); arr[~keep, 3] = 0; im = Image.fromarray(arr)
    im = im.crop(box); im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    o = Image.new('RGBA', size); o.paste(im, (round(size[0] / 2 - (center[0] - box[0]) * scale), round(size[1] / 2 - (center[1] - box[1]) * scale)))
    o.save(ART / 'itens' / f'{name}.png', optimize=True)

def middle(x0, y0, x1, y1):
    ys, xs = np.where(obj[y0:y1, x0:x1]); return (x0 + (xs.min() + xs.max()) / 2, y0 + (ys.min() + ys.max()) / 2)
BOX = {'piano': (0, 490, 320, 757), 'pedra': (0, 757, 145, 897), 'caixote': (0, 899, 150, 1040), 'globo': (0, 1040, 116, 1150),
       'demolicao': (0, 1136, 150, 1278), 'viga': (0, 1279, 330, 1352), 'cacamba': (0, 1354, 165, 1472), 'bola': (0, 1474, 90, 1556)}
item('piano', BOX['piano'], (320, 278), middle(*BOX['piano']), rim=True)
item('pedra', BOX['pedra'], (140, 140), middle(*BOX['pedra']), rim=True)
item('caixote', BOX['caixote'], (144, 144), middle(*BOX['caixote']), 1.05)
item('globo', BOX['globo'], (120, 120), (55, 1096), rim=True) # o centro é o da esfera, sem a haste
item('demolicao', BOX['demolicao'], (190, 190), (64, 1216), rim=True)
item('viga', BOX['viga'], (324, 80), middle(*BOX['viga']))
item('cacamba', BOX['cacamba'], (166, 120), middle(*BOX['cacamba']))
item('bola', BOX['bola'], (84, 84), middle(*BOX['bola']), rim=True)
