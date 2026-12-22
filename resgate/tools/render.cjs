// Renderiza folhas de sprites: um PNG por animação + art/sprites.json com o recorte.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..'), ART = path.join(ROOT, 'art');
let browser, page;
async function open() { browser = await chromium.launch(); page = await browser.newPage(); }
async function png(svg, w, h, out) {
  await page.setViewportSize({ width: Math.ceil(w), height: Math.ceil(h) });
  await page.setContent(`<style>body{margin:0;background:transparent}svg{display:block}</style>${svg}`, { waitUntil: 'load' });
  await page.evaluate(() => Promise.all([document.fonts.ready, ...[...document.querySelectorAll('image')].map(i => i.decode?.())]));
  fs.mkdirSync(path.dirname(out), { recursive: true });
  await page.screenshot({ path: out, omitBackground: true, clip: { x: 0, y: 0, width: w, height: h } });
}
// halo claro: separa o contorno preto do cenário noturno
const rim = (c, r = 2) => `<filter id="rim" x="-10%" y="-10%" width="120%" height="120%" color-interpolation-filters="sRGB"><feMorphology in="SourceAlpha" operator="dilate" radius="${r}" result="d"/><feFlood flood-color="${c}"/><feComposite in2="d" operator="in" result="o"/><feMerge><feMergeNode in="o"/><feMergeNode in="SourceGraphic"/></feMerge></filter>`;
async function sheet(name, frames, cw, ch, { defs = '', rimColor = '#b9c8ff', cols = 6 } = {}) {
  const n = frames.length, c = Math.min(cols, n), rows = Math.ceil(n / c);
  const cells = frames.map((f, i) => `<svg x="${(i % c) * cw}" y="${Math.floor(i / c) * ch}" width="${cw}" height="${ch}" viewBox="0 0 ${cw} ${ch}"><g ${rimColor !== 'none' ? 'filter="url(#rim)"' : ''}>${f}</g></svg>`).join('');
  await png(`<svg xmlns="http://www.w3.org/2000/svg" width="${c * cw}" height="${rows * ch}"><defs>${rimColor !== 'none' ? rim(rimColor) : ''}${defs}</defs>${cells}</svg>`, c * cw, rows * ch, path.join(ART, name + '.png'));
  return { cw, ch, cols: c, n };
}
module.exports = { open, close: () => browser.close(), png, sheet, ART, ROOT };
