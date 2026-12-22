// Gatinho de abraçar: 130x130, base em (62,122). Claro, para o jogo tingir cada um.
const K = '#08070a', L = (w = 5) => `stroke="${K}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const coracao = (x, y, s, o = 1) => `<path transform="translate(${x} ${y}) scale(${s})" opacity="${o}" d="M0 14C-20 0 -14 -14 -5 -13Q0 -12 0 -6Q0 -12 5 -13C14 -14 20 0 0 14Z" fill="#ff3f74" ${L(4)}/>`;
const cabeca = (olhos) => `<path d="M-32 -12L-34 -44L-10 -30ZM32 -12L34 -44L10 -30Z" fill="#f3eee6" ${L()}/><path d="M-27 -20L-28 -34L-16 -27ZM27 -20L28 -34L16 -27Z" fill="#ff9db9"/>
  <path d="M-37 2C-38 -24 -18 -34 0 -34S38 -24 37 2C36 22 18 30 0 30S-36 22 -37 2Z" fill="#fffaf0" ${L()}/><path d="M-9 -32L-6 -18M0 -33V-17M9 -32L6 -18M-35 4H-25M35 4H25" stroke="#c9b9a6" stroke-width="5" stroke-linecap="round"/>
  ${olhos === 'feliz' ? `<path d="M-23 3Q-15 -8 -7 3M23 3Q15 -8 7 3" fill="none" ${L()}/>` : olhos === 'pisca' ? `<path d="M-23 1H-8M23 1H8" ${L()}/>` : `<ellipse cx="-15" cy="0" rx="9" ry="11" fill="${K}"/><ellipse cx="15" cy="0" rx="9" ry="11" fill="${K}"/><circle cx="-12" cy="-4" r="3.500" fill="#fff"/><circle cx="18" cy="-4" r="3.500" fill="#fff"/>`}
  <ellipse cx="-24" cy="13" rx="6" ry="4" fill="#ffb3c7"/><ellipse cx="24" cy="13" rx="6" ry="4" fill="#ffb3c7"/><path d="M-4 9H4L0 13Z" fill="#ff5d8f"/><path d="M-7 17Q-3 21 0 16Q3 21 7 17" fill="none" ${L(3)}/>`;
const sentado = ({ olhos, cauda = 0, sq = 1, y = 0 }) => `<g transform="translate(62 ${122 - y}) scale(${2 - sq} ${sq})">
  <path d="M22 -8C50 -4 56 -30 ${44 + cauda} -46" fill="none" ${L(16)}/><path d="M22 -8C50 -4 56 -30 ${44 + cauda} -46" fill="none" stroke="#f3eee6" stroke-width="7" stroke-linecap="round"/>
  <path d="M-26 0C-34 -26 -18 -50 0 -50S34 -26 26 0Z" fill="#fffaf0" ${L()}/><path d="M-10 0V-16M10 0V-16" ${L(4)}/><path d="M-20 -46Q0 -34 20 -46" fill="none" stroke="#e8347e" stroke-width="7"/><circle cy="-38" r="5" fill="#ffd35c" ${L(3)}/><g transform="translate(0 -72)">${cabeca(olhos)}</g></g>`;
const colo = (olhos) => `<path d="M-26 14C-34 50 -20 84 4 84S36 54 28 14Z" fill="#fffaf0" ${L()}/><path d="M-22 70l-10 14M14 80l4 14" ${L(14)}/><path d="M-22 70l-10 14M14 80l4 14" stroke="#fffaf0" stroke-width="6" stroke-linecap="round"/><path d="M-22 26Q0 38 24 26" fill="none" stroke="#e8347e" stroke-width="7"/>${cabeca(olhos)}`;
module.exports = { cabeca, sentado, colo, coracao };
