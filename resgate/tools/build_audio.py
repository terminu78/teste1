"""Sintetiza todos os efeitos e as duas músicas (nada de terceiros). Requer numpy e ffmpeg."""
import subprocess, wave, pathlib
import numpy as np
SR = 32000; OUT = pathlib.Path(__file__).parent.parent / 'audio'; rng = np.random.default_rng(3)
def t(d): return np.arange(int(SR * d)) / SR
def env(n, a=.004, k=5): x = np.arange(n) / n; return np.minimum(1, np.arange(n) / (a * SR)) * np.exp(-k * x) * np.minimum(1, (n - np.arange(n)) / 200)
def sweep(f0, f1, d, shape='sin', k=4):
    f = np.geomspace(f0, f1, int(SR * d)); p = 2 * np.pi * np.cumsum(f) / SR
    w = {'sin': np.sin(p), 'sq': np.tanh(3 * np.sin(p)), 'saw': 2 * ((p / 2 / np.pi) % 1) - 1}[shape]
    return w * env(len(w), k=k)
def noise(d, lo, hi, k=5):
    n = int(SR * d); s = np.fft.rfft(rng.standard_normal(n)); f = np.fft.rfftfreq(n, 1 / SR)
    s[(f < lo) | (f > hi)] = 0; w = np.fft.irfft(s, n); return w / np.abs(w).max() * env(n, k=k)
def mix(*a): o = np.zeros(max(len(x) for x in a)); [o.__setitem__(slice(0, len(x)), o[:len(x)] + x) for x in a]; return o
def at(x, d): return np.concatenate([np.zeros(int(SR * d)), x])
def save(name, x, vol=.7, ogg=False):
    x = x / np.abs(x).max() * vol; f = OUT / f'{name}.wav'
    with wave.open(str(f), 'wb') as w: w.setparams((1, 2, SR, 0, 'NONE', '')); w.writeframes((x * 32767).astype('<i2').tobytes())
    if ogg: subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', f, '-c:a', 'libvorbis', '-q:a', '3', f.with_suffix('.ogg')], check=True); f.unlink()
save('jump', sweep(260, 620, .16, 'sq'), .35)
save('land', noise(.09, 60, 700), .4)
save('dash', noise(.24, 500, 6000, 4), .45)
save('swing', noise(.14, 900, 7000, 4), .4)
save('hit', mix(noise(.13, 200, 5000, 7), sweep(320, 90, .13, 'sq')), .7)
save('hurt', mix(sweep(520, 120, .32, 'saw'), noise(.2, 100, 2500)), .6)
save('kill', mix(sweep(700, 80, .3, 'sq'), noise(.3, 200, 4000)), .6)
save('heal', mix(sweep(520, 530, .4), at(sweep(660, 670, .4), .09), at(sweep(880, 890, .5), .18)), .5)
save('lamp', mix(*[at(sweep(f, f * 1.003, .7, k=5), i * .08) for i, f in enumerate([523, 659, 784, 1046])]), .5)
save('throw', sweep(300, 700, .2, 'sin'), .4)
save('slam', mix(sweep(140, 34, .5, 'sq'), noise(.4, 30, 900)), .9)
save('roar', mix(sweep(190, 70, .8, 'saw', 2), noise(.8, 100, 1400, 2) * .7), .7)
save('click', sweep(700, 1000, .06), .4)
save('crack', noise(.2, 800, 5000, 6), .4)
save('win', mix(*[at(sweep(f, f * 1.002, .9, 'sq', 5), i * .14) for i, f in enumerate([392, 523, 659, 784, 1046])]), .5)
def hz(m): return 440 * 2 ** ((m - 69) / 12)
def music(name, bpm, chords, bass_pat, lead, bars):
    b = 60 / bpm; n = int(SR * b * 4 * bars); o = np.zeros(n + SR * 2)
    def put(x, pos, v): i = int(pos * b * SR); o[i:i + len(x)] += x * v
    kick = sweep(150, 42, .22, k=6); hat = noise(.05, 7000, 15000, 8); snare = mix(noise(.18, 900, 8000, 6), sweep(240, 150, .1) * .6)
    for bar in range(bars):
        ch = chords[bar % len(chords)]
        for q in range(4): put(kick, bar * 4 + q, .75); put(hat, bar * 4 + q + .5, .22)
        put(snare, bar * 4 + 1, .4); put(snare, bar * 4 + 3, .4)
        for i, s in enumerate(bass_pat):
            if s is not None: put(sweep(hz(ch[0] - 24 + s), hz(ch[0] - 24 + s), b * .48, 'saw', 3) * .8, bar * 4 + i * .5, .34)
        for i in range(16): m = ch[[0, 1, 2, 1][i % 4]] + (12 if i % 8 > 3 else 0); put(sweep(hz(m), hz(m), b * .3, 'sq', 5), bar * 4 + i * .25, .09)
        for m in ch: tt = t(b * 4); put((np.sin(2 * np.pi * hz(m) * tt) + .5 * np.sin(2 * np.pi * hz(m) * 1.006 * tt)) * np.minimum(1, tt * 6) * np.minimum(1, (tt[-1] - tt) * 8), bar * 4, .06)
        if bar >= bars // 2 or name == 'chefe':
            for pos, m, d in lead[bar % len(lead)]: tt = t(b * d); put(np.tanh(2 * np.sin(2 * np.pi * hz(m) * tt + .25 * np.sin(2 * np.pi * 5.5 * tt))) * env(len(tt), .01, 2.2), bar * 4 + pos, .13)
    o[:SR * 2] += o[n:n + SR * 2]; save(name, o[:n], .6, True) # cauda volta ao início: laço sem emenda
