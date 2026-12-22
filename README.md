# Letícia: companheira virtual 2D (18+)

Godot **4.7.2**, GDScript, Android. Funciona offline e sem permissões.
Personagem original da autoria do projeto.

## Situação
- [x] 1. Projeto base e personagem provisória
- [x] 2. Malha, ossos, molas e tela de ajuste
- [x] 3. Toque e expressões
- [ ] 4. Necessidades, comida, banho, sono e save
- [ ] 5. Afeto, diálogos, loja e roupas
- [ ] 6. Otimização, testes em aparelho e exportação

## Testar
Abra `project.godot` no Godot e pressione F5. Testes automáticos:

    godot --headless --path . --import
    godot --headless --path . --script res://tests/run_tests.gd

Para rever a tela de idade, apague `settings.cfg` (Projeto > Abrir pasta de dados do usuário).

## Estrutura
| Pasta | Conteúdo |
|---|---|
| `art/leticia` | Um PNG por camada |
| `data/characters` | Ossos, camadas e pesos em `.tres` |
| `data/springs` | Perfis de mola em `.tres` |
| `scripts/core` | Preferências, FPS, pausa e verificação de idade |
| `scripts/character` | Montagem, molas, animação e ajustes salvos |
| `scripts/touch` | Zonas de toque e reconhecimento de gestos |
| `scripts/reactions` | Humor, reações, expressões, olhar e gesto da mão |
| `scripts/poses` | De costas, espacate e agilidade |
| `scripts/care` | Necessidades, banho, sono e sessão de jogo |
| `scripts/interactions` | Comida, beijo, travesseiro, soquinho, tapinha e efeitos |
| `data/items` | Catálogo de itens arrastáveis |
| `scripts/ui` | Tela de idade, HUD, tela de ajuste e enquadramento |
| `art_source` | Desenho original |
| `tools` | Recorte da arte e montagem da personagem |

## Trocar a arte
A personagem vem de `art_source/leticia.png`, que não entra no APK:

    python3 tools/cut_leticia.py                                        # recorta as camadas
    godot --headless --path . --import
    godot --headless --path . --script res://tools/build_leticia.gd     # monta o .tres

`cut_leticia.py` também completa as partes escondidas pela pose. `build_leticia.gd`
sobrescreve `data/characters/leticia.tres`, mas preserva os perfis de `data/springs`.

Para retocar uma camada só, edite o PNG em `art/leticia` mantendo tamanho e enquadramento;
não é preciso rodar as ferramentas. `AtlasTexture` também funciona.

## Malha e molas
- `grid`: divisões da malha. Total máximo de 1.500 vértices e 25 molas, validado ao montar.
- `bindings`: `RADIAL` (centro solto, borda presa) ou `GRADIENT` (de preso a solto).
- Botão **Molas**, só em compilações de teste: ajusta em tempo real. No editor, "Salvar"
  grava em `data/springs`; no celular, fica no aparelho, e "Copiar valores" gera o texto
  para passar ao projeto.

## Toque e reações
Tudo fica em `data/characters/leticia.tres`; os textos, em `locale/strings.csv`.
- `zones`: elipses presas a ossos. Com `intimate`, ela afasta a mão do jogador e nenhuma
  mola é acionada.
- `reactions`: regras em ordem; vale a primeira que combinar zona, gesto, humor e afeto.
- `expressions`: boca (camada do grupo `mouth`), pálpebras, rubor e, se a arte tiver, sobrancelhas.
- Os botões de humor e afeto na tela só existem em compilações de teste, até as etapas 4 e 5.

## Interações
- **Comida:** arraste até a boca, que abre conforme o alimento se aproxima.
- **Beijo:** arraste até bochecha, testa ou mão; na boca, só com afeto a partir de 50.
- **Travesseiro:** passe rápido sobre ela ou arremesse; no terceiro acerto, ela revida.
- **Soquinho:** toque no botão e depois na mão erguida.
- **Tapa de brincadeira (desvio):** um movimento curto e rápido da mão no corpo; ela sempre desvia.
- **Tapinha (18+):** em **Brincar > Tapinha**, tocar no busto ou no quadril dá um tapinha e a
  mola (`bust`, `thigh`) balança além do limite por um instante. Só funciona com afeto a partir
  de 60 e humor não irritado; fora disso ela recusa e o modo desliga. Mais de 6 tapinhas em 10 s
  a cansam. O modo desliga sozinho após 20 s, ao sair da linha ou ao dormir/banhar/virar.
  Zonas liberadas: campo `slappable` em `TouchZone`. Nenhuma interação a machuca.

- **Travessuras (Brincar > Travessuras):** marreta, torta, balde e bigorna, arrastados até ela.
  Cada uma irrita; com 4 pontos de raiva ela revida com uma torta, perde 2 de afeto e fica
  25 s emburrada (recusa travessuras, tapinha e agarrar). A raiva cai 0,12 por segundo.
