"""Compara Series S vs Series X: mesma config, mesmo save, benchmark de 5 min."""
import subprocess, os, glob, json, time, urllib.request

BASE = "http://127.0.0.1:8765"
CARDS = r"C:\Users\Swary\Downloads\GTA 6\KLBF-Lab-win64\bench-results"
OPTS = ("KLBF_TEXTURE_SHARE=40 KLBF_FAST_RECORD=1 KLBF_TEXTURE_HASH_EVERY=16 "
        "KLBF_RECLAIM_EARLY=1 VICTORY_ASK_EARLY=1")


def post(path, body):
    req = urllib.request.Request(
        BASE + path,
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json"}, method="POST")
    return json.load(urllib.request.urlopen(req, timeout=15))


def cards():
    out = []
    for f in glob.glob(os.path.join(CARDS, "*.json")):
        try:
            d = json.load(open(f, encoding="utf-8-sig"))
            if d.get("player") == "html-launcher":
                out.append((f, d))
        except Exception:
            pass
    return sorted(out, key=lambda x: os.path.getmtime(x[0]))


def kill():
    subprocess.run(["taskkill", "/F", "/IM", "victory.exe"], capture_output=True)
    subprocess.run(["powershell", "-NoProfile", "-Command",
                    "Get-CimInstance Win32_Process -Filter \"name='powershell.exe'\" | "
                    "Where-Object { $_.CommandLine -match 'launch-session|play.ps1' } | "
                    "ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"], capture_output=True)


results = []
for label, is_s in [("S-series-s", True), ("X-series-x", False)]:
    print(f"\n=== INICIO {label} {time.strftime('%H:%M:%S')} ===", flush=True)
    kill()
    before = {os.path.basename(f) for f, _ in cards()}
    post("/api/start", {"mode": "bench", "options": OPTS, "profile": "estavel",
                        "presetS": is_s, "fg": True})
    deadline = time.time() + 480
    found = None
    while time.time() < deadline:
        time.sleep(5)
        new = [(f, d) for f, d in cards() if os.path.basename(f) not in before]
        if new:
            found = new[-1]
            break
    if found:
        f, d = found
        r = {"label": label, "serial": d.get("serial"), "avg": d["fps"]["avg"],
             "median": d["fps"]["median"], "shown": d["fps_shown"]["avg"],
             "freezes": d.get("freezes_over_200ms"), "draws": d["settings"].get("draws_per_frame"),
             "share": d.get("share", "")}
        results.append(r)
        print(f"  {r}", flush=True)
    else:
        print("  SEM CARTAO", flush=True)
    kill()
    time.sleep(3)

json.dump(results, open(r"C:\Users\Swary\Downloads\gta6-rx7600-optimization-main\s-vs-x.json",
                        "w", encoding="utf-8"), indent=2, ensure_ascii=False)
print("\nDONE", flush=True)
