# Arquitetura e roadmap

## Decisões
- **Godot 4.4+, GDScript, renderer GL Compatibility** (maior alcance em Android/iOS antigos).
- **100% offline**: sem conta, sem rede, sem permissões. Projeto em `user://projects/<nome>/`.
- **Dados em JSON puro** (nunca `.tres`/`.res` vindos de fora: podem embutir scripts).

## Estrutura
| Pasta | Função |
|---|---|
| `scripts/core/limits.gd` | Limites e validadores (ids, nomes, caminhos, números finitos) |
| `scripts/model/` | `AnimProject`, `Piece` (master via `parent_id`, pivô/âncora), `Layer` (grupo de colisão) |
| `scripts/anim/` | `Track` (keyframes em arrays empacotados + busca binária), `AnimClip`, `Rig` (hierarquia master/slave), `OnionSkin` |
| `scripts/io/` | `ProjectIO` (salvar atômico, importar imagem reencodada), `FrameExporter` (PNGs em .zip, folha de sprites, frame atual) |
| `scripts/core/history.gd` | Desfazer/refazer por instantâneos (100 entradas / 64 MB), guarda imagens sobrescritas |
| `scripts/anim/key_ops.gd`, `piece_ops.gd` | Edição de chaves, âncora e corte (sem UI, testadas) |
| `scripts/physics/` | `PhysicsWorld` (corpos rígidos XPBD, 240 Hz), `PhysicsBaker` (grava em chaves), `PhysicsSettings` |
| `scripts/ui/` | `Stage` (desenho + toque), `Timeline`, `SidePanel` (camadas e física), `editor.gd` |

## Desempenho
- Curvas: `O(log n)` por amostra, sem alocação. Hierarquia ordenada uma vez (`Rig.rebuild`), `solve` reutiliza o dicionário.
- Palco só redesenha em mudança/reprodução (`queue_redraw`).
- Texturas em cache; limite de 4096 px por imagem, 512 peças, 3600 frames.
- Próximo: batching por atlas, `MultiMesh`/`Mesh2D` para malhas.
- Física: passo fixo, só nas peças com `physics`, no máximo 64, e no máximo 12 passos por quadro (aparelho lento atrasa a prévia, não trava). 180 Hz ou 2 iterações foram testados e a pilha de peças tomba ou o quique perde energia. Se faltar desempenho no celular, portar `PhysicsWorld` para GDExtension (C++).
- Gravação da física em fatias de 12 ms, com cancelamento; chaves redundantes são removidas (tolerância 0,5 px / 0,01 rad).

## Segurança
- Todo JSON passa por `from_dict`: tipos, limites, ids `[A-Za-z0-9_]`, ciclos de hierarquia, tempos crescentes, números finitos.
- Imagens só como `images/<id>.png`; importação reencoda o PNG (remove metadados/dados extras) e checa tamanho e dimensões.
- Pastas de projeto/exportação com nome sanitizado (sem `..`, `/`).
- Gravação atômica (`.tmp` + rename). Sem `OS.execute`, sem `load()` de caminho externo.
- Antes de publicar: assinatura Android (keystore fora do repo), permissões mínimas, ProGuard/R8 no export.

## Roadmap por fase
1. **(feito) Núcleo**: modelo, keyframes, master/slave, camadas, onion skin, salvar/carregar, exportar frames/spritesheet, testes.
2. **Peças** (importar imagem, editar âncora e cortar: feito): desfazer/refazer e linha do tempo (folha + curvas, mover/copiar/colar/apagar chaves, tipos de curva, inserir/remover frames): feito. Falta: copiar/colar peça, curvas Bézier.
3. **(feito) Camadas e física**: painel de camadas; física por peça (presa/solta/firmeza), colisão por `collision_group`, prévia ao vivo e gravação em chaves. Limites: colisor é o retângulo da peça; escala animada não muda o colisor de peça com física. Falta: colisor pelo contorno da imagem, massa por peça.
4. **Malha** (feito): grade por peça (`PieceMesh`), dureza por vértice, formas animadas (`DeformTrack`, prop `m`) e balanço das partes moles na reprodução (`SwaySim`).
   O balanço é só visual: não vira chave nem entra em "Gravar física", mas entra na exportação. Cortar uma peça cria a nova peça sem malha.
5. **Esqueleto**: ossos 2D, IK, vincular malha aos ossos.
6. **Pintura**: pincel, lápis, borracha, conta-gotas, preenchimento, recorte, copiar/colar, grade, modo pixel art (zoom inteiro, paleta, espelho).
7. **Exportação**: GIF, MP4 (plugin), spritesheet+JSON, vários tamanhos.
8. **Polimento**: desfazer/refazer (comandos), perfis de desempenho, testes em aparelhos, loja.

## Modelos prontos

`models/models.json` descreve cada modelo (peças, master, âncora, posição, ordem) e `models/<id>/*.png` guarda as imagens.
`ModelLibrary.add` copia as imagens para o projeto, então apagar ou atualizar um modelo do app não altera projetos salvos.

## Exportação

