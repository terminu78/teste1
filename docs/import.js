// Seletor de fotos e de projetos da versão web. Nada é enviado para a internet: as imagens
// são lidas, giradas conforme a foto (EXIF), reduzidas e convertidas em PNG
// dentro do próprio navegador.
(() => {
  'use strict';
  const MAX_SIDE = 2048;
  const MAX_BYTES = 60 * 1024 * 1024;
  const MAX_FILES = 20;
  const MAX_PROJECT = 256 * 1024 * 1024;

  const isVideo = (name, type) => /\.(mp4|webm|m4v|mov)$/i.test(name) || /^video\//.test(type || '');
  let videos = []; // só o da última escolha: guardar o arquivo não gasta memória

  // Entrega os quadros um por um: callback(buffer RGBA, largura, altura, i, total, tem mais),
  // e espera animadorNext(true) para buscar o seguinte. callback(null) = não abriu.
  let next = null;
  window.animadorNext = (go) => { const f = next; next = null; if (f) f(go); };
  window.animadorFrames = async (id, start, seconds, fps, maxFrames, maxPoints, callback) => {
    const file = videos[id];
    if (!file) return callback(null);
    const v = document.createElement('video');
    const url = URL.createObjectURL(file);
    const c = document.createElement('canvas');
    const wait = (event, act) => new Promise((ok, no) => {
      const t = setTimeout(() => no(new Error('tempo')), 15000);
      v.addEventListener(event, () => { clearTimeout(t); ok(); }, { once: true });
      v.addEventListener('error', () => { clearTimeout(t); no(new Error('vídeo')); }, { once: true });
      act();
    });
    let ready;
    const shown = () => new Promise((ok) => {
      setTimeout(ok, 400);
      if (v.requestVideoFrameCallback) v.requestVideoFrameCallback(() => ok());
    });
    try {
      v.muted = v.playsInline = true;
      v.preload = 'auto';
      await wait('loadeddata', () => { v.src = url; v.load(); });
      if (!isFinite(v.duration)) { // WebM gravado pelo navegador: a duração só aparece indo ao fim
        await wait('seeked', () => { v.currentTime = 1e7; });
      }
      const length = isFinite(v.duration) ? v.duration : v.currentTime;
      const from = start < length ? start : 0;
      const span = Math.min(seconds, length - from);
      const n = Math.max(1, Math.min(maxFrames, Math.ceil(span * fps - 1e-3)));
      const more = length - from > span + 0.5 || Math.ceil(span * fps - 1e-3) > n;
      const k = Math.min(1, Math.sqrt(maxPoints / (v.videoWidth * v.videoHeight * n)), 4096 / Math.max(v.videoWidth, v.videoHeight));
      c.width = Math.max(1, Math.floor(v.videoWidth * k));
      c.height = Math.max(1, Math.floor(v.videoHeight * k));
      const g = c.getContext('2d', { willReadFrequently: true });
      g.imageSmoothingQuality = 'high';
      for (let i = 0; i < n; i++) {
        const t = Math.min(from + i / fps + 0.002, Math.max(0, length - 0.001));
        await wait('seeked', () => { ready = shown(); v.currentTime = t; });
        await ready; // 'seeked' chega antes de o quadro novo poder ser copiado
        g.clearRect(0, 0, c.width, c.height);
        g.drawImage(v, 0, 0, c.width, c.height);
        const go = new Promise((ok) => { next = ok; });
        callback(g.getImageData(0, 0, c.width, c.height).data.buffer, c.width, c.height, i, n, more);
        if (!await go) break;
      }
    } catch (e) {
      callback(null);
    } finally {
      v.removeAttribute('src');
      v.load();
      URL.revokeObjectURL(url);
      c.width = c.height = 0;
    }
  };

  async function toPng(file) {
    if (file.size > MAX_BYTES) return null;
    if (/\.gif$/i.test(file.name) || file.type === 'image/gif') // animado: o app lê os quadros
      return file.arrayBuffer().catch(() => null);
    const url = URL.createObjectURL(file);
    try {
      const img = new Image();
      img.src = url;
      await img.decode();
      const k = Math.min(1, MAX_SIDE / Math.max(img.naturalWidth, img.naturalHeight));
      const c = document.createElement('canvas');
      c.width = Math.max(1, Math.round(img.naturalWidth * k));
      c.height = Math.max(1, Math.round(img.naturalHeight * k));
      c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
      const blob = await new Promise((ok) => c.toBlob(ok, 'image/png'));
      c.width = c.height = 0; // libera memória no Safari
      return blob ? await blob.arrayBuffer() : null;
    } catch (e) {
      return null;
    } finally {
      URL.revokeObjectURL(url);
    }
  }

  // O Safari só abre arquivos num toque direto em um elemento da página, e o
  // botão do Godot é desenhado no canvas; por isso esta caixa.
  function ask(label, accept, multiple, onFiles) {
    if (document.getElementById('pick')) return;
    const box = document.createElement('div');
    box.id = 'pick';
    box.style.cssText = 'position:fixed;inset:0;z-index:10;display:flex;flex-direction:column;gap:16px;' +
      'align-items:center;justify-content:center;background:rgba(0,0,0,.75);font:600 18px -apple-system,sans-serif';
    const style = 'min-width:220px;min-height:52px;border:0;border-radius:12px;font:inherit;color:#fff;' +
      'display:flex;align-items:center;justify-content:center;touch-action:manipulation;cursor:pointer;';
    const input = document.createElement('input');
    input.type = 'file';
    input.multiple = multiple;
    input.accept = accept;
    input.id = 'pick-input';
    input.style.cssText = 'position:absolute;opacity:0;width:1px;height:1px';
    const choose = document.createElement('label');
    choose.htmlFor = input.id;
    choose.textContent = label;
    choose.style.cssText = style + 'background:#3b6cf6';
    const cancel = document.createElement('button');
    cancel.textContent = 'Cancelar';
    cancel.style.cssText = style + 'background:#444';
    cancel.onclick = () => box.remove();
    input.onchange = async () => {
      const files = Array.from(input.files);
      if (!files.length) return;
      input.disabled = true;
      cancel.remove();
      const done = await onFiles(files, (t) => { choose.textContent = t; });
      box.remove();
      done();
    };
    box.append(input, choose, cancel);
    document.body.append(box);
  }

  window.animadorPick = (callback) => ask('Escolher imagens, GIF ou vídeo', 'image/png,image/jpeg,image/webp,image/gif,video/mp4,video/webm,video/quicktime', true, // o iPhone converte HEIC em JPEG
    async (all, show) => {
      const files = all.slice(0, MAX_FILES), out = [];
      videos = files.filter((f) => isVideo(f.name, f.type)).slice(0, 1);
      for (let i = 0; i < files.length; i++) { // uma por vez: menos memória
        show(`Lendo ${i + 1} de ${files.length}...`);
        if (isVideo(files[i].name, files[i].type)) { // um vídeo por vez; o app pergunta o trecho
          if (files[i] === videos[0]) out.push(files[i].name, 0);
          continue;
        }
        out.push(files[i].name, await toPng(files[i]));
      }
      return () => callback(...out);
    });

  // Projeto (.animador). Sem filtro de tipo: o iPhone esconderia o arquivo.
  window.animadorOpen = (callback) => ask('Escolher projeto (.animador)', '', false, async ([file], show) => {
    show('Lendo...');
    const data = file.size <= MAX_PROJECT ? await file.arrayBuffer().catch(() => null) : null;
    return () => callback(data);
  });
})();
