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

### Desfazer/refazer
- `Ctrl+Z` / `Ctrl+Shift+Z` (ou `Ctrl+Y`) e botões ↶ ↷ no projeto inteiro (camadas, keyframes, pincéis, ossos…). Alterações seguidas são agrupadas (ex.: um arrasto = um passo). Limite de 100 passos / ~90 MB.

### Editor de GIF / quadros (botão **🎞 Editor de GIF**)
- Abre GIF (decodificador próprio, com disposal/transparência/interlace e limites de tamanho), PNG, JPG ou WebP; descompacta todos os quadros.
- Ferramentas: pincel (opcional pixel-art), borracha, varinha/balde (tolerância, área ligada ou global), conta-gotas, seleção retangular e laço (apagar dentro/fora, copiar/colar, cortar a tela), escala. Opção **aplicar em todos os quadros**.
- Quadros: duplicar, excluir, em branco, mover, inverter, atraso por quadro, "1 a cada N".
- Estudo: casca de cebola, diferença com o quadro anterior, zoom, velocidade, paleta e leitura de pixel.
- Undo/redo próprio (pixels e operações de quadros). Exporta GIF (com transparência), MP4 e PNG.
- **Enviar ao Animador**: quadro, seleção ou todos os quadros (camadas + animação) para aplicar ossos, física e eventos.
- **Ossos nos quadros** (ferramenta 🦴, tecla K): desenhe um esqueleto sobre o quadro (modo *Criar*; comece na ponta de um osso para criar um filho) e, no modo *Posar*, ajuste a pose em quadros-chave (marcados com 🦴); entre eles a pose é interpolada no tempo. Casca de cebola também mostra os ossos do quadro anterior. **🦴 Ossos + carne → animação** envia ao Animador a imagem de referência como carne (malha) já vinculada aos ossos, com a animação das poses em loop. Tudo com undo/redo.
  Marcando **Textura por quadro**, cada quadro (até 40) vira sua própria malha, ligada aos ossos na pose desse quadro; a animação alterna as texturas no tempo do GIF e move os ossos, então o desenho muda de quadro a quadro e ainda segue o esqueleto.

### Segurança e desempenho
- CSP restritiva (`default-src 'none'`, sem rede, sem scripts externos); nenhum `eval`/`innerHTML`.
- Todo JSON importado/embutido passa por `sanitize()` (whitelist de campos, limites numéricos, tamanho exato dos mapas/pesos, limite de nós, imagens só `data:image` raster, sem SVG).
- Renderização em canvas com buffers tipados, matrizes calculadas uma vez por quadro e redesenho só quando algo muda.

### Pintura de pesos (aba Montagem → Carne)
Com a carne vinculada, escolha o osso e pinte: **Somar**, **Subtrair**, **Definir valor** (peso exato) ou **Suavizar** (mistura com vizinhos; bom para cotovelos/joelhos). Cada ponto aceita até 4 ossos e os pesos sempre somam 1. Visualização do osso selecionado (mapa de calor) ou do osso dominante (cores). **Limpar/normalizar pesos** remove influências < 3 %; **Revincular** refaz o cálculo automático. Tudo com undo/redo.
**Espelhar pesos:** copia os pesos de um lado para o outro em torno do centro da malha (ajustável por *Eixo*). Cada osso é trocado pelo osso espelhado, encontrado pela posição (ex.: braço E ↔ braço D); ossos centrais mapeiam para si mesmos. Use na pose base.

**Espelhar ossos:** botão *Espelhar osso* (aba Montagem e ferramenta 🦴 do Editor de GIF) cria uma cópia espelhada do osso selecionado e de todos os filhos em torno do centro do palco/quadro. Nomes terminados em D/E são trocados (senão recebem “(esp.)”). No Editor de GIF as poses dos quadros-chave também são espelhadas; no Animador as keyframes de todas as animações também são copiadas e espelhadas para os ossos novos.

