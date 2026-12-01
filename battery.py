"""Bateria automatica: mesmo save, mesma cena, 5 min por rodada, uma variavel por vez.

Base: Series S, 1080p, FSR 3.1 Quality, FG FSR x2, borderless, perfil max (5 flags do C7).
Cada rodada adiciona apenas um conjunto de flags em cima da base.

Uso:  python battery.py [nome-do-lote]
Saida: battery-results.json (incremental) + stdout.
"""
import glob
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

# console do PowerShell usa cp1252: sem isto, um "→" no resumo derruba o lote
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass

BASE = "http://127.0.0.1:8765"
ROOT = os.path.dirname(os.path.abspath(__file__))
CARDS = os.path.join(ROOT, "KLBF-Lab-win64", "bench-results")
OUT = os.path.join(ROOT, "battery-results.json")

SETTINGS = {
    "game": {"edition": "S", "start": "menu"},
    "video": {"resolution": "1920x1080", "display": "borderless", "fpsCap": 0,
              "lowLatency": False},
    "upscaling": {"upscaler": "fsr", "fsrVersion": "3.1", "quality": "quality",
                  "frameGen": "fsr"},
    "performance": {"profile": "max", "hooks": True, "texTrim": True,
                    "memory": "normal", "launchOptions": ""},
    "bench": {"length": "Short", "player": "battery"},
}

# (rotulo, flags extras, ajustes de settings)
LOTES = {
    "a": [
        ("base-max", "", {}),
        ("lod-agressivo", "KLBF_LOD_SCALE=0.15 KLBF_SMALL_CULL=6 KLBF_VEHICLE_LOD_BIAS=3", {}),
        ("card-lists", "VICTORY_CARD_LISTS=1", {}),
        ("wide-first", "KLBF_WIDE_FIRST=1", {}),
        ("gpu-detile", "KLBF_GPU_DETILE=1", {}),
        ("relay1", "VICTORY_RELAY=1", {}),
    ],
    "b": [
        ("sem-fg", "", {"upscaling": {"frameGen": "off"}}),
        ("pool-gate", "KLBF_POOL_GATE=1", {}),
        ("pressure-levels", "KLBF_PRESSURE_LEVELS=1", {}),
        ("8gb-safe", "KLBF_8GB_SAFE=1", {}),
        ("balanced", "KLBF_LOD_SCALE=0.15 KLBF_SMALL_CULL=6 KLBF_VEHICLE_LOD_BIAS=3 KLBF_POOL_GATE=1", {}),
        ("upscaling-performance", "", {"upscaling": {"quality": "performance"}}),
    ],
}


def deep_merge(dst, src):
    for k, v in src.items():
        if isinstance(v, dict) and isinstance(dst.get(k), dict):
            deep_merge(dst[k], v)
        else:
            dst[k] = v
    return dst


