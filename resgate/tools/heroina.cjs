// Esqueleto de recorte da heroína: cada parte usa os pixels da arte original
// e completa em vetor só o que a pose de perfil esconde.
const K = '#08070a', SKIN = '#fcbfac', TOP = '#242126', JEAN = '#3355a0', JDARK = '#294480', HAIR = '#fcd87f';
const G = require('./gatinho.cjs');
const P = { waist: [630, 565], neck: [634, 345], shN: [592, 395], shF: [640, 395], el: [609, 572], hipN: [600, 715], hipF: [648, 715], knee: [598, 932], ankle: [585, 1185] };
const clips = {
  head: '380,0 815,0 815,350 750,353 700,353 650,356 633,360 625,349 610,342 590,339 572,341 556,350 548,364 535,369 500,366 460,358 420,345 385,330',
  headUp: '372,0 780,0 780,292 732,306 684,326 676,336 642,340 622,328 605,321 585,327 568,345 560,362 558,382 478,408 372,404',
  torso: '646,350 662,356 720,366 805,392 812,450 792,502 722,517 706,540 700,552 646,552',
  pelvisL: '580,530 581,552 567,585 564,620 579,680 599,735 584,760 582,776 524,800 430,760 430,560',
  pelvisR: '655,560 704,565 712,605 726,630 712,648 690,658 668,668 655,655',
  shin: '500,960 634,960 640,1030 629,1120 640,1148 649,1165 643,1184 560,1200 530,1180 530,1130 500,1050',
  shoe: '541,1183 560,1197 590,1200 620,1184 642,1177 666,1198 702,1226 730,1241 740,1262 730,1292 526,1288 526,1240',
};
const defs = (uri, up) => `<image id="up" href="${up.uri}" width="${up.w}" height="${up.h}" x="${up.x}" y="${up.y}"/><image id="src" href="${uri}" width="1211" height="1299"/>` +
  Object.entries(clips).map(([k, v]) => `<clipPath id="c_${k}"><polygon points="${v}"/></clipPath>`).join('') +
  `<filter id="far" color-interpolation-filters="sRGB"><feColorMatrix values=".82 0 0 0 0  0 .78 0 0 0  0 0 .84 0 0  0 0 0 1 0"/></filter>`;
const cut = (k) => `<g clip-path="url(#c_${k})"><use href="#src"/></g>`;
const line = `stroke="${K}" stroke-width="10" stroke-linejoin="round" stroke-linecap="round"`;
const rot = (a, p, s) => `<g transform="rotate(${(-a).toFixed(2)} ${p[0]} ${p[1]})">${s}</g>`; // positivo = para a frente

