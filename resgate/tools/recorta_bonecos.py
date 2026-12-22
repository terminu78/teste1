"""Bruxa caída e namorada: recorte do desenho enviado, malha com ossos e discos dos olhos."""
import pathlib
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from ossos import malha
R = pathlib.Path(__file__).parent.parent; E = R / 'art_source/enviadas'; OUT = R / 'art/cenas'
CORPO = [('pescoco', 'topo'), ('quadril', 'pescoco'), ('coxa_e', 'coxa_d'), ('ombro_e', 'cotovelo_e'), ('cotovelo_e', 'mao_e'), ('ombro_d', 'cotovelo_d'), ('cotovelo_d', 'mao_d'),
         ('coxa_e', 'joelho_e'), ('joelho_e', 'pe_e'), ('coxa_d', 'joelho_d'), ('joelho_d', 'pe_d')]
def grava(a, m, nome):
    al = nd.gaussian_filter(m.astype(float), .7); a = a * nd.binary_dilation(m, iterations=3)[..., None]
    Image.fromarray(np.dstack([a, al * 255]).clip(0, 255).astype('uint8')).save(OUT / nome, optimize=True)
# --- bruxa
a = np.array(Image.open(E / 'bruxa_caida.png').convert('RGB')).astype(float); lo, sat = a.min(-1), a.max(-1) - a.min(-1)
lab, n = nd.label((lo > 140) & (sat < 34)); edge = np.unique(np.r_[lab[0], lab[-1], lab[:, 0], lab[:, -1]]); bg = np.isin(lab, edge[edge > 0])
for i, s in enumerate(nd.sum(lab > 0, lab, range(n + 1))): # vão dentro do rabo e entre pernas
    if i and s > 900: bg |= lab == i
fig = nd.binary_opening(~bg, iterations=2); corte = np.zeros_like(fig); H, W = fig.shape; yy, xx = np.mgrid[:H, :W]
lab, n = nd.label(fig); size = nd.sum(fig, lab, range(n + 1)); order = np.argsort(size[1:])[::-1] + 1
print('partes', [(int(size[i]), [int(v) for v in nd.center_of_mass(lab == i)[::-1]]) for i in order[:5]])
poli = lambda pts: np.array(ImageDraw.Draw(tela := Image.new('1', (W, H))).polygon(pts, fill=1) or tela)
orelha = poli([(418, 105), (404, 122), (388, 152), (454, 164), (441, 132), (428, 113)])
chapeu = poli([(60, 50), (325, 50), (322, 170), (311, 197), (304, 207), (262, 210), (240, 219), (248, 245), (277, 277), (279, 285), (248, 312), (130, 365), (60, 365)])
# riscos brancos e estrelinhas por cima da orelha e do chapéu: cor do vizinho mais próximo
risco = nd.binary_dilation((orelha | chapeu & (xx > 285)) & (lo > 105) & ~(orelha & (sat > 60)), iterations=3)
risco |= chapeu & (np.hypot(xx - 307, yy - 157) < 13)
iy, ix = nd.distance_transform_edt(risco, return_distances=False, return_indices=True); a = np.where(risco[..., None], a[iy, ix], a)
body = lab == order[0]; hat = (body | nd.binary_fill_holes(chapeu & (lab == lab[210, 150]))) & chapeu; hat = nd.binary_closing(hat, iterations=8) & chapeu
hat = nd.gaussian_filter(nd.binary_opening(hat, iterations=3).astype(float), 2.5) > .5
body = (body | orelha) & ~chapeu; l2, _ = nd.label(body); body = l2 == 1 + np.argmax(nd.sum(body, l2, range(1, l2.max() + 1)))
grava(a, body, 'bruxa_corpo.png'); grava(a, hat, 'bruxa_chapeu.png')
Image.open(OUT / 'bruxa_chapeu.png').crop((60, 60, 340, 370)).save(OUT / 'bruxa_chapeu.png', optimize=True)
for i, (cx, cy, r) in enumerate(((380, 262, 23), (441, 221, 22))):
    d = np.hypot(yy - cy, xx - cx)[cy - r:cy + r, cx - r:cx + r]
    Image.fromarray(np.dstack([a[cy - r:cy + r, cx - r:cx + r], np.clip(r - 1 - d, 0, 1) * 255]).astype('uint8')).save(OUT / f'bruxa_olho{i}.png')
J = dict(topo=(415, 215), pescoco=(470, 345), quadril=(605, 480), ombro_e=(425, 385), cotovelo_e=(362, 470), mao_e=(255, 540), ombro_d=(595, 325), cotovelo_d=(670, 345), mao_d=(785, 330),
         coxa_e=(585, 545), joelho_e=(735, 610), pe_e=(745, 785), coxa_d=(665, 440), joelho_d=(835, 495), pe_d=(1030, 585), rabo_a=(535, 555), rabo_b=(500, 675), rabo_c=(400, 685), rabo_d=(378, 590))
malha(body, J, CORPO + [('rabo_a', 'rabo_b'), ('rabo_b', 'rabo_c'), ('rabo_c', 'rabo_d')], OUT / 'bruxa.json', {0: 40}, 28)
# --- namorada
im = np.array(Image.open(E / 'namorada_paz.png')).astype(float); m = im[..., 3] > 150
lab, n = nd.label(nd.binary_opening(m, iterations=2)); m = lab == 1 + np.argmax(nd.sum(m, lab, range(1, n + 1))); m = nd.gaussian_filter(m.astype(float), 1.6) > .55
im = np.pad(im[..., :3], ((30, 40), (40, 40), (0, 0))); m = np.pad(m, ((30, 40), (40, 40))) # folga para a borda
grava(im, m, 'ela_corpo.png')
P = lambda x, y: (x + 40, y + 30)
J = dict(topo=P(520, 130), pescoco=P(552, 350), quadril=P(590, 640), ombro_e=P(445, 385), cotovelo_e=P(262, 252), mao_e=P(345, 190), ombro_d=P(710, 440), cotovelo_d=P(795, 545), mao_d=P(735, 330),
         coxa_e=P(450, 720), joelho_e=P(590, 1010), pe_e=P(270, 975), coxa_d=P(680, 740), joelho_d=P(575, 1130), pe_d=P(545, 1385), cabelo_e=P(415, 330), cabelo_d=P(665, 335))
malha(m, J, CORPO + [('topo', 'cabelo_e'), ('topo', 'cabelo_d')], OUT / 'ela.json', {0: 45, 11: 20, 12: 20})