def post(path, body):
    req = urllib.request.Request(
        BASE + path, data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"}, method="POST")
    return json.load(urllib.request.urlopen(req, timeout=30))


def get(path):
    return json.load(urllib.request.urlopen(BASE + path, timeout=20))


def card_set():
    return {os.path.basename(f) for f in glob.glob(os.path.join(CARDS, "*.json"))}


def kill():
    subprocess.run(["taskkill", "/F", "/IM", "victory.exe"], capture_output=True)
    subprocess.run(["taskkill", "/F", "/IM", "game_scarlett_master.exe"], capture_output=True)
    try:
        post("/api/stop", {})
    except Exception:
        pass


def summarize(f):
    d = json.load(open(f, encoding="utf-8-sig"))
    return {
        "card": os.path.basename(f),
        "serial": d.get("serial"),
        "avg": d.get("fps", {}).get("avg"),
        "median": d.get("fps", {}).get("median"),
        "min": d.get("fps", {}).get("min"),
        "low1": d.get("fps", {}).get("low_1pct"),
        "shown": d.get("fps_shown", {}).get("avg"),
        "freezes": d.get("freezes_over_200ms"),
        "draws": d.get("settings", {}).get("draws_per_frame"),
        "gpu": d.get("gpu_busy_pct"),
        "cpu": d.get("cpu_busiest_thread_pct"),
        "vram_peak": d.get("vram_peak_mb"),
        "ram_peak": d.get("ram_peak_mb"),
        "duration": d.get("duration_s"),
        "fg": d.get("settings", {}).get("frame_generation_name"),
        "res": d.get("settings", {}).get("resolution"),
        "profile": d.get("settings", {}).get("profile"),
        "reason": d.get("reason"),
        "stamp": d.get("stamp"),
    }


def run_one(label, extra, patch):
    print("\n=== %s | inicio %s ===" % (label, time.strftime("%H:%M:%S")), flush=True)
    kill()
    time.sleep(6)
    before = card_set()
    settings = deep_merge(json.loads(json.dumps(SETTINGS)), patch)
    if extra:
        settings["performance"]["launchOptions"] = extra
    body = {"mode": "bench", "settings": settings, "benchLength": "Short",
            "benchPlayer": "battery"}
    try:
        r = post("/api/start", body)
        print("  start ok: preset=%s player=%s" % (r.get("preset"), r.get("firstRun")), flush=True)
    except urllib.error.HTTPError as exc:
        msg = exc.read().decode("utf-8", "replace")
        print("  START RECUSADO: %s %s" % (exc.code, msg[:400]), flush=True)
        return {"label": label, "error": "start %s %s" % (exc.code, msg[:200])}
    except Exception as exc:
        print("  START FALHOU: %r" % (exc,), flush=True)
        return {"label": label, "error": repr(exc)}

    deadline = time.time() + 900
    found = None
    last_note = 0
    while time.time() < deadline:
        time.sleep(5)
        new = [(f, os.path.getmtime(f)) for f in
               glob.glob(os.path.join(CARDS, "*.json"))
               if os.path.basename(f) not in before]
        if new:
            new.sort(key=lambda x: x[1])
            found = new[-1][0]
            # espera o txt/png do mesmo serial terminarem de ser escritos
            time.sleep(4)
            break
        if time.time() - last_note > 60:
            last_note = time.time()
            try:
                st = get("/api/status")
                print("  ...%s running=%s" % (time.strftime("%H:%M:%S"), st.get("running")), flush=True)
            except Exception:
                pass
    kill()
    time.sleep(4)
    if not found:
        print("  SEM CARTAO", flush=True)
        return {"label": label, "extra": extra, "error": "sem cartao"}
    s = summarize(found)
    s["label"] = label
    s["extra"] = extra
    print("  %s" % json.dumps({k: s[k] for k in ("avg", "shown", "median", "low1",
                                                 "freezes", "draws", "gpu", "cpu",
                                                 "vram_peak", "ram_peak", "fg", "res",
                                                 "reason")}), flush=True)
    return s


def valid(r):
    """Rodada so conta se completou os 5 min com numeros reais."""
    if (r.get("avg") or 0) <= 0.5:
        return False
    return not str(r.get("reason") or "").startswith("PARTIAL")


def main():
    lote = sys.argv[1] if len(sys.argv) > 1 else "a"
    runs = LOTES[lote]
    results = []
    if os.path.exists(OUT):
        try:
            results = json.load(open(OUT, encoding="utf-8"))
        except Exception:
            results = []
    done = {r.get("label") for r in results
            if r.get("lote") == lote and valid(r)}
    for label, extra, patch in runs:
        if label in done:
            print("== %s: ja medido, pulando ==" % label, flush=True)
            continue
        s = run_one(label, extra, patch)
        s["lote"] = lote
        s["when"] = time.strftime("%Y-%m-%d %H:%M:%S")
        results.append(s)
        json.dump(results, open(OUT, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
    print("\n=== LOTE %s CONCLUIDO ===" % lote, flush=True)
    for s in results:
        if s.get("lote") == lote and s.get("avg") is not None:
            print("  %-22s real %6.2f  exibido %6.2f  freezes %4s  draws %7.1f"
                  % (s["label"], s["avg"], s.get("shown") or 0, s.get("freezes"), s.get("draws") or 0),
                  flush=True)


if __name__ == "__main__":
    main()
