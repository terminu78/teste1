const fs = require('fs'), path = require('path'), R = require('./render.cjs'), H = require('./heroina.cjs');
(async () => {
  await R.open();
  const uri = 'data:image/png;base64,' + fs.readFileSync(path.join(R.ROOT, 'art_source/heroina.png')).toString('base64');
  const dir = path.join(R.ROOT, 'art_source/poses'), M = JSON.parse(fs.readFileSync(path.join(dir, 'poses.json')));
  const b64 = (n) => 'data:image/png;base64,' + fs.readFileSync(path.join(dir, n + '.png')).toString('base64');
  // 420x414 por quadro; pés em (210, 384); arte em 2x do tamanho no jogo
  const s = 0.236, CW = 420, CH = 414, out = {};
  const up = M.olhar, defs = H.defs(uri, { uri: b64('olhar'), w: up.w, h: up.h, x: 625 - up.ax, y: up.oy }) + H.rastDefs + `<image id="rast" href="${b64('rastejar')}" x="${610 - M.rastejar.ax}" y="${M.rastejar.oy}" width="${M.rastejar.w}" height="${M.rastejar.h}"/>`;
  const face = (m) => `<g transform="matrix(${m[0]} ${m[1]} ${-m[1]} ${m[0]} ${m[2]} ${m[3]}) translate(${M.olhar.ax - 625} ${-M.olhar.oy})">${H.dorUp}</g>`;
  const rastejar = (p) => `<g transform="translate(210 384) scale(${M.rastejar.s}) translate(-610 -1222)">${H.rasteja(...p.rast, p.pain ? `<g transform="translate(${610 - M.rastejar.ax} ${M.rastejar.oy})">${face(M.rastejar.face)}</g>` : '')}</g>`;
  const zzz = (k) => [1, 2, 3].map(i => {
    const f = (k + i / 3) % 1, m = M['z' + i], s = (.2 + .2 * f) * [1, 1.3, 1.6][i - 1];
    return `<image href="${b64('z' + i)}" width="${m.w}" height="${m.h}" opacity="${Math.sin(f * Math.PI).toFixed(3)}" transform="translate(${318 - f * 26 + Math.sin(f * 9) * 5} ${300 - f * 62}) scale(${s}) translate(${-m.w / 2} ${-m.h / 2})"/>`;
  }).join('');
  const desenho = (p) => {
    const m = M[p.img], y = p.hip ? 250 : 384;
    return `<g transform="translate(210 ${y}) rotate(${p.r || 0}) scale(${m.s} ${m.s * (p.sy || 1)}) translate(${-m.ax} ${-m.ay})"><image href="${b64(p.img)}" width="${m.w}" height="${m.h}"/>${p.pain && m.face ? `<g transform="matrix(${m.face[0]} ${m.face[1]} ${-m.face[1]} ${m.face[0]} ${m.face[2]} ${m.face[3]}) translate(${M.olhar.ax - 625} ${-M.olhar.oy})">${H.dorUp}</g>` : ''}</g>${p.z === undefined ? '' : zzz(p.z)}`;
  };
  for (const [k, a] of Object.entries(H.anims)) {
    const fr = a.f.map(p => p.rast ? rastejar(p) : p.img ? desenho(p) : `<g transform="translate(${210 - 610 * s} ${384 - 1284 * s}) scale(${s})">${H.body(p)}</g>`);
    out[k] = { ...await R.sheet('heroina/' + k, fr, CW, CH, { defs }), fps: a.fps, loop: a.loop };
  }
  const corpo = {};
  for (const [k, [g, x0, y0, x1, y1]] of Object.entries(H.partes)) {
    const w = Math.ceil((x1 - x0) * s), h = Math.ceil((y1 - y0) * s);
    await R.sheet('corpo/' + k, [`<g transform="scale(${s}) translate(${-x0} ${-y0})">${g}</g>`], w, h, { defs: defs + H.parteDefs, rimColor: 'none' });
    corpo[k] = { x: x0, y: y0 }; // canto da imagem nas coordenadas da arte original
  }
  fs.writeFileSync(path.join(R.ART, 'corpo.json'), JSON.stringify(corpo, null, 1));
  const f = path.join(R.ART, 'sprites.json'), j = fs.existsSync(f) ? JSON.parse(fs.readFileSync(f)) : {};
  j.heroina = out; fs.writeFileSync(f, JSON.stringify(j, null, 1)); await R.close();
  require('child_process').execFileSync('python3', [path.join(__dirname, 'compacta.py')], { stdio: 'inherit' });
})();
