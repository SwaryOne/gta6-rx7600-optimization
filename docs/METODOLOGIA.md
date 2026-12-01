# Metodologia de medição

Este documento existe porque a maior parte dos "ganhos de FPS" que circulam na internet
não sobrevive a uma segunda rodada. Aqui está exatamente como medimos, o que conta como
ganho, o que descartamos — e por quê.

## Princípio

**Uma variável por rodada.** Se duas flags mudam ao mesmo tempo e o FPS sobe, não se sabe
qual das duas funcionou. Toda rodada parte de uma base fixa e aplica **um** conjunto.

## Base fixa

| Item | Valor |
|---|---|
| Perfil | Series S (720p → 1080p, FSR 3.1 Quality) |
| Saída | 1920×1080, borderless |
| Frame generation | **desligado** nas rodadas nativas |
| Save | `SARC0015~f3ad35e1a05a7da0` |
| Cena | mesmo percurso automático do KLBF Lab Bench BM-v1 |
| Duração | 300 s (`Short`) na triagem, 900 s (`Medium`) na confirmação |
| Entrada | nenhuma (sem input durante a corrida) |

O cartão só é aceito com `stamp = CERTIFIED` e `duration = 300.0`. Rodadas que terminam
antes, que perdem o processo ou que não geram cartão são marcadas `PARTIAL` e **não entram
em comparação**.

## Métricas

| Métrica | O que é | Por que importa |
|---|---|---|
| `avg` | FPS real médio do percurso | métrica principal de comparação |
| `median` | FPS mediano | mostra o "corpo" da distribuição |
| `low1` | percentil 1 % | mede o pior 1 % — é o que se sente como travada |
| `freezes` | eventos acima de 200 ms | estabilidade; o alvo é "mínimo de drops" |
| `draws` | draws por quadro | explica o custo: é a variável que dita o ms/frame |
| `gpu` / `cpu` | ocupação média | identifica quem é o gargalo |

## Ruído: a parte que quase todo mundo ignora

Repetimos a **mesma configuração** três vezes, sem mudar nada:

| Rodada | FPS médio | Freezes | Draws |
|---|---:|---:|---:|
| n07 | 11,51 | 118 | 2.375 |
| n08 | 11,48 | 124 | 2.129 |
| n09 | 12,40 | 49 | 2.340 |

Desvio observado: **±0,9 FPS** e até **±60 freezes** na mesma config. Consequências
práticas, que viraram regra do projeto:

1. **Ganho só conta acima de +0,7 FPS.** Abaixo disso é ruído, mesmo que o número seja
   "maior".
2. **Empate técnico desempata por freezes**, não por FPS.
3. **Todo vencedor é reconfirmado com 15 minutos** (`Medium`) antes de virar base.
4. Nunca comparar rodadas de dias diferentes sem checar o mesmo save e a mesma cena.

## Armadilha do perfil S (rodada invalidada)

O perfil Series S envia apenas `-Fsr` e `-FsrVersion` ao `play.ps1`. Ele **não envia**
`-Output` nem `-FsrQuality`. Consequência: pedir `1280x720` ou preset `ultraperformance`
dentro do perfil S **não muda nada** — o runtime continua em 1080p Quality.

Foi assim que as rodadas `n08-ultraperformance` e `n09-720p-native` acabaram medindo a
mesma config do `n07`. Longe de ser lixo, o episódio virou nossa melhor evidência de
repetibilidade. Mas **para testar resolução de verdade é obrigatório usar o perfil X**,
que envia `-Output` e `-FsrQuality`.

## Fluxo de uma rodada

```
battery.py
  ├── aplica o patch de settings (game / video / upscaling / performance)
  ├── define launchOptions (KLBF_* / VICTORY_*)
  ├── POST /api/start
  ├── espera o cartão aparecer em KLBF-Lab-win64/bench-results/*.json
  ├── valida stamp + duration
  └── grava em battery-results.json (incremental)
```

`auto.py` usa o mesmo motor, mas escolhe a próxima rodada com base no resultado da
anterior: triagem de alavancas isoladas → subida gulosa → descida por coordenadas no LOD →
varredura de upscaler/resolução → segunda passada. O estado fica em `auto-state.json`,
então o laço é retomável se o processo morrer.

## Critério de parada

- `avg >= 20,0` FPS nativos → meta batida;
- `MAX_RUNS` rodadas executadas;
- `NO_GAIN` rodadas consecutivas sem ganho acima do limiar.

## O que descartamos e por quê

| Situação | Decisão |
|---|---|
| Rodada `PARTIAL` (0 s de 5 min) | descartada, não comparável |
| Diferença < 0,7 FPS | empate técnico |
| Mudança de resolução dentro do perfil S | inválida — o switch não é enviado |
| Rodada com corrupção visual | descartada e flag vai para a lista negra |
| Rodada com crash (`0xC0000005` etc.) | descartada; investigar antes de repetir |

## Integridade dos dados

- Os cartões brutos ficam em `KLBF-Lab-win64/bench-results/` (JSON + PNG + TXT) e **não**
  são versionados — são grandes e contêm dados da máquina.
- O que é versionado é a **transcrição curada**: `data/benchmarks.json` (histórico) e
  `data/battery-2026-12-01.json` (ciclo nativo). Cada linha traz o rótulo da rodada, a
  linha de flags exata, FPS, freezes e draws.
- Qualquer pessoa pode reconferir um número lendo o cartão citado pelo `serial`.
