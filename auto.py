"""Piloto automatico: busca a meta de 20 FPS NATIVOS ate alcancar ou esgotar.

Diferente de optimize.py (ciclo fixo), aqui as rodadas sao geradas em estagios e o
vencedor vira a base do proximo estagio:

  1. triagem de alavancas isoladas (CPU, LOD, teto de GPU);
  2. subida gulosa: soma cada flag do conjunto a melhor config;
  3. descida por coordenadas no LOD (escala, cull, bias) - e o que corta draws;
  4. varredura de upscaler/resolucao (quanto a GPU ainda pesa);
  5. segunda passada gulosa com o novo melhor.

Para quando: avg >= 20,0 FPS nativos, ou MAX_RUNS rodadas, ou NO_GAIN rodadas sem ganho.

Estado em auto-state.json -> retomavel se o processo morrer.
Uso: python auto.py [max_runs]
"""
import json
import os
import sys
import time

import battery

TARGET = 20.0
STATE_PATH = os.path.join(battery.ROOT, "auto-state.json")
BEST_PATH = os.path.join(battery.ROOT, "best-config.json")
# Nota de destino: OBSIDIAN_DIR aponta para a pasta de notas; sem ele, grava ao lado do repo.
NOTE_PATH = os.path.join(os.environ.get("OBSIDIAN_DIR", battery.ROOT),
                         "Meta 20 FPS Nativos - Resultados.md")

# Base imutavel de todas as rodadas: Series S, 1080p, FSR 3.1 Quality, FG DESLIGADO.
BASE_PATCH = {
    "game": {"edition": "S"},
    "video": {"resolution": "1920x1080", "display": "borderless", "fpsCap": 0},
    "upscaling": {"upscaler": "fsr", "fsrVersion": "3.1", "quality": "quality",
                  "frameGen": "off"},
    "performance": {"profile": "max", "hooks": True, "texTrim": True,
                    "memory": "normal"},
    "bench": {"length": "Short", "player": "auto"},
}

LOD_MAX = "KLBF_LOD_SCALE=0.15 KLBF_SMALL_CULL=6 KLBF_VEHICLE_LOD_BIAS=3"
LOD_EXT = "KLBF_LOD_SCALE=0.05 KLBF_SMALL_CULL=16 KLBF_VEHICLE_LOD_BIAS=4"

# Alavancas candidatas do estagio guloso (nome curto, flag, por que).
POOL = [
    ("detile", "KLBF_GPU_DETILE=1", "conversao de textura sai da CPU"),
    ("card-lists", "VICTORY_CARD_LISTS=1", "rastreia copias em vez de varrer"),
    ("wide-first", "KLBF_WIDE_FIRST=1", "preparacao antes das copias"),
    ("pool-gate", "KLBF_POOL_GATE=1", "mantem VRAM no orcamento"),
    ("pressure", "KLBF_PRESSURE_LEVELS=1", "cria textura sem os 2 niveis maiores"),
    ("allocator-trim", "KLBF_ALLOCATOR_TRIM=1", "devolve memoria de comandos"),
    ("trim-15", "KLBF_ALLOCATOR_TRIM_S=15", "trim mais cedo"),
    ("big-views", "VICTORY_BIG_VIEW_HEAP=1", "mais slots de view"),
    ("relay1", "VICTORY_RELAY=1", "relay de dados mais simples"),
    ("relay0", "VICTORY_RELAY=0", "relay desligado"),
    ("ahead", "VICTORY_AHEAD_SEARCH=0", "sem busca antecipada"),
    ("staging-rest", "VICTORY_STAGING_REST_MS=0", "staging sem descanso"),
    ("dstorage-ram", "KLBF_DSTORAGE_CACHE_MB=2048", "cache de dstorage na RAM"),
    ("heap-skip", "KLBF_HEAP_SKIP=1", "pula slots reescritos sem mudanca"),
    ("8gb-safe", "KLBF_8GB_SAFE=1", "para upload mais cedo"),
    ("reclaim-always", "KLBF_RECLAIM_EARLY=1", "reclaim cedo (reforco)"),
    ("hash-8", "KLBF_TEXTURE_HASH_EVERY=8", "hash de textura mais frequente"),
    ("hash-32", "KLBF_TEXTURE_HASH_EVERY=32", "hash menos frequente"),
    ("share-55", "KLBF_TEXTURE_SHARE=55", "mais VRAM para copia de textura"),
    ("share-25", "KLBF_TEXTURE_SHARE=25", "menos VRAM para copia"),
    ("lazy-128", "KLBF_LAZY_COMPARE_MB=128", "comparacao mais larga"),
    ("lazy-32", "KLBF_LAZY_COMPARE_MB=32", "comparacao mais estreita"),
    ("no-coalesce", "KLBF_REFRESH_COALESCE=0", "sem coalescer refreshes"),
    ("no-narrow", "KLBF_LAZY_NARROW=0", "sem estreitar lazy"),
    ("no-priority", "KLBF_PRIORITY=0", "sem prioridade de processo"),
    ("no-apu", "KLBF_APU_ASYNC=0", "audio no fluxo principal (controle)"),
    ("workers-all", "VICTORY_DSTORAGE_WORKERS=all", "todos os nucleos no dstorage"),
    ("workers-half", "VICTORY_DSTORAGE_WORKERS=half", "metade dos nucleos"),
    ("deep-pool", "KLBF_SNAPSHOT_POOL_MB=512", "pool de snapshot maior"),
    ("pool-128", "KLBF_SNAPSHOT_POOL_MB=128", "pool de snapshot menor"),
]

