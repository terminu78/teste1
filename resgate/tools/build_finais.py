"""Cenas PROVISÓRIAS dos finais, montadas com a arte do jogo. Para trocar, basta pôr outra imagem
em art/cenas/final_bom.jpg e art/cenas/final_ruim.jpg (de preferência com cerca de 1312x1200)."""
import json, pathlib
from PIL import Image, ImageDraw, ImageFont
A = pathlib.Path(__file__).parent.parent / 'art'; J = json.loads((A / 'sprites.json').read_text()); W, H = 1312, 1000
def frame(s, n, i, k, flip=False):
    d = J[s][n]; x, y = i % d['cols'] * d['cw'], i // d['cols'] * d['ch']
    f = Image.open(A / s / f'{n}.png').convert('RGBA').crop((x, y, x + d['cw'], y + d['ch'])); f = f.crop(f.getbbox())
    f = f.transpose(Image.FLIP_LEFT_RIGHT) if flip else f
    return f.resize((int(f.width * k), int(f.height * k)), Image.LANCZOS)
def stage(pre, near):
    b = Image.open(A / f'fundo/{pre}ceu.png').convert('RGBA').crop((100, 0, 100 + W, 900)).resize((W, H))
    for n, y in (('longe', 250), ('perto', near)): im = Image.open(A / f'fundo/{pre}{n}.png').convert('RGBA'); b.alpha_composite(im.crop((0, 0, W, min(620, H - y))), (0, y))
    return b
def foot(b, f, x, y): b.alpha_composite(f, (int(x - f.width / 2), int(y - f.height)))
def ground(b, y, tiles):
    t = Image.open(A / tiles).convert('RGBA').crop((0, 0, 128, 128))
    for x in range(0, W, 128): b.alpha_composite(t.crop((0, 0, 128, min(128, H - y))), (x, y))
b = stage('parque_', 330); ground(b, 890, 'blocos_parque.png')
foot(b, frame('heroina', 'idle', 0, 1.75), 480, 893); foot(b, frame('namorado', 'livre', 0, 1.75), 850, 893)
for i in range(5): c = Image.open(A / f'itens/refri_{i}.png').convert('RGBA').rotate(12 - i * 6, expand=True, resample=Image.BICUBIC); foot(b, c, 400 + i * 128, 210 + abs(i - 2) * 26)
b.convert('RGB').save(A / 'cenas/final_bom.jpg', quality=88)
b = stage('', 360); ground(b, 890, 'blocos.png')
b.alpha_composite(Image.new('RGBA', (W, H), (12, 6, 40, 90)))
foot(b, frame('chefe', 'idle', 0, 1.0), 1090, 893); foot(b, frame('namorado', 'preso', 0, 1.15), 880, 893); foot(b, frame('heroina', 'sleep', 6, 1.9), 380, 905)
b.convert('RGB').save(A / 'cenas/final_ruim.jpg', quality=88)
