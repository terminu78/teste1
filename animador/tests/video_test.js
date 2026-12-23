// node tests/video_test.js <ffmpeg>   Confere o GIF decodificando com o ffmpeg.
'use strict';
const { Gif } = require('../web/video.js');
const { execFileSync } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const ff = process.argv[2] || 'ffmpeg';
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'gif'));
let fails = 0;
const check = (ok, m) => { if (!ok) { fails++; console.log('FALHOU:', m); } };

async function round(name, w, h, fps, n, transparent, paint) {
  const g = new Gif(w, h, fps, n, transparent), src = [];
  const t0 = Date.now();
  for (let i = 0; i < n; i++) {
    const px = new Uint8Array(w * h * 4);
    for (let y = 0, o = 0; y < h; y++) for (let x = 0; x < w; x++, o += 4) px.set(paint(x, y, i), o);
    src.push(px);
    g.add(px.slice());
  }
  const buf = Buffer.from(await (await g.finish()).arrayBuffer());
  const f = path.join(dir, name + '.gif');
  fs.writeFileSync(f, buf);
  const raw = execFileSync(ff, ['-v', 'error', '-i', f, '-fps_mode', 'passthrough', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-'], { maxBuffer: 1 << 30 });
  const shown = [...g.show.keys()];
  check(raw.length === shown.length * w * h * 4, `${name}: ${raw.length / (w * h * 4)} frames, esperado ${shown.length}`);
  let worst = 0, sum = 0, alpha = 0;
  shown.forEach((i, k) => {
    for (let p = 0; p < w * h * 4; p += 4) {
      const vis = src[i][p + 3] >= 128, got = raw[k * w * h * 4 + p + 3] >= 128;
      if (vis !== got) alpha++;
      if (vis && got) for (let c = 0; c < 3; c++) { const d = Math.abs(src[i][p + c] - raw[k * w * h * 4 + p + c]); if (d > worst) worst = d; sum += d; }
    }
  });
  const total = [...g.show.values()].reduce((a, b) => a + b, 0);
  check(alpha === 0, `${name}: ${alpha} pixels com transparência errada`);
  check(Math.abs(total - n * 100 / fps) <= 2, `${name}: duração ${total} cs`);
  console.log(`  ${name}: erro máx ${worst}, médio ${(sum / (shown.length * w * h * 3)).toFixed(2)}, ${buf.length} bytes, ${Date.now() - t0} ms`);
  return worst;
}

(async () => {
  let seed = 7;
  const rnd = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) >> 16 & 255;
  check(await round('chapado', 97, 61, 12, 10, false, (x, y, i) => ((x - 10 - i * 5) ** 2 + (y - 30) ** 2 < 200 ? [200, 30, 40, 255] : [255, 255, 255, 255])) === 0, 'cor chapada exata');
  check(await round('transparente', 97, 61, 12, 10, true, (x, y, i) => ((x - 10 - i * 5) ** 2 + (y - 30) ** 2 < 200 ? [200, 30, 40, 255] : [0, 0, 0, 0])) === 0, 'transparente exato');
  check(await round('degrade', 256, 128, 24, 3, false, (x, y, i) => [x, y * 2, (x + i * 9) & 255, 255]) < 50, 'degradê próximo');
  await round('ruido', 400, 300, 12, 2, false, () => [rnd(), rnd(), rnd(), 255]); // enche o dicionário LZW
  await round('vazio', 20, 20, 12, 3, true, () => [0, 0, 0, 0]);
  await round('parado', 20, 20, 12, 5, false, () => [9, 9, 9, 255]);
  await round('rapido', 20, 20, 120, 60, false, (x, y, i) => [i * 4, 0, 0, 255]);
  await round('um', 1, 1, 12, 1, false, () => [1, 2, 3, 255]);
  await round('hd', 1280, 720, 12, 4, false, (x, y, i) => ((x - 300 - i * 9) ** 2 + (y - 360) ** 2 < 90000 ? [x & 255, 90, y & 127, 255] : [255, 255, 255, 255]));
  fs.rmSync(dir, { recursive: true });
  console.log('GIF RESULTADO:', fails ? fails + ' falhas' : 'OK');
  process.exit(fails ? 1 : 0);
})();