LOD_SWEEP = {
    "KLBF_LOD_SCALE": ["0.3", "0.2", "0.15", "0.1", "0.05"],
    "KLBF_SMALL_CULL": ["3", "6", "10", "16"],
    "KLBF_VEHICLE_LOD_BIAS": ["1", "2", "3", "4"],
}

QUALITY_SWEEP = ["quality", "balanced", "performance", "ultraperformance"]


def now():
    return time.strftime("%Y-%m-%d %H:%M:%S")


def load_state():
    if os.path.exists(STATE_PATH):
        try:
            return json.load(open(STATE_PATH, encoding="utf-8"))
        except Exception:
            pass
    return {"stage": 1, "queue": [], "runs": 0, "no_gain": 0, "best": None,
            "history": [], "tried": [], "lod": {"KLBF_LOD_SCALE": "0.3",
                                               "KLBF_SMALL_CULL": "3",
                                               "KLBF_VEHICLE_LOD_BIAS": "1"},
            "quality": "quality", "resolution": "1920x1080"}


def save_state(st):
    json.dump(st, open(STATE_PATH, "w", encoding="utf-8"), indent=2, ensure_ascii=False)


def base_settings():
    return json.loads(json.dumps(BASE_PATCH))


def stage_candidates(st):
    """Gera a fila do estagio atual; devolve [] quando nao ha mais o que testar."""
    stage = st["stage"]
    best = st["best"] or {}
    best_opts = best.get("options", "")
    if stage == 1:
        return [
            {"label": "n01-base-native", "options": ""},
            {"label": "n02-detile", "options": "KLBF_GPU_DETILE=1"},
            {"label": "n03-card-lists", "options": "VICTORY_CARD_LISTS=1"},
            {"label": "n04-wide-first", "options": "KLBF_WIDE_FIRST=1"},
            {"label": "n05-lod-max", "options": LOD_MAX},
            {"label": "n06-lod-extremo", "options": LOD_EXT},
            {"label": "n07-sem-hooks", "options": "",
             "patch": {"performance": {"hooks": False, "texTrim": False}}},
            {"label": "n08-ultraperformance", "options": "",
             "patch": {"upscaling": {"quality": "ultraperformance"}}},
            {"label": "n09-720p-native", "options": "",
             "patch": {"video": {"resolution": "1280x720"},
                       "upscaling": {"quality": "native"}}},
        ]
    if stage == 2 or stage == 5:
        out = []
        used = set(best_opts.split())
        for name, flag, _why in POOL:
            if flag in used:
                continue
            out.append({"label": "g-%s" % name, "options": flag,
                        "note": "guloso sobre a melhor"})
        return out
    if stage == 3:
        out = []
        for key, values in LOD_SWEEP.items():
            current = st["lod"].get(key)
            for v in values:
                if v == current:
                    continue
                out.append({"label": "lod-%s-%s" % (key.replace("KLBF_", "").lower(), v),
                            "options": "%s=%s" % (key, v),
                            "lod": {"key": key, "value": v}})
        return out
    if stage == 4:
        # No perfil S o launcher NAO passa -Output nem preset de qualidade: o jogo roda
        # sempre em 1080p FSR Quality. Para testar resolucao de verdade e preciso o
        # perfil X, que envia -Output e -FsrQuality.
        return [
            {"label": "x-1080-quality", "options": "",
             "patch": {"game": {"edition": "X"}}},
            {"label": "x-720-native", "options": "",
             "patch": {"game": {"edition": "X"},
                       "video": {"resolution": "1280x720"},
                       "upscaling": {"quality": "native"}}},
            {"label": "x-936-native", "options": "",
             "patch": {"game": {"edition": "X"},
                       "video": {"resolution": "1664x936"},
                       "upscaling": {"quality": "native"}}},
        ]
    return []


