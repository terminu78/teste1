"""Recorta os quatro desenhos da bruxa (art_source/enviadas/bruxa_*.png). Cada pose vira uma textura só;
rabo, chapéu e respiração se mexem no shader scripts/actors/witch.gdshader."""
import json, pathlib
import numpy as np
from PIL import Image
from scipy import ndimage as nd
R = pathlib.Path(__file__).parent.parent; OUT = R / 'art/bruxa'; OUT.mkdir(exist_ok=True)
W, H, K = 700, 1160, .55 # quadro em pixels do desenho e redução
FOOT = {'costas': (432, 1112), 'lado': (455, 1108), 'frente': (425, 1108), 'lanca': (425, 1108)}
for name, (fx, fy) in FOOT.items():
    a = np.array(Image.open(R / f'art_source/enviadas/bruxa_{name}.png').convert('RGB')).astype(float)
    lo, sat = a.min(-1), a.max(-1) - a.min(-1)
    lab, _ = nd.label((lo > np.where(np.arange(len(a)) > 980, 150, 226)[:, None]) & (sat < 26)) # branco e a sombra cinza do chão
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    bg = np.isin(lab, edge[edge > 0])
    hole, n = nd.label((lo > 236) & ~bg) # vãos fechados entre braço, pernas e corpo
    for i in range(1, n + 1):
        h = hole == i; y, x = nd.center_of_mass(h)
        if h.sum() > 120 and y > 380: bg |= nd.binary_dilation(h, iterations=2)
    fig, n = nd.label(~nd.binary_dilation(bg, iterations=1)); size = nd.sum(fig > 0, fig, range(n + 1)); size[0] = 0; order = np.argsort(size)
    if name == 'frente': # balão com coração, usado no feitiço
        b = fig == order[-2]; ys, xs = np.where(b); s = slice(ys.min() - 3, ys.max() + 4), slice(xs.min() - 3, xs.max() + 4)
        im = np.dstack([a[s], nd.gaussian_filter(b[s].astype(float), .7) * 255]); Image.fromarray(im.clip(0, 255).astype('uint8')).save(R / 'art/itens/feitico.png')
    m = nd.gaussian_filter((fig == order[-1]).astype(float), .8)
    rim = nd.binary_dilation(m > .5, iterations=5); rim = nd.gaussian_filter(rim.astype(float), .9) # halo claro: ela é preta no cenário escuro
    al = np.maximum(m, rim); rgb = a * m[..., None] + np.array([222, 160, 255.]) * (1 - m[..., None])
    im = Image.fromarray(np.dstack([rgb, al * 255]).clip(0, 255).astype('uint8'))
    c = Image.new('RGBA', (W, H)); c.paste(im, (W // 2 - fx, H - 20 - fy)); c.resize((int(W * K), int(H * K)), Image.LANCZOS).save(OUT / f'{name}.png', optimize=True)
    print(name, size[order[-3:]])
f = R / 'art/sprites.json'; j = json.loads(f.read_text()); d = dict(cw=int(W * K), ch=int(H * K), cols=1, n=1, fps=1, loop=True)
j['bruxa'] = {n: {**d, 'file': p} for n, p in dict(idle='lado', run='lado', charm='frente', throw='frente', slam='frente', stun='costas', back='costas', windup='lanca', jump='lanca').items()}
f.write_text(json.dumps(j, indent=1))
