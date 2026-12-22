const fs = require('fs'), path = require('path'), R = require('./render.cjs'), H = require('./heroina.cjs');
(async () => {
  await R.open();
  const uri = 'data:image/png;base64,' + fs.readFileSync(path.join(R.ROOT, 'art_source/heroina.png')).toString('base64');
  // 420x380 por quadro; pés em (210, 384); arte em 2x do tamanho no jogo
  const s = 0.236, CW = 420, CH = 414, out = {};
  for (const [k, a] of Object.entries(H.anims)) {
    const fr = a.f.map(p => `<g transform="translate(${210 - 610 * s} ${384 - 1284 * s}) scale(${s})">${H.body(p)}</g>`);
    out[k] = { ...await R.sheet('heroina/' + k, fr, CW, CH, { defs: H.defs(uri) }), fps: a.fps, loop: a.loop };
  }
  const f = path.join(R.ART, 'sprites.json'), j = fs.existsSync(f) ? JSON.parse(fs.readFileSync(f)) : {};
  j.heroina = out; fs.writeFileSync(f, JSON.stringify(j, null, 1)); await R.close();
})();
