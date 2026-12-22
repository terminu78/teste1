"""Corta a sobra vazia das folhas da heroína; ox/oy em sprites.json guardam o deslocamento."""
import json, pathlib
from PIL import Image

ART = pathlib.Path(__file__).parent.parent / 'art'
data = json.loads((ART / 'sprites.json').read_text()); before = after = 0
for name, d in data['heroina'].items():
    if 'ox' in d: continue
    f = ART / 'heroina' / f'{name}.png'; im = Image.open(f).convert('RGBA'); cw, ch, cols, n = d['cw'], d['ch'], d['cols'], d['n']
    cells = [im.crop((i % cols * cw, i // cols * ch, (i % cols + 1) * cw, (i // cols + 1) * ch)) for i in range(n)]
    b = [c.getchannel('A').getbbox() for c in cells]
    x0, y0 = max(0, min(v[0] for v in b) - 2), max(0, min(v[1] for v in b) - 2)
    x1, y1 = min(cw, max(v[2] for v in b) + 2), min(ch, max(v[3] for v in b) + 2)
    w, h = x1 - x0, y1 - y0; out = Image.new('RGBA', (w * cols, h * -(-n // cols)))
    for i, c in enumerate(cells): out.paste(c.crop((x0, y0, x1, y1)), (i % cols * w, i // cols * h))
    before += im.width * im.height * 4; after += out.width * out.height * 4
    out.save(f, optimize=True); d.update(cw=w, ch=h, ox=x0, oy=y0, fw=cw, fh=ch)
(ART / 'sprites.json').write_text(json.dumps(data, indent=1))
print(f'memória de vídeo da heroína: {before / 1e6:.0f} MB -> {after / 1e6:.0f} MB')
