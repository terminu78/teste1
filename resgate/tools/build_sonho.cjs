// Mundo dos sonhos: blocos de colcha, céu, ovelha, despertador, nuvem, cama e coração dourado.
const fs = require('fs'), path = require('path'), R = require('./render.cjs');
const K = '#08070a', L = (w = 5) => `stroke="${K}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const seq = (n, f) => Array.from({ length: n }, (_, i) => f(i, n));
let sd = 7; const rnd = () => (sd = (sd * 16807) % 2147483647) / 2147483647;
const star = (x, y, r, c) => `<path transform="translate(${x} ${y}) scale(${r})" d="M0-1L.27-.33L1-.27L.45.2L.62.9L0 .52L-.62.9L-.45.2L-1-.27L-.27-.33Z" fill="${c}"/>`;
const quilt = (a, b, deco = '') => `<rect width="128" height="128" fill="${a}"/><path d="M64 0H128V64H64ZM0 64H64V128H0Z" fill="${b}"/><path d="M8 8H56V56H8ZM72 72H120V120H72ZM72 8H120V56H72ZM8 72H56V120H8Z" fill="none" stroke="#fff" stroke-opacity=".38" stroke-width="3" stroke-dasharray="9 7"/>${deco}`;
const fluff = `<path d="M0 0H128V34Q116 52 98 40Q84 58 64 44Q46 60 30 42Q14 52 0 34Z" fill="#fff6ff"/><path d="M0 34Q14 52 30 42Q46 60 64 44Q84 58 98 40Q116 52 128 34" fill="none" stroke="#cdb4f2" stroke-width="6"/><path d="M0 3H128" stroke="${K}" stroke-width="7"/>`;
const A = '#8f78d8', B = '#7f68c9';
const tiles = [quilt(A, B, fluff), quilt(A, B), quilt(A, B, `<path d="M108 14A20 20 0 1 0 114 42A16 16 0 0 1 108 14Z" fill="#ffe7a0"/>`), quilt(A, B, star(32, 96, 17, '#ffb8dc')), quilt('#6f59b8', '#6450aa'),
  `<path d="M0 6H128V26Q118 46 100 36Q84 52 64 38Q44 52 28 36Q10 46 0 26Z" fill="#fff6ff" ${L(6)}/><path d="M0 6H128" ${L(7)}/><path d="M12 26Q28 34 40 26" stroke="#d9c4f7" stroke-width="5" fill="none" stroke-linecap="round"/>`];

const wool = [[60, 78, 26], [84, 60, 25], [114, 54, 27], [144, 62, 25], [164, 80, 24], [146, 98, 25], [114, 104, 26], [82, 98, 25], [112, 78, 34]];
const ovelha = (sq, blink) => `<g transform="translate(110 150) scale(${2 - sq} ${sq}) translate(-110 -150)">
  ${[72, 92, 132, 152].map(x => `<path d="M${x} 112V142" ${L(17)}/><path d="M${x} 112V141" stroke="#4a3f63" stroke-width="8" stroke-linecap="round"/>`).join('')}
  ${wool.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r + 4}" fill="${K}"/>`).join('')}${wool.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#fff8ff"/>`).join('')}
  <path d="M96 92Q112 104 128 92M70 82Q80 90 92 84" fill="none" stroke="#dcc9f5" stroke-width="6" stroke-linecap="round"/>
  <ellipse cx="150" cy="60" rx="8" ry="15" transform="rotate(50 150 60)" fill="#5a4d78" ${L(5)}/><ellipse cx="180" cy="80" rx="25" ry="30" fill="#6b5c8d" ${L(6)}/>
  <circle cx="164" cy="50" r="14" fill="#fff8ff"/><circle cx="180" cy="46" r="15" fill="#fff8ff"/><path d="M152 44Q160 32 172 34Q188 26 196 44" fill="none" ${L(5)}/>
  ${blink ? `<path d="M166 76Q172 81 178 76M186 76Q192 81 198 76" fill="none" ${L(5)}/>` : `<path d="M165 78A8 8 0 0 0 181 78ZM185 78A8 8 0 0 0 200 78Z" fill="#fff" ${L(4)}/><path d="M163 77H182M184 77H201" ${L(5)}/><circle cx="175" cy="81" r="2.6" fill="${K}"/><circle cx="194" cy="81" r="2.6" fill="${K}"/>`}
  <path d="M178 96Q184 100 190 96" fill="none" ${L(4)}/></g>`;

