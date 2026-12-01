# KLBF Lab A/B Bench — RX 7600 8 GB

Metodologia e resultados de otimização de flags do KLBF Lab para a build Xbox de GTA VI
em uma máquina CPU-bound: **RX 7600 8 GB + Xeon E5-2667 v3 (8c/16t) + 24 GB RAM**.

## Resultado principal

| Configuração | FPS base (avg) | FPS exibidos (FG 2x) | Freezes >200 ms |
|---|---:|---:|---:|
| Baseline (sem ajustes) | 9.90 | 14.95 | 76 |
| `KLBF_TEXTURE_SHARE=40` | 10.22 | 16.25 | 56 |
| `KLBF_TEXTURE_SHARE=40` + `KLBF_FAST_RECORD=1` + sem `VICTORY_THIN` | 9.99 | 17.19 | 174 |
| + `VICTORY_ASK_EARLY=1` | 11.58 | 19.45 | 43 |
| + `KLBF_RECLAIM_EARLY=1` | 11.12 | 18.18 | 67 |
| + `KLBF_TEXTURE_HASH_EVERY=16` | 11.28 | 18.61 | 63 |

`VICTORY_ASK_EARLY=1` foi o maior ganho isolado: +17% em FPS exibidos e −43% em
freezes contra o baseline da mesma cena.

## Notas sobre hardware

As medições abaixo foram feitas em **RX 7600 8 GB + Xeon E5-2667 v3 + 24 GB RAM**.
Outros hardwares podem responder diferente — use o `index.html` para testar cada flag
isoladamente no seu PC antes de adotar.

| Flag | Observação |
|---|---|
| `VICTORY_THIN` | Nesta máquina causou command lists inválidas (~7 min). Em outros sistemas pode funcionar. |
| `VICTORY_STALE_TEXTURES=overlap` | Piorou a imagem aqui; o efeito depende do driver/GPU. |
| `KLBF_TEXTURE_MAX_DIM` | Reduz VRAM, mas corta detalhe e gerou glitches aqui. |
| `KLBF_REBAR_DIRECT` | Requer ReBAR/SAM; útil em placas de 16 GB segundo o upstream, não testado em 8 GB. |

## Começando (um clique)

1. Baixe/clone este repo.
2. Rode `Iniciar Launcher.cmd`.
   - Na primeira vez, `setup.ps1` baixa automaticamente o runtime KLBF Lab
     (v26.11.17, ~8 MB) para `KLBF-Lab-win64/`.
   - Agility SDK, AMD FSR, NVIDIA DLSS e Intel XeSS são baixados e verificados
     pelo próprio KLBF Lab na primeira execução, a partir dos sites dos fabricantes.
   - **A build do jogo não vem neste repo.** Coloque-a em `Downloads` ou defina
     `GTA6_DIR` apontando para a pasta que contém `game_scarlett_master.exe`.
3. O navegador abre em `http://127.0.0.1:8765`. Escolha um perfil e clique em **Jogar**.

No card **Execução**, o seletor **Console / perfil de render** escolhe entre:
- **Series S** (padrão) — 720p → 1080p com FSR 3.1; mais leve, recomendado para RX 7600 8 GB.
- **Series X** — 1080p → 4K com FSR 4; mais qualidade, exige mais GPU/RAM.

A escolha fica salva em `active-preset.json` e é usada no próximo start (enviada como
`-Fsr` ou `-FsrX`/`-FsrQuality`/`-Output 1920x1080` ao `play.ps1`). O status do launcher
mostra o preset ativo.

Para usar outra instalação do KLBF Lab, defina `KLBF_DIR` antes de rodar o `.cmd`.


## Config recomendada (launch options)

```
KLBF_TEXTURE_SHARE=40
KLBF_FAST_RECORD=1
VICTORY_ASK_EARLY=1
KLBF_RECLAIM_EARLY=1
KLBF_TEXTURE_HASH_EVERY=16
```

`VICTORY_THIN` e `VICTORY_THIN_THREADS` devem estar **ausentes**.

## Gerador de perfis (index.html)

Abra [`index.html`](index.html) no navegador — funciona via `file://`, sem servidor.
Escolha um perfil, ajuste as flags, copie a linha e cole no launcher. Inclui os
resultados medidos e a lista do que evitar.

## Como os dados foram coletados

Cada linha da tabela vem de um cartão `KLBF Lab Bench BM-v1` de 5 minutos,
mesmo save, mesma cena (~2.500 draws/frame), com **uma variável alterada por vez**
sobre a base estável. Os cartões brutos estão em [`data/benchmarks.csv`](data/benchmarks.csv)
e [`data/benchmarks.json`](data/benchmarks.json).

`scripts/battery.ps1` monta a lista de launch options e chama `play.ps1 -Bench`.
`scripts/battery-driver.py` lança cada teste, espera o cartão aparecer e encerra o
processo antes que o launcher reabra a janela de configurações.

## Aviso

Este repositório contém **apenas scripts, configurações e medições**. Não contém
arquivos do jogo, caches de shaders, saves nem binários do runtime. O jogo e o KLBF
Lab devem ser obtidos separadamente por seus respectivos canais.
