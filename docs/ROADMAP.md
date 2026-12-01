# Roadmap

Estado: **2026-12-01**. Meta declarada: **20 FPS nativos**, estáveis, com o mínimo de
drops. Melhor medido: **11,51** (reproduzido até 12,40).

O caminho por flags está esgotado — nenhuma opção de lançamento corta os 43 % de tempo de
quadro necessários. O próximo passo é mexer no runtime.

---

## Onde estamos

| Fase | Estado |
|---|---|
| Catálogo de flags medido | ✅ concluído (586 flags catalogadas, 9 rodadas nativas + 20 históricas) |
| Diagnóstico de gargalo | ✅ CPU, tradução/submissão, ~0,027 ms por draw |
| Launcher público | ✅ este repositório |
| Otimização além das flags | ⬜ próximo |
| Meta de 20 FPS | ❌ não alcançada |

## Por que o runtime, e não mais flags

```
20 FPS  =  50 ms/frame
hoje    =  87 ms/frame
corte   =  43 %
```

Pelo modelo `ms ≈ 23 + 0,027 × draws`, chegar a 50 ms exigiria ~1.000 draws (quatro vezes
menos geometria) ou uma redução equivalente no custo por draw. As flags de LOD não cortam
draws nesta cena. Logo, o corte tem que vir de dentro do runtime.

---

## Fase A — Reproduzir (base de confiança)

- Clonar [`PastiiJay/klbf-lab`](https://github.com/PastiiJay/klbf-lab) (GPL-3.0, Rust).
- Buildar **sem mudar nada** e exigir **paridade** com o cartão atual (10,7–11,5 FPS,
  ~2.300 draws). Sem paridade, nada depois vale.
- Toolchain já validado nesta máquina: Rust 1.98.1 (exato do `rust-toolchain.toml`),
  MSVC x64 (VS 2022), Windows SDK 10.0.26100.

**Risco:** build release no Xeon leva 10–30 min. Aceitável.

## Fase B — Instrumentar

Adicionar contadores de tempo onde os logs já apontam:

| Caminho | Custo por quadro |
|---|---|
| heap view pass | 38–43 ms |
| texture refresh | 13–27 ms |
| copy-back | a medir |
| criação de pipeline | a medir |
| submissão de command lists (~67 por quadro) | a medir |

O resultado da Fase B é o **teto**: se a soma dos caminhos não permitir 50 ms, não há
como chegar a 20 nativos sem mudar de abordagem, e isso será dito com número.

## Fase C — Otimizar (um patch, uma medição)

| # | Alvo | Hipótese |
|---|---|---|
| C1 | heap view pass | pular/estreitar a varredura de views por quadro |
| C2 | texture refresh | dirty-tracking + hash a cada N, sem reenvio |
| C3 | cópias | paralelizar preparação/cópia entre threads |
| C4 | submissão | agrupar command lists (1 submit em vez de ~67) |
| C5 | shaders | cache de pipeline mais agressivo |
| C6 | copy-back | pool de readback reutilizável |

Cada patch passa por: bancada de 5 min → confirmação de 15 min se ganhar → **checagem
visual** (textura correta). Ganho de FPS não paga imagem quebrada.

## Fase D — Binário próprio

- Defaults para 8 GB / CPU-bound: as flags que hoje são experimentais viram padrão.
- O launcher passa a apontar para o `victory.exe` compilado por nós.
- Se distribuído: GPL-3.0, código junto.

## Fase E — Baterias contínuas

Laço infinito de medição com checkpoint a cada ~10 rodadas:

1. **Método** — baseline repetido 3× para medir desvio real do dia.
2. **Custo de CPU** — afinidade (`free` vs `console`), plano Alto desempenho, HAGS, C-states.
3. **Trabalho por frame** — textura segura (`TEXTURE_SHARE` 25/40/55, `HASH_EVERY` 8/16/32).
4. **Teto de hardware** — resolução real via perfil X (1080p / 936p / 720p nativo).
5. **Pesquisa externa** — issues do upstream, fóruns, threads de Xeon E5 v3.

---

## Portão de decisão

Se a Fase B provar teto **abaixo de 15 FPS nativos**, apresentar os números e as
alternativas:

- **(a)** continuar só na busca de 20;
- **(b)** otimizar para 30 exibidos com frame generation;
- **(c)** registrar o veredito e parar.

A decisão é do dono do projeto, com os números na mesa.

---

## Antes de escrever código: o atalho do upstream

Estamos no **v26.11.17**. O upstream já publicou **v26.11.24** (estável) e **v26.12.1**
(pré), com trabalho de desempenho:

| Recurso | Ganho reportado pelo upstream |
|---|---|
| `KLBF_WC_HOST_SKIP` automático em RX 6000/7000/9000 | +33 % num 6750 XT, +20 % num 7700 XT |
| `KLBF_HEAP_SKIP` padrão em RX 7000/9000 | +8 % / +14 % |

Vale forkar o **26.11.24** e medir antes de qualquer patch. Pode entregar parte do ganho
de graça — e o teste custa uma tarde, não uma semana.

---

## Fora de escopo

- Contornar DRM, crackear ou distribuir o jogo.
- Escrever um tradutor Xbox→PC do zero (projeto de anos; o fork é de dias).
- Prometer 20 FPS. O compromisso é **medir** e publicar, inclusive quando o número é ruim.