const relogio = ({ sq = 1, r = 0, arm = 0, ring = 0 }) => `<g transform="translate(10 2)"><g transform="translate(90 168) rotate(${r}) scale(${2 - sq} ${sq}) translate(-90 -168)">
  <path d="M62 142L48 164M118 142L132 164" ${L(18)}/><path d="M62 142L48 164M118 142L132 164" stroke="#ffd35c" stroke-width="9" stroke-linecap="round"/>
  <path d="M28 104Q10 ${104 + arm} 8 ${84 + arm}M152 104Q170 ${104 - arm} 172 ${84 - arm}" fill="none" ${L(12)}/>
  <path d="M90 34V20M76 18H104" ${L(9)}/>
  <g transform="rotate(${ring} 50 44)"><path d="M26 58A28 28 0 0 1 72 30Z" fill="#ffd35c" ${L(6)}/></g><g transform="rotate(${-ring} 130 44)"><path d="M154 58A28 28 0 0 0 108 30Z" fill="#ffd35c" ${L(6)}/></g>
  <circle cx="90" cy="98" r="58" fill="#ff5d7f" ${L(8)}/><circle cx="90" cy="98" r="43" fill="#fff8e6" ${L(5)}/>
  ${seq(12, i => `<path d="M90 60V${i % 3 ? 64 : 69}" transform="rotate(${i * 30} 90 98)" stroke="${K}" stroke-width="4" stroke-linecap="round"/>`).join('')}
  <path d="M62 78L84 88M118 78L96 88" ${L(8)}/><circle cx="76" cy="95" r="7" fill="${K}"/><circle cx="104" cy="95" r="7" fill="${K}"/><circle cx="78" cy="93" r="2.4" fill="#fff"/><circle cx="106" cy="93" r="2.4" fill="#fff"/>
  <path d="M72 114Q90 106 108 114Q104 130 90 130Q76 130 72 114Z" fill="#7a1230" ${L(5)}/><path d="M78 113L83 119L88 111M92 111L97 119L102 113" fill="#fff"/></g></g>`;

const cama = `<path d="M22 34Q22 14 42 14Q62 14 62 34V150H22Z" fill="#b8763f" ${L(7)}/><circle cx="42" cy="38" r="9" fill="#ffd35c" ${L(4)}/><path d="M314 74Q314 58 330 58Q346 58 346 74V150H314Z" fill="#b8763f" ${L(7)}/>
  <path d="M50 104H326V134H50Z" fill="#8a5630" ${L(7)}/><path d="M56 78H318Q326 78 326 92V112H50V92Q50 78 56 78Z" fill="#fff6ff" ${L(7)}/>
  <path d="M66 82Q62 58 84 58H128Q148 58 146 82Z" fill="#c9b6ff" ${L(6)}/><path d="M84 68H120" stroke="#fff" stroke-width="5" stroke-linecap="round"/>
  <path d="M158 76H326V126Q312 136 298 126Q284 136 270 126Q256 136 242 126Q228 136 214 126Q200 136 186 126Q172 136 158 126Z" fill="#ff5d8f" ${L(7)}/>${[[190, 100], [232, 106], [274, 98], [308, 108]].map(p => star(...p, 11, '#ffe24d')).join('')}<path d="M162 86H322" stroke="#ff9dbd" stroke-width="7"/>`;
const nuvem = `<path d="M34 72Q8 72 10 50Q14 32 34 36Q40 12 66 18Q82 2 106 14Q128 4 146 20Q172 14 180 36Q206 32 208 52Q208 72 184 72Z" fill="#fff6ff" ${L(7)}/><path d="M36 60Q60 66 84 58M118 62Q146 66 172 58" fill="none" stroke="#d9c4f7" stroke-width="7" stroke-linecap="round"/>`;
const ouro = (full) => `<path d="M40 68C6 44 6 14 26 12C36 11 40 22 40 22S44 11 54 12C74 14 74 44 40 68Z" fill="${full ? '#ffc928' : '#5a4a1e'}" ${L(7)}/>${full ? `<path d="M40 60C20 46 14 32 18 24" fill="none" stroke="#e08e12" stroke-width="5" stroke-linecap="round"/><path d="M20 30C19 22 23 20 28 20" fill="none" stroke="#fff6c8" stroke-width="6" stroke-linecap="round"/>${star(57, 27, 7, '#fffbe0')}` : ''}`;

