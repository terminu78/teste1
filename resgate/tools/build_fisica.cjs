// Peças das armadilhas de física e o gato cestinha. Desenhos originais, em SVG.
const fs = require('fs'), path = require('path'), R = require('./render.cjs');
const K = '#08070a', L = (w = 5) => `stroke="${K}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const g = (x, y, r, s) => `<g transform="translate(${x} ${y}) rotate(${r})">${s}</g>`;
const seq = (n, f) => Array.from({ length: n }, (_, i) => f(i, n));

const G = require('./gatinho.cjs');
const bola = (r = 38) => `<g transform="scale(${r / 38})"><circle r="38" fill="#ff8a3d" ${L(6)}/><path d="M-26 -22A34 34 0 0 1 8 -33" fill="none" stroke="#ffd0a0" stroke-width="7" stroke-linecap="round"/><path d="M30 14A33 33 0 0 1 -14 31A40 40 0 0 0 30 14Z" fill="#c9571f"/><path d="M-37 4Q0 -8 37 4M2 -37Q-10 0 2 37M-25 -27Q-2 -4 -27 25M27 -26Q8 0 25 27" fill="none" ${L(4)}/></g>`;
// facetas da rocha com luz vinda de cima, à esquerda
const pedra = `<path d="M22 44L44 16L82 8L116 24L132 58L126 96L100 126L62 132L26 116L8 80Z" fill="#7d7596" ${L(7)}/><path d="M22 44L44 16L82 8L70 40L40 62Z" fill="#aaa2c4"/><path d="M82 8L116 24L104 52L70 40Z" fill="#958daf"/><path d="M132 58L126 96L100 126L62 132L84 98L104 52Z" fill="#5a5374"/><path d="M8 80L40 62L84 98L62 132L26 116Z" fill="#6d6588"/><path d="M40 62L70 40L104 52L84 98Z" fill="#8a82a6"/><path d="M52 60l12 14-4 12M96 70l-8 8M34 92l14 6" fill="none" ${L(4)}/><path d="M30 46L48 24L72 17" fill="none" stroke="#dcd6ee" stroke-width="5" stroke-linecap="round"/>`;
const lasca = `<path d="M6 20L18 5L36 9L38 26L22 37L8 32Z" fill="#8a82a6" ${L(5)}/><path d="M12 20L20 10L30 12L22 22Z" fill="#c4bdd9"/>`;
const caixote = `<rect x="5" y="5" width="134" height="134" rx="8" fill="#b8763f" ${L(8)}/><path d="M26 28H118V48H26ZM26 54H118V74H26ZM26 80H118V98H26Z" fill="#c98a50"/><path d="M26 50H118M26 76H118M26 100H118" ${L(4)}/><path d="M24 104L104 24L122 40L42 120Z" fill="#d9a066" ${L(5)}/><path d="M8 8H136V28H8ZM8 116H136V136H8Z" fill="#d9a066" ${L(5)}/><path d="M8 28H28V116H8ZM116 28H136V116H116Z" fill="#a5672f" ${L(5)}/><path d="M12 12H132" stroke="#f2c78f" stroke-width="4"/>${[[18, 18], [126, 18], [18, 126], [126, 126]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="4" fill="${K}"/>`).join('')}`;
const globo = `<defs><clipPath id="gl"><circle cx="55" cy="55" r="46"/></clipPath></defs><circle cx="55" cy="55" r="48" fill="#8f7fd6" ${L(6)}/><g clip-path="url(#gl)">${seq(7, r => seq(8, c => `<rect x="${c * 14 - 1 + (r % 2) * 4}" y="${r * 14 + 6}" width="12" height="12" fill="${['#fff', '#ff9fd0', '#4de3dc', '#b9a6ff', '#7a5fd0', '#ffe24d', '#5b48a8'][(r * 5 + c * 3) % 7]}"/>`).join('')).join('')}<path d="M98 40A46 46 0 0 1 30 98A62 62 0 0 0 98 40Z" fill="#2b1f57" opacity=".45"/></g><circle cx="55" cy="55" r="48" fill="none" ${L(6)}/><path d="M28 26l4 9 9 4-9 4-4 9-4-9-9-4 9-4z" fill="#fff"/>`;
const demolicao = `<path d="M52 14V-4H76V14" fill="none" ${L(12)}/><circle cx="64" cy="64" r="54" fill="#3a3650" ${L(8)}/><path d="M24 48A44 44 0 0 1 62 19" fill="none" stroke="#a79fc9" stroke-width="9" stroke-linecap="round"/><path d="M108 78A48 48 0 0 1 40 106A62 62 0 0 0 108 78Z" fill="#211e33"/><path d="M44 58L62 68M84 58L66 68" ${L(8)}/><circle cx="52" cy="72" r="6" fill="#ff5d8f"/><circle cx="78" cy="72" r="6" fill="#ff5d8f"/><path d="M50 92Q64 82 80 92" fill="none" ${L(6)}/>`;
const elo = `<rect x="7" y="3" width="18" height="34" rx="9" fill="none" ${L(11)}/><rect x="7" y="3" width="18" height="34" rx="9" fill="none" stroke="#9a92bd" stroke-width="5"/><path d="M16 30V50" ${L(11)}/><path d="M16 32V48" stroke="#c4bdd9" stroke-width="5"/>`;
const viga = `<rect x="6" y="14" width="308" height="44" fill="#ffb13d" ${L(7)}/><path d="${seq(9, i => `M${18 + i * 34} 56L${35 + i * 34} 18L${52 + i * 34} 56`).join('')}" fill="none" ${L(6)}/><path d="M8 16H312" stroke="#ffe0a8" stroke-width="6"/><rect x="6" y="14" width="308" height="44" fill="none" ${L(7)}/><circle cx="160" cy="54" r="14" fill="#6b6394" ${L(6)}/>`;
const cacamba = `<path d="M24 40L80 4L136 40" fill="none" ${L(8)}/><path d="M22 26l12-16 26 2 14 14 22-14 24 8 14 16Z" fill="#8a82a6" ${L(6)}/><path d="M10 38H150L132 112H28Z" fill="#ffb13d" ${L(8)}/><path d="M18 44H50L56 106H32Z" fill="#ffd08a"/><path d="M62 46L56 106M100 46L104 106" ${L(6)}/><path d="M22 84L40 66M118 110L144 70M88 108L134 48" stroke="${K}" stroke-width="10"/><rect x="4" y="32" width="152" height="16" rx="6" fill="#ffd08a" ${L(7)}/>`;
const piano = `<path d="M60 224V262M250 224V262" ${L(18)}/><path d="M60 224V256M250 224V256" stroke="#5a2a1c" stroke-width="8"/><circle cx="60" cy="264" r="9" fill="#ffd35c" ${L(5)}/><circle cx="250" cy="264" r="9" fill="#ffd35c" ${L(5)}/><path d="M22 60Q20 40 44 40H268Q290 40 288 60V226H22Z" fill="#8a3b2a" ${L(9)}/><path d="M32 60Q32 50 46 50H140V130H32Z" fill="#a85238"/><rect x="14" y="30" width="282" height="22" rx="8" fill="#b9634a" ${L(8)}/><path d="M22 34H288" stroke="#e79a7c" stroke-width="5" stroke-linecap="round"/><rect x="52" y="68" width="88" height="52" rx="6" fill="#6b2a1e" ${L(5)}/><rect x="170" y="68" width="88" height="52" rx="6" fill="#6b2a1e" ${L(5)}/><path d="M8 136H302V176H8Z" fill="#fff4e0" ${L(8)}/><path d="${seq(13, i => `M${30 + i * 21} 138V174`).join('')}" ${L(3)}/>${seq(13, i => i % 7 === 2 || i % 7 === 6 ? '' : `<rect x="${24 + i * 21}" y="138" width="12" height="23" fill="${K}"/>`).join('')}<path d="M8 176H302V192H8Z" fill="#6b2a1e" ${L(7)}/><path d="M134 208h42" stroke="#ffd35c" stroke-width="7" stroke-linecap="round"/>`;

// Gato cestinha: 220x240, pés em (110,226), olhando para a direita
const gato = ({ y = 0, sq = 1, arm = 0, ball = null, tail = 0, mouth = 0, lean = 0 }) => {
  const fur = '#f09a4a', dk = '#c56a28', lt = '#ffe3bd';
  const limb = (x, yy, r, len, c) => g(x, yy, r, `<path d="M0 0V${len}" ${L(24)}/><path d="M0 0V${len}" stroke="${c}" stroke-width="14" stroke-linecap="round"/>`);
  const shoe = x => `<path d="M${x - 14} 226V206H${x + 8}Q${x + 26} 208 ${x + 26} 226Z" fill="#ff4f7d" ${L(5)}/><path d="M${x - 13} 224H${x + 25}" stroke="#fff" stroke-width="5"/>`;
  return `${limb(88, 178, 0, 34, dk)}${limb(124, 178, 0, 34, fur)}${shoe(88)}${shoe(124)}
  <g transform="translate(0 ${226 * (1 - sq) + y}) scale(1 ${sq}) rotate(${lean} 110 200)">
  <path d="M74 176C36 184 22 150 ${34 + tail} 122" fill="none" ${L(22)}/><path d="M74 176C36 184 22 150 ${34 + tail} 122" fill="none" stroke="${fur}" stroke-width="12" stroke-linecap="round"/>
  ${limb(82, 134, 28, 34, dk)}
  <path d="M72 124Q106 110 142 124L146 190Q108 202 68 190Z" fill="#4de3dc" ${L(6)}/><path d="M72 126L80 190" stroke="#fff" stroke-width="6"/><path d="M70 184Q108 196 146 184" fill="none" stroke="#ff4f7d" stroke-width="7"/><text x="112" y="172" text-anchor="middle" font-family="L" font-size="38" fill="#fff" stroke="${K}" stroke-width="7" paint-order="stroke">8</text>
  <path d="M66 50L56 10L92 28ZM126 26L160 6L156 50Z" fill="${fur}" ${L(6)}/><path d="M68 38L64 22L80 30ZM138 26L152 18L150 38Z" fill="#ff9db9"/>
  <path d="M50 74C48 40 76 24 110 24C146 24 172 42 172 76C172 106 146 124 110 124C74 124 52 104 50 74Z" fill="${fur}" ${L(7)}/>
  <path d="M100 88C108 72 156 70 168 86C166 106 146 116 126 114C110 112 98 104 100 88Z" fill="${lt}" ${L(4)}/><path d="M54 66H72M52 82H68M58 98H72" stroke="${dk}" stroke-width="7" stroke-linecap="round"/>
  <path d="M48 58Q108 36 174 58L172 42Q108 18 52 42Z" fill="#ff4f7d" ${L(6)}/>
  <ellipse cx="100" cy="74" rx="13" ry="12" fill="#d8ff6a" ${L(4)}/><ellipse cx="148" cy="74" rx="12" ry="12" fill="#d8ff6a" ${L(4)}/><ellipse cx="104" cy="75" rx="4" ry="8" fill="${K}"/><ellipse cx="152" cy="75" rx="4" ry="8" fill="${K}"/><path d="M84 60L114 68M138 68L164 60" ${L(7)}/>
  <path d="M132 86h14l-7 8z" fill="#ff5d8f" ${L(3)}/>${mouth ? `<path d="M118 98Q138 104 160 96Q154 114 138 114Q122 112 118 98Z" fill="#7a1230" ${L(4)}/><path d="M126 100l4 7 5-6zM148 100l4 7 4-8z" fill="#fff"/>` : `<path d="M122 102Q138 108 156 99" fill="none" ${L(4)}/><path d="M130 105l4 7 4-6z" fill="#fff" ${L(2)}/>`}
  ${limb(136, 134, arm, 40, fur)}</g>${ball ? g(ball[0], ball[1], ball[2] || 0, bola(24)) : ''}`;
};
(async () => {
  await R.open(); const f = path.join(R.ART, 'sprites.json'), j = JSON.parse(fs.readFileSync(f));
  const font = `<style>@font-face{font-family:L;src:url(data:font/ttf;base64,${fs.readFileSync(path.join(R.ROOT, 'fonts/LilitaOne.ttf')).toString('base64')})}</style>`;
  const rim = { rimColor: '#ffc4d6' }, dr = [0, .55, 1, .75, .35, .1]; // altura da bola no drible
  j.gato = {
    idle: { ...await R.sheet('gato/idle', dr.map((d, i) => font + gato({ arm: -62 + d * 26, ball: [182, 158 + d * 42, i * 30], tail: Math.sin(i / 6 * 6.28) * 10, sq: 1 - d * .02 })), 220, 240, rim), fps: 11, loop: true },
    throw: { ...await R.sheet('gato/throw', [{ sq: .9, arm: 60, ball: [58, 150], lean: -6 }, { sq: .86, arm: 100, ball: [52, 110], lean: -10, mouth: 1 }, { sq: .97, arm: -120, lean: 8, mouth: 1 }, { arm: -80, lean: 4, mouth: 1 }].map(p => font + gato(p)), 220, 240, rim), fps: 9, loop: false },
  };
  j.gatinho = {
    idle: { ...await R.sheet('gatinho/idle', [0, 5, 9, 5, 0, -4].map((c, i) => G.sentado({ olhos: i === 4 ? 'pisca' : '', cauda: c, sq: 1 + (i % 3) * .012 })), 130, 130, { rimColor: '#c9fff6' }), fps: 6, loop: true },
    feliz: { ...await R.sheet('gatinho/feliz', [0, 1, 2, 3].map(i => G.sentado({ olhos: 'feliz', cauda: [0, 8, 0, -6][i], y: [0, 7, 9, 3][i], sq: [.95, 1.03, 1.03, 1][i] })), 130, 130, { rimColor: '#c9fff6' }), fps: 8, loop: true },
  };
  await R.sheet('itens/amor', [G.coracao(24, 24, 1.1)], 48, 48, { rimColor: 'none' });
  // vida extra: balão com o rosto dela
  const rosto = fs.readFileSync(path.join(R.ART, 'corpo/cabeca.png')).toString('base64');
  await R.sheet('itens/balao', [`<path d="M70 134Q58 152 72 166Q84 178 72 190" fill="none" ${L(5)}/><path d="M60 136L70 122L80 136Z" fill="#d92a72" ${L(5)}/><path d="M70 8C108 8 130 34 130 66C130 100 98 124 70 126C42 124 10 100 10 66C10 34 32 8 70 8Z" fill="#ff5d8f" ${L(7)}/><path d="M28 50Q34 28 54 22" fill="none" stroke="#ffc2d8" stroke-width="8" stroke-linecap="round"/><image href="data:image/png;base64,${rosto}" x="24" y="28" width="92" height="78"/>`], 140, 196, { rimColor: '#ffd9f2' });
  const one = (n, s, w, h, c = '#ffc4d6') => R.sheet('itens/' + n, [s], w, h, { rimColor: c });
  await one('bola', g(42, 42, 0, bola()), 84, 84); await one('pedra', pedra, 140, 140); await one('lasca', lasca, 44, 44, 'none');
  await one('caixote', caixote, 144, 144, 'none'); await one('globo', globo, 110, 110); await one('demolicao', demolicao, 128, 128);
  await one('elo', elo, 32, 50, 'none'); await one('viga', viga, 320, 72, 'none'); await one('cacamba', cacamba, 160, 120, 'none'); await one('piano', piano, 310, 278);
  fs.writeFileSync(f, JSON.stringify(j, null, 1)); await R.close();
  // a folha enviada substitui o gato cestinha e as peças
  require('child_process').execFileSync('python3', [path.join(__dirname, 'recorta_fisica.py')], { stdio: 'inherit' });
})();
