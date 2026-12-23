# teste1

## Animador Interativo (`animador/index.html`)

Editor 2D de animação + eventos interativos, em um único arquivo HTML (sem dependências, funciona offline).
Abra o arquivo no navegador.

- **Camadas**: retângulo, elipse, texto (`{{variavel}}`) e imagem (PNG/JPG/WebP/GIF), com pivô e hierarquia pai/filho ("ossos").
- **Timeline**: animações com keyframes (x, y, rotação, escala, opacidade), easing, loop; gravação automática ao arrastar no palco (Alt+arrastar gira).
- **Eventos**: ao iniciar, clique, mouse entra/sai, tecla, timer, fim de animação → tocar/parar anim, mostrar/ocultar, variáveis (com condição), bip.
- **Preview** dentro do editor e **Exportar HTML jogável** (arquivo único com o runtime embutido).
- Projeto salvo como `.json` (e autosave no navegador).

### Física, distorção e pincéis (aba **Física**)
- **Malha física** em camadas de imagem/retângulo/elipse (4×4 até 40×40 nós, máx. 5000 nós no projeto): soft-body (Verlet) com reguladores de gravidade, amortecimento, rigidez, ancoragem, quique, atrito, vento, massa, raio de colisão e campo.
- **Distorção**: onda, inchar/afundar, torção, inclinação e pincel **Empurrar** (deformação manual persistente).
- **Pincéis** (raio, intensidade e suavidade ajustáveis, com mapa visual): Fixar, Maciez, Massa, **Camada de colisão 1/2/3**, **Atração**, **Repulsão**, **Perfuração** (região por onde outras partes entram; também recorta a imagem), Peso do osso e Borracha.
- **Mundo**: piso, paredes, matriz de colisão entre camadas (1↔1, 1↔2…), e mouse atraindo/repelindo no preview.

### Montagem de personagem (aba **Montagem**): esqueleto + carne
- Ossos são camadas (`kind: bone`): hierarquia, keyframes e eventos funcionam como em qualquer camada. Botão **Humanoide** cria um esqueleto completo.
- **Peças rígidas** se encaixam em ossos mantendo a posição; **carne** (malha física) é vinculada aos ossos com pesos automáticos e pincel de pesos; "Carne segue osso" controla o balanço.

### Exportar (aba **Exportar**)
- **GIF** (encoder próprio, paleta por quadro) e **MP4/H.264** (WebCodecs + muxer próprio; Chrome/Edge). Simulação em passo fixo, portanto determinística.

### Segurança e desempenho
- CSP restritiva (`default-src 'none'`, sem rede, sem scripts externos); nenhum `eval`/`innerHTML`.
- Todo JSON importado/embutido passa por `sanitize()` (whitelist de campos, limites numéricos, tamanho exato dos mapas/pesos, limite de nós, imagens só `data:image` raster, sem SVG).
- Renderização em canvas com buffers tipados, matrizes calculadas uma vez por quadro e redesenho só quando algo muda.
