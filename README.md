# Launcher & Bancada de Medição — GTA VI (build Xbox)

[![Licença: GPL-3.0](https://img.shields.io/badge/licen%C3%A7a-GPL--3.0-blue.svg)](LICENSE)
[![Python 3.11+](https://img.shields.io/badge/python-3.11%2B-3776ab.svg)](https://www.python.org/)
[![Windows 10/11](https://img.shields.io/badge/plataforma-Windows%2010%2F11-0078d4.svg)](#requisitos)

> **English summary.** A local, browser-based launcher and measurement bench for the
> Xbox build of GTA VI running on the open-source [KLBF Lab](https://github.com/PastiiJay/klbf-lab)
> runtime. It does not ship the game, game assets, cracks or third-party binaries — it
> only talks to a runtime you already have, records real benchmark cards and A/B-tests
> one flag at a time. Every number in this repository was measured on the hardware
> described in [docs/HARDWARE.md](docs/HARDWARE.md), on a fixed save and a fixed scene,
> and the honest headline is: **11.5–12.4 native FPS**, not 20. See
> [docs/RESULTADOS.md](docs/RESULTADOS.md).

Um launcher local, com interface no navegador, para a build Xbox de GTA VI rodando sobre o
KLBF Lab. O objetivo deste repositório não é vender FPS: é **medir**. Cada sugestão de
configuração que aparece aqui nasceu de um cartão de benchmark de 5 minutos, no mesmo
save e na mesma cena, com **uma variável por vez** — e o que não passou no teste está
registrado como não tendo passado.

---

## O que é e o que não é

| É | Não é |
|---|---|
| Um launcher local (Python + um único HTML) | Um emulador ou tradutor Xbox→PC |
| Uma bancada de A/B com cartões de benchmark | Um pacote com o jogo |
| Um catálogo de flags medidas, com resultados | Um "FPS boost" garantido |
| Um registro honesto de erros e listas negras | Um crack, um bypass ou um DRM remover |
| Código aberto sob GPL-3.0 | Um instalador que baixa binários de terceiros no seu PC |

O repositório contém **apenas scripts, configurações e medições**. O jogo e o runtime KLBF
Lab são obtidos separadamente, pelos canais oficiais de cada um.

## Requisitos

- Windows 10/11 x64
- Python 3.11+ (o `setup.ps1` instala via `winget` se não encontrar)
- Uma cópia legítima da build Xbox de GTA VI (`game_scarlett_master.exe`)
- O runtime [KLBF Lab](https://github.com/PastiiJay/klbf-lab/releases) — o setup baixa a
  versão fixada em `setup.ps1` (~8 MB) e o próprio runtime busca Agility SDK e FSR/DLSS/XeSS
  nos sites dos fabricantes na primeira execução

## Começando em um clique

1. Baixe ou clone este repositório.
2. Rode **`Iniciar Launcher.cmd`**.
3. O navegador abre em `http://127.0.0.1:8765`. Escolha um perfil e clique em **Jogar**.

Na primeira execução o `setup.ps1`:

- baixa o runtime KLBF Lab para `KLBF-Lab-win64/` e confere a versão em `VERSION`;
- instala Python via `winget` se necessário;
- deixa o runtime pronto para receber o jogo.

A build do jogo **não vem neste repositório**. Coloque-a em `Downloads` ou defina
`GTA6_DIR` apontando para a pasta que contém `game_scarlett_master.exe`. Para usar outra
instalação do runtime, defina `KLBF_DIR`.

## O que o launcher faz

| Tela | O que entrega |
|---|---|
| **Início** | Pré-voo de componentes, console da sessão ao vivo, últimos cartões |
| **Jogo & versão** | Escolha da build instalada, metadados do manifesto, como o jogo entra |
| **Vídeo & resolução** | Resolução de saída, monitor, modo de janela, teto de FPS |
| **Upscaling & FG** | FSR 3.1 / FSR 4 / DLSS / XeSS, preset de qualidade, frame generation |
| **Desempenho** | Perfis medidos, hooks, trim de texturas, flags experimentais, linha final |
| **KLBF Lab Bench** | Configura a corrida automática e lê os cartões gravados |
| **Logs & diagnóstico** | Categorias de log, console ao vivo, sessões gravadas |
| **Sistema** | Hardware, DLLs encontradas, versões, caminhos |

Dois detalhes que economizam tempo:

- **Seletor de console (Series S / Series X)** — o perfil `S` pede 720p→1080p com FSR 3.1
  Quality; o `X` pede 1080p→4K com FSR 4. A escolha fica em `active-preset.json` e vale no
  próximo start. Atenção: **o perfil S ignora `-Output` e `-FsrQuality`** — para testar
  resolução de verdade é preciso o perfil X. Isso já invalidou uma rodada nossa e está
  documentado em [docs/METODOLOGIA.md](docs/METODOLOGIA.md).
- **`index.html`** — gerador de perfis que funciona via `file://`, sem servidor. Escolhe
  perfil, monta a linha de flags e mostra o que foi medido.

## Resultados medidos

Hardware: **RX 7600 8 GB + Xeon E5-2667 v3 (8c/16t) + 24 GB RAM**, 1080p de saída,
FSR 3.1 Quality, mesmo save, mesma cena (~2.300 draws/frame), 5 min por rodada.

### Ciclo nativo — frame generation desligado

| # | Rodada | Diferença aplicada | FPS médio | Freezes >200 ms | Draws |
|---|---|---|---:|---:|---:|
| n01 | `base-native` | — (baseline) | 10,72 | 132 | 2.251 |
| n02 | `detile` | `KLBF_GPU_DETILE=1` | 10,44 | 133 | 2.381 |
| n03 | `card-lists` | `VICTORY_CARD_LISTS=1` | 10,16 | 162 | 2.230 |
| n04 | `wide-first` | `KLBF_WIDE_FIRST=1` | 9,82 | 195 | 2.222 |
| n05 | `lod-max` | `LOD_SCALE=0.15 SMALL_CULL=6 BIAS=3` | 10,31 | 160 | 2.308 |
| n06 | `lod-extremo` | `LOD_SCALE=0.05 SMALL_CULL=16 BIAS=4` | 10,70 | 118 | 2.411 |
| **n07** | **`sem-hooks`** | **LOD extremo + `-Hooks` off + `-TexTrim` off** | **11,51** | **118** | **2.375** |
| n08 | `ultraperformance` | *igual ao n07 na prática* ¹ | 11,48 | 124 | 2.129 |
| n09 | `720p-native` | *igual ao n07 na prática* ¹ | 12,40 | 49 | 2.340 |

¹ No perfil S o launcher não envia `-Output` nem `-FsrQuality`. As rodadas n08 e n09
pediram outro preset e outra resolução, mas o runtime recebeu exatamente a config do n07.
Isso não é um defeito do teste — é uma **repetição acidental da mesma config**, e ela
reproduziu o resultado três vezes: 11,51 / 11,48 / 12,40. O desvio real do bench fica em
torno de ±0,9 FPS, e é por isso que só aceitamos ganho acima de **+0,7 FPS**.

### Lote anterior — frame generation ligado (FSR 3.1 x2)

| Rodada | FPS real | FPS exibido | Freezes | Draws |
|---|---:|---:|---:|---:|
| `base-max` | 10,39 | 15,65 | 145 | 2.254 |
| `card-lists` | 10,23 | 16,31 | 131 | 2.302 |

### Configuração recomendada

```
Perfil: Series S · 1080p · FSR 3.1 Quality · frame generation OFF
Perfil de desempenho: max
- Hooks: OFF
- Texture trim: OFF
Opcional (sem efeito medido nesta cena):
KLBF_LOD_SCALE=0.05 KLBF_SMALL_CULL=16 KLBF_VEHICLE_LOD_BIAS=4
```

## O que os números dizem

O gargalo **não é a GPU**. A GPU fica entre 50 % e 63 % de uso enquanto a preparação de
quadro consome 55–130 ms/frame. O custo escala com o número de draws da cena:

```
ms/frame ≈ 23 + 0,027 × draws
```

| Draws/frame | FPS esperado |
|---:|---:|
| 1.000 | 27,3 |
| 2.500 | 11,0 |
| 6.000 | 5,4 |
| 9.000+ | 4,3 |

Ou seja: para 20 FPS nativos são necessários ~50 ms/frame contra os ~87 ms de hoje —
**43 % de corte**. E as flags de LOD/culling que deveriam cortar draws **não cortam nada
nesta cena**: medimos 2.230–2.411 draws em qualquer valor de `LOD_SCALE`, `SMALL_CULL` ou
`VEHICLE_LOD_BIAS`. A tese "metade dos draws = 20 FPS" falhou por essa via, e o registro
disso está em [docs/RESULTADOS.md](docs/RESULTADOS.md).

O ganho reproduzível que sobrou — ~+0,8 FPS — veio de **desligar os hooks de
instrumentação e o trim de texturas**, não do LOD. É pouco, mas é real e repetiu três vezes.

## Flags: o que ganhou, o que não ganhou, o que quebra

Resumo; detalhes técnicos em [docs/FLAGS.md](docs/FLAGS.md).

| Flag | Veredito nesta máquina |
|---|---|
| `-Hooks` **off** + `-TexTrim` **off** | ✅ Melhor resultado nativo (11,51 FPS) |
| `VICTORY_ASK_EARLY=1` | ✅ Melhor ganho em FPS exibidos no lote com FG (+17 %) |
| `KLBF_TEXTURE_SHARE=40` | ✅ Ganho pequeno e consistente no lote com FG |
| `KLBF_FAST_RECORD=1` | ✅ Ajuda, mas aumentou freezes em uma das rodadas |
| `KLBF_LOD_SCALE` / `SMALL_CULL` / `VEHICLE_LOD_BIAS` | ⚪ Sem efeito medido — não cortam draws aqui |
| `KLBF_GPU_DETILE=1`, `VICTORY_CARD_LISTS=1`, `KLBF_WIDE_FIRST=1` | ❌ Dentro do ruído ou pior |
| `KLBF_TEXTURE_MAX_DIM` / `_AUX_MAX_DIM` | ⛔ **Lista negra** — textura corrompida |
| `VICTORY_STALE_TEXTURES=overlap` | ⛔ **Lista negra** — view realocada usada pelo upscaler |
| `VICTORY_KEEP_VIEWS=0` | ⛔ **Lista negra** — mesma família de corrupção |
| `VICTORY_THIN=1` | ⛔ **Lista negra aqui** — command lists inválidas em ~7m28s |
| FSR 4 em RDNA 3 | ⚠️ 10 exceções `0xC0000005` em `amd_fidelityfx_upscaler_dx12.dll`; use FSR 3.1 |

Nenhuma flag é rotulada como "não use" para o mundo: cada linha é **contexto + medição**.
O que quebrou aqui pode funcionar em outra GPU, e o launcher existe justamente para você
testar no seu PC.

## Reproduzindo os testes

```powershell
# 1 rodada de 5 min com um conjunto de flags
python battery.py

# piloto automático em estágios: triagem → subida gulosa → confirmação de 15 min
python auto.py

# registrar uma rodada órfã (iniciada antes de um restart do servidor)
python collect.py <rótulo> <lote> [minutos]
```

- `battery.py` — executa rodadas, valida o cartão e resume os resultados.
- `auto.py` — busca a meta de 20 FPS nativos em 5 estágios, retomável por estado
  (`auto-state.json`), confirma todo vencedor com 15 min, e exporta a nota final.
- `optimize.py` — laço fixo de auto-aprimoramento (versão anterior, mais simples).
- `collect.py` — não perde rodada órfã.

Estado local (`auto-state.json`, `best-config.json`, `battery-results.json`, logs) fica
fora do versionamento. Os cartões históricos que sustentam as tabelas estão em
[`data/benchmarks.json`](data/benchmarks.json) e
[`data/battery-2026-12-01.json`](data/battery-2026-12-01.json).

## Limitações — leia antes de citar os números

- **20 FPS nativos não foram alcançados.** O melhor medido é 11,51 (reproduzido até 12,40).
  Quem afirmar 20 nesta combinação de hardware precisa mostrar o cartão.
- Todos os números vêm de **um** PC. Outra GPU, outro driver, outro save → outros números.
- O bench de 5 min tem ruído de ~±0,9 FPS e ±60 freezes. Ganho menor que 0,7 FPS não é ganho.
- A cena é fixa e densa (~2.300 draws). Cenas abertas podem escalar diferente.
- O Xeon E5-2667 v3 (Haswell-EP) **emula** as instruções `CLWB` e `MWAITX`, que o runtime
  usa. Isso custa tempo de CPU; não corrompe imagem. Ver [docs/HARDWARE.md](docs/HARDWARE.md).
- Rodadas marcadas `PARTIAL` (não completaram os 5 min) não entram em comparação.

## Documentação

| Documento | Conteúdo |
|---|---|
| [docs/METODOLOGIA.md](docs/METODOLOGIA.md) | Como medimos, ruído, regra de +0,7 FPS, confirmação de 15 min, erros que invalidaram rodadas |
| [docs/RESULTADOS.md](docs/RESULTADOS.md) | Todas as tabelas, o ciclo nativo completo e as conclusões |
| [docs/FLAGS.md](docs/FLAGS.md) | Catálogo de flags, ganhos, neutras e lista negra com o motivo técnico |
| [docs/HARDWARE.md](docs/HARDWARE.md) | RX 7600 8 GB + Xeon E5-2667 v3, instruções emuladas, limites |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Próximos passos, incluindo o fork do runtime em Rust |

## Créditos e licença

- **KLBF Lab** — runtime e formato de benchmark: [PastiiJay/klbf-lab](https://github.com/PastiiJay/klbf-lab)
  (GPL-3.0). Este repositório **não** redistribui o runtime; o `setup.ps1` baixa o release
  oficial e confere a versão.
- **AMD FidelityFX** e **Microsoft Agility SDK** são baixados pelo próprio runtime, dos
  canais oficiais, com suas licenças ao lado.
- **GTA VI** e todos os seus ativos pertencem à Rockstar Games / Take-Two. Nada do jogo
  está aqui.

Este projeto é distribuído sob **GNU GPL-3.0** — veja [LICENSE](LICENSE).

## Aviso

Este repositório não contém o jogo, caches de shaders, saves nem binários do runtime.
Use apenas com uma cópia que você possui legalmente. Se um dia o runtime forkado for
distribuído, o código correspondente vai junto, como a GPL-3.0 exige.
