# Resultados

Todas as medições: **RX 7600 8 GB + Xeon E5-2667 v3 (8c/16t) + 24 GB RAM**, Windows 11,
mesmo save (`SARC0015~f3ad35e1a05a7da0`), mesma cena do KLBF Lab Bench BM-v1, 5 minutos,
sem input. Data: **2026-12-01**.

`avg` = FPS real médio · `freezes` = eventos > 200 ms · `draws` = média por quadro.

---

## 1. Ciclo nativo (frame generation desligado)

Objetivo declarado: **20 FPS nativos, estáveis**.

| # | Rótulo | Diferença aplicada | avg | median | low1 | freezes | draws | gpu % | cpu % |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|
| n01 | `base-native` | baseline | 10,72 | 13,45 | 1,41 | 132 | 2.251 | 53,5 | 53,6 |
| n02 | `detile` | `KLBF_GPU_DETILE=1` | 10,44 | 13,04 | 1,49 | 133 | 2.381 | 53,7 | 54,7 |
| n03 | `card-lists` | `VICTORY_CARD_LISTS=1` | 10,16 | 13,37 | 1,25 | 162 | 2.230 | 51,1 | 50,9 |
| n04 | `wide-first` | `KLBF_WIDE_FIRST=1` | 9,82 | 13,57 | 1,11 | 195 | 2.222 | 48,4 | 50,0 |
| n05 | `lod-max` | `LOD_SCALE=0.15 SMALL_CULL=6 BIAS=3` | 10,31 | 13,17 | 1,12 | 160 | 2.308 | 52,0 | 53,3 |
| n06 | `lod-extremo` | `LOD_SCALE=0.05 SMALL_CULL=16 BIAS=4` | 10,70 | 13,12 | 1,43 | 118 | 2.411 | 54,6 | 55,8 |
| **n07** | **`sem-hooks`** | n06 + `-Hooks` off + `-TexTrim` off | **11,51** | 13,82 | 2,07 | 118 | 2.375 | 57,6 | 59,5 |
| n08 | `ultraperformance` | igual ao n07 na prática ¹ | 11,48 | 14,50 | 1,48 | 124 | 2.129 | 55,8 | 56,3 |
| n09 | `720p-native` | igual ao n07 na prática ¹ | 12,40 | 14,00 | 2,72 | 49 | 2.340 | 61,7 | 62,5 |

¹ O perfil S não envia `-Output`/`-FsrQuality`; as duas rodadas receberam a config do n07.
Servem como **repetição da mesma config**, não como teste de resolução.

### Leitura

- **Nenhuma flag de LOD/culling cortou draws.** 2.222–2.411 em qualquer valor testado.
  A hipótese "reduzir geometria reduz draws reduz ms/frame" não se confirmou nesta cena.
- **O único ganho acima do ruído** foi desligar `-Hooks` e `-TexTrim`: +0,79 FPS sobre o
  n06, reproduzido em 11,51 / 11,48 / 12,40.
- `VICTORY_CARD_LISTS=1` e `KLBF_WIDE_FIRST=1` **pioraram** (−0,56 e −0,90), mas dentro ou
  no limite do ruído — ficam como "não recomendadas", não como "proibidas".
- `KLBF_GPU_DETILE=1` ficou em 10,44: neutro.

---

## 2. Lote com frame generation ligado (FSR 3.1 x2)

Mede FPS **exibido**, não nativo. Serve para avaliar fluidez percebida.

| Rótulo | avg | exibido | freezes | draws | VRAM pico | RAM pico |
|---|---:|---:|---:|---:|---:|---:|
| `base-max` | 10,39 | 15,65 | 145 | 2.254 | 6.376 MB | 17.189 MB |
| `card-lists` | 10,23 | 16,31 | 131 | 2.302 | 6.524 MB | 17.405 MB |
| `lod-agressivo` | — | — | — | — | — | — |

`lod-agressivo` saiu `PARTIAL` (0 s de 5 min) e foi descartada.

---

## 3. Histórico anterior (2026-11-28 a 2026-11-30)

As primeiras 20 rodadas, com conjuntos experimentais grandes, ficaram entre **2,25 e
4,76 FPS** com 4.100–4.800 draws. Elas ensinaram o essencial: **empilhar flags
experimentais piora**, e o custo acompanha os draws, não a quantidade de flags.

| Métrica | Faixa observada |
|---|---|
| avg | 2,25 – 4,76 |
| draws | 4.100 – 4.819 |
| freezes | 178 – 508 |
| VRAM | 7,96 GB (no teto) |

Dados completos em [`data/benchmarks.json`](../data/benchmarks.json).

---

## 4. Diagnóstico consolidado

**O gargalo é CPU, na tradução e submissão de trabalho por quadro.**

| Evidência | Valor |
|---|---|
| Uso de GPU durante a corrida | 48–62 % |
| Tempo de preparação de quadro | 55–130 ms/frame |
| Custo por draw | ~0,027 ms |
| Custo fixo por quadro | ~23 ms |
| Draws por quadro | 2.222–2.411 |

Modelo empírico ajustado aos dados:

```
ms/frame ≈ 23 + 0,027 × draws
```

| Draws | FPS previsto |
|---:|---:|
| 1.000 | 27,3 |
| 2.500 | 11,0 |
| 4.000 | 7,0 |
| 6.000 | 5,4 |
| 9.000 | 4,3 |

### O que isso implica para a meta de 20 FPS

20 FPS = **50 ms/frame**. Hoje: **~87 ms**. É preciso cortar **43 %** do tempo de quadro.
Pelo modelo, isso exigiria ~1.000 draws por quadro — quatro vezes menos geometria — ou uma
redução equivalente no custo por draw, que é onde o runtime gasta o tempo (varredura de
heap views, refresh de texturas, cópias e submissão de command lists).

Nenhuma flag de launch option disponível hoje entrega esse corte. É por isso que o próximo
passo é **mexer no runtime**, não no catálogo de flags — ver
[ROADMAP.md](ROADMAP.md).

---

## 5. Estabilidade

| Item | Estado em 2026-12-01 |
|---|---|
| Device removed | nenhum |
| Exceções | nenhuma nas rodadas nativas |
| OOM | nenhum |
| Saída do processo | `exit 0` |
| VRAM pico | 6,28–6,52 GB de 8 GB |
| RAM pico | 17,1–18,7 GB de 24 GB |

Os crashes de 2026-11-30 (12× `0x80070020`/`0x8007000E`, 3× `0x80070057`, 10 exceções em
`amd_fidelityfx_upscaler_dx12.dll` com FSR 4) estão documentados e **não** se repetiram
depois de voltar ao FSR 3.1 e remover as flags da lista negra.
