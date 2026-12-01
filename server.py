"""Backend local do launcher. Escuta apenas em 127.0.0.1.

Endpoints:
  GET  /api/status          -> estado do jogo, perfil ativo, ultimas linhas de log
  POST /api/start           -> inicia jogo ou benchmark  {mode, options, preset, fg}
  POST /api/stop            -> encerra o jogo
  GET  /api/cards           -> cartoes de benchmark salvos
  GET  /api/options         -> catalogo de flags
  GET  /api/hardware        -> GPU / CPU / RAM
"""
import os, json, glob, csv, subprocess, threading, time, re
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs
from datetime import datetime

ROOT = os.path.dirname(os.path.abspath(__file__))
KLBF = os.environ.get("KLBF_DIR", ROOT)
SETTINGS = os.path.join(os.environ.get("KLBF_HOME", os.path.expanduser("~/Saved Games/KLBF Lab")), "launcher", "settings.json")
LOGDIR = os.path.join(os.environ.get("KLBF_HOME", os.path.expanduser("~/Saved Games/KLBF Lab")), "logs")
CARDS = os.path.join(KLBF, "bench-results")
PROFILE = os.path.join(ROOT, "active-profile.json")
PRESET_FILE = os.path.join(ROOT, "active-preset.json")
PORT = int(os.environ.get("LAUNCHER_PORT", "8765"))
LOGROOT = os.path.join(ROOT, "logs")
LOGCONFIG = os.path.join(ROOT, "log-config.json")
LOGKINDS = ("errors", "events", "metrics", "general")

_state = {"proc": None, "mode": "", "started": None, "cmd": "", "log": "", "session": ""}
_lock = threading.Lock()
_log_state = {"enabled": False, "files": {}, "offset": 0, "path": "", "session": "", "last_sample": 0, "cpu_prev": None}

OPTIONS = [
    {"k":"KLBF_TEXTURE_SHARE","v":"40","risk":"safe","tier":"geral",
     "label":"Textura na VRAM","desc":"Mais texturas ficam na VRAM em vez de memória compartilhada. Ganho medido em RX 7600 8 GB; teste no seu hardware."},
    {"k":"KLBF_FAST_RECORD","v":"1","risk":"safe","tier":"geral",
     "label":"Gravação rápida","desc":"Menos retenção nas threads de gravação. Ganho de ~26% no Xeon 8c/16t; seu resultado pode variar."},
    {"k":"VICTORY_ASK_EARLY","v":"1","risk":"exp","tier":"geral",
     "label":"Write-check antecipado","desc":"Checa escritas em fatias durante a gravação. Maior ganho medido na RX 7600; experimental."},
    {"k":"KLBF_RECLAIM_EARLY","v":"1","risk":"exp","tier":"memoria",
     "label":"Reclaim antecipado","desc":"Libera memória antes do teto de shared GPU. Ajuda especialmente em 8–16 GB de RAM."},
    {"k":"KLBF_TEXTURE_HASH_EVERY","v":"16","risk":"exp","tier":"geral",
     "label":"Hash de textura 16","desc":"Menos hash por frame; pode atrasar texturas em vídeos/telas. Compare no seu jogo."},
    {"k":"VICTORY_TEXTURE_MIP_DROP","v":"1","risk":"exp","tier":"vram",
     "label":"Mip drop 1","desc":"Menos VRAM, texturas mais suaves. Útil em placas de 8 GB; desligue se notar perda de nitidez."},
    {"k":"KLBF_OWNERLESS_VIEWS","v":"1048576","risk":"safe","tier":"estabilidade",
     "label":"Limite de views órfãs","desc":"Evita vazamento de views em sessões longas. Padrão do launcher; incluído para facilitar o A/B."},
    {"k":"KLBF_EXACT_TRIM","v":"1","risk":"safe","tier":"memoria",
     "label":"Trim exato","desc":"Libera cópias de views ociosas após 60 s. Menos RAM, com custo de recopiar sob demanda."},
    {"k":"KLBF_GPU_DETILE","v":"1","risk":"exp","tier":"amd",
     "label":"Detiling na GPU","desc":"Move a conversão de texturas da CPU para a GPU. Pode ajudar em CPU limitada; medido sem ganho consistente na RX 7600."},
    {"k":"KLBF_WIDE_FIRST","v":"1","risk":"exp","tier":"vram",
     "label":"Preparação primeiro","desc":"Prioriza a thread de preparação sobre cópias. Pensado para placas de 8–12 GB."},
    {"k":"VICTORY_CARD_LISTS","v":"1","risk":"exp","tier":"geral",
     "label":"Listas de cópias","desc":"Rastreia cópias alteradas em vez de varrer todas. Sem ganho medido na RX 7600."},
    {"k":"KLBF_BORDERLESS","v":"1","risk":"safe","tier":"video",
     "label":"Tela cheia sem borda","desc":"Ocupa a tela toda sem mudar de modo no Windows. Alternativa: janela."},
    {"k":"KLBF_WINDOW_MONITOR","v":"0","risk":"safe","tier":"video",
     "label":"Monitor","desc":"Monitor onde a janela abre, na ordem em que o Windows lista. 0 = principal."},
]

