"""Laco de auto-aprimoramento: mede candidatos, guarda o melhor, repete.

Meta declarada pelo dono: 20 FPS NATIVOS (frame generation desligado) estaveis,
com o minimo de drops.

Regras:
- toda rodada e Series S, 1080p, FSR 3.1 Quality, FG DESLIGADO (mede o nativo);
- 5 min, mesmo save, uma variavel por rodada;
- rodada so vale se completou (battery.valid);
- melhor = maior FPS real medio; empate (< 0,3) desempata por menos freezes;
- estado persistido em best-config.json; historico em battery-results.json.

Uso: python optimize.py <ciclo>
"""
import json
import os
import sys
import time

import battery

TARGET = 20.0
BEST = os.path.join(battery.ROOT, "best-config.json")
REPORT = os.path.join(battery.ROOT, "optimize-report.md")

# Base do ciclo: mesma do battery.py, mas sem frame generation.
SETTINGS = json.loads(json.dumps(battery.SETTINGS))
SETTINGS["upscaling"]["frameGen"] = "off"

LOD = "KLBF_LOD_SCALE=0.15 KLBF_SMALL_CULL=6 KLBF_VEHICLE_LOD_BIAS=3"

# (rotulo, flags extras, ajustes de settings)
CICLOS = {
    "1": [
        ("n01-base-native", "", {}),
        ("n02-detile", "KLBF_GPU_DETILE=1", {}),
        ("n03-card-lists", "VICTORY_CARD_LISTS=1", {}),
        ("n04-wide-first", "KLBF_WIDE_FIRST=1", {}),
        ("n05-lod-max", LOD, {}),
        ("n06-lod-extremo", "KLBF_LOD_SCALE=0.05 KLBF_SMALL_CULL=16 KLBF_VEHICLE_LOD_BIAS=4", {}),
        ("n07-sem-hooks", "", {"performance": {"hooks": False, "texTrim": False}}),
        ("n08-ultraperformance", "", {"upscaling": {"quality": "ultraperformance"}}),
        ("n09-720p-native", "", {"video": {"resolution": "1280x720"},
                                 "upscaling": {"quality": "native"}}),
    ],
    "2": [
        # preenchido depois: repete o vencedor do ciclo 1 e soma uma variavel nova
        ("m00-confirmar", "", {}),
    ],
}


def load_results():
    if os.path.exists(battery.OUT):
        try:
            return json.load(open(battery.OUT, encoding="utf-8"))
        except Exception:
            return []
    return []


def load_best():
    if os.path.exists(BEST):
        try:
            return json.load(open(BEST, encoding="utf-8"))
        except Exception:
            pass
    return None


def effective(results, best):
    """Rodada efetiva: a do ciclo atual, ou a melhor ja registrada."""
    return results or ([best] if best else [])


def main():
    ciclo = sys.argv[1] if len(sys.argv) > 1 else "1"
    cands = CICLOS[ciclo]
    results = load_results()
    best = load_best()
    print("=== ciclo %s | %d candidatos | melhor atual: %s" %
          (ciclo, len(cands), (best or {}).get("avg")), flush=True)
    for label, extra, patch in cands:
        settings = json.loads(json.dumps(SETTINGS))
        for k, v in patch.items():
            battery.deep_merge(settings, {k: v})
        s = battery.run_one(label, extra, patch)
        if extra:
            s["extra"] = extra
        s["lote"] = "c" + ciclo
        s["when"] = time.strftime("%Y-%m-%d %H:%M:%S")
        results.append(s)
        json.dump(results, open(battery.OUT, "w", encoding="utf-8"),
                  indent=2, ensure_ascii=False)
        if battery.valid(s):
            if best is None or s["avg"] > best["avg"] + 0.3 or (
                    abs(s["avg"] - best["avg"]) <= 0.3 and
                    (s.get("freezes") or 9999) < (best.get("freezes") or 9999)):
                best = s
                json.dump(best, open(BEST, "w", encoding="utf-8"),
                          indent=2, ensure_ascii=False)
                print("  ^ novo melhor: %.2f real (%.2f exibido, %s freezes)" %
                      (s["avg"], s.get("shown") or 0, s.get("freezes")), flush=True)
            if s["avg"] >= TARGET:
                print("  META ATINGIDA: %.2f FPS nativos" % s["avg"], flush=True)
                break
    else:
        print("  ciclo concluido sem atingir a meta", flush=True)

    ciclo_results = [r for r in results if r.get("lote") == "c" + ciclo and battery.valid(r)]
    ciclo_results.sort(key=lambda r: r["avg"], reverse=True)
    with open(REPORT, "w", encoding="utf-8") as f:
        f.write("# Ciclo %s — FPS nativos (FG desligado)\n\n" % ciclo)
        f.write("| Rodada | FPS real | 1%% low | freezes | draws | GPU %% | CPU thread %% | VRAM pico |\n")
        f.write("|---|---|---|---|---|---|---|---|\n")
        for r in ciclo_results:
            f.write("| `%s` | %.2f | %.2f | %s | %.0f | %.0f | %.0f | %.0f |\n" % (
                r["label"], r["avg"], r.get("low1") or 0, r.get("freezes") or 0,
                r.get("draws") or 0, r.get("gpu") or 0, r.get("cpu") or 0,
                r.get("vram_peak") or 0))
        f.write("\nMelhor do ciclo: `%s` — %.2f FPS nativos.\n" %
                ((ciclo_results[0]["label"], ciclo_results[0]["avg"]) if ciclo_results else ("-", 0)))
    print("\n=== ranking ciclo %s ===" % ciclo, flush=True)
    for r in ciclo_results:
        print("  %-22s %6.2f real  %4s freezes  %7.0f draws" %
              (r["label"], r["avg"], r.get("freezes"), r.get("draws") or 0), flush=True)


if __name__ == "__main__":
    main()
