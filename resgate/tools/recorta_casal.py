"""Namorado (boneco com ossos e folhas da fase), namorada de costas e imagens dos finais, a partir dos desenhos enviados."""
import json, pathlib
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from ossos import malha
R = pathlib.Path(__file__).parent.parent; E = R / 'art_source/enviadas'; ART = R / 'art'; OUT = ART / 'cenas'
CORPO = [('pescoco', 'topo'), ('quadril', 'pescoco'), ('coxa_e', 'coxa_d'), ('ombro_e', 'cotovelo_e'), ('cotovelo_e', 'mao_e'), ('ombro_d', 'cotovelo_d'), ('cotovelo_d', 'mao_d'),
         ('coxa_e', 'joelho_e'), ('joelho_e', 'pe_e'), ('coxa_d', 'joelho_d'), ('joelho_d', 'pe_d')]
def figura(nome):
    """Maior parte opaca do desenho (o balão de coração fica de fora)."""
    a = np.array(Image.open(E / nome).convert('RGBA')).astype(float); m = a[..., 3] > 150
    lab, n = nd.label(nd.binary_opening(m, iterations=2)); m = lab == 1 + np.argmax(nd.sum(m, lab, range(1, n + 1)))
    return a[..., :3], nd.gaussian_filter(m.astype(float), 1.4) > .55
def rgba(a, m): return Image.fromarray(np.dstack([a * nd.binary_dilation(m, iterations=3)[..., None], nd.gaussian_filter(m.astype(float), .7) * 255]).clip(0, 255).astype('uint8'))

# --- namorado com ossos
a, m = figura('namorado.png'); rgba(a, m).save(OUT / 'ele_corpo.png', optimize=True)
malha(m, dict(topo=(410, 130), pescoco=(430, 470), quadril=(445, 745), ombro_e=(325, 500), cotovelo_e=(225, 595), mao_e=(355, 690), ombro_d=(530, 490), cotovelo_d=(645, 470), mao_d=(685, 310),
              coxa_e=(385, 780), joelho_e=(350, 910), pe_e=(310, 1070), coxa_d=(500, 780), joelho_d=(495, 910), pe_d=(520, 1060)), CORPO, OUT / 'ele.json', {0: 60}, 30)

# --- folhas da fase: o antebraço acena por trás da manga dobrada
H, W = m.shape; tela = Image.new('L', (W, H)); ImageDraw.Draw(tela).polygon([(595, 235), (760, 235), (760, 400), (668, 463), (640, 452), (612, 415), (590, 330)], fill=255)
braco = m & (np.array(tela) > 0); corpo = rgba(a, m & ~braco); mao = rgba(a, braco)
def quadro(ang, estica, corda):
    f = Image.new('RGBA', (W, H)); f.alpha_composite(mao.rotate(ang, Image.BICUBIC, center=(638, 455))); f.alpha_composite(corpo)
    if corda:
        d = ImageDraw.Draw(f)
        for y in (590, 640, 690):
            p = [(308 + t * 27, y + np.sin(t / 10 * np.pi) * 20) for t in range(11)]
            d.line(p, fill=(8, 7, 10, 255), width=40, joint='curve'); d.line(p, fill=(232, 194, 122, 255), width=22, joint='curve')
            for x, z in p[1:-1]: d.line([(x - 6, z - 10), (x + 6, z + 10)], fill=(160, 118, 58, 255), width=6)
    k = .3; w, h = round(W * k), round(H * k * estica); f = f.convert('RGBa').resize((w, h), Image.LANCZOS).convert('RGBA')
    c = Image.new('RGBA', (240, 340)); c.paste(f, (120 - round(412 * k), 326 - round(1108 * k * estica)))
    c = np.array(c).astype(float); al = c[..., 3:] / 255 # borda clara para destacar do fundo escuro
    halo = np.clip(nd.gaussian_filter(nd.binary_dilation(al[..., 0] > .5, iterations=2).astype(float), .7) * 1.3 - .15, 0, 1)
    return Image.fromarray(np.dstack([np.array([185, 200, 255]) * (1 - al) + c[..., :3] * al, np.maximum(al[..., 0], halo) * 255]).clip(0, 255).astype('uint8'))
data = json.loads((ART / 'sprites.json').read_text())
for nome, amp, fps, corda in (('livre', 16, 9, False), ('preso', 24, 12, True)):
    folha = Image.new('RGBA', (960, 680))
    for i in range(8): s = np.sin(i / 8 * 2 * np.pi); folha.paste(quadro(amp * s, 1 + .012 * s, corda), (i % 4 * 240, i // 4 * 340))
    folha.save(ART / f'namorado/{nome}.png', optimize=True); data['namorado'][nome] = dict(cw=240, ch=340, cols=4, n=8, fps=fps, loop=True)
(ART / 'sprites.json').write_text(json.dumps(data, indent=1))

# --- namorada de costas, na mesma tela e com o mesmo pé de apoio de ela_corpo.png
K, DX, DY = 1.2, 63, 101; a, m = figura('namorada_costas.png'); f = rgba(a, m); f = f.convert('RGBa').resize((round(f.width * K), round(f.height * K)), Image.LANCZOS).convert('RGBA')
c = Image.new('RGBA', Image.open(OUT / 'ela_corpo.png').size); c.paste(f, (DX, DY)); c.save(OUT / 'ela_costas_corpo.png', optimize=True)
P = lambda x, y: (round(x * K + DX), round(y * K + DY))
malha(np.array(c)[..., 3] > 128, dict(topo=P(410, 90), pescoco=P(435, 285), quadril=P(430, 490), ombro_e=P(340, 315), cotovelo_e=P(205, 200), mao_e=P(275, 180), ombro_d=P(535, 335), cotovelo_d=P(625, 440), mao_d=P(588, 255),
      coxa_e=P(330, 600), joelho_e=P(390, 790), pe_e=P(215, 770), coxa_d=P(490, 620), joelho_d=P(445, 850), pe_d=P(435, 1095), cabelo_e=P(300, 235), cabelo_d=P(515, 245)),
      CORPO + [('topo', 'cabelo_e'), ('topo', 'cabelo_d')], OUT / 'ela_costas.json', {0: 45, 11: 20, 12: 20})

# --- finais: o bom é a foto do casal; o ruim é ela derrotada
for de, para in (('final_bom.jpg', 'final_bom.jpg'), ('game_over.png', 'final_ruim.jpg')): Image.open(E / de).convert('RGB').save(OUT / para, quality=90)
