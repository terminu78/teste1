// Inimigos, chefe, namorado, itens, efeitos, blocos e fundo. Tudo original, em SVG.
const fs = require('fs'), path = require('path'), R = require('./render.cjs');
const K = '#08070a', L = (w = 5) => `stroke="${K}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const sin = (i, n, ph = 0) => Math.sin((i / n + ph) * Math.PI * 2);
const seq = (n, f) => Array.from({ length: n }, (_, i) => f(i, n));
const g = (x, y, r, s) => `<g transform="translate(${x} ${y}) rotate(${r})">${s}</g>`;

// --- Rato de gravata: 220x160, pés em (110,146) ---
const rato = (i, n, bravo) => {
  const a = sin(i, n) * 26, b = -a, y = Math.abs(sin(i, n)) * -5;
  const leg = (x, r, c) => g(x, 118, r, `<path d="M0 0V20H13" fill="none" ${L(13)}/><path d="M0 0V20H12" fill="none" stroke="${c}" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>`);
  return leg(78, b, '#c98596') + leg(130, a, '#c98596') + `<g transform="translate(0 ${y})">
  <path d="M52 104C22 108 10 84 20 ${62 + a * .3}" fill="none" ${L(12)}/><path d="M52 104C22 108 10 84 20 ${62 + a * .3}" fill="none" stroke="#e79aac" stroke-width="5" stroke-linecap="round"/>
  <path d="M46 104C42 62 84 44 120 54C150 56 178 78 204 102C200 116 176 124 150 124H74C56 124 47 118 46 104Z" fill="#8b87a3" ${L(6)}/>
  <path d="M74 122C96 104 130 106 150 122Z" fill="#c4c0d6"/>
  <circle cx="122" cy="52" r="22" fill="#8b87a3" ${L(6)}/><circle cx="122" cy="53" r="12" fill="#e79aac"/>
  <circle cx="204" cy="102" r="8" fill="#ff5d8f" ${L(4)}/>
  <ellipse cx="164" cy="80" rx="13" ry="12" fill="${bravo ? '#ffdf4d' : '#fff'}" ${L(4)}/><circle cx="168" cy="82" r="5" fill="${K}"/>
  <path d="M146 ${bravo ? 62 : 70}L182 ${bravo ? 78 : 72}" ${L(7)}/>
  <path d="M184 114l5 11 6-12" fill="#fff" ${L(3)}/><path d="M176 98L150 92M176 103L150 106" ${L(2.5)}/>
  <path d="M132 112l16-3 4 12-8 5z" fill="#d42c4a" ${L(4)}/><path d="M142 125l-13 ${22 + b * .15} 11 9 12-12-3-20z" fill="#d42c4a" ${L(4)}/></g>` + leg(90, a, '#e79aac') + leg(142, b, '#e79aac');
};
// --- Pombo: 220x200, centro (110,110) ---
const pombo = (i, n, dive) => {
  const w = dive ? -58 : -10 + sin(i, n) * 52;
  const wing = (c, d) => g(100 + d, 92, w, `<path d="M8 6C-14 -10 -52 -14 -84 2C-72 8 -74 14 -80 20C-64 20 -62 26 -66 34C-40 34 -8 32 14 20Z" fill="${c}" ${L(5)}/><path d="M-70 8L-30 10M-62 24L-28 20" ${L(3)}/>`);
  return g(0, 0, 0, `<g transform="rotate(${dive ? 38 : -4} 110 110)">` + wing('#5a6d94', 14) +
    `<path d="M50 118L12 110L18 126L10 138L54 134Z" fill="#5a6d94" ${L(5)}/>
   <path d="M44 122C52 92 92 88 118 84C122 60 164 54 172 82C174 108 150 142 104 146C74 148 48 140 44 122Z" fill="#8296bd" ${L(6)}/>
   <path d="M118 88C132 104 152 104 168 94C160 112 136 116 118 104Z" fill="#3fb58d"/><path d="M122 104C136 114 150 112 160 104C152 122 132 124 122 114Z" fill="#9a5bc4"/>
   <path d="M170 80L200 88L170 96Z" fill="#ffb13d" ${L(4)}/><circle cx="150" cy="78" r="13" fill="#fff" ${L(4)}/><circle cx="154" cy="79" r="6" fill="#ff4d2e"/><circle cx="154" cy="79" r="2.5" fill="${K}"/><path d="M134 62L166 72" ${L(6)}/>
   <path d="M92 146l-6 16M108 146l-2 16" stroke="${K}" stroke-width="9" stroke-linecap="round"/><path d="M92 146l-6 14M108 146l-2 14" stroke="#ff8f6b" stroke-width="4" stroke-linecap="round"/>` + wing('#a9badb', 0) + '</g>');
};
// --- Lixeira: 220x240, base (110,226) ---
const lixeira = (lid, look, arm = null, sq = 1) => `<g transform="translate(0 ${226 * (1 - sq)}) scale(1 ${sq})">
  ${lid > 8 ? `<path d="M52 96H168V70Q110 50 52 70Z" fill="#141022"/><circle cx="${88 + look}" cy="80" r="14" fill="#c9ff5e" ${L(4)}/><circle cx="${130 + look}" cy="80" r="14" fill="#c9ff5e" ${L(4)}/><ellipse cx="${84 + look}" cy="81" rx="4" ry="8" fill="${K}"/><ellipse cx="${126 + look}" cy="81" rx="4" ry="8" fill="${K}"/>` : ''}
  <path d="M46 92H174L162 222H58Z" fill="#3f8f7c" ${L(7)}/><path d="M52 98H78L86 218H62Z" fill="#5db59d"/><path d="M96 108L99 212M126 108L123 212M150 108L143 212" ${L(6)}/>
  <rect x="38" y="86" width="144" height="18" rx="8" fill="#5db59d" ${L(6)}/>
  <path d="M84 168l12-20 12 20zM112 168l12-20 12 20z" fill="#fff" opacity=".0"/>
  ${g(44, 84 - lid * .5, -lid, `<path d="M-8 2C2 -30 44 -36 66 -36S130 -30 140 2Z" fill="#4aa08a" ${L(7)}/><path d="M50 -36q0-14 16-14t16 14" fill="none" ${L(7)}/>`)}
  ${arm === null ? '' : g(60, 120, arm, `<path d="M0 0L-30 -34" ${L(20)}/><path d="M0 0L-30 -34" stroke="#c9ff5e" stroke-width="9" stroke-linecap="round"/><circle cx="-33" cy="-38" r="13" fill="#c9ff5e" ${L(5)}/>`)}</g>`;

// --- Guaxinim, o chefe: 520x480, pés (270,486) no quadro de 560x510 ---
function chefe({ y = 0, lean = 0, l = 0, k = 0, aF = 20, aB = 20, mouth = 0, stun = 0, sq = 1, item = 0 }) {
  const fur = '#6f6a80', dk = '#3a3548', lt = '#d9d3e6';
  const leg = (x, r) => g(x, 392, r, `<path d="M-26 -24H26L22 44Q50 46 52 64H-26Z" fill="${dk}" ${L(8)}/><path d="M-28 62H54" stroke="#ff5d8f" stroke-width="7"/>`);
  const arm = (x, r, it) => g(x, 226, -r, (it ? `<g transform="translate(6 150)"><rect x="-44" y="-20" width="88" height="70" rx="8" fill="#2a2440" ${L(7)}/><circle r="20" cx="0" cy="15" fill="#ff5d8f" ${L(5)}/><circle r="7" cx="0" cy="15" fill="${K}"/></g>` : '') +
    `<path d="M-26 -8C-34 50 -30 96 -22 122H26C34 90 32 40 26 -8Z" fill="#8a2be2" ${L(8)}/><path d="M-20 108H26" stroke="#ffd35c" stroke-width="9"/><path d="M-22 122C-32 150 -14 172 4 170S34 146 26 122Z" fill="${dk}" ${L(8)}/>`);
  const eye = (x) => stun ? `<path d="M${x - 11} 118l22 22m0-22l-22 22" stroke="#fff" stroke-width="7" stroke-linecap="round"/>` : `<ellipse cx="${x}" cy="128" rx="17" ry="14" fill="#ffe24d" ${L(5)}/><circle cx="${x + 6}" cy="130" r="6" fill="${K}"/>`;
  return `<g transform="translate(0 ${456 * (1 - sq) + y}) scale(1 ${sq})">` +
    `<g transform="rotate(${lean * .6} 200 350)"><path d="M190 370C110 400 60 350 66 270C68 230 100 214 116 238C130 262 110 300 140 312C170 320 190 310 200 320Z" fill="${fur}" ${L(8)}/><path d="M71 300q30-14 46-2M84 345q22-26 46-34M72 258q26-14 44-4" stroke="${dk}" stroke-width="17" fill="none"/></g>` +
    leg(225, -l) + leg(300, k || l) + `<g transform="rotate(${lean} 260 380)">` + arm(200, -aB + 24, 0) +
    `<path d="M168 230C176 190 350 190 362 232C392 300 384 376 350 404C310 424 214 424 178 404C142 370 146 290 168 230Z" fill="#8a2be2" ${L(9)}/>
    <path d="M250 206C300 240 330 300 318 410C356 400 380 350 368 270L352 214Z" fill="${lt}" ${L(6)}/><path d="M250 206C270 270 280 340 268 416" fill="none" ${L(6)}/>
    <path d="M214 214C240 282 316 286 344 220" fill="none" ${L(18)}/><path d="M214 214C240 282 316 286 344 220" fill="none" stroke="#ffd35c" stroke-width="10" stroke-dasharray="14 5"/><circle cx="288" cy="276" r="21" fill="#ffd35c" ${L(6)}/><path d="M280 268v16h16" fill="none" ${L(5)}/>
    <path d="M176 78L168 18L222 46ZM330 46L378 20L374 82Z" fill="${fur}" ${L(8)}/><path d="M184 62L182 36L206 50ZM346 50L366 38L364 66Z" fill="#e79aac"/>
    <path d="M150 124C150 60 210 36 276 38C340 38 392 66 396 124C404 160 372 206 280 208C192 208 150 176 150 124Z" fill="${fur}" ${L(9)}/>
    <path d="M168 132C180 100 230 96 262 122L290 122C316 96 366 98 384 132C370 166 330 168 296 146H262C230 170 186 166 168 132Z" fill="${dk}"/>
    <path d="M232 168C250 138 336 134 372 160C372 190 330 204 288 203C252 202 230 190 232 168Z" fill="${lt}" ${L(6)}/>
    ${eye(224)}${eye(338)}${stun ? '' : `<path d="M196 96L250 116M322 116L370 98" ${L(10)}/>`}
    <ellipse cx="344" cy="152" rx="18" ry="12" fill="${K}"/>
    ${mouth ? `<path d="M272 172Q318 184 360 170Q352 202 312 202Q280 200 272 172Z" fill="#7a1230" ${L(5)}/><path d="M282 175l7 11 8-9zM336 178l7 9 6-12z" fill="#fff"/>` : `<path d="M276 180Q316 190 352 174" fill="none" ${L(6)}/><path d="M290 183l5 10 7-9z" fill="#ffd35c" ${L(3)}/>`}
    <path d="M158 84C196 26 350 20 392 82" fill="none" ${L(20)}/><path d="M158 84C196 26 350 20 392 82" fill="none" stroke="#ff5d8f" stroke-width="10"/><rect x="138" y="80" width="34" height="58" rx="14" fill="#ff5d8f" ${L(7)}/>` +
    arm(330, aF, item) + '</g></g>';
}
// --- Namorado provisório: 240x340, pés (120,326) ---
const namorado = ({ tied, b = 0, happy = 0 }) => {
  const arm = (x, r) => g(x, 146, r, `<path d="M-13 0V52H13V0Z" fill="#c2402f" ${L(6)}/><path d="M-11 52V84Q0 96 11 84V52Z" fill="#d99a78" ${L(6)}/>`);
  return `<ellipse cx="120" cy="326" rx="0" ry="0"/>
  <path d="M92 220H148L144 306H124L120 250L114 306H92Z" fill="#40434f" ${L(6)}/><path d="M86 306H116V324H80Q78 312 86 306ZM124 306H148Q166 312 164 324H124Z" fill="#f3efe6" ${L(6)}/>
  <g transform="translate(0 ${b})">${arm(156, happy ? -128 + b * 3 : -8)}<path d="M84 142Q120 126 156 142L152 228H88Z" fill="#c2402f" ${L(6)}/><path d="M104 136V228M136 136V228M86 170H154M88 202H152" stroke="#7d1f1a" stroke-width="6" opacity=".7"/><path d="M106 134L120 160L134 134Z" fill="#f3efe6" ${L(4)}/>${arm(86, happy ? 128 - b * 3 : 8)}
  <path d="M108 112H132V140Q120 150 108 140Z" fill="#c98a68" ${L(5)}/>
  <path d="M74 76C72 36 168 36 168 78C168 118 146 132 122 132S76 118 74 76Z" fill="#d99a78" ${L(6)}/>
  <path d="M76 84C84 98 92 92 100 98Q122 88 144 98C152 92 160 98 167 84C168 122 146 137 122 137S76 122 76 84Z" fill="#4b2a1c" ${L(5)}/>
  ${happy ? '<path d="M106 106Q122 122 138 106Z" fill="#fff"/>' : '<path d="M112 110Q122 103 132 110" fill="none" stroke="#f0b8a0" stroke-width="5" stroke-linecap="round"/>'}
  <path d="M68 74C58 24 104 14 124 22C160 8 182 44 170 74C160 58 140 62 122 52C104 64 82 58 68 74Z" fill="#4b2a1c" ${L(6)}/>
  <circle cx="102" cy="78" r="13" fill="#fff" ${L(4)}/><circle cx="140" cy="78" r="13" fill="#fff" ${L(4)}/><path d="M115 78H127" ${L(4)}/><circle cx="103" cy="${happy ? 77 : 82}" r="5" fill="${K}"/><circle cx="139" cy="${happy ? 77 : 82}" r="5" fill="${K}"/></g>
  ${tied ? `<g transform="translate(0 ${b})">` + [168, 190, 212].map(y => `<path d="M70 ${y}Q120 ${y + 12} 170 ${y}" fill="none" ${L(15)}/><path d="M70 ${y}Q120 ${y + 12} 170 ${y}" fill="none" stroke="#e8c27a" stroke-width="7" stroke-dasharray="9 4"/>`).join('') + '</g>' : ''}`;
};

// --- Efeitos ---
const slash = (i) => { const o = [1, 1, .7, .35][i], t = [30, 24, 14, 6][i], a0 = [-75, -72, -40, 0][i], a1 = [10, 66, 74, 78][i]; const pt = (r, a) => [150 + r * 1.0 * Math.cos(a * Math.PI / 180) - 60, 130 + r * .92 * Math.sin(a * Math.PI / 180)].map(v => v.toFixed(1)).join(' '); const arc = (w, c, op) => `<path d="M${pt(118, a0)}A118 108 0 0 1 ${pt(118, a1)}A${118 - w} ${108 + w * .2} 0 0 0 ${pt(118, a0)}Z" fill="${c}" opacity="${op}"/>`; return arc(t + 34, '#ff4f97', o * .75) + arc(t + 16, '#ffd1e4', o) + arc(t * .5, '#fff', o); };
const poof = (i) => seq(6, (j) => { const a = j / 6 * 6.283 + .4, d = 14 + i * 13, r = [24, 22, 14, 6][i]; return `<circle cx="${80 + Math.cos(a) * d}" cy="${80 + Math.sin(a) * d}" r="${r}" fill="#e9e4ff" opacity="${[1, .9, .7, .4][i]}"/>`; }).join('');
const hit = (i) => seq(8, (j) => { const a = j / 8 * 360 + 12, r0 = [4, 26, 48][i], r1 = [44, 72, 78][i]; return `<path d="M${80 + r0} ${80 - 7 + i * 2}L${80 + r1} 80L${80 + r0} ${80 + 7 - i * 2}Z" fill="${j % 2 ? '#fff' : '#ffe24d'}" transform="rotate(${a} 80 80)"/>`; }).join('');
const vapor = (i, n) => seq(7, (j) => { const p = ((j / 7 + i / n) % 1), y = 390 - p * 370, r = 16 + p * 26; return `<circle cx="${64 + Math.sin(j * 2.4 + p * 5) * (6 + p * 14)}" cy="${y}" r="${r}" fill="${p < .25 ? '#ffd1b0' : '#f4efff'}" opacity="${(p < .15 ? p / .15 : 1 - p * .75) * .8}"/>`; }).join('');
const onda = (i) => `<path d="M6 118C20 ${70 - i * 8} 40 ${40 + i * 6} 62 ${28 + i * 5}C52 60 76 60 88 ${46 - i * 6}C88 82 112 92 118 118Z" fill="#ff5d8f" ${L(5)}/><path d="M28 116C36 88 50 76 62 70C62 90 84 96 90 116Z" fill="#ffe24d"/>`;
const garrafa = `<path d="M22 14H38V28Q48 34 48 46V74H12V46Q12 34 22 28Z" fill="#6fd08c" ${L(5)}/><path d="M12 48H48V64H12Z" fill="#fff4e0"/><path d="M19 38V72" stroke="#d3ffdf" stroke-width="4"/>`;
const coracao = (f) => `<path d="M40 68C6 44 6 14 26 12C36 11 40 22 40 22S44 11 54 12C74 14 74 44 40 68Z" fill="${f ? '#ff3f74' : '#2b2346'}" ${L(6)}/>${f ? '<path d="M19 30C18 22 22 20 27 20" fill="none" stroke="#ffc2d4" stroke-width="5" stroke-linecap="round"/>' : ''}`;
const cafe = (f) => `<path d="M18 26H62L56 72H24Z" fill="${f ? '#fff4e0' : '#2b2346'}" ${L(6)}/>${f ? '<path d="M20 42H60L57.500 60H22.500Z" fill="#8a5a3c"/>' : ''}<rect x="13" y="14" width="54" height="13" rx="5" fill="${f ? '#e8347e' : '#40365f'}" ${L(6)}/>`;
// gato de rua no poste: ponto de salvamento
const poste = (on) => `<path d="M60 316V60" ${L(18)}/><path d="M60 316V60" stroke="#6b6394" stroke-width="8"/><path d="M36 318H84L74 292H46Z" fill="#6b6394" ${L(6)}/>${on ? '<circle cx="60" cy="44" r="42" fill="#ffd35c" opacity=".28"/>' : ''}<path d="M38 20H82L74 64H46Z" fill="${on ? '#ffe9a3' : '#3b3260'}" ${L(6)}/><path d="M32 20L60 4L88 20Z" fill="#6b6394" ${L(6)}/><path d="M92 250H168V262H92ZM100 200H160V212H100ZM100 222H160V234H100Z" fill="#b8763f" ${L(5)}/><path d="M104 262V318M156 262V318" ${L(9)}/>`;
const espinho = `<path d="M2 128L20 58L36 128ZM30 128L50 36L68 128ZM62 128L84 52L98 128ZM92 128L112 44L126 128Z" fill="#c9d6f2" ${L(6)}/><path d="M20 62L24 128H32ZM50 42L56 128H64ZM84 58L88 128H95ZM112 50L116 128H123Z" fill="#7f8fbd"/><path d="M50 36l7 26-7 6-6-8zM112 44l6 22-6 5-5-6z" fill="#ff4f6d"/>`;
const gondola = `<path d="M30 0V44M226 0V44" ${L(6)}/><rect x="6" y="24" width="244" height="36" rx="8" fill="#ffb13d" ${L(6)}/><path d="M30 26L14 58M74 26L50 58M118 26L94 58M162 26L138 58M206 26L182 58M246 30L226 58" stroke="${K}" stroke-width="10"/><rect x="6" y="24" width="244" height="36" rx="8" fill="none" ${L(6)}/><path d="M8 22H248" stroke="#fff1cf" stroke-width="5"/>`;
const placa = `<rect x="5" y="8" width="118" height="46" rx="7" fill="#c44569" ${L(6)}/><path d="M12 14H116" stroke="#ff9db9" stroke-width="5"/><path d="M40 10L52 30L42 40L56 54M88 10L80 26L92 38" fill="none" ${L(4)}/>`;
const bueiro = `<path d="M16 62V30H112V62Z" fill="#6b6394" ${L(6)}/><path d="M34 32V60M54 32V60M74 32V60M94 32V60" ${L(6)}/><rect x="8" y="16" width="112" height="16" rx="6" fill="#ff8a3d" ${L(6)}/>`;
const portao = `<rect x="10" y="4" width="44" height="248" fill="#40365f" ${L(7)}/><path d="M10 40L54 4M10 90L54 50M10 140L54 100M10 190L54 150M10 240L54 200" stroke="#ffb13d" stroke-width="12"/><rect x="10" y="4" width="44" height="248" fill="none" ${L(7)}/>`;

// --- Blocos 128px (atlas 8x1) ---
const base = '#4a3c7d', bdark = '#392d66';
const brick = (o = 0) => `<rect width="128" height="128" fill="${base}"/>` + seq(4, (r) => seq(3, (c) => { const x = c * 64 - (r % 2 ? 32 : 0); return `<rect x="${x + 3}" y="${r * 32 + 3}" width="58" height="26" rx="3" fill="${(c % 2 * 7 + r * 5 + o) % 4 ? '#54458c' : '#5f4f9c'}"/>`; }).join('')).join('');
const tiles = [
  brick(1) + `<rect width="128" height="30" fill="#8f7fd6"/><rect width="128" height="9" fill="#d5caff"/><rect y="28" width="128" height="7" fill="${K}"/><path d="M0 1H128" ${L(5)}/>`,
  brick(1), brick(1) + `<rect x="30" y="22" width="68" height="84" fill="#171130" ${L(6)}/><rect x="37" y="29" width="54" height="70" fill="#ffce6b"/><path d="M64 29V99M37 62H91" ${L(5)}/><rect x="22" y="104" width="84" height="12" fill="#8f7fd6" ${L(5)}/>`,
  brick(1) + `<rect x="30" y="22" width="68" height="84" fill="#171130" ${L(6)}/><rect x="37" y="29" width="54" height="70" fill="#2b2352"/><path d="M64 29V99M37 62H91" ${L(5)}/><rect x="22" y="104" width="84" height="12" fill="#8f7fd6" ${L(5)}/>`,
  `<rect width="128" height="128" fill="${bdark}"/><path d="M0 40H128M0 90H128" stroke="#33285c" stroke-width="5"/>`,
  `<rect x="0" y="3" width="128" height="26" fill="#3fc7c1"/><rect x="0" y="3" width="128" height="8" fill="#c2fff6"/><path d="M0 3H128M0 30H128" ${L(6)}/><path d="M16 30L32 52L48 30M80 30L96 52L112 30" fill="none" ${L(5)}/>`,
];

// --- Fundo em camadas repetíveis (1600 px de largura) ---
let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
function skyline(w, h, minH, maxH, col, win, winP, signs = []) {
  let x = 0, s = '', idx = 0;
  while (x < w) {
    let bw = 90 + rnd() * 130; if (w - x - bw < 90) bw = w - x;
    const bh = minH + rnd() * (maxH - minH), y = h - bh;
    s += `<rect x="${x.toFixed(0)}" y="${y.toFixed(0)}" width="${Math.ceil(bw) - 6}" height="${bh.toFixed(0)}" fill="${col}"/>`;
    if (rnd() > .5) s += `<path d="M${x + bw * .3} ${y}v-46m-18 5h36m-30 9h24m-19 9h14" stroke="${col}" stroke-width="4"/>`; else s += `<path d="M${x + 18} ${y}v-26h34v26z" fill="${col}"/>`;
    for (let wy = y + 18; wy < h - 20; wy += 34) for (let wx = x + 14; wx < x + bw - 28; wx += 26) if (rnd() < winP) s += `<rect x="${wx.toFixed(0)}" y="${wy.toFixed(0)}" width="12" height="17" fill="${win[Math.floor(rnd() * win.length)]}"/>`;
    if (signs[idx] && bw > 100) { const [t, c] = signs[idx]; const fs = Math.min(30, (bw - 34) / t.length * 1.75); s += `<rect x="${x + 8}" y="${y + 34}" width="${bw - 22}" height="${fs + 22}" rx="7" fill="#120c26" stroke="${c}" stroke-width="4"/><text x="${x + 8 + (bw - 22) / 2}" y="${y + 34 + fs + 6}" text-anchor="middle" font-family="L" font-size="${fs}" fill="${c}">${t}</text>`; }
    idx++; x += bw;
  }
  return s;
}
(async () => {
  await R.open(); const out = {}; const f = path.join(R.ART, 'sprites.json');
  const mk = async (set, name, fr, w, h, fps, loop, o) => { (out[set] ??= {})[name] = { ...await R.sheet(`${set}/${name}`, fr, w, h, o), fps, loop }; };
  const inimigo = { rimColor: '#ffc4d6' };
  await mk('rato', 'run', seq(6, (i, n) => rato(i, n, false)), 220, 160, 12, true, inimigo);
  await mk('rato', 'charge', seq(6, (i, n) => rato(i, n, true)), 220, 160, 20, true, inimigo);
  await mk('pombo', 'fly', seq(6, (i, n) => pombo(i, n, false)), 220, 200, 14, true, inimigo);
  await mk('pombo', 'dive', seq(2, (i) => pombo(i, 2, true)), 220, 200, 10, true, inimigo);
  await mk('lixeira', 'idle', [lixeira(4, 0), lixeira(6, 0), lixeira(16, 0), lixeira(18, 6), lixeira(18, 6), lixeira(12, 0)], 220, 240, 6, true, inimigo);
  await mk('lixeira', 'throw', [lixeira(20, 0, 60, .92), lixeira(24, 0, 95, .86), lixeira(24, 4, 20, 1.03), lixeira(20, 4, -10, 1)], 220, 240, 9, false, inimigo);
  const B = async (n, a, fps, loop) => mk('chefe', n, a.map(p => `<g transform="translate(10 30)">${chefe(p)}</g>`), 560, 510, fps, loop, { ...inimigo, cols: 4 });
  await B('idle', seq(6, (i, n) => ({ y: sin(i, n) * 4, aF: 14 + sin(i, n) * 5, aB: 14, sq: 1 + sin(i, n) * .012 })), 9, true);
  await B('run', seq(6, (i, n) => ({ y: -Math.abs(sin(i, n)) * 14, lean: 11, l: sin(i, n) * 34, k: -sin(i, n) * 34, aF: sin(i, n) * 50, aB: -sin(i, n) * 50, mouth: 1 })), 14, true);
  await B('windup', [{ sq: .94, lean: -6, aF: -40, aB: -30 }, { sq: .9, lean: -9, aF: -56, aB: -44, mouth: 1 }], 8, true);
  await B('jump', [{ y: -6, lean: 4, l: 24, k: -20, aF: 150, aB: 150, mouth: 1 }], 8, false);
  await B('slam', [{ sq: .82, lean: 10, l: 14, k: -16, aF: 40, aB: 30, mouth: 1 }, { sq: .9, lean: 6, l: 8, k: -8, aF: 34, aB: 26, mouth: 1 }], 8, false);
  await B('throw', [{ lean: -8, aF: -70, aB: 20, item: 1 }, { lean: -10, aF: -100, aB: 26, item: 1, mouth: 1 }, { lean: 10, aF: 95, aB: -10, mouth: 1 }, { lean: 6, aF: 60 }], 8, false);
  await B('stun', seq(4, (i, n) => ({ sq: .9 + sin(i, n) * .015, lean: 5 + sin(i, n) * 4, aF: 8, aB: 8, stun: 1, mouth: 1 })), 8, true);
  await mk('namorado', 'preso', seq(4, (i, n) => namorado({ tied: 1, b: sin(i, n) * 2 })), 240, 340, 5, true);
  await mk('namorado', 'livre', seq(4, (i, n) => namorado({ happy: 1, b: sin(i, n) * 4 - 4 })), 240, 340, 9, true);
  const nr = { rimColor: 'none' };
  await mk('fx', 'slash', seq(4, slash), 240, 260, 20, false, nr);
  await mk('fx', 'poof', seq(4, poof), 160, 160, 16, false, nr);
  await mk('fx', 'hit', seq(3, hit), 160, 160, 20, false, nr);
  await mk('fx', 'vapor', seq(6, vapor), 128, 400, 12, true, nr);
  await mk('fx', 'onda', seq(2, onda), 124, 124, 12, true, nr);
  const one = (n, s, w, h, c = 'none') => R.sheet('itens/' + n, [s], w, h, { rimColor: c });
  await one('garrafa', garrafa, 60, 80, '#ffc4d6'); await one('caixa', `<rect x="6" y="6" width="88" height="70" rx="8" fill="#2a2440" ${L(7)}/><circle r="20" cx="50" cy="41" fill="#ff5d8f" ${L(5)}/><circle r="7" cx="50" cy="41" fill="${K}"/>`, 100, 82, '#ffc4d6');
  await one('coracao', coracao(1), 80, 80); await one('coracao_vazio', coracao(0), 80, 80); await one('cafe', cafe(1), 80, 80); await one('cafe_vazio', cafe(0), 80, 80);
  await one('poste_off', poste(0), 180, 320); await one('poste_on', poste(1), 180, 320);
  await one('espinho', espinho, 128, 128); await one('gondola', gondola, 256, 64); await one('placa', placa, 128, 64); await one('bueiro', bueiro, 128, 64); await one('portao', portao, 64, 256);
  await R.png(`<svg xmlns="http://www.w3.org/2000/svg" width="${128 * tiles.length}" height="128">${tiles.map((t, i) => `<svg x="${i * 128}" width="128" height="128" viewBox="0 0 128 128">${t}</svg>`).join('')}</svg>`, 128 * tiles.length, 128, path.join(R.ART, 'blocos.png'));
  const font = `<style>@font-face{font-family:L;src:url(data:font/ttf;base64,${fs.readFileSync(path.join(R.ROOT, 'fonts/LilitaOne.ttf')).toString('base64')})}</style>`;
  // a última linha fica transparente: a textura se repete e vazaria no topo
  const layer = (n, s, h = 620) => R.png(`<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="${h}">${font}${n === 'ceu' ? s : `<clipPath id="m"><rect width="1600" height="${h - 3}"/></clipPath><g clip-path="url(#m)">${s}</g>`}</svg>`, 1600, h, path.join(R.ART, `fundo/${n}.png`));
  await layer('ceu', `<defs><linearGradient id="a" x2="0" y2="1"><stop offset="0" stop-color="#1b1147"/><stop offset=".55" stop-color="#5a2a83"/><stop offset="1" stop-color="#e0567f"/></linearGradient></defs><rect width="1600" height="900" fill="url(#a)"/>` + seq(90, () => `<circle cx="${(rnd() * 1600).toFixed(0)}" cy="${(rnd() * 420).toFixed(0)}" r="${(.8 + rnd() * 1.6).toFixed(1)}" fill="#fff" opacity="${(.4 + rnd() * .6).toFixed(2)}"/>`).join('') + `<circle cx="1180" cy="190" r="120" fill="#ffe9c9" opacity=".12"/><circle cx="1180" cy="190" r="84" fill="#ffe9c9"/><circle cx="1150" cy="170" r="14" fill="#efd2ad"/><circle cx="1206" cy="214" r="20" fill="#efd2ad"/><circle cx="1212" cy="152" r="9" fill="#efd2ad"/>`, 900);
  await layer('longe', skyline(1600, 620, 180, 430, '#5b2f86', ['#b45c9c', '#f0a37a'], .22));
  await layer('perto', skyline(1600, 620, 120, 380, '#33205f', ['#ffcf73', '#6f4aa8', '#58d6d0'], .3, [0, ['PASTEL', '#ffd35c'], 0, 0, ['KARAOKÊ', '#ff5d8f'], 0, ['XEROX', '#4de3dc'], 0, ['PADARIA', '#ffb13d'], 0, ['BREGA 24H', '#c98bff']]));
  const j = fs.existsSync(f) ? JSON.parse(fs.readFileSync(f)) : {}; fs.writeFileSync(f, JSON.stringify({ ...j, ...out }, null, 1)); await R.close();
  // a folha enviada substitui chefe, lixeira, namorado, rastro, vapor e cidade
  require('child_process').execFileSync('python3', [path.join(__dirname, 'recorta_folha.py')], { stdio: 'inherit' });
})();
