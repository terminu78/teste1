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
| `scripts/io/` | `ProjectIO` (salvar atômico, importar imagem reencodada), `FrameExporter` (PNG seq., spritesheet) |
| `scripts/core/history.gd` | Desfazer/refazer por instantâneos (100 entradas / 64 MB), guarda imagens sobrescritas |
| `scripts/anim/key_ops.gd`, `piece_ops.gd` | Edição de chaves, âncora e corte (sem UI, testadas) |
| `scripts/ui/` | `Stage` (desenho + toque), `editor.gd` (barra mínima) |

## Desempenho
- Curvas: `O(log n)` por amostra, sem alocação. Hierarquia ordenada uma vez (`Rig.rebuild`), `solve` reutiliza o dicionário.
- Palco só redesenha em mudança/reprodução (`queue_redraw`).
- Texturas em cache; limite de 4096 px por imagem, 512 peças, 3600 frames.
- Próximo: batching por atlas, `MultiMesh`/`Mesh2D` para malhas, física em passo fixo e só nas peças com `physics = true`.

## Segurança
- Todo JSON passa por `from_dict`: tipos, limites, ids `[A-Za-z0-9_]`, ciclos de hierarquia, tempos crescentes, números finitos.
- Imagens só como `images/<id>.png`; importação reencoda o PNG (remove metadados/dados extras) e checa tamanho e dimensões.
- Pastas de projeto/exportação com nome sanitizado (sem `..`, `/`).
- Gravação atômica (`.tmp` + rename). Sem `OS.execute`, sem `load()` de caminho externo.
- Antes de publicar: assinatura Android (keystore fora do repo), permissões mínimas, ProGuard/R8 no export.

## Roadmap por fase
1. **(feito) Núcleo**: modelo, keyframes, master/slave, camadas, onion skin, salvar/carregar, exportar frames/spritesheet, testes.
2. **Peças** (importar imagem, editar âncora e cortar: feito): desfazer/refazer e linha do tempo (folha + curvas, mover/copiar/colar/apagar chaves, tipos de curva, inserir/remover frames): feito. Falta: copiar/colar peça, reordenar camadas, curvas Bézier.
3. **Física liga/desliga**: por peça (`physics`), massa/atrito, passo fixo; colisão só entre camadas do mesmo `collision_group`; "gravar física em keyframes".
4. **Malha**: deformar imagem inteira (grade de vértices), pesos, endurecer/amolecer (rigidez por vértice, molas).
5. **Esqueleto**: ossos 2D, IK, vincular malha aos ossos.
6. **Pintura**: pincel, lápis, borracha, conta-gotas, preenchimento, recorte, copiar/colar, grade, modo pixel art (zoom inteiro, paleta, espelho).
7. **Exportação**: GIF, MP4 (plugin), spritesheet+JSON, vários tamanhos.
8. **Polimento**: desfazer/refazer (comandos), perfis de desempenho, testes em aparelhos, loja.