const PEL = 'M578 540C500 550 447 610 447 680C449 740 480 772 525 795C590 812 672 800 704 730C716 700 716 660 712 625L703 570L640 562Z';
const head = `<path d="M530 320H630L637 357Q590 362 535 362Z" fill="${HAIR}"/>${cut('head')}<path d="M532 363Q590 364 636 358" fill="none" ${line}/>`;
// cabeça do desenho "olhar para cima", encaixada no mesmo pescoço
const headUp = `<g transform="translate(-28 19)"><path d="M552 325H650L660 338L557 384Z" fill="${HAIR}"/><g clip-path="url(#c_headUp)"><use href="#up"/></g>@DOR@<path d="M552 384L655 339L678 334" fill="none" ${line}/></g>`;
// pouca vida: pálpebra caída, dentes cerrados e suor. "dor" no rosto de perfil,
// "dorUp" nas coordenadas do desenho enviado "olhar para cima"
const gota = (x, y) => `<path d="M${x} ${y}C${x - 14} ${y + 20} ${x - 11} ${y + 32} ${x} ${y + 32}S${x + 14} ${y + 20} ${x} ${y}Z" fill="#9fe3ff" stroke="${K}" stroke-width="6"/>`;
const dentes = (d, m) => `<path d="${d}" fill="#fff" stroke="${K}" stroke-width="7" stroke-linejoin="round"/><path d="${m}" stroke="${K}" stroke-width="4" fill="none"/>`;
const dor = `<path d="M614 192L704 192C708 204 706 210 702 215Q660 224 618 208Z" fill="#7c45d0"/><path d="M604 199Q630 219 708 214" fill="none" stroke="${K}" stroke-width="11" stroke-linecap="round"/><path d="M640 250Q664 258 690 248" fill="none" stroke="#d98a7c" stroke-width="6" stroke-linecap="round"/>
<path d="M684 262L716 258L712 284L688 286Z" fill="${SKIN}"/><path d="M677 214H698Q700 230 688 231Q678 229 677 214Z" fill="${K}"/>${dentes('M679 280Q684 266 713 263Q712 276 707 283Q692 278 679 288Z', 'M686 276Q698 271 710 273')}${gota(634, 246)}`;
const dorUp = `<path d="M590 154C594 128 612 108 634 104L654 106L676 138Q642 156 592 158Z" fill="#7c45d0"/><path d="M584 157Q640 160 678 139" fill="none" stroke="${K}" stroke-width="11" stroke-linecap="round"/><path d="M618 186Q646 192 668 178" fill="none" stroke="#d98a7c" stroke-width="6" stroke-linecap="round"/>
<path d="M664 172L700 160L712 172L708 196L668 200Z" fill="${SKIN}"/><path d="M646 152L672 143Q676 156 664 160Q650 162 646 152Z" fill="${K}"/>${dentes('M680 197Q682 181 711 172Q713 184 709 192Q694 190 682 203Z', 'M688 190Q698 182 710 182')}${gota(628, 200)}`;
// cintura sem caixa: a pele vai por baixo da calça e da blusa, só os lados têm contorno
const waist = `<path d="M574 505Q584 535 572 600H700Q694 560 704 520Z" fill="${SKIN}"/><path d="M574 505Q584 535 574 580M704 520Q695 548 697 575" fill="none" ${line}/>`;
const torso = `<path d="M612 335L562 354Q540 380 541 440L556 472L572 520Q640 536 704 530L722 480L700 380L650 350Z" fill="${TOP}" ${line}/>${cut('torso')}<path d="M572 520Q640 536 706 527" fill="none" ${line}/>`;
const pelvis = `<path d="${PEL}" fill="${JEAN}"/>${cut('pelvisL')}${cut('pelvisR')}<path d="M703 570L708 607L718 632M560 551Q575 543 588 552Q640 570 703 568" fill="none" ${line}/>`;
const thigh = `<path d="M515 715A86 86 0 0 1 688 715C694 780 672 860 639 932A41 41 0 0 1 557 932C552 890 524 840 515 715Z" fill="${JEAN}" ${line}/><path d="M524 760C532 830 552 872 562 905L590 800Z" fill="${JDARK}" opacity=".7"/><path d="M588 700Q610 820 601 925" stroke="#1d2f5c" stroke-width="4" fill="none"/>`;
const shin = `${cut('shin')}<path d="M557 934C540 958 524 975 516 1000L520 1010H630L639 934A41 41 0 0 0 557 934Z" fill="${JEAN}"/><path d="M557 934C540 958 522 978 513 1010M639 934L634 970" fill="none" ${line}/><path d="M600 932Q575 965 572 1010" stroke="#1d2f5c" stroke-width="4" fill="none"/>`;
// braço em vetor, nas medidas do desenho: contorno dos dois pedaços primeiro, pele por cima, sem emenda no cotovelo
const UP = 'M556 372L577 578A34 34 0 0 0 645 570L637 372Z', FO = 'M577 566Q564 612 580 655Q596 692 605 745H656Q656 655 645 566A34 34 0 0 0 577 566Z';
const upper = { o: `<path d="${UP}" ${line}/>`, f: `<path d="${UP}" fill="${SKIN}"/>` };
const sleeve = `<path d="M562 350Q590 334 616 343Q640 354 644 392L640 434Q592 420 548 440Q534 420 538 388Q543 360 562 350Z" fill="${TOP}" ${line}/>`;
const fore = { o: `<path d="${FO}" ${line}/>`, f: `<path d="${FO}" fill="${SKIN}"/><path d="M571 625Q572 640 580 655Q596 692 605 745M656 745Q656 680 650 625" fill="none" ${line}/>` };
const fist = `<path d="M605 738Q590 750 588 776Q584 800 598 808Q606 814 618 812Q630 822 644 814Q658 822 668 811Q684 811 685 794Q698 780 692 762Q684 746 656 738Z" fill="${SKIN}"/><path d="M605 738Q590 750 588 776Q584 800 598 808Q606 814 618 812Q630 822 644 814Q658 822 668 811Q684 811 685 794Q698 780 692 762Q684 746 656 738" fill="none" ${line}/><path d="M684 768Q684 782 674 788" fill="none" stroke="${K}" stroke-width="7" stroke-linecap="round"/>`;
const bag = `<g transform="translate(640 780)"><path d="M0 0L-34 95M0 0L38 95" stroke="#0a0810" stroke-width="13"/><path d="M0 0L-34 95M0 0L38 95" stroke="#ffd35c" stroke-width="6" stroke-dasharray="10 5"/><rect x="-75" y="90" width="150" height="105" rx="26" fill="#e8347e" ${line}/><path d="M-70 122Q0 172 70 122" fill="none" stroke="#8c1249" stroke-width="8"/><circle cx="0" cy="148" r="13" fill="#ffd35c" stroke="${K}" stroke-width="6"/></g>`;
const cup = `<g transform="translate(662 772) rotate(90)"><path d="M-34 -50H34L25 48H-25Z" fill="#fff4e0" ${line}/><path d="M-31 -18H31L28 18H-28Z" fill="#8a5a3c"/><rect x="-40" y="-64" width="80" height="18" rx="7" fill="#e8347e" ${line}/></g>`;
const leg = ([t, s, f = 0], hip, far) => {
  const d = hip[0] - P.hipN[0];
  const g = `<g transform="translate(${d} 0)">` + rot(t, P.hipN, rot(-s, P.knee, rot(f, P.ankle, cut('shoe')) + shin) + thigh) + '</g>';
  return far ? `<g filter="url(#far)">${g}</g>` : g; // joelho antes da coxa: a coxa cobre a emenda
};
const arm = ([u, f], sh, far, hold = '') => {
  const g = `<g transform="translate(${sh[0] - P.shN[0]} 0)">` + rot(u, P.shN, upper.o + rot(f, P.el, fore.o) + upper.f + sleeve + rot(f, P.el, hold + fore.f + fist)) + '</g>';
  return far ? `<g filter="url(#far)">${g}</g>` : g;
};
// altura da sola, para manter o pé de apoio no chão
const R = (p, c, a) => { a = -a * Math.PI / 180; const x = p[0] - c[0], y = p[1] - c[1]; return [c[0] + x * Math.cos(a) - y * Math.sin(a), c[1] + x * Math.sin(a) + y * Math.cos(a)]; };
const sole = ([t, s, f = 0], r) => Math.max(...[[535, 1278], [728, 1284]].map(p => R(R(R(R(p, P.ankle, f), P.knee, -s), P.hipN, t), P.hipN, r)[1]));
function body(p) {
  const { r = 0, t = 0, h = 0, aN = [0, 0], aF = [0, 0], lN = [0, 0], lF = [0, 0], y = 0, x = 0, air, hold, up = false, pain = false, armFront = true, solta } = p;
  const drop = air ? 0 : 1284 - Math.max(sole(lN, r), sole(lF, r));
  const near = solta ? '' : arm(aN, P.shN, false, hold === 'bag' ? bag : hold === 'cup' ? cup : '');
  const pet = p.pet ? `<g transform="translate(766 ${436 - (p.petY || 0)}) scale(2.1) rotate(-10)">${G.colo('feliz')}</g>` : '';
  const back = solta ? '' : rot(t, P.waist, arm(aF, P.shF, true)); // o braço de trás fica atrás do corpo todo
  const top = rot(t, P.waist, torso + pet + (armFront ? '' : near) + rot(h, P.neck, up ? headUp.replace('@DOR@', pain ? dorUp : '') : head + (pain ? dor : '')) + (armFront ? near : ''));
  return `<g transform="translate(${x} ${(drop - y).toFixed(1)})">` + rot(r, P.hipN,
    back + rot(t, P.waist, waist) + `<path d="${PEL}" fill="${JEAN}" ${line}/>` + leg(lF, P.hipF, true) + leg(lN, P.hipN, false) + pelvis + top) + '</g>';
}
const S = (i, n, ph = 0) => Math.sin((i / n + ph) * Math.PI * 2);
const seq = (n, f) => Array.from({ length: n }, (_, i) => f(i, n));
// coxa, joelho e pé ao longo de um ciclo de corrida
const RUN = [[42, 28, 8], [30, 18, 0], [12, 12, 0], [-8, 10, 0], [-26, 18, -22], [-30, 52, -30], [-12, 92, -20], [16, 100, -5], [40, 78, 5], [50, 48, 12]];
// Entre um desenho e outro do ciclo, suaviza: k de 0 a 1 dá a volta toda.
const ciclo = (tab, k) => { const n = tab.length, u = ((k % 1) + 1) % 1 * n, i = Math.floor(u), f = u - i, at = d => tab[(i + d + n) % n]; return tab[0].map((_, c) => { const [a, b, e, g] = [at(-1)[c], at(0)[c], at(1)[c], at(2)[c]]; return b + .5 * f * (e - a + f * (2 * a - 5 * b + 4 * e - g + f * (3 * (b - e) + g - a))); }); };
const PASSO = [[24, 8, 10], [17, 14, 0], [8, 10, 0], [-4, 8, 0], [-16, 10, -6], [-22, 30, -18], [-12, 52, -14], [6, 56, -4], [20, 40, 6], [27, 18, 14]];
const anims = {
  idle: { fps: 8, loop: true, f: seq(8, (i, n) => ({ t: S(i, n) * 1.2, h: S(i, n, -.15) * 1.6, aN: [S(i, n, -.1) * 2, 4 + S(i, n) * 2], aF: [-9 - S(i, n) * 2, 2], lN: [-1, 0, 1], lF: [3, 1, -2] })) },
  run: { fps: 26, loop: true, f: seq(20, (i, n) => { const s = Math.cos(i / n * Math.PI * 2); return { t: 9, h: -5 + S(i, n / 2) * 2, lN: ciclo(RUN, i / n), lF: ciclo(RUN, i / n + .5), aN: [-38 * s - 4, 62 + 14 * s], aF: [38 * s, 62 - 14 * s], y: Math.max(0, S(i, n / 2, -.22)) * 26 }; }) },
  walk: { fps: 18, loop: true, f: seq(20, (i, n) => { const s = Math.cos(i / n * Math.PI * 2); return { t: 2 + S(i, n / 2), h: -2 + S(i, n / 2, -.15) * 2, lN: ciclo(PASSO, i / n), lF: ciclo(PASSO, i / n + .5), aN: [-22 * s, 14 + 8 * s], aF: [22 * s, 14 - 8 * s] }; }) },
  jump: { fps: 10, loop: false, f: [{ air: 1, t: 4, h: 5, aN: [-30, 40], aF: [70, 50], lN: [48, 82, -10], lF: [-14, 34, -28] }, { air: 1, t: 2, h: 3, aN: [-38, 36], aF: [82, 40], lN: [58, 92, -12], lF: [-10, 46, -26] }] },
  fall: { fps: 8, loop: true, f: seq(2, (i) => ({ air: 1, t: 6, h: -7 - i, aN: [-62 - i * 6, 30], aF: [96 + i * 6, 26], lN: [30, 48, 0], lF: [-6, 28 + i * 4, -12] })) },
  dash: { fps: 20, loop: true, f: seq(2, (i) => ({ air: 1, r: -26, t: -12, h: 20, aN: [-66 - i * 4, 14], aF: [-40, 22], lN: [38, 66, -8], lF: [-30, 14 + i * 4, -30], y: 20 })) },
  attack: { fps: 22, loop: false, f: [[150, 40, -8], [104, 14, 12], [66, 8, 16], [40, 8, 14], [18, 20, 6]].map(([u, f, t]) => ({ t, h: -t * .5, aN: [u, f], aF: [-30, 40], lN: [24, 22, 0], lF: [-24, 12, -12], hold: 'bag' })) },
  attack_up: { fps: 22, loop: false, f: [[20, 40, 6], [110, 40, 0], [172, 10, -8], [196, 6, -10], [150, 30, -4]].map(([u, f, t]) => ({ t, up: true, h: -2 - t * .5, aN: [u, f], aF: [-20, 40], lN: [14, 18, 0], lF: [-14, 10, -4], hold: 'bag' })) },
  attack_down: { fps: 22, loop: false, f: [[90, 40, 4], [30, 10, 16], [-6, 4, 18], [-26, 10, 14]].map(([u, f, t]) => ({ air: 1, t, h: -t, aN: [u, f], aF: [100, 40], lN: [70, 104, 0], lF: [48, 108, 0], hold: 'bag' })) },
  hurt: { fps: 8, loop: false, f: [{ air: 1, r: 8, t: -18, h: -14, aN: [70, 30], aF: [90, 30], lN: [34, 24, 6], lF: [10, 40, 0] }] },
  heal: { fps: 10, loop: false, f: [[40, 60, 0], [62, 104, 2], [70, 122, 12], [70, 126, 16], [70, 122, 14], [40, 80, 0]].map(([u, f, h]) => ({ t: -h * .3, h, aN: [u, f], aF: [-9, 2], lN: [-1, 0, 1], lF: [3, 1, -2], hold: 'cup' })) },
  dead: { fps: 9, loop: false, f: [{ r: 0, t: -14, h: -10, aN: [40, 30], aF: [60, 30], lN: [30, 50, 0], lF: [10, 40, 0] }, { r: 0, t: 14, h: -12, aN: [30, 20], aF: [40, 20], lN: [66, 118, -20], lF: [40, 110, -30] }, { t: 22, h: -24, aN: [14, 10], aF: [20, 10], lN: [84, 150, -30], lF: [56, 140, -40] }, { t: 26, h: -30, aN: [6, 8], aF: [12, 8], lN: [88, 156, -34], lF: [60, 146, -44] }] },
};
// sem braços: o jogo desenha os braços guiados pelo mouse por cima
for (const k of ['idle', 'run', 'walk', 'jump', 'fall']) anims['m_' + k] = { ...anims[k], f: anims[k].f.map(p => ({ ...p, solta: 1 })) };
// Desenhos enviados inteiros. foot: sola no chão; hip: quadril parado no ar.
const D = (img, o = {}) => ({ img, ...o });
const respira = [1, 1.002, 1.006, 1.008, 1.006, 1.002];
Object.assign(anims, {
  look_up: { fps: 7, loop: true, f: respira.map(sy => D('olhar', { sy })) },
  walk: { fps: 10, loop: true, f: seq(11, (i) => D('andar_' + String(i + 1).padStart(2, '0'))) },
  jump: { fps: 9, loop: false, f: [D('salto_1', { hip: 1 }), D('salto_2', { hip: 1 }), D('salto_3', { hip: 1 })] },
  fall: { fps: 7, loop: true, f: [D('queda', { hip: 1 }), D('queda', { hip: 1, r: 2 })] },
  land: { fps: 12, loop: false, f: [D('pouso_1'), D('pouso_1', { sy: 1.03 }), D('pouso_2')] },
});
anims.crouch = { fps: 16, loop: false, f: [D('pouso_1'), D('espacate', { sy: .94 }), D('espacate', { sy: 1.03 }), D('espacate')] };
anims.dash_attack = { fps: 20, loop: false, f: [{ ...anims.dash.f[0], aN: [150, 40], hold: null }, D('golpe_dash', { r: -2 }), D('golpe_dash'), D('golpe_dash', { r: 1 }), D('golpe_dash', { r: 1 })] };
// Rastejar: o desenho enviado cortado em partes. Coordenadas do desenho original.
const RAST = {
  armN: '868,705 1008,722 1004,905 999,1130 1036,1174 1112,1186 1112,1250 868,1250 905,900',
  armF: '1003,890 1066,890 1072,1108 1199,1130 1199,1182 1040,1180 1003,1070',
  legN: '296,740 610,740 642,830 692,925 708,1050 704,1150 682,1174 620,1210 480,1205 270,1162 195,1135 60,1178 0,1178 0,935 165,935 212,1030 290,1040 440,1020 538,1032 478,985 398,870 372,832 330,815',
  body: '296,555 655,555 630,640 640,190 1223,190 1223,925 1003,925 1003,728 880,715 905,912 800,892 690,892 636,832 600,760 520,765 440,800 372,845 300,810',
};
const rastDefs = Object.entries(RAST).map(([k, v]) => `<clipPath id="r_${k}"><polygon points="${v}"/></clipPath>`).join('');
// w: fase do passo, -1 a 1. Braço e perna opostos avançam juntos.
const rasteja = (w, lift, dor) => {
  const part = (k) => `<g clip-path="url(#r_${k})"><use href="#rast"/></g>`;
  const turn = (a, x, y, s, dy = 0) => `<g transform="translate(0 ${dy}) rotate(${a} ${x} ${y})">${s}</g>`;
  const L12 = `stroke="${K}" stroke-width="11" stroke-linejoin="round" stroke-linecap="round"`;
  const leg = `<circle cx="462" cy="748" r="146" fill="${JEAN}"/>` + part('legN');
  const up = Math.max(0, lift) * -16, up2 = Math.max(0, -lift) * -16;
  return `<g transform="translate(0 ${Math.abs(w) * 5})"><g filter="url(#far)">${turn(-w * 13, 1032, 890, `<path d="M1000 840H1064V912H1004Z" fill="${SKIN}"/>` + part('armF'), up2)}${turn(w * 8 - 3, 490, 748, part('legN'), up)}</g>
  ${turn(-w * 8, 462, 748, leg, up2)}
  <path d="M872 706L1010 725L1010 912L905 905Z" fill="${TOP}"/>
  ${turn(w * 13, 944, 750, `<circle cx="944" cy="752" r="50" fill="${SKIN}"/>` + part('armN'), up)}${part('body')}
  <path d="M882 729C910 714 970 716 1002 736" fill="none" ${L12}/>${dor}</g>`;
};
anims.crawl = { fps: 11, loop: true, f: seq(8, (i, n) => ({ rast: [S(i, n), Math.cos(i / n * Math.PI * 2)] })) };
anims.hug_low = { fps: 9, loop: false, f: [[14, 50, 6, 0], [22, 66, 10, 14], [26, 78, 14, 26], [28, 82, 16, 32], [26, 78, 13, 26], [28, 82, 16, 32], [26, 78, 14, 26], [18, 62, 7, 10]].map(([u, f, h, petY]) => ({ t: 10 - h * .25, h, aN: [u, f], aF: [u + 4, f + 4], lN: [92, 172, -34], lF: [78, 166, -40], pet: 1, petY })) };
anims.hug = { fps: 9, loop: false, f: [[14, 50, 6, 0], [22, 66, 10, 14], [26, 78, 14, 26], [28, 82, 16, 32], [26, 78, 13, 26], [28, 82, 16, 32], [26, 78, 14, 26], [18, 62, 7, 10]].map(([u, f, h, petY]) => ({ t: -h * .25, h, aN: [u, f], aF: [u + 4, f + 4], lN: [-1, 0, 1], lF: [3, 1, -2], pet: 1, petY })) };
// dorme com o desenho enviado: o corpo respira e os Z sobem
anims.sleep = { fps: 6, loop: true, f: seq(12, (i, n) => D('dormir', { sy: 1 + .022 * S(i, n), z: i / n })) };
for (const p of [...anims.hurt.f, ...anims.dead.f]) p.pain = true;
anims.dead.f.splice(2, 2, D('joelhos', { sy: .97 }), D('joelhos'));
// versões com pouca vida; o motor escolhe pelo sufixo _dor
for (const k of ['idle', 'look_up', 'walk', 'run', 'jump', 'dash', 'attack', 'attack_up', 'attack_down', 'heal', 'crouch', 'crawl', 'm_idle', 'm_run', 'm_walk'])
  anims[k + '_dor'] = { ...anims[k], f: anims[k].f.map(p => ({ ...p, pain: true })) };
// partes soltas do corpo, para o boneco de pano e os braços: [desenho, x0, y0, x1, y1]
const partes = {
  cabeca: [head, 360, -12, 830, 384], tronco: [waist + torso, 520, 325, 830, 596], quadril: [`<path d="${PEL}" fill="${JEAN}" ${line}/>` + pelvis, 430, 525, 740, 820],
  coxa: [thigh, 500, 618, 700, 984], canela: [cut('shoe') + shin, 490, 924, 756, 1302], braco: [upper.o + upper.f + sleeve, 520, 325, 656, 616],
  antebraco: [fore.o + fore.f + `<circle cx="611" cy="572" r="29" fill="${SKIN}"/>`, 545, 525, 706, 745], mao: [fist, 575, 730, 706, 832], manga: [sleeve, 525, 325, 656, 450],
};
const parteDefs = '';
module.exports = { partes, parteDefs, rasteja, rastDefs, dorUp, defs, body, anims };