`FrameExporter` desenha num viewport próprio com o mesmo `Stage`, e a física e o balanço avançam em passos fixos: o resultado não depende da velocidade do aparelho.
Um shader desfaz a pré-multiplicação do alfa (senão as bordas transparentes escurecem). O .zip é montado na pasta temporária, até `MAX_EXPORT_BYTES`, e apagado no fim.
GIF e MP4 são codificados no navegador por `web/video.js`: o Godot envia cada frame em RGBA; o GIF usa codificador próprio e o MP4 usa `VideoEncoder` (H.264) com montagem própria do arquivo. Nas versões nativas faltaria um codificador para cada sistema.

## Arquivo do projeto

`.animador` é um .zip com `project.json` e `images/`. `ProjectFile.unpack` lê os tamanhos no índice antes de descompactar, só extrai imagens citadas pelo projeto, decodifica e regrava cada uma, e só troca o projeto atual se tudo estiver válido.

## Formato, opacidade e tutorial

- `DocOps` muda folha, FPS e duração. Só as peças sem master são reposicionadas; as presas acompanham.
- A opacidade é `Piece.opacity`, ou a prop `o` do clipe se houver chaves. Modelos com `"swap": true` (caminhada da mascote) são um desenho por peça, mostrados um de cada vez por essas chaves.
- `PieceOps.reparent` troca o master recalculando repouso e chaves, para a peça não sair do lugar.
- `Tutorial` roda na pasta `tutorial`; o projeto da pessoa e o histórico ficam na memória e voltam no fim. Cada passo avança pela ação real.
- As imagens do app são importadas em WebP com perda (qualidade 0,9), definido em `[importer_defaults]`: o site baixa menos dados.
- As aulas são dados em `Lessons`; o `Tutorial` as executa. A prática zera a rotação de uma peça em alguns frames e devolve os outros quando a pessoa acerta o principal.
- Modelo com `"base"` é animação pronta: usa as peças e imagens do outro modelo e guarda só `keys` (`[frame, diferença do repouso, curva]`), `fps`, `length` e `z`.

## Base (silhueta guia), montagem e rig automáticos

Regra do projeto: peças, sprites e modelos novos ficam dentro da silhueta base.

- `BaseShape` guarda contornos e 15 juntas. Contorno anti-horário é forma; horário é vão. A base é só guia: `Stage` não a desenha na exportação.
- `BaseOps` lê a silhueta de uma imagem ou das peças da cena, estima as juntas e edita (puxar, somar, apagar).
- `AutoRig.make` corta a silhueta nas travessias mais estreitas perto das juntas e cria ou atualiza 11 peças ligadas (`Piece.auto`). As chaves de animação são mantidas.
- `AutoRig.split` separa uma folha de peças. `classify` testa as divisões possíveis (membros em 1 ou 2 partes, com ou sem mão e pé, corpo inteiro ou separado), com a pista de que membros vêm em pares. É um palpite: a pessoa corrige em `Piece.slot`, e `set_slot` troca as duas peças.
- Além das 11 partes (`SLOTS`) há as extras (`EXTRA`: corpo inteiro, mãos, pés). Quando uma parte não existe, a vizinha ocupa a região dela (`_zones`).
- `AutoRig.assemble` procura posição, giro e tamanho que cobrem a base sem sair dela e apara sobras pequenas na linha. Folha com encaixe ruim (`final` falso) não tem os desenhos alterados. Imagens mudadas vão para arquivo novo, para o desfazer funcionar.
- O campo de distância (`Field`) é uma grade aproximada, usada na busca. Os testes medem a distância exata até o contorno.
- Silhuetas prontas: `models/bases.json`.

## Vista: frente, costas ou lado

- `ViewGuess` identifica pela posição das coxas (`from_pieces`) ou só pelo contorno (`from_shape`: vão entre as pernas e semelhança com o espelho). Contorno não distingue frente de costas e só serve para personagem em pé.
- A escolha da pessoa fica em `Piece.view` (na raiz) e `BaseShape.view`. Os modelos trazem `"view"` no `models.json`: todo modelo novo deve ter.
- Cada animação pronta tem a sua vista: `nica_*` (frente e costas) e `lado_*` (perfil, feitas olhando para a direita e espelhadas por `AnimApply.Guide`).

## Camadas, parafusos, cola e gravação ao vivo
- `Layer.collision_group`: 0 não colide, -1 (`OWN`) só na própria camada, 1 a 8 também com camadas do mesmo número.
- `Screw` (`project.screws`, no máximo 256): `hung` são slaves de `hub` com a âncora no ponto, então animação, física e
  exportação não mudam. `pins` são pontos extras, quando a peça já tem outro master: valem só na física (`_hold`).
  `clean_links()` descarta o que ficou inválido (peça apagada, master trocado, arquivo adulterado).
- `Piece.glued`: na física as coladas formam um corpo só (`_join_glued`): massa somada e um contorno por peça.
- `LayerOps`: enviar, copiar e separar em 3 camadas, e a física da personagem inteira (`set_doll`, opcional).
- Ao vivo: `PhysicsBaker.begin_live` grava pela `on_frame` do mundo; `grab/drag/drop` aceitam vários dedos. Se passar do
  limite de chaves, simplifica mais. Uma gravação = um desfazer; até 60 s.