- **Agarrar (Brincar > Agarrar):** o dedo segura cabeça/cabelo, pernas (afeto 40), busto ou
  quadril (afeto 60); as molas seguem a mão e voltam balançando. Movimento brusco por mais
  de 1,2 s a irrita e o modo desliga. Zonas: campo `grabbable`; tabela em `GrabController.PARTS`.
- **Macarrão de piscina (Travessuras):** balançado rápido dá uma batida mole (leve tranco,
  estrela); devagar sobre ela, uma cutucada. O macarrão pende conforme o movimento. Em busto
  e quadril só com afeto 60; mais de 5 batidas em 6 s e ela reclama.
- **Guarda-chuva e banana:** o guarda-chuva bate e cutuca como o macarrão; solto devagar sobre
  ela, abre por 15 s e barra marreta, torta, balde e bigorna. A banana é comida (arraste à
  boca) e, balançada rápido, também dá uma batida mole.
- **Gatos (Brincar > Gatos):** minigame com a pose de quatro (`all_fours`). Arraste para os
  lados; gatos caem do céu e é preciso pegá-los nas costas. 3 vidas e 60 s; a queda acelera
  a cada gato. Gasta 6 de energia; dá carinho e, a cada 5 gatos, 1 de afeto (máx. 3).
  Ajustes em `CatchGame` (`CATCH_OFFSET`, `CATCH_HALF`, velocidades).
- **Dançar (Brincar > Dançar):** twerk, samba e balé por 15 s; molas no ritmo, mais balanço
  lateral e salto do corpo conforme o estilo. Exige afeto 50 e energia 20 e gasta 8 de energia.
  Parâmetros de cada estilo em `DanceController.STYLES`.
- **Quarto (Brincar > Quarto):** alterna o cenário. A imagem fica em `art/room/bedroom.jpg`
  (provisória); os nós da sala ficam no grupo `living_room`.

- **Celular (botão no canto):** menu e galeria (`art/phone`, gerada por
  `tools/prepare_phone_photos.py`). Cada foto aberta aumenta a suspeita; ao 3º toque ela briga,
  toma o celular, perde 5 de afeto e fica emburrada. A suspeita cai com o tempo.
- **Modo edição (botão Editar):** pincel, conta-gotas, tesoura (laço), borracha e pincéis de
  propriedade sobre o corpo: física (a tinta balança), dureza (reduz o balanço), atração e
  repulsão (puxam ou afastam itens arrastados), sucção (engole itens soltos ali) e vazio
  (toques e itens atravessam). Desfazer (6 passos) e 3 espaços para salvar/carregar em
  `user://custom` (PNG + JSON com SHA-256). A tinta fica fixa ao tronco da personagem
  (não acompanha o balanço dos ossos) e só cobre a pose de frente. Código em `scripts/edit`.

As falas ficam em `reactions.event_rules`, com o nome do evento em `zones`
(por exemplo, `eat_coffee`). Os desenhos vêm de `tools/make_items.py`.
Novas comidas entram em `data/items/catalog.tres`, sem mudar código.

## Cuidados e save (etapa 4)
- **Necessidades** (0 a 100): de cheia a vazia, fome leva 10 h, higiene 24 h,
  energia 14 h e carinho 16 h (`scripts/care/needs_system.gd`). No zero, apenas param.
- **Banho:** ensaboar com a esponja e enxaguar. A roupa troca pelo campo `outfits` das camadas.
- **Sono:** recupera de 0 a 100 em 6 h, também com o jogo fechado.
- **Save:** `user://save.json`, com versão, SHA-256, cópia `.bak` e valores validados.
  Tempo fora do jogo limitado a 12 h; relógio atrasado conta como zero.
  O checksum detecta arquivo corrompido, mas não impede trapaça: compras
  precisam ser validadas em servidor.
- O botão **+1 h** só existe na versão de teste.

## Poses e agilidade
- **Virar:** mostra a pose de costas; tocar nela a faz voltar de frente.
- **Agilidade** (0 a 100): alongar dá 10 e gasta 5 de energia; desviar dá 1 e a
  guerra de travesseiros, 3. Em 100, libera o espacate para sempre.
- As poses ficam em `CharacterData.poses` (`PoseData` + `PoseLayer`), recortadas por
  `tools/cut_poses.py` a partir de `art_source/leticia_back.jpg` e `leticia_split.jpg`.
- **Selfie** e **Espacate costas:** poses de camada única (`art/leticia_poses/selfie.png` e
  `split_back.png`), sem descida animada; tocar nela volta de frente. O espacate de costas
  também exige agilidade 100.
- O botão **+25 agil.** só existe na versão de teste.
