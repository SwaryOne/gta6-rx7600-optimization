# Hardware

Uma máquina, um conjunto de números. Este documento existe para que ninguém aplique os
resultados deste repositório a um hardware diferente sem saber o que está fazendo.

## A bancada

| Componente | Modelo | Detalhe |
|---|---|---|
| GPU | **AMD Radeon RX 7600 8 GB** | RDNA 3, 32 CU, 128-bit GDDR6 |
| CPU | **Intel Xeon E5-2667 v3** | Haswell-EP, 8c/16t, 3,2–3,6 GHz, LGA2011-3 |
| RAM | 24 GB | DDR4 ECC, quad-channel |
| SO | Windows 11 x64 | |
| API | Direct3D 12 | via Agility SDK |
| Upscaler | FSR 3.1 (Quality) | FSR 4 **não** é seguro nesta GPU |

## Por que este hardware é interessante

É uma combinação barata e comum no Brasil: uma GPU moderna de entrada com uma CPU de
servidor de 2014. O resultado é **fortemente CPU-bound** — e é exatamente aí que a
tradução Xbox→PC dói, porque o trabalho de tradução é quase todo de CPU.

| Sintoma | Número |
|---|---|
| Uso de GPU | 48–62 % |
| Tempo de preparação de quadro | 55–130 ms |
| FPS nativo | 10,7–12,4 |

A GPU fica ociosa metade do tempo esperando trabalho. Trocar a placa de vídeo **não
resolveria**; o gargalo está antes dela.

## Instruções emuladas no Haswell-EP

O runtime usa instruções que o Xeon E5 v3 não tem em hardware:

| Instrução | Origem | Efeito aqui |
|---|---|---|
| `CLWB` (Cache Line Write Back) | Intel Skylake-SP+ | emulada por software; custo de CPU |
| `MWAITX` (Mwait with timeout) | Intel Skylake+ | emulada; custo de CPU |

**Não** causam corrupção de imagem nem crash — custam tempo. Se um dia o runtime tiver um
caminho alternativo para CPUs sem essas instruções, é ganho direto nesta máquina.

## Limites observados

| Recurso | Pico medido | Teto | Folga |
|---|---:|---:|---:|
| VRAM | 6,52 GB | 8 GB | ~1,5 GB |
| RAM | 18,7 GB | 24 GB | ~5,3 GB |
| GPU | 62 % | 100 % | muita |
| CPU | 62 % médio | 100 % | ver nota |

A média de CPU engana: o gargalo é **serial por quadro** (uma thread preparando o quadro
enquanto as outras esperam), não falta de núcleos. Por isso afinidade e plano de energia
importam mais que "usar todos os threads".

## O que já sabemos que não ajuda aqui

- **FSR 4**: 10 exceções `0xC0000005` em `amd_fidelityfx_upscaler_dx12.dll`. RDNA 3 não é
  alvo do FSR 4. Fique no 3.1.
- **Aumentar qualidade gráfica**: como a GPU sobra, subir preset não derruba o FPS — mas
  também não sobe. O limite é CPU.
- **Reduzir resolução no perfil S**: o switch não é enviado (ver
  [METODOLOGIA.md](METODOLOGIA.md)). Precisa do perfil X.

## Se você tem outro hardware

Rode a bancada e compare **draws** antes de comparar FPS. Se a sua cena tem 4.000 draws e
a nossa 2.300, os números não são comparáveis — mas o modelo
`ms ≈ 23 + 0,027 × draws` ajuda a estimar onde você está.

Abra uma issue com o cartão (JSON) anexado. Números de outras máquinas são bem-vindos,
desde que com hardware e data.
