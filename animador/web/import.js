// Seletor de fotos e de projetos da versão web. Nada é enviado para a internet: as imagens
// são lidas, giradas conforme a foto (EXIF), reduzidas e convertidas em PNG
// dentro do próprio navegador.
(() => {
  'use strict';
  const MAX_SIDE = 2048;
  const MAX_BYTES = 60 * 1024 * 1024;
  const MAX_FILES = 20;
  const MAX_PROJECT = 256 * 1024 * 1024;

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

  window.animadorPick = (callback) => ask('Escolher imagens ou GIF', 'image/png,image/jpeg,image/webp,image/gif', true, // o iPhone converte HEIC em JPEG
    async (all, show) => {
      const files = all.slice(0, MAX_FILES), out = [];
      for (let i = 0; i < files.length; i++) { // uma por vez: menos memória
        show(`Lendo ${i + 1} de ${files.length}...`);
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