NOTES = [
    {"t":"VICTORY_THIN","d":"Em RX 7600 8 GB + Xeon causou command lists inválidas (~7 min). Em outras máquinas pode ser útil — teste por sua conta e risco."},
    {"t":"VICTORY_STALE_TEXTURES=overlap","d":"Regra mais ampla de views obsoletas: nas nossas medições piorou a imagem. Pode comportar-se diferente em outro driver/GPU."},
    {"t":"KLBF_TEXTURE_MAX_DIM","d":"Corta níveis de detalhe. Reduz VRAM, mas produziu glitches aqui. Compare visualmente no seu hardware."},
    {"t":"KLBF_REBAR_DIRECT","d":"Requer Resizable BAR/SAM. Útil em placas de 16 GB segundo o upstream; não testado aqui em 8 GB."},
]

BASE = [
    "KLBF_SHRINK_KEPT=0","KLBF_SNAPSHOT_POOL_MB=256","VICTORY_STAGING_REST_MS=250",
    "KLBF_BUFFER_POOL=1","KLBF_DSTORAGE_CACHE_MB=0","VICTORY_DSTORAGE_STAGING_MB=128",
    "VICTORY_MEMORY_MAP=0","KLBF_PRIORITY=1","VICTORY_AFFINITY=free",
    "VICTORY_DSTORAGE_WORKERS=physical","KLBF_WC_HOST_SKIP=1","KLBF_LAZY_COMPARE_MB=64",
    "KLBF_LAZY_NARROW=1","VICTORY_CLEAN_STAMP=1","KLBF_REFRESH_COALESCE=1",
    "VICTORY_AHEAD_SEARCH=1","KLBF_APU_ASYNC=1","KLBF_LOD_SCALE=0.3",
    "KLBF_SMALL_CULL=3","KLBF_VEHICLE_LOD_BIAS=1"
]

PROFILES = {
    "estavel": {"name":"Estável", "tag":"RECOMENDADO",
        "on":["KLBF_TEXTURE_SHARE","KLBF_FAST_RECORD"], "off":[]},
    "max": {"name":"Máximo medido", "tag":"MAIS FPS",
        "on":["KLBF_TEXTURE_SHARE","KLBF_FAST_RECORD","VICTORY_ASK_EARLY",
              "KLBF_RECLAIM_EARLY","KLBF_TEXTURE_HASH_EVERY"], "off":[]},
    "original": {"name":"Original", "tag":"BASELINE",
        "on":["VICTORY_THIN"], "off":["KLBF_TEXTURE_SHARE","KLBF_FAST_RECORD"]},
}


def options_for(profile, overrides=None):
    p = PROFILES.get(profile, PROFILES["estavel"])
    d = {}
    for x in BASE:
        k, _, v = x.partition("=")
        d[k] = v
    for o in OPTIONS:
        if o["risk"] == "bad":
            continue
        if o["k"] in p["on"]:
            d[o["k"]] = o["v"]
    for k in p["off"]:
        d.pop(k, None)
    if overrides:
        for k, v in overrides.items():
            if v in (None, "", False):
                d.pop(k, None)
            else:
                d[k] = str(v)
    return " ".join(f"{k}={v}" for k, v in d.items() if v != "")