- Sem parafuso extra, cola ou dedo, a física segue exatamente o caminho antigo. Limite: o contorno é um retângulo por peça.

## Animações prontas em outras personagens

`AnimApply` converte a animação original chave por chave: tronco e cabeça giram o mesmo tanto, braços copiam a direção, pés vão ao ponto equivalente por cinemática inversa e o corpo é ajustado ao chão. Peças fora do corpo seguem o master. Não há cópias das animações por personagem: um modelo novo já funciona com todas. Se o movimento sair da folha, a personagem diminui.

## Modo de jogo, cenário e pixelização
- `play/play_actor.gd`: uma personagem. Movimentos são clipes montados por `AnimApply.clip_for` no primeiro uso;
  por quadro só se amostram curvas. Lado, tamanho e posição são somados à raiz. Sem corpo reconhecido, a peça
  se move inteira. `step`, no `models.json`, é a passada do ciclo de andar: dá a velocidade em que o pé não desliza.
- `play/play_world.gd`: quem é controlada, soco, gravação e `apply()`. Jogar não altera o projeto. A gravação dá
  passos que terminam em cada frame, simplifica as curvas (`PhysicsBaker.simplify`) e usa chave Degrau na virada
  de lado, para a personagem não achatar. Só muda quem foi controlada ou atingida.
- `ui/play_mode.gd`: botões, toques, teclado. O editor grava com um único desfazer e, antes de cobrir uma
  animação feita à mão, guarda uma cópia em `project.clips` (o clipe 0 é sempre a linha do tempo).
- `play/backdrop.gd`: cenários desenhados por código; o nome vem do arquivo e só vale se estiver na lista.
- Fundo próprio: `project.photo` (`images/<id>.png`, mesma validação das peças) com `scene = "imagem"`.
- `model/block.gd`: construção (`project.blocks`). `polys()` = partes convexas (desenho, toque, jogo); `boxes()` =
  retângulos girados (física). `shown` e `solid` são independentes. Tudo validado em `from_dict`.
- `play/ground.gd`: chão, parede e teto por consulta vertical, em colunas de 64 px. Sem blocos o jogo não muda.
  `PlayActor._stand` sobe degraus, cai das beiradas e pousa; a queda usa uma pose do pulo.
- `PhysicsWorld._build_walls`: paredes fixas; cada peça confere no máximo as 6 mais próximas. Peça que começa bem
  dentro de um bloco só colide depois de sair, como já era entre peças.
- `ui/build_mode.gd`: ferramentas e guias; a personagem aparece no tamanho e no lugar em que vai jogar.
- `ui/pixel_view.gd`: a folha é desenhada pequena num SubViewport e ampliada; cada pixel é a média de até 4x4
  amostras. O mesmo nó serve ao palco e à exportação. Só redesenha quando o palco muda.

## Versão para computador
- `io/native_video.gd` (`NativeVideo`): abre o `animador_video` ao lado do programa e manda os frames RGBA pela entrada
  padrão; o motivo de uma falha vem no código de saída. Só esse arquivo é executado; o caminho não vem do projeto.
- `pc/video.c`: codificador, sem rede; confere todos os argumentos e limita o arquivo a 256 MB, como na web.

## Copiar e inverter
- `anim/copy_ops.gd` (`CopyOps`): a cópia fica só na memória do programa. Inverter grava imagens novas e deixa as antigas
  para o desfazer; `cleanup_orphans` apaga o que sobrou ao abrir o projeto.
- O palco escolhe peças pelo que está desenhado (`BitMap` por imagem, feito uma vez), não pelo retângulo.

## GIF, vídeo e preparo automático

- `GifReader`/`GifImport` e `VideoImport` devolvem a mesma coisa: quadros PNG + tempos. A peça guarda os quadros em `frames` e a trilha `i` diz qual aparece.
- Vídeo no Windows: `animador_video read` (`pc/read_video.c`), processo separado que usa o Media Foundation do sistema (carregado só da pasta do sistema) e grava os quadros num arquivo temporário. Na web: `<video>` + canvas em `web/import.js`, um quadro por vez. Limites: 300 quadros e 48 milhões de pontos somados (metade na web).
- `SceneSplit` (cores + movimento) separa; `SceneBuild` recorta e refaz o cenário com os quadros em que cada ponto aparece longe da personagem.
- `LimbFinder` acha mãos e cotovelos andando por dentro da silhueta; `AutoRig.cut_out` corta.
- `PoseTrack` segue as peças, do quadril para as pontas, a partir da pose do quadro vizinho: cor, contorno e área da figura ainda sem peça. `AutoAnimate` ensaia 5 quadros de partida numa cópia do projeto e fica com o de maior semelhança. Só as chaves que a interpolação não faz são gravadas.
- `Piece.origin` liga a personagem à peça com os quadros: é o que permite "Seguir de novo daqui".
- `MyModels`: cada modelo é um `.animador` pequeno em `user://modelos`, lido pela mesma validação de `ProjectFile`.
