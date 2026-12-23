# Animador de Peças (Godot 4, iOS + Android)

Animação por peças estilo Flash, offline. Projeto Godot independente (esta pasta).

    godot --headless --path . --import
    godot --headless --path . --script res://tests/run_tests.gd   # testes de lógica
    godot --headless --path . --script res://tests/ui_smoke.gd    # toques simulados na interface
    godot --headless --path . --script res://tests/anim_tests.gd  # animações prontas em todas as personagens
    godot --headless --path . --script res://tests/physics_tests.gd   # física e camadas
    xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tests/export_tests.gd   # exportação (precisa de tela)
    node tests/video_test.js /caminho/do/ffmpeg   # codificador de GIF
    # abrir project.godot no Godot e F5 para o editor

Editor: toque numa peça para selecionar, arraste para mover (grava chave). O botão Tutorial,
com a Nica, a mascote, ensina o básico num projeto à parte e abre sozinho na primeira vez.
Tem também seis aulas de animação: twerk, espacate, pulo, soco, queda e arremesso.

Painel lateral: abas Peças (adicionar, nomear, camada, a quem está presa, física, opacidade, ordem,
duplicar, excluir), Base, Camadas (ordem, ver, travar, grupo de colisão), Física e Malha.
Formato: tamanho da folha (horizontal, vertical, quadrado ou livre), FPS e total de frames.
Física: selecione a peça, escolha presa ou solta, ligue a física e aperte Play.
"Gravar física em chaves" transforma o resultado em animação, do frame atual ao fim.

Modelos: abre os personagens prontos; os marcados "(peças)" vêm articulados.
Aba Malha: Deformar puxa a imagem (grava chave no frame), Amolecer e Endurecer pintam
a dureza. Laranja balança no Play, azul não deforma.

Aba Base: a silhueta guia da personagem. Vem de uma imagem, das peças da cena ou de uma pronta, e a
forma e as juntas são editáveis. A partir dela o app importa e monta uma folha de peças, encaixa as
peças da cena ou cria 11 peças novas, já ligadas. A base nunca aparece na exportação.

Animar personagem (aba Peças): aplica twerk, pulo, espacate, soco, queda ou arremesso em qualquer
personagem ligada, com qualquer quantidade de peças, a partir do frame atual. O app identifica se ela
está de frente, de costas ou de lado (e para onde olha) e mostra as animações feitas para essa vista;
a opção Vista corrige.

Exportar: GIF, MP4 (os dois só na versão web), PNGs em .zip, folha de sprites ou o frame atual, com fundo transparente ou cor.
Inclui a física ligada e o balanço das partes moles.

Arquivo: baixa ou abre o projeto inteiro (.animador). Atalhos de teclado e mouse: botão Atalhos.

Detalhes e roadmap: `docs/ARQUITETURA.md`.

## Versão web (teste no iPhone)
`GODOT=/caminho/do/godot tools/export_web.sh` gera o site em `<repo>/docs`, a única
pasta publicada pelo GitHub Pages. Tudo roda no navegador: a página não envia dados
(política CSP só permite o próprio site). Os projetos ficam no armazenamento do Safari.