# ---------------- Coletores de log ----------------

def logs_config():
    cfg = {k: False for k in LOGKINDS}
    try:
        if os.path.exists(LOGCONFIG):
            cfg.update(json.load(open(LOGCONFIG, encoding="utf-8-sig")))
    except Exception:
        pass
    return cfg


def save_logs_config(cfg):
    json.dump({k: bool(cfg.get(k, False)) for k in LOGKINDS},
              open(LOGCONFIG, "w", encoding="utf-8"), indent=2)


ERROR_RE = re.compile(
    r'ERROR|first-chance|unhandled exception|host GPU failure|device removed|'
    r'exit code -|0xc0000005|0x8007000E|0x80070057|E_OUTOFMEMORY|E_INVALIDARG|'
    r'a read of the title\'s failed|emergency reclaim', re.I)

EVENT_RE = re.compile(
    r'KLBF summary \||KLBF Lab Bench|bench finished|title suspended|'
    r'upscaler choice|frame generation|shader|pipelines pending|'
    r'memory housekeeping: card|texture blocks|texture trim|slot evict|'
    r'console |profile |Settings:|saves backed up|cache ready|'
    r'first start|pre-release|component|installed|downloaded|'
    r'game exited|emergency reclaim|slot-evict|stale|mismatch|refused', re.I)

METRIC_RES = [
    ("memtrend", re.compile(
        r'KLBF memory trend \| t=([^|]+) \| RAM process (\d+) MB \| VRAM (\d+) MB \| '
        r'shared (\d+) MB \| fps ([\d.]+) \| (\S+)')),
    ("card", re.compile(
        r'memory housekeeping: card (\d+) MB in use \(([^)]+)\) of (\d+) MB '
        r'\(high (\d+) MB, low (\d+) MB\)')),
    ("busy", re.compile(r'the card\'s clock per frame:.*?the card about (\d+)% busy')),
    ("fps", re.compile(r'(\d+\.\d+) fps,(?:.*?(\d+) draws/frame)?')),
    ("framegen", re.compile(r'frames rendered and frames shown.*?real=([\d.]+) presented=([\d.]+)')),
]


def classify(line):
    """Devolve dict de metricas quando a linha e de metrica, senao None."""
    for name, rx in METRIC_RES:
        m = rx.search(line)
        if m:
            return {"kind": name, "values": [v for v in m.groups() if v is not None]}
    return None


def perf_sample(prev):
    """Amostra CPU/RAM do victory.exe por Get-Process. Devolve (dict, novo_prev)."""
    try:
        out = subprocess.run(
            ["powershell", "-NoProfile", "-Command",
             "$p=Get-Process victory -ErrorAction SilentlyContinue | Select-Object -First 1; "
             "if($p){ '{0} {1} {2}' -f $p.Id, $p.CPU.ToString('F3',[cultureinfo]::InvariantCulture), "
             "[math]::Round($p.WorkingSet64/1MB) }"],
            capture_output=True, text=True, errors="replace", timeout=8).stdout.strip()
        parts = out.split()
        if len(parts) < 3:
            return None, prev
        pid, seconds, ws = int(parts[0]), float(parts[1]), int(parts[2])
        cpu = None
        if prev and prev[2] == pid and seconds > prev[0]:
            elapsed = time.time() - prev[1]
            cores = os.cpu_count() or 1
            if elapsed > 0:
                cpu = round((seconds - prev[0]) / elapsed / cores * 100, 1)
        return {"cpu_pct": cpu, "ram_proc_mb": ws}, (seconds, time.time(), pid)
    except Exception:
        return None, prev