music('fase', 104, [[57, 60, 64], [53, 57, 60], [60, 64, 67], [55, 59, 62]], [0, None, 0, 12, None, 0, 7, 12],
      [[(0, 76, 1.5), (1.5, 74, .5), (2, 72, 2)], [(0, 72, 1), (1, 69, 1), (2, 72, 2)], [(0, 79, 1.5), (1.5, 76, 1), (2.5, 74, 1.5)], [(0, 74, 1), (1, 71, 1), (2, 67, 2)]], 16)
music('chefe', 138, [[52, 55, 59], [52, 55, 59], [48, 52, 55], [47, 51, 54]], [0, 0, 12, 0, 0, 10, 0, 7],
      [[(0, 76, .5), (.5, 76, .5), (1.5, 79, .5), (2, 78, 1), (3, 74, 1)], [(0, 71, 1), (1, 74, 1), (2, 76, 2)], [(0, 72, .5), (.5, 76, .5), (1, 79, 1), (2, 84, 2)], [(0, 83, 1), (1, 78, 1), (2, 75, 2)]], 8)
music('sonho', 72, [[60, 64, 67, 71], [57, 60, 64, 67], [53, 57, 60, 64], [55, 59, 62, 65]], [0, None, 7, None, 12, None, 7, None],
      [[(0, 83, 1.5), (2, 79, 2)], [(0, 76, 1), (1, 79, 1), (2, 84, 2)], [(0, 81, 1.5), (1.5, 79, .5), (2, 76, 2)], [(0, 74, 1), (1, 77, 1), (2, 79, 2)]], 8)
music('fim', 66, [[57, 60, 64], [55, 58, 62], [53, 57, 60], [52, 56, 59]], [0, None, None, 7, None, None, 12, None],
      [[(0, 76, 1), (1, 75, 1), (2, 74, 2)], [(0, 74, 1), (1, 73, 1), (2, 70, 2)], [(0, 72, 1), (1, 70, 1), (2, 69, 2)], [(0, 68, 1.5), (2, 64, 2)]], 8)
music('parque', 126, [[60, 64, 67], [60, 63, 68], [55, 59, 62], [60, 64, 67], [57, 60, 64], [53, 57, 60], [55, 59, 65], [60, 64, 67]], [0, None, 7, None, 12, None, 7, None],
      [[(0, 79, .5), (.5, 78, .5), (1, 79, 1), (2, 76, 1), (3, 72, 1)], [(0, 75, .5), (.5, 74, .5), (1, 75, 1), (2, 80, 2)], [(0, 79, .5), (.5, 77, .5), (1, 74, 1), (2, 71, 2)], [(0, 72, 1), (1, 76, 1), (2, 79, 2)]], 16)
music('lixao', 118, [[50, 53, 57], [50, 53, 57], [46, 50, 53], [45, 49, 52]], [0, 0, 12, 0, 7, 0, 12, 10],
      [[(0, 74, .5), (.5, 77, .5), (1.5, 76, .5), (2, 74, 2)], [(0, 81, .5), (.5, 79, .5), (1.5, 77, .5), (2, 74, 2)], [(0, 77, 1), (1, 74, 1), (2, 70, 2)], [(0, 73, 1), (1, 76, 1), (2, 81, 2)]], 8)
music('bruxa', 150, [[52, 55, 58], [51, 54, 58], [50, 53, 57], [51, 54, 57]], [0, 0, 12, 0, 6, 0, 12, 1],
      [[(0, 82, .5), (.5, 81, .5), (1, 79, .5), (1.5, 76, .5), (2, 82, 2)], [(0, 78, .5), (.5, 82, .5), (1, 85, 1), (2, 78, 2)], [(0, 81, .5), (.5, 77, .5), (1, 74, 1), (2, 81, 2)], [(0, 82, 1), (1, 84, 1), (2, 87, 2)]], 16)
music('shopping', 112, [[60, 64, 67, 71], [57, 60, 64, 67], [62, 65, 69, 72], [55, 59, 65, 69]], [0, None, 7, 12, None, 7, 9, None],
      [[(0, 79, .75), (1, 76, .5), (1.5, 74, .5), (2, 71, 2)], [(0, 72, .75), (1, 76, .5), (1.5, 79, .5), (2, 81, 2)], [(0, 81, 1), (1, 77, .5), (1.5, 74, .5), (2, 72, 2)], [(0, 71, .5), (.5, 74, .5), (1, 77, 1), (2, 79, 2)]], 16)
music('sogra', 144, [[57, 60, 64], [56, 59, 64], [57, 60, 64], [53, 57, 62]], [0, 7, 12, 7, 0, 7, 12, 11],
      [[(0, 81, .5), (.5, 80, .5), (1, 81, .5), (1.5, 84, .5), (2, 76, 2)], [(0, 80, .5), (.5, 79, .5), (1, 80, .5), (1.5, 83, .5), (2, 76, 2)], [(0, 88, 1), (1, 84, .5), (1.5, 81, .5), (2, 76, 2)], [(0, 77, .5), (.5, 81, .5), (1, 86, 1), (2, 80, 2)]], 16)