// faixa de nuvens que emenda nas pontas
const bank = (y, r, cols, n) => seq(3, k => { const c = seq(n, () => [rnd() * 1600, y + k * r * .75 + rnd() * r * .5, r * (.6 + rnd() * .6)]);
  return `<g fill="${cols[k]}">${c.map(([x, yy, q]) => [-1600, 0, 1600].map(d => `<circle cx="${x + d}" cy="${yy}" r="${q}"/>`).join('')).join('')}<rect y="${y + k * r * .75 + r * .3}" width="1600" height="700"/></g>`; }).join('');
(async () => {
  await R.open(); const f = path.join(R.ART, 'sprites.json'), j = JSON.parse(fs.readFileSync(f)), W = 1600;
  const svg = (w, h, s) => `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}">${s}</svg>`;
  await R.png(svg(768, 128, tiles.map((t, i) => `<svg x="${i * 128}" width="128" height="128" viewBox="0 0 128 128">${t}</svg>`).join('')), 768, 128, path.join(R.ART, 'blocos_sonho.png'));
  const moon = `<circle cx="1130" cy="230" r="190" fill="#fff3c9" opacity=".12"/><circle cx="1130" cy="230" r="150" fill="#fff3c9" opacity=".16"/><path d="M1180 100A135 135 0 1 0 1240 300A112 112 0 0 1 1180 100Z" fill="#ffeeb5"/><path d="M1040 216Q1056 232 1074 218M1058 288Q1078 300 1096 286" fill="none" stroke="#c98f5a" stroke-width="8" stroke-linecap="round"/><circle cx="1036" cy="258" r="13" fill="#ffb7a0" opacity=".7"/>
    <path d="M1088 118Q1150 40 1262 92Q1226 96 1206 118L1196 128Q1140 92 1088 118Z" fill="#ff7fae"/><circle cx="1264" cy="98" r="17" fill="#fff6ff"/>`;
  await R.png(svg(W, 900, `<defs><linearGradient id="a" x2="0" y2="1"><stop offset="0" stop-color="#3b2a8c"/><stop offset=".5" stop-color="#a65fc4"/><stop offset="1" stop-color="#ffb3c7"/></linearGradient></defs><rect width="1600" height="900" fill="url(#a)"/>${seq(70, () => star(rnd() * W, rnd() * 560, 2 + rnd() * 6, rnd() < .3 ? '#ffe7a0' : '#fff')).join('')}${moon}`), W, 900, path.join(R.ART, 'fundo/sonho_ceu.png'));
  await R.png(svg(W, 620, bank(300, 80, ['#c58ad8', '#d49be0', '#dfaae6'], 22)), W, 620, path.join(R.ART, 'fundo/sonho_longe.png'));
  await R.png(svg(W, 620, bank(420, 70, ['#a98be6', '#b99cf0', '#c8aef6'], 24)), W, 620, path.join(R.ART, 'fundo/sonho_perto.png'));
  j.ovelha = { idle: { ...await R.sheet('ovelha/idle', seq(6, i => ovelha(1 + Math.sin(i / 6 * 6.283) * .025, i === 4)), 220, 160, { rimColor: '#ffd9f2' }), fps: 6, loop: true } };
  j.despertador = {
    idle: { ...await R.sheet('despertador/idle', seq(4, i => relogio({ sq: [1, .97, .95, .97][i], arm: [0, 4, 8, 4][i] })), 200, 184, { rimColor: '#ffe3a8' }), fps: 8, loop: true },
    hop: { ...await R.sheet('despertador/hop', seq(4, i => relogio({ r: [-7, 7, -5, 5][i], arm: [-28, -22, -28, -22][i], ring: [-9, 9, -9, 9][i], sq: 1.04 })), 200, 184, { rimColor: '#ffe3a8' }), fps: 20, loop: true },
  };
  fs.writeFileSync(f, JSON.stringify(j, null, 1));
  const one = (n, s, w, h, o = {}) => R.sheet('itens/' + n, [s], w, h, { rimColor: 'none', ...o });
  await one('cama', cama, 368, 160, { rimColor: '#b9c8ff' }); await one('nuvem', nuvem, 218, 82);
  await one('coracao_ouro', ouro(1), 80, 80); await one('coracao_ouro_vazio', ouro(0), 80, 80); await one('premio', `<g transform="scale(2)">${ouro(1)}</g>`, 160, 160, { rimColor: '#fff3b0' });
  await R.close();
})();