def begin_log_session():
    cfg = logs_config()
    if not any(cfg.values()):
        _log_state.update(enabled=False, files={}, offset=0, path="", session="", cpu_prev=None)
        return None
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    sid = f"{stamp}_{_state.get('mode') or 'session'}"
    files = {}
    for kind in LOGKINDS:
        if not cfg.get(kind):
            continue
        d = os.path.join(LOGROOT, kind)
        os.makedirs(d, exist_ok=True)
        p = os.path.join(d, f"{sid}.log")
        with open(p, "w", encoding="utf-8") as f:
            f.write(f"# sessao {sid} | iniciada {datetime.now().isoformat(timespec='seconds')}\n")
        files[kind] = p
    _log_state.update(enabled=True, files=files, offset=0, path="", session=sid,
                      last_sample=0, cpu_prev=None)
    return sid


def write_log(kind, text):
    p = _log_state["files"].get(kind)
    if not p:
        return
    try:
        with open(p, "a", encoding="utf-8") as f:
            f.write(text.rstrip("\r\n") + "\n")
    except Exception:
        pass


def log_collector():
    """Thread: acompanha o run log e distribui linhas pelos arquivos ativados."""
    while _log_state["enabled"]:
        time.sleep(1)
        path = _state.get("log")
        if not path:
            with _lock:
                path = _state.get("log")
        if not path or not os.path.exists(path):
            continue
        if _log_state["path"] != path:
            _log_state["path"] = path
            _log_state["offset"] = 0
        try:
            with open(path, "rb") as f:
                f.seek(_log_state["offset"])
                chunk = f.read()
                _log_state["offset"] = f.tell()
        except Exception:
            continue
        for raw in chunk.decode("utf-8", "replace").splitlines():
            line = raw.strip()
            if not line:
                continue
            write_log("general", line)
            if ERROR_RE.search(line):
                write_log("errors", line)
            if EVENT_RE.search(line):
                write_log("events", line)
            met = classify(line)
            if met:
                write_log("metrics", f"{met['kind']}\t" + "\t".join(met["values"]))
        # amostra de CPU/RAM a cada 10 s
        if time.time() - _log_state["last_sample"] >= 10:
            s, prev = perf_sample(_log_state["cpu_prev"])
            _log_state["cpu_prev"] = prev
            _log_state["last_sample"] = time.time()
            if s:
                write_log("metrics", "proc\tcpu_pct={cpu_pct}\tram_proc_mb={ram_proc_mb}".format(**s))


def log_sessions():
    out = {}
    for kind in LOGKINDS:
        d = os.path.join(LOGROOT, kind)
        out[kind] = []
        if os.path.isdir(d):
            for f in sorted(glob.glob(os.path.join(d, "*.log")), key=os.path.getmtime, reverse=True):
                out[kind].append({"name": os.path.basename(f), "size": os.path.getsize(f),
                                  "mtime": os.path.getmtime(f)})
    return out


def hardware():
    def wmic(q, fields):
        try:
            out = subprocess.run(["wmic"] + q.split() + ["get", fields], capture_output=True,
                                 text=True, errors="replace", timeout=8).stdout
            lines = [l.strip() for l in out.splitlines() if l.strip()]
            return [l for l in lines[1:] if l and not set(l) <= set("- ")] or []
        except Exception:
            return []
    gpus = wmic("path win32_VideoController", "Name")
    gpu = next((g for g in gpus if "AMD" in g.upper() or "NVIDIA" in g.upper() or "Radeon" in g),
               gpus[0] if gpus else "")
    ram = wmic("computersystem", "TotalPhysicalMemory")
    ram_gb = round(int(ram[0]) / 1073741824, 1) if ram and ram[0].isdigit() else 0
    return {"gpu": gpu, "cpu": wmic("cpu", "Name"), "ram_gb": ram_gb}


def cards():
    out = []
    for f in glob.glob(os.path.join(CARDS, "*.json")):
        try:
            d = json.load(open(f, encoding="utf-8-sig"))
            out.append({"serial": d.get("serial"), "date": d.get("date"),
                        "player": d.get("player", ""), "avg": d.get("fps", {}).get("avg"),
                        "median": d.get("fps", {}).get("median"),
                        "shown": d.get("fps_shown", {}).get("avg"),
                        "freezes": d.get("freezes_over_200ms")})
        except Exception:
            pass
    return sorted(out, key=lambda x: x.get("date") or "")


