# Flags

O runtime aceita **586 flags** (`KLBF_*` e `VICTORY_*`), catalogadas em
`KLBF-Lab-win64/launch-options.json`. Este documento não repete o catálogo: registra o
que foi **medido**, com o motivo técnico, e separa o que ganhou, o que é neutro e o que
quebrou.

Regra do projeto: **nenhuma flag é "proibida" para o mundo.** Cada veredito é
contexto + medição, nesta máquina, nesta cena, nesta data. O launcher existe para você
testar no seu PC.

---

## Como as flags entram

| Caminho | Exemplo | Quando usar |
|---|---|---|
| `launchOptions` (string) | `KLBF_TEXTURE_SHARE=40 KLBF_FAST_RECORD=1` | flags de ambiente do runtime |
| switches (`-Nome`) | `-Hooks`, `-TexTrim`, `-Fsr` | opções de linha de comando |
| perfil de desempenho | `max` | conjuntos pré-medidos do launcher |

A linha final aparece em **Desempenho → Opções de lançamento**, e é o que o servidor
manda ao `play.ps1`.

---

## ✅ Ganharam (acima de +0,7 FPS ou ganho consistente)

| Flag | Efeito medido | Observação |
|---|---|---|
| `-Hooks` **off** + `-TexTrim` **off** | 11,51 FPS nativos (vs 10,72) | melhor resultado nativo; reproduzido 3× |
| `VICTORY_ASK_EARLY=1` | +17 % em FPS exibidos; −43 % freezes no lote com FG | maior ganho isolado do lote A |
| `KLBF_TEXTURE_SHARE=40` | +0,3 FPS reais; +1,3 FPS exibidos | ganho pequeno e consistente |
| `KLBF_RECLAIM_EARLY=1` | ajuda em conjunto | sozinho fica no ruído |
| `KLBF_TEXTURE_HASH_EVERY=16` | ajuda em conjunto | reduz reenvio de textura |

`-TexTrim` exige `-Hooks` ligado para ter efeito; desligar os dois é o estado que medimos
como melhor. Desligar só o trim não é possível pela UI — o launcher normaliza isso.

## ⚪ Neutras (dentro do ruído de ±0,9 FPS)

| Flag | Medido | Comentário |
|---|---|---|
| `KLBF_LOD_SCALE` (0.05 / 0.15 / 0.3) | 10,31–10,70 | **não corta draws nesta cena** |
| `KLBF_SMALL_CULL` (3 / 6 / 16) | idem | idem |
| `KLBF_VEHICLE_LOD_BIAS` (1 / 3 / 4) | idem | idem |
| `KLBF_GPU_DETILE=1` | 10,44 | neutro |
| `KLBF_SNAPSHOT_POOL_MB` (128 / 512) | não medido isoladamente | candidato para a próxima bateria |

A família de LOD é a maior decepção do ciclo: 2.222–2.411 draws em **qualquer** valor.
A cena parece ter a geometria dominada por objetos que essas escalas não alcançam.

## ❌ Pioraram (não recomendadas)

| Flag | Medido | Delta |
|---|---:|---:|
| `KLBF_WIDE_FIRST=1` | 9,82 | −0,90 |
| `VICTORY_CARD_LISTS=1` | 10,16 | −0,56 |
| `KLBF_FAST_RECORD=1` sozinho | 9,99 | aumentou freezes para 174 |

Deltas negativos no limite do ruído. A recomendação é **não usar por padrão**; em outra
máquina podem se comportar diferente.

## ⛔ Lista negra (quebraram a imagem ou o processo)

Estas não são "lentas": elas **corrompem** o resultado. O motivo técnico importa porque
mostra que o problema é de coerência de recurso, não de desempenho.

| Flag / conjunto | Sintoma | Causa |
|---|---|---|
| `KLBF_TEXTURE_MAX_DIM` (+ `_AUX_MAX_DIM`) | textura borrada/errada | reduz dimensão de recursos que o jogo acessa com as dimensões originais |
| `VICTORY_STALE_TEXTURES=overlap` | textura trocada, cintilância | view realocada continua sendo usada pelo upscaler |
| `VICTORY_KEEP_VIEWS=0` | mesma família | libera views que o quadro seguinte ainda referencia |
| `VICTORY_THIN=1` (nesta máquina) | command lists inválidas em ~7m28s | caminho fino de submissão não sobrevive ao volume de listas da cena |
| FSR 4 em RDNA 3 | 10 exceções `0xC0000005` em `amd_fidelityfx_upscaler_dx12.dll` | incompatibilidade do upscaler com a arquitetura |

### O caso `placed texture views`

O log que fechou o diagnóstico:

```
placed texture views: 93.252
slots reescritos:     51.976
endereço reutilizado: 0x229961a448
```

O runtime realoca uma view de textura, mas o upscaler ainda guarda o endereço antigo. O
quadro seguinte lê lixo — daí a textura trocada. Não é bug de driver nem de CPU: é ordem
de liberação. Por isso `KEEP_VIEWS=0` e `STALE_TEXTURES=overlap` entraram na lista negra
junto com as flags de dimensão máxima.

---

## Flags ainda não medidas (próximos candidatos)

Ordenadas por expectativa, todas de custo de CPU — o gargalo real:

| Flag | Hipótese |
|---|---|
| `VICTORY_RELAY` (0 / 1 / 2) | muda o caminho de repasse de comandos; 2 pode reduzir round-trips |
| `VICTORY_AHEAD_SEARCH` | busca antecipada de trabalho; pode esconder latência de preparação |
| `KLBF_STAGING_REST_MS` | descanso do staging; afeta picos de freezes |
| `KLBF_ALLOCATOR_TRIM` | trim de alocador; menos page faults em 24 GB |
| `KLBF_SNAPSHOT_POOL_MB` | tamanho do pool de snapshots |
| `KLBF_HEAP_SKIP` (upstream ≥ 26.11.24) | +8 % em RX 7000 segundo o upstream |
| `KLBF_WC_HOST_SKIP` (upstream ≥ 26.11.24) | +33 % num 6750 XT segundo o upstream |

As duas últimas já existem no upstream mais novo. Antes de escrever qualquer código, vale
forkar o **v26.11.24** e medir — pode entregar parte do ganho de graça.

## Como testar uma flag nova

```powershell
# 1) triagem de 5 min, uma flag, contra a melhor config atual
python battery.py

# 2) se passar de +0,7 FPS, confirmar com 15 min
#    (auto.py faz isso automaticamente)
python auto.py
```

Se a imagem quebrar, **pare a rodada e registre aqui**. Ganho de FPS não paga textura
errada.