def combine(best, cand):
    """Monta as flags efetivas: melhor + candidato (candidato vence duplicatas)."""
    base = (best or {}).get("options", "")
    parts = [p for p in base.split() if p]
    cand_parts = [p for p in (cand.get("options") or "").split() if p]
    cand_keys = {p.split("=")[0] for p in cand_parts}
    parts = [p for p in parts if p.split("=")[0] not in cand_keys]
    return " ".join(parts + cand_parts).strip()


def run_full(st, cand):
    """Executa de fato, com settings combinados (melhor + candidato)."""
    best = st["best"]
    opts = combine(best, cand)
    settings = base_settings()
    merged_patch = {}
    if best and best.get("patch"):
        battery.deep_merge(merged_patch, json.loads(json.dumps(best["patch"])))
    if cand.get("patch"):
        battery.deep_merge(merged_patch, json.loads(json.dumps(cand["patch"])))
    if merged_patch:
        battery.deep_merge(settings, json.loads(json.dumps(merged_patch)))
    length = cand.get("bench_length", "Short")
    settings["bench"] = {"length": length, "player": "auto"}
    settings["performance"]["launchOptions"] = opts
    print("\n--- %s | %s | bench %s" % (cand["label"], now(), length), flush=True)
    print("    flags: %s" % (opts or "(base)"), flush=True)

    battery.kill()
    time.sleep(6)
    before = battery.card_set()
    try:
        r = battery.post("/api/start", {"mode": "bench", "settings": settings,
                                        "benchLength": length, "benchPlayer": "auto"})
        print("    start ok (preset %s)" % r.get("preset"), flush=True)
    except Exception as exc:
        print("    START FALHOU: %r" % (exc,), flush=True)
        return {"label": cand["label"], "error": repr(exc)}

    deadline = time.time() + (1500 if length == "Medium" else 900)
    found = None
    while time.time() < deadline:
        time.sleep(5)
        new = [(f, os.path.getmtime(f)) for f in
               __import__("glob").glob(os.path.join(battery.CARDS, "*.json"))
               if os.path.basename(f) not in before]
        if new:
            new.sort(key=lambda x: x[1])
            found = new[-1][0]
            time.sleep(4)
            break
    battery.kill()
    time.sleep(4)
    if not found:
        print("    SEM CARTAO", flush=True)
        return {"label": cand["label"], "options": opts, "error": "sem cartao"}
    s = battery.summarize(found)
    s.update(label=cand["label"], options=opts, when=now())
    if merged_patch:
        s["patch"] = merged_patch
    print("    %.2f real | %.2f exibido | %s freezes | %.0f draws | GPU %.0f%% | CPU %.0f%%"
          % (s.get("avg") or 0, s.get("shown") or 0, s.get("freezes"),
             s.get("draws") or 0, s.get("gpu") or 0, s.get("cpu") or 0), flush=True)
    return s


def is_better(s, best):
    if not battery.valid(s):
        return False
    if best is None:
        return True
    return s["avg"] > best["avg"] + 0.7


