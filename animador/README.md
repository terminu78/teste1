# Animador de Peças (Godot 4, iOS + Android)

Animação por peças estilo Flash, offline. Projeto Godot independente (esta pasta).

    godot --headless --path . --import
    godot --headless --path . --script res://tests/run_tests.gd   # testes de lógica
    godot --headless --path . --script res://tests/ui_smoke.gd    # toques simulados na interface
    godot --headless --path . --script res://tests/anim_tests.gd  # animações prontas em todas as personagens
    godot --headless --path . --script res://tests/physics_tests.gd   # física e camadas
    godot --headless --path . --script res://tests/layer_tests.gd     # parafusos, cola, 3 camadas e gravação ao vivo
    godot --headless --path . --script res://tests/play_tests.gd      # modo de jogo, cenas, cenário
    godot --headless --path . --script res://tests/build_tests.gd     # modo construção, colisão, fundo próprio
    xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/export_tests.gd   # exportação (precisa de tela)
    node tests/video_test.js /caminho/do/ffmpeg   # codificador de GIF
    # abrir project.godot no Godot e F5 para o editor

Editor: toque numa peça para selecionar, arraste para mover (grava chave). O botão Tutorial,
com a Nica, a mascote, ensina o básico num projeto à parte e abre sozinho na primeira vez.
Tem também seis aulas de animação: twerk, espacate, pulo, soco, queda e arremesso.

Painel lateral: abas Peças (adicionar, nomear, camada, a quem está presa, física, opacidade, ordem,
duplicar, excluir), Base, Camadas (ordem, ver, travar, em que ela bate, parafusos e cola), Física e Malha.
Formato: tamanho da folha (horizontal, vertical, quadrado ou livre), FPS e total de frames.
Física: selecione a peça, escolha presa ou solta, ligue a física e aperte Play.
"Gravar física em chaves" transforma o resultado em animação, do frame atual ao fim.

Camadas: cada uma escolhe em que bate (nada, só ela mesma ou um grupo). Dá para trabalhar só numa camada,
mandar uma peça com as presas a ela, duplicar uma perna inteira e "Separar personagem em 3 camadas"
(um lado na frente, corpo no meio, o outro atrás), para algo caber entre as pernas.
Parafusos e cola: ancoragens que só aparecem no editor. O parafuso simples une peças de uma camada e
deixa girar; o que fura atravessa todas ou quantas você escolher; a cola faz duas peças virarem uma.
Ao vivo: a animação toca com a física, você puxa as peças com o dedo ou o mouse e tudo vira chaves.
"Marionete" conduz pelo quadril ou tronco; "Boneco de pano" solta o corpo inteiro.

Jogar (tecla J): controle a personagem. Setas ou A/D andam, Espaço pula, S agacha, J ou Enter bate, 1 a 9
fazem danças e movimentos, Tab ou um toque troca de personagem; no celular há botões na tela, com vários
dedos. A animação da linha do tempo e as guardadas viram movimentos. "Gravar cena" (R) transforma o jogo em
chaves, até 60 s; gravando de novo com outra personagem, as que já têm animação tocam junto.
Cenário: deserto, cidade, floresta ou praia, e um controle de pixelização, de muito pixelada a lisa.
Os dois são salvos no projeto e entram na exportação (em Fundo dá para tirar o cenário).
Fundo próprio: Cenário → Enviar imagem de fundo (ou Importar → Imagem de fundo). PNG, JPG ou WebP; preenche a
folha sem deformar (o que sobra é cortado) e é reduzida para no máximo 2048 px.

Zoom no jogo: roda do mouse, + e -, botões ou dois dedos; 0 ou Ver tudo volta. A câmera segue quem é controlada.
É só a vista: a cena gravada e a exportação saem com a folha inteira.

### Modo construção (Construir ou tecla B)
Bloco, Rampa, Degraus, Risco e Linha reta: arraste na folha. Mover escolhe, arrasta e muda o tamanho; Pintar e
Apagar funcionam passando por cima. **Visível** e **Colisão** são separados: parede invisível que segura, ou
enfeite que não segura. Com um bloco escolhido, os botões mudam só ele; sem nenhum, valem para os próximos.
Invisíveis aparecem tracejados só aqui. A colisão vale no modo de jogo e nas peças com física ligada.
A personagem sobe andando degraus de até 1/5 da altura dela; acima disso, precisa pular. Até 200 blocos.
Teclas: 1 a 8 ferramentas, setas movem, Delete exclui, J joga, Esc sai.

