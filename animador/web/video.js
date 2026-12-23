// GIF e MP4 da versão web. Tudo é gerado dentro do navegador; nada é enviado.
// O Godot manda os frames prontos (RGBA) e este arquivo só codifica.
(() => {
  'use strict';
  const MAX_BYTES = 256 * 1024 * 1024;

  // ---------- GIF ----------
  // Paleta de até 255 cores por frame (corte mediano em blocos de 5 bits por
  // canal), sem pontilhado: melhor para desenho de cor chapada.
  class Gif {
    constructor(w, h, fps, count, transparent) {
      Object.assign(this, { w, h, transparent, parts: [], size: 0, prev: null, n: 0, map: new Uint16Array(4096 * 256) });
      // O GIF conta o tempo em centésimos, e os navegadores ignoram menos de 2:
      // acima de 50 FPS alguns frames são pulados para manter a velocidade.
      this.show = new Map();
      let last = -2, lastI = -1;
      for (let i = 0; i < count; i++) {
        const t = Math.round(i * 100 / fps);
        if (t - last < 2) continue;
        if (lastI >= 0) this.show.set(lastI, t - last);
        last = t; lastI = i;
      }
      this.show.set(lastI, Math.max(2, Math.round(count * 100 / fps) - last));
      this.put([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, w & 255, w >> 8, h & 255, h >> 8, 0x70, 0, 0]);
      this.put([0x21, 0xff, 11, ...[...'NETSCAPE2.0'].map((c) => c.charCodeAt(0)), 3, 1, 0, 0, 0]); // repete sempre
    }

    put(a) {
      const b = a instanceof Uint8Array ? a : Uint8Array.from(a);
      this.parts.push(b);
      this.size += b.length;
      if (this.size > MAX_BYTES) throw new Error('Arquivo grande demais: escolha um tamanho menor');
    }

    add(px) {
      const i = this.n++;
      if (!this.show.has(i)) return;
      const { w, h } = this;
      const cur = new Uint32Array(px.buffer, px.byteOffset, w * h);
      const prev = this.prev;
      const opaque = !this.transparent;
      // só grava a área que interessa: o que mudou, ou o que não é transparente
      let x0 = w, y0 = h, x1 = -1, y1 = -1;
      const use = (p) => opaque ? !prev || cur[p] !== prev[p] : px[p * 4 + 3] >= 128;
      for (let y = 0, p = 0; y < h; y++) {
        for (let x = 0; x < w; x++, p++) {
          if (!use(p)) continue;
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          y1 = y;
        }
      }
      if (x1 < 0) x0 = y0 = x1 = y1 = 0;
      const cw = x1 - x0 + 1, ch = y1 - y0 + 1;

      const cnt = new Uint32Array(32768), sr = new Float64Array(32768), sg = new Float64Array(32768), sb = new Float64Array(32768);
      const bins = [];
      const keys = new Int32Array(cw * ch).fill(-1);
      for (let y = y0, k = 0; y <= y1; y++) {
        for (let x = x0, p = y * w + x0; x <= x1; x++, p++, k++) {
          if (!use(p)) continue;
          const o = p * 4, r = px[o], g = px[o + 1], b = px[o + 2];
          const key = (r >> 3) << 10 | (g >> 3) << 5 | b >> 3;
          if (!cnt[key]++) bins.push(key);
          sr[key] += r; sg[key] += g; sb[key] += b;
          keys[k] = key;
        }
      }
      const { pal, index } = Gif.quantize(bins, cnt, sr, sg, sb);
      const idx = new Uint8Array(cw * ch);
      for (let k = 0; k < idx.length; k++) idx[k] = keys[k] < 0 ? 255 : index[keys[k]];

      const delay = this.show.get(i);
      this.put([0x21, 0xf9, 4, (opaque ? 1 : 2) << 2 | 1, delay & 255, delay >> 8, 255, 0]);
      this.put([0x2c, x0 & 255, x0 >> 8, y0 & 255, y0 >> 8, cw & 255, cw >> 8, ch & 255, ch >> 8, 0x87]);
      this.put(pal);
      this.put(this.lzw(idx));
      if (opaque) this.prev = cur;
    }

    static quantize(bins, cnt, sr, sg, sb) {
      const pal = new Uint8Array(768), index = new Uint8Array(32768);
      const box = (list) => {
        let n = 0, lo = [32, 32, 32], hi = [-1, -1, -1];
        for (const k of list) {
          n += cnt[k];
          for (let a = 0; a < 3; a++) {
            const v = k >> (10 - 5 * a) & 31;
            if (v < lo[a]) lo[a] = v;
            if (v > hi[a]) hi[a] = v;
          }
        }
        const d = lo.map((v, a) => hi[a] - v);
        const axis = d[0] > d[1] ? (d[0] > d[2] ? 0 : 2) : (d[1] >= d[2] ? 1 : 2);
        return { list, n, axis, score: d[axis] * Math.sqrt(n) };
      };
      const boxes = bins.length ? [box(bins)] : [];
      while (boxes.length < 255) {
        let best = -1;
        for (let i = 0; i < boxes.length; i++) if (boxes[i].score > 0 && (best < 0 || boxes[i].score > boxes[best].score)) best = i;
        if (best < 0) break;
        const { list, n, axis } = boxes[best], s = 10 - 5 * axis;
        list.sort((a, b) => (a >> s & 31) - (b >> s & 31));
        let acc = 0, cut = 0;
        while (cut < list.length - 1 && (acc += cnt[list[cut]]) < n / 2) cut++;
        cut = Math.min(cut + 1, list.length - 1);
        boxes[best] = box(list.slice(0, cut));
        boxes.push(box(list.slice(cut)));
      }
      boxes.forEach((b, i) => {
        let r = 0, g = 0, bl = 0;
        for (const k of b.list) { r += sr[k]; g += sg[k]; bl += sb[k]; index[k] = i; }
        pal[i * 3] = Math.round(r / b.n); pal[i * 3 + 1] = Math.round(g / b.n); pal[i * 3 + 2] = Math.round(bl / b.n);
      });
      return { pal, index };
    }

    lzw(idx) {
      const map = this.map.fill(0); // (prefixo << 8 | cor) -> código
      let out = new Uint8Array(1024 + (idx.length >> 1)), n = 0, acc = 0, bits = 0, size = 9, next = 258;
      const emit = (code) => {
        acc |= code << bits; bits += size;
        while (bits >= 8) {
          if (n === out.length) { const t = new Uint8Array(n * 2); t.set(out); out = t; }
          out[n++] = acc & 255; acc >>>= 8; bits -= 8;
        }
      };
      emit(256);
      let cur = idx[0];
      for (let i = 1; i < idx.length; i++) {
        const key = cur << 8 | idx[i];
        if (map[key]) { cur = map[key]; continue; }
        emit(cur);
        if (next < 4096) {
          if (next === 1 << size) size++;
          map[key] = next++;
        } else {
          emit(256); map.fill(0); size = 9; next = 258;
        }
        cur = idx[i];
      }
      emit(cur);
      if (next === 1 << size && size < 12) size++;
      emit(257);
      if (bits) { size = 8 - bits; emit(0); }
      const blocks = new Uint8Array(1 + n + Math.ceil(n / 255) + 1);
      let o = 0;
      blocks[o++] = 8;
      for (let i = 0; i < n; i += 255) {
        const len = Math.min(255, n - i);
        blocks[o++] = len;
        blocks.set(out.subarray(i, i + len), o);
        o += len;
      }
      return blocks.subarray(0, o + 1);
    }

    pending() { return 0; }
    async finish() { this.put([0x3b]); return new Blob(this.parts, { type: 'image/gif' }); }
    close() { this.parts = []; }
  }

  // ---------- MP4 (H.264 pelo codificador do próprio navegador) ----------
  const u32 = (v) => [v >>> 24 & 255, v >>> 16 & 255, v >>> 8 & 255, v & 255];
  const u16 = (v) => [v >> 8 & 255, v & 255];
  const zeros = (n) => new Array(n).fill(0);
  const cat = (list) => {
    const out = new Uint8Array(list.reduce((s, a) => s + a.length, 0));
    let o = 0;
    for (const a of list) { out.set(a, o); o += a.length; }
    return out;
  };
  const box = (type, ...parts) => {
    const body = cat(parts);
    return cat([u32(body.length + 8), [...type].map((c) => c.charCodeAt(0)), body]);
  };
  const MATRIX = [...u32(0x10000), ...zeros(12), ...u32(0x10000), ...zeros(12), ...u32(0x40000000)];

  /** samples = [{data, key, index}] em ordem de decodificação; index = posição do frame. */
  function muxMp4(w, h, fps, samples, avcC, color) {
    const TICK = 512, scale = fps * TICK, n = samples.length, dur = n * TICK;
    const list = (type, items) => box(type, u32(0), u32(items.length), items.flat());
    const c = color || {};
    const prim = { bt709: 1, bt470bg: 5, smpte170m: 6 }[c.primaries] || 1;
    const trc = { bt709: 1, smpte170m: 6, 'iec61966-2-1': 13 }[c.transfer] || 1;
    const mtx = { rgb: 0, bt709: 1, bt470bg: 5, smpte170m: 6 }[c.matrix] ?? 1;
    const avc1 = box('avc1', zeros(6), u16(1), zeros(16), u16(w), u16(h), u32(0x480000), u32(0x480000), u32(0), u16(1), zeros(32), u16(24), u16(0xffff),
      box('avcC', avcC), box('colr', [0x6e, 0x63, 0x6c, 0x78], u16(prim), u16(trc), u16(mtx), [c.fullRange ? 128 : 0]));
    const reordered = samples.some((s, i) => s.index !== i);
    const moov = (offset) => box('moov',
      box('mvhd', u32(0), u32(0), u32(0), u32(scale), u32(dur), u32(0x10000), u16(0x100), zeros(10), MATRIX, zeros(24), u32(2)),
      box('trak',
        box('tkhd', u32(3), u32(0), u32(0), u32(1), u32(0), u32(dur), zeros(8), u16(0), u16(0), u16(0), u16(0), MATRIX, u32(w * 65536), u32(h * 65536)),
        box('mdia',
          box('mdhd', u32(0), u32(0), u32(0), u32(scale), u32(dur), u16(0x55c4), u16(0)),
          box('hdlr', u32(0), u32(0), [0x76, 0x69, 0x64, 0x65], zeros(12), [0]),
          box('minf', box('vmhd', u32(1), zeros(8)), box('dinf', box('dref', u32(0), u32(1), box('url ', u32(1)))),
            box('stbl',
              box('stsd', u32(0), u32(1), avc1),
              list('stts', [[...u32(n), ...u32(TICK)]]),
              ...(reordered ? [box('ctts', [1, 0, 0, 0], u32(n), samples.flatMap((s, i) => [...u32(1), ...u32((s.index - i) * TICK)]))] : []),
              list('stss', samples.flatMap((s, i) => (s.key ? [u32(i + 1)] : []))),
              list('stsc', [[...u32(1), ...u32(n), ...u32(1)]]),
              box('stsz', u32(0), u32(0), u32(n), samples.flatMap((s) => u32(s.data.length))),
              list('stco', [u32(offset)]))))));
    const ftyp = box('ftyp', [...'isom'].map((x) => x.charCodeAt(0)), u32(512), [...'isomiso2avc1mp41'].map((x) => x.charCodeAt(0)));
    const total = samples.reduce((s, x) => s + x.data.length, 0);
    const head = ftyp.length + moov(0).length + 8;
    return [ftyp, moov(head), Uint8Array.from([...u32(total + 8), 0x6d, 0x64, 0x61, 0x74]), ...samples.map((s) => s.data)];
  }

  const BT709 = { primaries: 'bt709', transfer: 'bt709', matrix: 'bt709', fullRange: false };

  /** RGBA -> YUV 4:2:0 BT.709 de faixa limitada, o que todo player espera. w e h pares. */
  function rgbToI420(px, w, h) {
    const n = w * h, out = new Uint8Array(n * 3 / 2), cw = w >> 1;
    for (let i = 0, o = 0; i < n; i++, o += 4) out[i] = 16.5 + 0.18259 * px[o] + 0.61423 * px[o + 1] + 0.06201 * px[o + 2];
    for (let y = 0, k = n; y < h; y += 2) {
      for (let x = 0; x < w; x += 2, k++) {
        const a = (y * w + x) * 4, b = a + w * 4;
        const r = px[a] + px[a + 4] + px[b] + px[b + 4], g = px[a + 1] + px[a + 5] + px[b + 1] + px[b + 5], l = px[a + 2] + px[a + 6] + px[b + 2] + px[b + 6];
        out[k] = 128.5 + (-0.10064 * r - 0.33857 * g + 0.43922 * l) / 4;
        out[k + (cw * h >> 1)] = 128.5 + (0.43922 * r - 0.39894 * g - 0.04027 * l) / 4;
      }
    }
    return out;
  }

  class Mp4 {
    constructor(w, h, fps) { Object.assign(this, { w, h, fps, n: 0, size: 0, samples: [], err: null, desc: null }); }

    async open() {
      const no = new Error('Este navegador não gera MP4. Use o Chrome ou o Edge atualizado, ou exporte em GIF');
      if (typeof VideoEncoder === 'undefined') throw no;
      const { w: width, h: height, fps: framerate } = this;
      const bitrate = Math.round(Math.min(40e6, Math.max(2e6, width * height * Math.max(framerate, 12) * 0.2)));
      for (const codec of ['avc1.640028', 'avc1.4d0028', 'avc1.42e028', 'avc1.640033', 'avc1.4d0033', 'avc1.42e033']) {
        const config = { codec, width, height, framerate, bitrate, avc: { format: 'avc' }, latencyMode: 'quality' };
        let ok = false;
        try { ok = (await VideoEncoder.isConfigSupported(config)).supported; } catch (e) { /* tenta o próximo */ }
        if (!ok) continue;
        this.enc = new VideoEncoder({ output: (c, m) => this.chunk(c, m), error: (e) => { this.err = this.err || e; } });
        this.enc.configure(config);
        return;
      }
      throw no;
    }

    chunk(c, meta) {
      const d = meta && meta.decoderConfig;
      if (d && d.description && !this.desc) {
        const b = d.description;
        this.desc = (b instanceof ArrayBuffer ? new Uint8Array(b) : new Uint8Array(b.buffer, b.byteOffset, b.byteLength)).slice();
      }
      const data = new Uint8Array(c.byteLength);
      c.copyTo(data);
      this.size += data.length;
      if (this.size > MAX_BYTES) this.err = this.err || new Error('Arquivo grande demais: escolha um tamanho menor');
      this.samples.push({ data, key: c.type === 'key', index: Math.round(c.timestamp * this.fps / 1e6) });
    }

    add(px) {
      if (this.err) throw this.err;
      const i = this.n++;
      const f = new VideoFrame(rgbToI420(px, this.w, this.h), { format: 'I420', colorSpace: BT709, codedWidth: this.w, codedHeight: this.h, timestamp: Math.round(i * 1e6 / this.fps), duration: Math.round(1e6 / this.fps) });
      this.enc.encode(f, { keyFrame: i % (this.fps * 4) === 0 });
      f.close();
    }

    pending() { return this.enc.encodeQueueSize; }

    async finish() {
      await this.enc.flush();
      if (this.err) throw this.err;
      if (!this.desc || this.samples.length !== this.n) throw new Error('O navegador não completou o vídeo');
      const blob = new Blob(muxMp4(this.w, this.h, this.fps, this.samples, this.desc, BT709), { type: 'video/mp4' });
      this.close();
      return blob;
    }

    close() { this.samples = []; if (this.enc && this.enc.state !== 'closed') this.enc.close(); }
  }

  if (typeof module !== 'undefined') { module.exports = { Gif, muxMp4 }; return; }

  // ---------- ligação com o Godot ----------
  let enc = null, blob = null, error = '';
  const text = (e) => (e && e.message) || 'Falha ao gerar o vídeo';
  const bytes = (b64) => {
    if (Uint8Array.fromBase64) return Uint8Array.fromBase64(b64);
    const s = atob(b64), out = new Uint8Array(s.length);
    for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i);
    return out;
  };
  window.animadorVideo = {
    start(kind, w, h, fps, count, transparent, cb) {
      this.cancel();
      error = ''; blob = null;
      try {
        enc = kind === 'mp4' ? new Mp4(w, h, fps) : new Gif(w, h, fps, count, transparent);
        Promise.resolve(enc.open && enc.open()).then(() => cb(''), (e) => cb(text(e)));
      } catch (e) { cb(text(e)); }
    },
    frame(b64) { try { enc.add(bytes(b64)); } catch (e) { error = error || text(e); } },
    pending: () => (enc ? enc.pending() : 0),
    error: () => error || (enc && enc.err ? text(enc.err) : ''),
    finish(cb) { enc.finish().then((b) => { blob = b; enc = null; cb('', b.size); }, (e) => cb(text(e), 0)); },
    cancel() { if (enc) enc.close(); enc = null; },
    save(name) {
      if (!blob) return;
      const a = document.createElement('a');
      a.href = URL.createObjectURL(blob);
      a.download = name;
      a.click();
      setTimeout(() => URL.revokeObjectURL(a.href), 60000);
    },
  };
})();