def tail(path, n=60):
    if not path or not os.path.exists(path):
        return []
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - 200000))
            text = f.read().decode("utf-8", "replace")
        return text.splitlines()[-n:]
    except Exception:
        return []


def latest_run_log():
    fs = glob.glob(os.path.join(LOGDIR, "run-*.log"))
    if not fs:
        return None
    f = max(fs, key=os.path.getmtime)
    if _state.get("started") and os.path.getmtime(f) < _state["started"] - 5:
        return None
    return f


def status():
    with _lock:
        p = _state["proc"]
        running = p is not None and p.poll() is None
        log = _state.get("log") or latest_run_log()
        lines = tail(log, 80)
        fps = []
        for l in lines:
            m = re.search(r"(\d+\.\d+) fps,.*?(\d+) draws/frame", l)
            if m:
                fps.append({"fps": float(m.group(1)), "draws": int(m.group(2))})
        return {"running": running, "mode": _state.get("mode") if running else None,
                "started": _state.get("started"), "log": os.path.basename(log) if log else None,
                "lines": lines[-45:], "fps": fps[-40:],
                "session": _state.get("session") or (_log_state.get("session") if _log_state["enabled"] else ""),
                "logging": {k: k in _log_state["files"] for k in LOGKINDS} if _log_state["enabled"] else {},
                "exit": p.poll() if p and not running else None,
                "profile": json.load(open(PROFILE)) if os.path.exists(PROFILE) else {"id":"estavel"},
                "preset": active_preset()}


def active_preset():
    """Perfil de console ativo (S = Series S, X = Series X). Padrão: S."""
    try:
        if os.path.exists(PRESET_FILE):
            v = json.load(open(PRESET_FILE, encoding="utf-8")).get("preset")
            if v in ("S", "X"):
                return v
    except Exception:
        pass
    return "S"


def cache_ready():
    home = os.environ.get("KLBF_HOME", os.path.expanduser("~/Saved Games/KLBF Lab"))
    cache = os.path.join(home, "cache")
    early = os.path.join(cache, "pipelines", "early-pipelines.txt")
    try:
        return os.path.exists(early) and len(open(early, encoding="utf-8", errors="replace").read().splitlines()) >= 1000
    except Exception:
        return False


def start(mode, opts, preset, fg):
    stop()
    if mode == "bench" and not cache_ready():
        mode = "play"   # primeiro start precisa traduzir shaders e construir efeitos
    preset = preset if preset in ("S", "X") else active_preset()
    json.dump({"preset": preset}, open(PRESET_FILE, "w", encoding="utf-8"))
    switches = ["-Fsr"] if preset == "S" else ["-FsrX", "-FsrQuality", "quality", "-Output", "1920x1080"]
    switches += ["-FsrVersion", "3.1", "-Hooks", "-TexTrim", "-Memory", "light", "-SkipShaderCheck"]
    if fg:
        switches.append("-FrameGen")
    if mode == "bench":
        switches += ["-Bench", "-BenchLength", "Short", "-BenchPlayer", "html-launcher"]
    else:
        switches.append("-AutoStart")
    # hashtable via arquivo temporario (PowerShell 5.1 nao aceita -File hashtable)
    cfg = os.path.join(ROOT, "_active-options.json")
    json.dump({"options": opts}, open(cfg, "w", encoding="utf-8"))
    wrapper = os.path.join(ROOT, "launch-session.ps1")
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", wrapper,
           "-Switches", ("|".join(switches)), "-OptionsFile", cfg, "-KlbfDir", KLBF]
    with _lock:
        before = set(glob.glob(os.path.join(LOGDIR, "run-*.log")))
        _state["proc"] = subprocess.Popen(cmd, cwd=KLBF, stdout=subprocess.DEVNULL,
                                          stderr=subprocess.DEVNULL)
        _state["mode"] = mode
        _state["started"] = time.time()
        _state["cmd"] = " ".join(cmd)
        _state["log"] = None
    sid = begin_log_session()
    _state["session"] = sid or ""
    if sid:
        write_log("events", f"session\t{sid}\tmode={mode}\toptions={opts}")
        threading.Thread(target=log_collector, daemon=True).start()
    def find_log():
        for _ in range(60):
            time.sleep(1)
            new = set(glob.glob(os.path.join(LOGDIR, "run-*.log"))) - before
            if new:
                f = max(new, key=os.path.getmtime)
                with _lock:
                    _state["log"] = f
                return
    threading.Thread(target=find_log, daemon=True).start()
    return True