Modelos: abre os personagens prontos; os marcados "(peças)" vêm articulados.
Aba Malha: Deformar puxa a imagem (grava chave no frame), Amolecer e Endurecer pintam
a dureza. Laranja balança no Play, azul não deforma.

Aba Base: a silhueta guia da personagem. Vem de uma imagem, das peças da cena ou de uma pronta, e a
forma e as juntas são editáveis. A partir dela o app importa e monta uma folha de peças, encaixa as
peças da cena ou cria 11 peças novas, já ligadas. A base nunca aparece na exportação.

Animar personagem (aba Peças): aplica andar, agachar, passinho, twerk, pulo, espacate, soco, queda ou arremesso em qualquer
personagem ligada, com qualquer quantidade de peças, a partir do frame atual. O app identifica se ela
está de frente, de costas ou de lado (e para onde olha) e mostra as animações feitas para essa vista;
a opção Vista corrige.

Exportar: GIF, MP4 (os dois só na versão web), PNGs em .zip, folha de sprites ou o frame atual, com fundo transparente ou cor.
Inclui a física ligada e o balanço das partes moles.

Arquivo: baixa ou abre o projeto inteiro (.animador). Atalhos de teclado e mouse: botão Atalhos.

Detalhes e roadmap: `docs/ARQUITETURA.md`.

## GIF e vídeo: abrir, separar e editar

Importar aceita GIF, MP4, WebM e MOV, além de imagens. No vídeo você escolhe o começo, a duração (até 60 s) e os quadros por segundo (até 300 quadros).

- **Preparar para edição (automático)**: separa personagem e cenário, corta a personagem em peças ligadas e cria as chaves de cada quadro. No fim mostra a semelhança com o original.
- **Ajuste manual**: *Conferir as juntas e refazer*; *Corrigir o recorte do cenário* (toques de "é personagem" / "é cenário"); ou pare num quadro, acerte a peça e use *Seguir de novo daqui* (aba Peças). *Comparar com o original* põe o original transparente por cima.
- **Passo a passo**: *Separar personagem e cenário* (U), *Dividir em partes do corpo*, *Distorcer a imagem* com pinos (D).
- **Guardar como modelo** (aba Peças): a personagem, uma parte só ou o cenário vão para Modelos > Meus. *Tirar de um GIF ou vídeo*, na tela Modelos, faz tudo de uma vez a partir de um arquivo exportado.
- **Só esta peça**: copia, recorta e inverte sem as peças presas a ela. Ctrl+V cola onde está o mouse.

O automático acerta mais com o corpo aberto e as cores do cenário diferentes das da personagem. Braço que passa na frente ou atrás do corpo e giro do corpo costumam pedir correção.

## Vista, copiar e inverter
- **Mover a vista**: arraste com o botão esquerdo (ou um dedo) no vazio, ou com o botão direito ou do meio em qualquer
  lugar. **Mão** (tecla H) faz o botão esquerdo mover a vista mesmo em cima das peças. No jogo, com zoom, arrastar olha
  em volta e a câmera volta a seguir quando a personagem anda.
- **Ctrl+C, Ctrl+X, Ctrl+V**: a peça escolhida com as presas a ela, ou as chaves, se houver chaves escolhidas na linha do
  tempo. Na construção valem para o bloco. **Ctrl+Z / Ctrl+Y** desfazem e refazem.
- **Inverter lado** (tecla I) e **Ponta-cabeça** (Shift+I): espelham imagens, malhas e chaves, sem escala negativa.

## Versão web (teste no iPhone)
`GODOT=/caminho/do/godot tools/export_web.sh` gera o site em `<repo>/docs`, a única
pasta publicada pelo GitHub Pages. Tudo roda no navegador: a página não envia dados
(política CSP só permite o próprio site). Os projetos ficam no armazenamento do Safari.

## Programa para Windows
`tools/export_windows.sh` gera `build/AnimadorDePecas-Windows.zip` (Windows 10/11 de 64 bits; o cabeçalho do script diz o
que é preciso). O GIF e o MP4 são feitos pelo `animador_video.exe` (`pc/video.c`), que precisa ficar ao lado do programa:
o GIF é idêntico ao da web e o MP4 usa o OpenH264. Para testar os dois no Linux, compile `pc/video.c` e rode
`tests/export_tests.gd` com `ANIMADOR_VIDEO=/caminho/do/binário`. O projeto do programa é separado do que está no
navegador: use Arquivo para levar de um para o outro. Fechar com mudanças não salvas pergunta antes.
