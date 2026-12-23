# teste1

## Animador Interativo (`animador/index.html`)

Editor 2D de animação + eventos interativos, em um único arquivo HTML (sem dependências, funciona offline).
Abra o arquivo no navegador.

- **Camadas**: retângulo, elipse, texto (`{{variavel}}`) e imagem (PNG/JPG/WebP/GIF), com pivô e hierarquia pai/filho ("ossos").
- **Timeline**: animações com keyframes (x, y, rotação, escala, opacidade), easing, loop; gravação automática ao arrastar no palco (Alt+arrastar gira).
- **Eventos**: ao iniciar, clique, mouse entra/sai, tecla, timer, fim de animação → tocar/parar anim, mostrar/ocultar, variáveis (com condição), bip.
- **Preview** dentro do editor e **Exportar HTML jogável** (arquivo único com o runtime embutido).
- Projeto salvo como `.json` (e autosave no navegador).

### Segurança e desempenho
- CSP restritiva (`default-src 'none'`, sem rede, sem scripts externos); nenhum `eval`/`innerHTML`.
- Todo JSON importado/embutido passa por `sanitize()` (whitelist de campos, limites numéricos, imagens só `data:image` raster, sem SVG).
- Renderização em canvas com buffers tipados, matrizes calculadas uma vez por quadro e redesenho só quando algo muda.