**Espelhar ossos também copia as peças rígidas** presas aos ossos copiados (refletidas no eixo do osso, com suas keyframes). Carnes com malha/física não são copiadas.

### Grade de pixel-art (Editor de GIF)
Em qualquer ferramenta, marque **Mostrar grade** e ajuste **Pixels por célula** (1–64). Com **Pincel alinhado à grade** o pincel e a borracha pintam células inteiras (Tamanho ÷ célula = nº de células). **Pixelizar** converte o quadro (ou todos, com “Aplicar em TODOS”) em blocos do tamanho da célula, usando a cor média de cada bloco. Tudo com undo.

### Paleta limitada (Editor de GIF)
**Reduzir cores** (2–256) usa uma única paleta para todos os quadros afetados (respeita “Aplicar em TODOS”), evitando cintilação; o **pontilhado** ordenado dá textura de pixel-art. Em **Exportar GIF com** você limita a paleta na saída (256…4 cores) para arquivos menores. Tudo com undo.

### Movimento e cenário automáticos (Editor de GIF)
Seção **Movimento e cenário**: **Analisar movimento** compara todos os quadros; pixels que quase não mudam (mediana no tempo) viram **cenário**, o resto é **movimento** (máscara por quadro com limpeza de ruído e borda expansível). Ajustes: tolerância de cor, expandir borda, limiar de “parado”.
- **Ver:** máscara de movimento (com caixa), só cenário ou só movimento. Barras vermelhas nos quadros mostram a quantidade de movimento.
- **✨ Automático:** analisa e já **separa em duas camadas** (Cenário e Movimento). Em **Editar camada** você escolhe em qual pintar/apagar/usar varinha; **Mostrar cenário/movimento** liga e desliga cada uma; **Mesclar camadas** volta ao normal. Exportar GIF/MP4/PNG e enviar quadro já combinam as duas.
- **Sequência:** mostra trechos parados ■ e em movimento ▶; **Remover quadros parados** (soma o tempo ao anterior), **Cortar pontas paradas** e **Cortar ao ciclo** (detecta quando o movimento volta ao início).
- **🦴 Criar ossos e poses (do movimento):** cria uma cadeia de 2–10 ossos ao longo do eixo principal do objeto em movimento no quadro atual e gera a pose de todos os quadros automaticamente.
- **Enviar cenário + movimento → Animador:** cenário como imagem de fundo e os quadros de movimento recortados à área ativa, com a animação em loop.

### Vários objetos (Editor de GIF)
**👥 Rastrear objetos** separa o movimento em objetos (componentes conectados, juntando partes a até *N px*, ignorando áreas pequenas) e os segue de quadro a quadro (até 12). Cada objeto ganha cor, caixa e número.
- **Objeto ativo:** *Isolar* mostra só ele; *Travar edição* restringe pincel, borracha, varinha etc. aos pixels dele.
- **🦴 Ossos do objeto ativo / de todos:** uma cadeia de ossos por objeto, com a pose de cada quadro.
- **Enviar objetos → Animador:** cenário de fundo, uma sequência de camadas recortadas para cada objeto (aparecendo só nos quadros em que ele existe) e os ossos de cada objeto animados.
**Separar por cor quando se cruzam** (ligado por padrão): cada objeto guarda sua cor média; quando duas formas se tocam/cruzam e viram um bloco só, cada pixel vai para o objeto de cor mais parecida, mantendo as identidades. **Agrupar por cor objetos já juntos** (opcional): para blocos que já aparecem unidos, informe quantos objetos há (2–6) e o rastreio os separa por agrupamento de cores (k-means, ignorando cores raras) no primeiro quadro em que aparecem. Atenção: um único objeto com várias cores bem diferentes seria dividido — use só quando souber que são objetos distintos. Limitações: os objetos precisam ter cores diferentes; trechos onde objetos ficam parados/passam muito tempo no mesmo lugar podem ser tratados como cenário pela mediana.