def export_note(st):
    rows = [h for h in st["history"] if battery.valid(h)]
    rows.sort(key=lambda r: r["avg"], reverse=True)
    best = st["best"] or {}
    lines = [
        "---",
        "tipo: resultado",
        "area: benchmarks",
        "status: ativo",
        'resumo: "Ranking automático das rodadas do laço de 20 FPS; gerado por auto.py."',
        "tags: [gta6, benchmark, resultado, auto]",
        "aliases: [Resultados 20 FPS]",
        "atualizado: %s" % time.strftime("%Y-%m-%d"),
        "---",
        "",
        "# Meta 20 FPS Nativos — Resultados Automáticos",
        "",
        "> Gerado por `auto.py`. Todas as rodadas: Series S, 1080p, FSR 3.1 Quality,",
        "> **frame generation desligado**, 5 min, mesmo save. Meta: **20,0 FPS nativos**.",
        "",
        "## Estado",
        "",
        "- Rodadas executadas: **%d**" % st["runs"],
        "- Estágio atual: **%d**" % st["stage"],
        "- Rodadas sem ganho: **%d**" % st["no_gain"],
        "- Última atualização: %s" % now(),
        "",
        "## Melhor configuração até agora",
        "",
    ]
    if best:
        lines += [
            "**%s** — **%.2f FPS nativos** (1%% low %.2f, %s freezes, %.0f draws)" % (
                best["label"], best["avg"], best.get("low1") or 0,
                best.get("freezes"), best.get("draws") or 0),
            "",
            "```",
            best.get("options") or "(sem flags extras; perfil max do launcher)",
            "```",
            "",
        ]
        if best.get("patch"):
            lines += ["Ajustes de settings: `%s`" % json.dumps(best["patch"]), ""]
    else:
        lines += ["Ainda sem rodada válida.", ""]
    lines += [
        "## Ranking",
        "",
        "| Rodada | FPS real | 1% low | freezes | draws | GPU % | CPU % | VRAM MB |",
        "|---|---|---|---|---|---|---|---|",
    ]
    for r in rows:
        lines.append("| `%s` | **%.2f** | %.2f | %s | %.0f | %.0f | %.0f | %.0f |" % (
            r["label"], r["avg"], r.get("low1") or 0, r.get("freezes") or 0,
            r.get("draws") or 0, r.get("gpu") or 0, r.get("cpu") or 0,
            r.get("vram_peak") or 0))
    lines += ["", "## Histórico completo (ordem de execução)", "",
              "| # | Rodada | FPS real | freezes | draws | resultado |", "|---|---|---|---|---|---|"]
    for i, r in enumerate(st["history"], 1):
        res = "válida" if battery.valid(r) else "descartada"
        lines.append("| %d | `%s` | %s | %s | %s | %s |" % (
            i, r["label"], ("%.2f" % r["avg"]) if r.get("avg") is not None else "-",
            r.get("freezes") if r.get("freezes") is not None else "-",
            ("%.0f" % r["draws"]) if r.get("draws") else "-", res))
    lines += ["", "Ligado a [[Meta 20 FPS Nativos]] · [[Bateria de FPS e Estabilidade 2026-12-01]] · [[GTA 6]]."]
    os.makedirs(os.path.dirname(NOTE_PATH), exist_ok=True)
    with open(NOTE_PATH, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


def main():
    max_runs = int(sys.argv[1]) if len(sys.argv) > 1 else 40
    no_gain_stop = int(sys.argv[2]) if len(sys.argv) > 2 else 10
    st = load_state()
    print("=== auto | rodadas ja feitas: %d | melhor: %.2f ===" % (
        st["runs"], (st["best"] or {}).get("avg") or 0), flush=True)
    while st["runs"] < max_runs and st["no_gain"] < no_gain_stop:
        if st["best"] and st["best"]["avg"] >= TARGET:
            print("=== META ATINGIDA: %.2f FPS nativos ===" % st["best"]["avg"], flush=True)
            break
        if not st["queue"]:
            cands = [c for c in stage_candidates(st) if c["label"] not in st["tried"]]
            if not cands:
                if st["stage"] >= 5:
                    print("=== estagios esgotados ===", flush=True)
                    break
                st["stage"] += 1
                print("=== avancando para o estagio %d ===" % st["stage"], flush=True)
                save_state(st)
                continue
            st["queue"] = cands
        cand = st["queue"].pop(0)
        st["tried"].append(cand["label"])
        s = run_full(st, cand)
        st["runs"] += 1
        st["history"].append(s)
        if s.get("error"):
            save_state(st)
            print("    (erro, seguindo)", flush=True)
            continue
        if not battery.valid(s) and not cand.get("retried"):
            cand["retried"] = True
            st["queue"].insert(0, cand)
            print("    (rodada invalida, repetindo uma vez)", flush=True)
            save_state(st)
            continue
        if is_better(s, st["best"]):
            if not cand.get("confirm"):
                conf = dict(cand)
                conf["label"] = cand["label"] + "-conf"
                conf["confirm"] = True
                conf["bench_length"] = "Medium"
                st["queue"].insert(0, conf)
                st["pending"] = {"label": cand["label"], "avg": s["avg"],
                                 "freezes": s.get("freezes")}
                save_state(st)
                print("    candidato acima da margem; confirmando com 15 min", flush=True)
                continue
            st["best"] = s
            st["no_gain"] = 0
            s["stage"] = st["stage"]
            json.dump(st["best"], open(BEST_PATH, "w", encoding="utf-8"),
                      indent=2, ensure_ascii=False)
            print("    ** NOVO MELHOR CONFIRMADO: %.2f FPS nativos **" % s["avg"], flush=True)
        else:
            st["no_gain"] += 1
        # aprende com a varredura de LOD
        if cand.get("lod") and battery.valid(s):
            st["lod"][cand["lod"]["key"]] = cand["lod"]["value"]
        save_state(st)
        export_note(st)
    export_note(st)
    best = st["best"] or {}
    print("\n=== FIM | %d rodadas | melhor %.2f FPS nativos (%s) ===" % (
        st["runs"], best.get("avg") or 0, best.get("label")), flush=True)


if __name__ == "__main__":
    main()