def stop():
    with _lock:
        p = _state["proc"]
        if p and p.poll() is None:
            p.terminate()
            try: p.wait(4)
            except Exception: p.kill()
    subprocess.run(["taskkill", "/F", "/IM", "victory.exe"], capture_output=True)
    if _log_state["enabled"]:
        write_log("events", f"end\t{datetime.now().isoformat(timespec='seconds')}")
        _log_state["enabled"] = False


class Handler(BaseHTTPRequestHandler):
    def _json(self, obj, code=200):
        data = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(data)

    def _body(self):
        n = int(self.headers.get("Content-Length", 0))
        if not n:
            return {}
        try:
            return json.loads(self.rfile.read(n))
        except Exception:
            return {}

    def do_GET(self):
        path = urlparse(self.path).path
        if path in ("/", "/index.html"):
            data = open(os.path.join(ROOT, "launcher.html"), "rb").read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        elif path == "/api/status": self._json(status())
        elif path == "/api/cards": self._json(cards())
        elif path == "/api/options": self._json({"options":OPTIONS,"profiles":PROFILES,"base":BASE,"notes":NOTES})
        elif path == "/api/hardware": self._json(hardware())
        elif path == "/api/logs-config": self._json(logs_config())
        elif path == "/api/logs": self._json(log_sessions())
        elif path == "/api/logs/file":
            q = parse_qs(urlparse(self.path).query)
            kind = q.get("kind", [""])[0]
            name = q.get("name", [""])[0]
            if kind in LOGKINDS and name and os.path.basename(name) == name:
                p = os.path.join(LOGROOT, kind, name)
                if os.path.exists(p):
                    data = open(p, "rb").read()
                    self.send_response(200)
                    self.send_header("Content-Type", "text/plain; charset=utf-8")
                    self.send_header("Content-Disposition", f'attachment; filename="{name}"')
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)
                    return
            self._json({"error": "not found"}, 404)
        else: self._json({"error":"not found"}, 404)

    def do_POST(self):
        path = urlparse(self.path).path
        b = self._body()
        if path == "/api/start":
            preset = b.get("preset")
            if preset not in ("S", "X"):
                # compatibilidade com clientes antigos que enviam presetS
                preset = "S" if b.get("presetS", True) else "X"
            start(b.get("mode","play"), b.get("options",""), preset,
                  bool(b.get("fg", True)))
            json.dump({"id":b.get("profile","estavel"),"options":b.get("options","")},
                      open(PROFILE,"w",encoding="utf-8"))
            self._json({"ok":True,"preset":preset,
                        "firstRun":b.get("mode")=="bench" and not cache_ready()})
        elif path == "/api/preset":
            preset = b.get("preset")
            if preset not in ("S", "X"):
                self._json({"error": "preset deve ser S ou X"}, 400)
            else:
                json.dump({"preset": preset}, open(PRESET_FILE, "w", encoding="utf-8"))
                self._json({"ok": True, "preset": preset})
        elif path == "/api/stop":
            stop(); self._json({"ok":True})
        elif path == "/api/logs-config":
            cfg = logs_config()
            for k in LOGKINDS:
                if k in b: cfg[k] = bool(b[k])
            save_logs_config(cfg)
            self._json(cfg)
        else: self._json({"error":"not found"},404)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    print(f"Launcher em http://127.0.0.1:{PORT}  (KLBF_DIR={KLBF})")
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
