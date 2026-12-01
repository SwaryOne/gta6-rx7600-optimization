"""Backend local do launcher. Escuta apenas em 127.0.0.1.

Endpoints principais:
  GET  /api/bootstrap       -> tudo que a interface precisa na abertura
  GET  /api/settings        -> configuracoes salvas
  POST /api/settings        -> salva configuracoes validadas
  GET  /api/games           -> builds do jogo encontradas (com versao)
  GET  /api/preflight       -> checagens antes de iniciar
  GET  /api/status          -> estado do jogo, metricas e ultimas linhas de log
  POST /api/start           -> inicia jogo ou benchmark
  POST /api/stop            -> encerra o jogo
  GET  /api/cards           -> cartoes de benchmark salvos
  GET  /api/options         -> catalogo de flags e perfis
  GET  /api/hardware        -> GPU / CPU / RAM / monitores
  GET  /api/logs            -> sessoes de log salvas
"""
import copy
import glob
import json
import os
import re
import subprocess
import threading
import time
import xml.etree.ElementTree as ET
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

ROOT = os.path.dirname(os.path.abspath(__file__))


def _find_klbf_root():
    """KLBF_DIR manda; sem ele, usa a pasta do runtime ao lado do repo."""
    env = os.environ.get("KLBF_DIR")
    if env and os.path.isdir(env):
        return env
    for candidate in (os.path.join(ROOT, "KLBF-Lab-win64"), ROOT,
                      os.path.expanduser("~/Downloads/GTA 6/KLBF-Lab-win64")):
        if os.path.isfile(os.path.join(candidate, "play.ps1")):
            return candidate
    return ROOT


KLBF = _find_klbf_root()
KLBF_HOME = os.environ.get("KLBF_HOME", os.path.expanduser("~/Saved Games/KLBF Lab"))
SETTINGS = os.path.join(KLBF_HOME, "launcher", "settings.json")
LOGDIR = os.path.join(KLBF_HOME, "logs")
CARDS = os.path.join(KLBF, "bench-results")
PROFILE = os.path.join(ROOT, "active-profile.json")
PRESET_FILE = os.path.join(ROOT, "active-preset.json")
SETTINGS_FILE = os.path.join(ROOT, "launcher-settings.json")
PORT = int(os.environ.get("LAUNCHER_PORT", "8765"))
LOGROOT = os.path.join(ROOT, "logs")
LOGCONFIG = os.path.join(ROOT, "log-config.json")
LOGKINDS = ("errors", "events", "metrics", "general")
LAUNCHER_VERSION = "2.0.0"

_state = {"proc": None, "mode": "", "started": None, "cmd": "", "log": "", "session": "", "first_run": False,
          "settings": None}
_lock = threading.Lock()
_log_state = {"enabled": False, "files": {}, "offset": 0, "path": "", "session": "", "last_sample": 0, "cpu_prev": None}
_hw_cache = {"at": 0.0, "data": None}
_settings_cache = {"mtime": -1.0, "data": None}
_games_cache = {"at": 0.0, "data": None}

# ---------------------------------------------------------------------------
# Catalogo de flags medidas
# ---------------------------------------------------------------------------

OPTIONS = [
    {"k": "KLBF_TEXTURE_SHARE", "v": "40", "risk": "safe", "tier": "vram",
     "label": "Texturas na VRAM",
     "desc": "Mais texturas ficam na VRAM em vez de memória compartilhada. Ganho medido na RX 7600 8 GB."},
    {"k": "KLBF_FAST_RECORD", "v": "1", "risk": "safe", "tier": "cpu",
     "label": "Gravação rápida",
     "desc": "Menos retenção nas threads de gravação. Ganho de ~26% no Xeon 8c/16t; teste no seu hardware."},
    {"k": "VICTORY_ASK_EARLY", "v": "1", "risk": "exp", "tier": "cpu",
     "label": "Write-check antecipado",
     "desc": "Checa escritas em fatias durante a gravação. Maior ganho isolado medido (+17% exibidos, -43% freezes)."},
    {"k": "KLBF_RECLAIM_EARLY", "v": "1", "risk": "exp", "tier": "memoria",
     "label": "Reclaim antecipado",
     "desc": "Libera memória antes do teto de shared GPU. Ajuda especialmente em 8-16 GB de RAM."},
    {"k": "KLBF_TEXTURE_HASH_EVERY", "v": "16", "risk": "exp", "tier": "cpu",
     "label": "Hash de textura 16",
     "desc": "Menos hash por frame; pode atrasar texturas em vídeos/telas. Compare no seu jogo."},
    {"k": "VICTORY_TEXTURE_MIP_DROP", "v": "1", "risk": "exp", "tier": "vram",
     "label": "Mip drop 1",
     "desc": "Menos VRAM, texturas mais suaves. Útil em placas de 8 GB; desligue se notar perda de nitidez."},
    {"k": "KLBF_OWNERLESS_VIEWS", "v": "1048576", "risk": "safe", "tier": "estabilidade",
     "label": "Limite de views órfãs",
     "desc": "Evita vazamento de views em sessões longas. Padrão do launcher; incluído para A/B."},
    {"k": "KLBF_EXACT_TRIM", "v": "1", "risk": "safe", "tier": "memoria",
     "label": "Trim exato",
     "desc": "Libera cópias de views ociosas após 60 s. Menos RAM, com custo de recopiar sob demanda."},
    {"k": "KLBF_GPU_DETILE", "v": "1", "risk": "exp", "tier": "amd",
     "label": "Detiling na GPU",
     "desc": "Move a conversão de texturas da CPU para a GPU. Pode ajudar em CPU limitada."},
    {"k": "KLBF_WIDE_FIRST", "v": "1", "risk": "exp", "tier": "vram",
     "label": "Preparação primeiro",
     "desc": "Prioriza a thread de preparação sobre cópias. Pensado para placas de 8-12 GB."},
    {"k": "VICTORY_CARD_LISTS", "v": "1", "risk": "exp", "tier": "cpu",
     "label": "Listas de cópias",
     "desc": "Rastreia cópias alteradas em vez de varrer todas. Sem ganho medido na RX 7600."},
    {"k": "KLBF_POOL_GATE", "v": "1", "risk": "exp", "tier": "vram",
     "label": "Portão do pool",
     "desc": "Mantém o cartão dentro do orçamento de VRAM em sessões longas; evita picos de 0,8-1 GB."},
    {"k": "KLBF_PRESSURE_LEVELS", "v": "1", "risk": "exp", "tier": "vram",
     "label": "Níveis sob pressão",
     "desc": "Com a VRAM cheia, cria texturas sem os dois maiores níveis em vez de esperar."},
    {"k": "VICTORY_BIG_VIEW_HEAP", "v": "1", "risk": "exp", "tier": "vram",
     "label": "Heap de views grande",
     "desc": "Mais slots para tables em locais cheios; cerca de 128 MB extras de VRAM."},
    {"k": "KLBF_HEAP_SKIP", "v": "1", "risk": "exp", "tier": "cpu",
     "label": "Heap skip",
     "desc": "Pula slots de textura reescritos sem mudança. Pode mostrar textura antiga por um instante."},
    {"k": "KLBF_REBAR_UPLOAD", "v": "1", "risk": "exp", "tier": "amd",
     "label": "Upload ReBAR",
     "desc": "Uploads direto na VRAM; exige Resizable BAR/SAM ativo. Sem ReBAR não faz efeito."},
    {"k": "KLBF_APU_ASYNC", "v": "1", "risk": "safe", "tier": "cpu",
     "label": "Áudio assíncrono",
     "desc": "Decodifica pacotes Opus em thread própria, tirando trabalho das threads do frame."},
    {"k": "KLBF_BORDERLESS", "v": "1", "risk": "safe", "tier": "video",
     "label": "Tela cheia sem borda",
     "desc": "Ocupa a tela toda sem mudar de modo no Windows. Controlado pelo cartão de tela."},
    {"k": "KLBF_WINDOW_MONITOR", "v": "0", "risk": "safe", "tier": "video",
     "label": "Monitor",
     "desc": "Monitor onde a janela abre, na ordem do Windows. Controlado pelo cartão de tela."},
]

NOTES = [
    {"t": "VICTORY_THIN", "d": "Em RX 7600 8 GB + Xeon causou command lists inválidas (~7 min). Em outras máquinas pode ser útil; teste por sua conta e risco."},
    {"t": "VICTORY_STALE_TEXTURES=overlap", "d": "Regra mais ampla de views obsoletas: nas nossas medições piorou a imagem. Pode comportar-se diferente em outro driver/GPU."},
    {"t": "KLBF_TEXTURE_MAX_DIM", "d": "Corta níveis de detalhe. Reduz VRAM, mas produziu glitches aqui. Compare visualmente."},
    {"t": "KLBF_REBAR_DIRECT", "d": "Requer Resizable BAR/SAM. Útil em placas de 16 GB segundo o upstream; não testado em 8 GB."},
]

BASE = [
    "KLBF_SHRINK_KEPT=0", "KLBF_SNAPSHOT_POOL_MB=256", "VICTORY_STAGING_REST_MS=250",
    "KLBF_BUFFER_POOL=1", "KLBF_DSTORAGE_CACHE_MB=0", "VICTORY_DSTORAGE_STAGING_MB=128",
    "VICTORY_MEMORY_MAP=0", "KLBF_PRIORITY=1", "VICTORY_AFFINITY=free",
    "VICTORY_DSTORAGE_WORKERS=physical", "KLBF_WC_HOST_SKIP=1", "KLBF_LAZY_COMPARE_MB=64",
    "KLBF_LAZY_NARROW=1", "VICTORY_CLEAN_STAMP=1", "KLBF_REFRESH_COALESCE=1",
    "VICTORY_AHEAD_SEARCH=1", "KLBF_APU_ASYNC=1", "KLBF_LOD_SCALE=0.3",
    "KLBF_SMALL_CULL=3", "KLBF_VEHICLE_LOD_BIAS=1",
]

PROFILES = {
    "estavel": {"name": "Estável", "tag": "RECOMENDADO",
                "desc": "As duas flags com melhor relação ganho/risco.",
                "on": ["KLBF_TEXTURE_SHARE", "KLBF_FAST_RECORD"], "off": []},
    "max": {"name": "Máximo medido", "tag": "MAIS FPS",
            "desc": "As cinco flags do teste que rendeu mais FPS exibidos.",
            "on": ["KLBF_TEXTURE_SHARE", "KLBF_FAST_RECORD", "VICTORY_ASK_EARLY",
                   "KLBF_RECLAIM_EARLY", "KLBF_TEXTURE_HASH_EVERY"], "off": []},
    "original": {"name": "Original", "tag": "BASELINE",
                 "desc": "Sem as otimizações medidas; útil para comparar.",
                 "on": [], "off": ["KLBF_TEXTURE_SHARE", "KLBF_FAST_RECORD"]},
}

EDITION_LABELS = {"S": "Series S", "X": "Series X"}
RESOLUTIONS = [
    ("1280x720", "720p", "16:9"), ("1664x936", "936p", "16:9"),
    ("1920x1080", "1080p", "16:9"), ("2560x1440", "1440p", "16:9"),
    ("3840x2160", "4K", "16:9"),
    ("2560x1080", "1080p ultrawide", "21:9"), ("3440x1440", "1440p ultrawide", "21:9"),
    ("3840x1600", "1600p ultrawide", "21:9"), ("5120x2160", "5K ultrawide", "21:9"),
    ("3840x1080", "1080p super ultrawide", "32:9"), ("5120x1440", "1440p super ultrawide", "32:9"),
]
RESOLUTION_KEYS = [r[0] for r in RESOLUTIONS]
QUALITY_LABELS = {
    "native": "Native AA", "ultraquality": "Ultra Quality", "quality": "Quality",
    "balanced": "Balanced", "performance": "Performance", "ultraperformance": "Ultra Performance",
}
QUALITY_BY_UPSCALER = {
    "title": [],
    "fsr": ["native", "quality", "balanced", "performance", "ultraperformance"],
    "dlss": ["native", "quality", "balanced", "performance", "ultraperformance"],
    "xess": ["native", "ultraquality", "quality", "balanced", "performance", "ultraperformance"],
}
UPSCALER_LABELS = {"title": "Built-in (console)", "fsr": "AMD FSR", "dlss": "NVIDIA DLSS", "xess": "Intel XeSS"}
FG_LABELS = {
    "off": "Desligado", "fsr": "AMD FSR x2", "xess2": "Intel XeSS x2",
    "xess3": "Intel XeSS x3", "xess4": "Intel XeSS x4", "dlss2": "NVIDIA DLSS x2",
    "dlss3": "NVIDIA DLSS x3", "dlss4": "NVIDIA DLSS x4", "dlss6": "NVIDIA DLSS x6",
}
FPS_CAPS = [0, 30, 40, 60, 90, 120, 144, 165, 240]
BENCH_LENGTHS = ["Short", "Medium", "Long", "Marathon"]
EXPERIMENTAL = {
    "heapSkip": {"switch": "-HeapSkip", "label": "Heap skip", "desc": "Pula slots reescritos sem mudança; pode mostrar textura antiga por um instante."},
    "heapSkipVerify": {"switch": "-HeapSkipVerify", "label": "Verificar heap skip", "desc": "Confere cada slot ignorado e registra divergências. Mais lento."},
    "rebarUpload": {"switch": "-RebarUpload", "label": "Upload ReBAR", "desc": "Uploads direto na VRAM. Requer Resizable BAR/SAM."},
    "refreshCoalesce": {"switch": "-RefreshCoalesce", "label": "Refresh coalesce", "desc": "Junta refreshes de buffer que se tocam em um só."},
    "pagePool": {"switch": "-PagePool", "label": "Pool de páginas 16 GB", "desc": "Compartilha páginas de textura para usar menos RAM. Pode travar."},
    "safe8gb": {"switch": "-Safe8GB", "label": "Modo seguro 8 GB", "desc": "Faz uploads em 65% do orçamento da placa em vez de 90%."},
    "emergencyReclaim": {"switch": "-EmergencyReclaim", "label": "Reclaim de emergência", "desc": "Libera memória ociosa quando o commit livre cai abaixo de 2,5 GB."},
}

DEFAULT_SETTINGS = {
    "game": {"edition": "S", "folder": "", "start": "menu"},
    "video": {"resolution": "1920x1080", "display": "borderless", "monitor": -1,
              "fpsCap": 0, "lowLatency": False},
    "upscaling": {"upscaler": "fsr", "fsrVersion": "3.1", "dlssModel": "4",
                  "quality": "quality", "frameGen": "off"},
    "performance": {"profile": "estavel", "hooks": False, "texTrim": False, "rayTracing": False,
                    "memory": "normal", "lowPerf": False, "flags": {}, "launchOptions": "",
                    "experimental": {k: False for k in EXPERIMENTAL}},
    "bench": {"length": "Short", "player": ""},
}

FLAG_VALUE_RE = re.compile(r"^[A-Za-z0-9_.,:+/=\-]+$")
LAUNCH_RE = re.compile(r"^((KLBF|VICTORY)_[A-Z0-9_]+)=([A-Za-z0-9_.,:+/=\-]+)$")
ALLOWED_FLAGS = {o["k"] for o in OPTIONS} | {x.split("=", 1)[0] for x in BASE}

ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")


def strip_ansi(text):
    return ANSI_RE.sub("", text)


MEMTREND_RE = re.compile(
    r"KLBF memory trend \| t=([^|]+) \| RAM process (\d+) MB \| VRAM (\d+) MB \| "
    r"shared (\d+) MB \| fps ([\d.]+)(?: \| (\S+))?")
FRAMEGEN_RE = re.compile(r"frames rendered and frames shown.*?real=([\d.]+) presented=([\d.]+)")
FPS_RE = re.compile(r"(\d+\.\d+) fps,.*?(\d+) draws/frame")
ERROR_RE = re.compile(
    r"ERROR|first-chance|unhandled exception|host GPU failure|device removed|"
    r"exit code -|0xc0000005|0x8007000E|0x80070057|E_OUTOFMEMORY|E_INVALIDARG|"
    r"a read of the title's failed|emergency reclaim", re.I)
EVENT_RE = re.compile(
    r"KLBF summary \||KLBF Lab Bench|bench finished|title suspended|"
    r"upscaler choice|frame generation|shader|pipelines pending|"
    r"memory housekeeping: card|texture blocks|texture trim|slot evict|"
    r"console |profile |Settings:|saves backed up|cache ready|"
    r"first start|pre-release|component|installed|downloaded|"
    r"game exited|emergency reclaim|slot-evict|stale|mismatch|refused", re.I)
METRIC_RES = [
    ("memtrend", MEMTREND_RE),
    ("card", re.compile(r"memory housekeeping: card (\d+) MB in use \(([^)]+)\) of (\d+) MB \(high (\d+) MB, low (\d+) MB\)")),
    ("busy", re.compile(r"the card's clock per frame:.*?the card about (\d+)% busy")),
    ("fps", FPS_RE),
    ("framegen", FRAMEGEN_RE),
]


# ---------------------------------------------------------------------------
# Utilidades
# ---------------------------------------------------------------------------

def read_json(path, default=None):
    try:
        with open(path, encoding="utf-8-sig") as f:
            return json.load(f)
    except Exception:
        return default


def write_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def as_bool(value, default=False):
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        return value.strip().lower() in ("1", "true", "on", "yes", "sim")
    if isinstance(value, (int, float)):
        return bool(value)
    return default


def as_int(value, default=0):
    try:
        return int(value)
    except Exception:
        return default


def deep_merge(base, patch):
    out = copy.deepcopy(base)
    if not isinstance(patch, dict):
        return out
    for key, value in patch.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = deep_merge(out[key], value)
        else:
            out[key] = value
    return out


def local_saved_games():
    """game-folder.txt pode estar na raiz do repo ou na pasta do runtime."""
    out = []
    for base in (ROOT, KLBF):
        path = os.path.join(base, "game-folder.txt")
        try:
            if os.path.exists(path):
                with open(path, encoding="utf-8-sig") as f:
                    value = f.readline().strip().strip('"')
                if value:
                    out.append(value)
        except Exception:
            pass
    return out


# ---------------------------------------------------------------------------
# Hardware e capacidades
# ---------------------------------------------------------------------------

PS_HARDWARE = r"""
$ErrorActionPreference = 'SilentlyContinue'
$gpus = @(Get-CimInstance Win32_VideoController)
$gpu = $gpus | Where-Object { $_.Name -match 'AMD|Radeon|NVIDIA|GeForce|RTX|GTX|Intel|Arc' } | Select-Object -First 1
if (-not $gpu) { $gpu = $gpus | Select-Object -First 1 }
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$cs = Get-CimInstance Win32_ComputerSystem
$os = Get-CimInstance Win32_OperatingSystem
$vram = 0
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' |
  ForEach-Object {
    $p = Get-ItemProperty $_.PSPath
    if ($p.'HardwareInformation.qwMemorySize' -gt $vram) { $vram = $p.'HardwareInformation.qwMemorySize' }
  }
$screens = @()
try {
  Add-Type -AssemblyName System.Windows.Forms
  $screens = @([System.Windows.Forms.Screen]::AllScreens | ForEach-Object {
    [pscustomobject]@{ primary = $_.Primary; device = $_.DeviceName; width = $_.Bounds.Width; height = $_.Bounds.Height }
  })
} catch {}
[pscustomobject]@{
  gpu = [string]$gpu.Name
  driver = [string]$gpu.DriverVersion
  width = [int]$gpu.CurrentHorizontalResolution
  height = [int]$gpu.CurrentVerticalResolution
  hz = [int]$gpu.CurrentRefreshRate
  vram = [math]::Round([double]$vram / 1GB, 1)
  cpu = [string]$cpu.Name
  cores = [int]$cpu.NumberOfCores
  threads = [int]$cpu.NumberOfLogicalProcessors
  ram = [math]::Round([double]$cs.TotalPhysicalMemory / 1GB, 1)
  os = [string]$os.Caption
  gpus = @($gpus | ForEach-Object { [string]$_.Name })
  screens = $screens
} | ConvertTo-Json -Depth 5 -Compress
"""


def get_hardware(force=False):
    now = time.time()
    if not force and _hw_cache["data"] and now - _hw_cache["at"] < 60:
        return _hw_cache["data"]
    data = None
    try:
        result = subprocess.run(
            ["powershell", "-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-Command", PS_HARDWARE],
            capture_output=True, text=True, errors="replace", timeout=20,
            creationflags=0x08000000)
        text = (result.stdout or "").strip()
        if text:
            parsed = json.loads(text)
            screens = parsed.get("screens") or []
            if isinstance(screens, dict):
                screens = [screens]
            parsed["screens"] = screens
            data = parsed
    except Exception:
        data = None
    if not data:
        data = {"gpu": "", "cpu": "", "ram": 0, "vram": 0, "width": 0, "height": 0,
                "hz": 0, "cores": os.cpu_count() or 0, "threads": os.cpu_count() or 0,
                "os": "", "screens": [], "gpus": [], "driver": ""}
    data["gpu"] = data.get("gpu") or ""
    data["cpu"] = data.get("cpu") or ""
    data["ram"] = data.get("ram") or 0
    data["vram"] = data.get("vram") or 0
    data["screens"] = data.get("screens") or []
    _hw_cache.update(at=now, data=data)
    return data


def gpu_info(hw=None):
    hw = hw or get_hardware()
    name = (hw.get("gpu") or "").strip()
    upper = name.upper()
    vendor, generation, rtx_gen, arc = "generic", "", 0, False
    if re.search(r"NVIDIA|GEFORCE|RTX|GTX", upper):
        vendor = "nvidia"
        match = re.search(r"RTX\s*(\d)0\d\d", upper)
        if match:
            rtx_gen = int(match.group(1))
            generation = "RTX %d0" % rtx_gen
        elif "GTX" in upper:
            generation = "GTX"
        else:
            generation = "GeForce"
    elif re.search(r"AMD|RADEON|ATI", upper):
        vendor = "amd"
        match = re.search(r"RX\s*(\d)\d{3}", upper)
        if match:
            series = int(match.group(1))
            generation = {9: "RDNA 4", 7: "RDNA 3", 6: "RDNA 2", 5: "RDNA"}.get(series, "Radeon")
        else:
            generation = "Radeon"
    elif re.search(r"INTEL|\bARC\b", upper):
        vendor = "intel"
        arc = "ARC" in upper
        generation = "Arc" if arc else "Intel"
    return {"name": name, "vendor": vendor, "generation": generation,
            "rtx_gen": rtx_gen, "arc": arc, "vram": hw.get("vram") or 0}


def capabilities(hw=None):
    hw = hw or get_hardware()
    gpu = gpu_info(hw)
    vendor, generation, rtx_gen, arc = gpu["vendor"], gpu["generation"], gpu["rtx_gen"], gpu["arc"]
    vram = gpu["vram"] or 0
    name = gpu["name"] or "GPU não detectada"

    recommended = "fsr3.1"
    if vendor == "nvidia" and rtx_gen >= 2:
        recommended = "dlss"
    elif vendor == "intel" and arc:
        recommended = "xess"
    elif vendor == "amd" and generation == "RDNA 4":
        recommended = "fsr4"

    upscalers = [
        {"key": "title", "upscaler": "title", "version": "", "label": "Built-in (console)",
         "desc": "O upscaler interno do jogo. Sem frame generation e sem preset de qualidade.",
         "available": True, "recommended": False, "experimental": False, "note": "Disponível no Series X."},
        {"key": "fsr4", "upscaler": "fsr", "version": "4", "label": "AMD FSR 4",
         "desc": "O mais nítido da AMD; usa o modelo novo do FidelityFX.",
         "available": True, "recommended": recommended == "fsr4",
         "experimental": generation not in ("RDNA 4",),
         "note": "Recomendado na RDNA 4." if generation == "RDNA 4" else "Pesado nesta GPU; teste antes."},
        {"key": "fsr3.1", "upscaler": "fsr", "version": "3.1", "label": "AMD FSR 3.1",
         "desc": "Equilíbrio entre nitidez e custo; recomendado na RX 7600.",
         "available": True, "recommended": recommended == "fsr3.1",
         "experimental": False, "note": "Recomendado nesta GPU."},
        {"key": "fsr2", "upscaler": "fsr", "version": "2", "label": "AMD FSR 2",
         "desc": "Compatibilidade máxima. Não aceita frame generation.",
         "available": True, "recommended": False, "experimental": True, "note": "Último recurso."},
        {"key": "dlss", "upscaler": "dlss", "version": "", "label": "NVIDIA DLSS",
         "desc": "Super resolution da NVIDIA via Streamline.",
         "available": vendor == "nvidia" and rtx_gen >= 2,
         "recommended": recommended == "dlss", "experimental": False,
         "note": "Requer GeForce RTX." if not (vendor == "nvidia" and rtx_gen >= 2) else "Recomendado em RTX."},
        {"key": "xess", "upscaler": "xess", "version": "", "label": "Intel XeSS",
         "desc": "Upscaler da Intel; roda também em placas AMD e NVIDIA.",
         "available": True, "recommended": recommended == "xess",
         "experimental": vendor != "intel", "note": "Recomendado no Arc." if arc else "Compatível; experimental fora do Arc."},
    ]

    frame_gen = [
        {"key": "fsr", "label": "AMD FSR x2", "requires": "fsr", "available": True,
         "experimental": False, "note": "Dois frames exibidos por frame real."},
        {"key": "xess2", "label": "Intel XeSS x2", "requires": "xess", "available": True,
         "experimental": vendor != "intel", "note": "Funciona melhor junto do XeSS."},
        {"key": "xess3", "label": "Intel XeSS x3", "requires": "xess", "available": arc,
         "experimental": not arc, "note": "Somente Intel Arc."},
        {"key": "xess4", "label": "Intel XeSS x4", "requires": "xess", "available": arc,
         "experimental": not arc, "note": "Somente Intel Arc."},
        {"key": "dlss2", "label": "NVIDIA DLSS x2", "requires": "dlss", "available": rtx_gen >= 4,
         "experimental": rtx_gen < 4, "note": "Requer RTX 40 ou 50."},
        {"key": "dlss3", "label": "NVIDIA DLSS x3", "requires": "dlss", "available": rtx_gen >= 5,
         "experimental": rtx_gen < 5, "note": "Requer RTX 50."},
        {"key": "dlss4", "label": "NVIDIA DLSS x4", "requires": "dlss", "available": rtx_gen >= 5,
         "experimental": rtx_gen < 5, "note": "Requer RTX 50."},
        {"key": "dlss6", "label": "NVIDIA DLSS x6", "requires": "dlss", "available": rtx_gen >= 5,
         "experimental": rtx_gen < 5, "note": "Requer RTX 50."},
    ]

    hz = as_int(hw.get("hz"), 0)
    fps_caps = [0] + [c for c in FPS_CAPS if c and (not hz or c <= hz)]
    width, height = as_int(hw.get("width"), 0), as_int(hw.get("height"), 0)
    modes = []
    for value, short, aspect in RESOLUTIONS:
        w, h = (int(v) for v in value.split("x"))
        modes.append({"value": value, "short": short, "aspect": aspect,
                      "native": bool(width == w and height == h)})

    return {
        "gpu": gpu,
        "upscalers": upscalers,
        "recommendedUpscaler": recommended,
        "quality": QUALITY_BY_UPSCALER,
        "qualityLabels": QUALITY_LABELS,
        "frameGen": frame_gen,
        "fpsCaps": fps_caps,
        "resolutions": modes,
        "editions": [
            {"id": "S", "label": "Series S", "short": "720p → 1080p",
             "desc": "Mais leve, feito para 8 GB de VRAM.", "recommended": vram <= 10},
            {"id": "X", "label": "Series X", "short": "1080p → 4K",
             "desc": "Mais qualidade; use resolução personalizada.", "recommended": vram > 10},
        ],
        "lowLatency": {
            "label": {"amd": "AMD Radeon Anti-Lag 2", "nvidia": "NVIDIA Reflex",
                      "intel": "Intel XeLL"}.get(vendor, "Baixa latência"),
            "kind": {"amd": "antilag", "nvidia": "reflex", "intel": "xell"}.get(vendor, ""),
            "available": vendor in ("amd", "nvidia", "intel"),
            "blockedByFsr": vendor == "amd",
        },
        "display": {"width": width, "height": height, "hz": hz, "name": name},
    }


# ---------------------------------------------------------------------------
# Deteccao da build do jogo
# ---------------------------------------------------------------------------

def game_metadata(folder):
    version, title = "", "Grand Theft Auto VI"
    manifest = os.path.join(folder, "appxmanifest.xml")
    try:
        if os.path.exists(manifest):
            root = ET.parse(manifest).getroot()
            for node in root.iter():
                tag = node.tag.split("}")[-1]
                if tag == "Identity" and not version:
                    version = (node.attrib.get("Version") or "").strip()
                elif tag == "DisplayName" and node.text and node.text.strip():
                    title = node.text.strip()
    except Exception:
        pass
    if not version:
        match = re.search(r"(\d+\.\d+\.\d+\.\d+)", os.path.basename(folder))
        if match:
            version = match.group(1)
    return title, version


def _game_entry(folder):
    folder = os.path.abspath(folder.strip().strip('"'))
    exe = os.path.join(folder, "game_scarlett_master.exe")
    if not os.path.isfile(exe):
        return None
    title, version = game_metadata(folder)
    return {"folder": folder, "exe": exe, "title": title, "version": version or "desconhecida",
            "name": os.path.basename(folder.rstrip("\\/")),
            "label": "%s %s" % (title, version or "desconhecida")}


def scan_games(force=False):
    now = time.time()
    if not force and _games_cache["data"] is not None and now - _games_cache["at"] < 25:
        return _games_cache["data"]

    seen, out = set(), []

    def add(folder):
        try:
            entry = _game_entry(folder)
        except Exception:
            entry = None
        if not entry:
            return
        key = os.path.normcase(entry["folder"])
        if key not in seen:
            seen.add(key)
            out.append(entry)

    for folder in local_saved_games():
        add(folder)
    env_game = os.environ.get("GTA6_DIR", "")
    if env_game:
        add(env_game)
    try:
        current = ""
        cached = _settings_cache.get("data")
        if cached:
            current = cached.get("game", {}).get("folder", "")
        elif os.path.exists(SETTINGS_FILE):
            current = (read_json(SETTINGS_FILE, {}) or {}).get("game", {}).get("folder", "")
        if current:
            add(current)
    except Exception:
        pass

    home = os.path.expanduser("~")
    bases = [os.path.join(home, "Downloads"), os.path.join(home, "Desktop"),
             os.path.join(home, "Documents"), os.path.join(home, "Games"),
             "C:\\Games", "D:\\Games"]
    for base in bases:
        try:
            if not os.path.isdir(base):
                continue
            for entry in list(os.scandir(base))[:300]:
                if not entry.is_dir() or entry.name.startswith(("$", ".")):
                    continue
                add(entry.path)
                try:
                    for sub in list(os.scandir(entry.path))[:80]:
                        if sub.is_dir() and not sub.name.startswith(("$", ".")):
                            add(sub.path)
                except Exception:
                    pass
        except Exception:
            pass

    out.sort(key=lambda g: (g["title"].lower(), g["version"], g["folder"].lower()))
    _games_cache.update(at=now, data=out)
    return out


def pick_game(settings=None):
    settings = settings or load_settings()
    games = scan_games()
    wanted = (settings.get("game", {}).get("folder") or "").strip()
    if wanted:
        for game in games:
            if os.path.normcase(game["folder"]) == os.path.normcase(os.path.abspath(wanted)):
                return game
    for remembered in local_saved_games():
        for game in games:
            if os.path.normcase(game["folder"]) == os.path.normcase(os.path.abspath(remembered)):
                return game
    return games[0] if games else None


# ---------------------------------------------------------------------------
# Configuracoes
# ---------------------------------------------------------------------------

def parse_launch_options(text):
    found = {}
    for token in (text or "").split():
        match = LAUNCH_RE.match(token)
        if not match:
            raise ValueError("Launch option inválida: %s. Use NOME=valor, com NOME em maiúsculas "
                             "começando por KLBF_ ou VICTORY_." % token)
        found[match.group(1)] = match.group(3)
    return found


def filter_launch_options(text):
    valid = []
    for token in (text or "").split():
        if LAUNCH_RE.match(token):
            valid.append(token)
    return " ".join(valid)


def _default_from_hardware(hw):
    s = copy.deepcopy(DEFAULT_SETTINGS)
    gpu = gpu_info(hw)
    vendor, generation, vram = gpu["vendor"], gpu["generation"], gpu["vram"] or 0
    s["game"]["edition"] = "X" if vram > 10 else "S"
    if vendor == "nvidia" and gpu["rtx_gen"] >= 2:
        s["upscaling"].update(upscaler="dlss", dlssModel="4", quality="quality")
        s["game"]["edition"] = "X"
    elif vendor == "intel" and gpu["arc"]:
        s["upscaling"].update(upscaler="xess", quality="quality")
    elif vendor == "amd" and generation == "RDNA 4":
        s["upscaling"].update(upscaler="fsr", fsrVersion="4", quality="quality")
        s["game"]["edition"] = "X"
    else:
        s["upscaling"].update(upscaler="fsr", fsrVersion="3.1", quality="quality")
    if s["game"]["edition"] == "X":
        width, height = as_int(hw.get("width")), as_int(hw.get("height"))
        if "%dx%d" % (width, height) in RESOLUTION_KEYS:
            s["video"]["resolution"] = "%dx%d" % (width, height)
        elif width >= 3840 and height >= 2160:
            s["video"]["resolution"] = "3840x2160"
        else:
            s["video"]["resolution"] = "2560x1440"
    game = pick_game({"game": {"folder": ""}})
    if game:
        s["game"]["folder"] = game["folder"]
    return s


def normalize_settings(data, strict=False, hw=None):
    hw = hw or get_hardware()
    caps = capabilities(hw)
    s = deep_merge(DEFAULT_SETTINGS, data if isinstance(data, dict) else {})

    edition = s["game"].get("edition")
    s["game"]["edition"] = edition if edition in ("S", "X") else "S"
    start = s["game"].get("start")
    s["game"]["start"] = start if start in ("menu", "auto") else "menu"
    folder = s["game"].get("folder")
    if not isinstance(folder, str):
        folder = ""
    folder = folder.strip().strip('"')
    s["game"]["folder"] = "" if "|" in folder else folder

    res = s["video"].get("resolution")
    s["video"]["resolution"] = res if res in RESOLUTION_KEYS else "1920x1080"
    display = s["video"].get("display")
    s["video"]["display"] = display if display in ("window", "borderless") else "borderless"
    s["video"]["monitor"] = max(-1, min(15, as_int(s["video"].get("monitor"), -1)))
    cap = as_int(s["video"].get("fpsCap"), 0)
    s["video"]["fpsCap"] = cap if cap in FPS_CAPS else 0
    s["video"]["lowLatency"] = as_bool(s["video"].get("lowLatency"), False)

    up = s["upscaling"]
    upscaler = up.get("upscaler")
    up["upscaler"] = upscaler if upscaler in UPSCALER_LABELS else "fsr"
    fsr_version = up.get("fsrVersion")
    up["fsrVersion"] = fsr_version if fsr_version in ("4", "3.1", "2") else "3.1"
    model = up.get("dlssModel")
    up["dlssModel"] = model if model in ("4.5", "4", "3.7") else "4"
    if up["upscaler"] == "dlss":
        dlss = next((u for u in caps["upscalers"] if u["upscaler"] == "dlss"), None)
        if not dlss or not dlss["available"]:
            up["upscaler"] = "fsr"
    if s["game"]["edition"] == "S" and up["upscaler"] == "title":
        up["upscaler"] = "fsr"
    quality = up.get("quality")
    allowed = QUALITY_BY_UPSCALER.get(up["upscaler"], [])
    if quality not in allowed:
        quality = "quality" if "quality" in allowed else (allowed[0] if allowed else "quality")
    up["quality"] = quality
    fg = up.get("frameGen")
    up["frameGen"] = fg if fg in FG_LABELS else "off"
    if up["upscaler"] == "title" or (up["upscaler"] == "fsr" and up["fsrVersion"] == "2"):
        up["frameGen"] = "off"
    else:
        fg_caps = {f["key"]: f for f in caps["frameGen"]}
        if up["frameGen"] != "off" and not fg_caps.get(up["frameGen"], {}).get("available"):
            up["frameGen"] = "off"
    cap = s["video"]["fpsCap"]
    if cap:
        hz = as_int(hw.get("hz"), 0)
        mult = 1
        if up["frameGen"] == "fsr":
            mult = 2
        else:
            match = re.match(r"^(?:dlss|xess)(\d)$", up["frameGen"])
            if match:
                mult = int(match.group(1))
        if (hz and cap > hz) or (mult > 1 and cap / mult < 15):
            s["video"]["fpsCap"] = 0

    perf = s["performance"]
    perf["profile"] = perf.get("profile") if perf.get("profile") in PROFILES else "estavel"
    for key in ("hooks", "texTrim", "rayTracing", "lowPerf"):
        perf[key] = as_bool(perf.get(key), False)
    if perf["texTrim"] and not perf["hooks"]:
        perf["texTrim"] = False
    perf["memory"] = perf.get("memory") if perf.get("memory") in ("normal", "light", "verylight") else "normal"

    exp = perf.get("experimental") if isinstance(perf.get("experimental"), dict) else {}
    perf["experimental"] = {k: as_bool(exp.get(k), False) for k in EXPERIMENTAL}
    if not perf["experimental"]["heapSkip"]:
        perf["experimental"]["heapSkipVerify"] = False

    raw_flags = perf.get("flags") if isinstance(perf.get("flags"), dict) else {}
    flags = {}
    for key, value in raw_flags.items():
        if key not in ALLOWED_FLAGS:
            continue
        if value in (None, False, ""):
            flags[key] = ""
            continue
        value = str(value)
        if FLAG_VALUE_RE.match(value):
            flags[key] = value
    perf["flags"] = flags

    text = perf.get("launchOptions")
    if not isinstance(text, str):
        text = ""
    text = text.strip()
    if len(text) > 4000:
        text = text[:4000]
    if strict:
        parse_launch_options(text)
        perf["launchOptions"] = text
    else:
        perf["launchOptions"] = filter_launch_options(text)

    bench = s["bench"]
    bench["length"] = bench.get("length") if bench.get("length") in BENCH_LENGTHS else "Short"
    player = re.sub(r"[^A-Za-z0-9_.\-]", "", str(bench.get("player") or ""))[:39]
    bench["player"] = player
    return s


def load_settings():
    global _settings_cache
    try:
        mtime = os.path.getmtime(SETTINGS_FILE)
    except Exception:
        mtime = -1.0
    if _settings_cache["data"] is not None and mtime == _settings_cache["mtime"]:
        return copy.deepcopy(_settings_cache["data"])
    if os.path.exists(SETTINGS_FILE):
        data = read_json(SETTINGS_FILE, {})
        settings = normalize_settings(data, strict=False)
    else:
        settings = normalize_settings(_default_from_hardware(get_hardware()), strict=False)
        save_settings(settings)
        return copy.deepcopy(settings)
    _settings_cache.update(mtime=mtime, data=copy.deepcopy(settings))
    return settings


def reset_settings():
    global _settings_cache
    try:
        if os.path.exists(SETTINGS_FILE):
            os.remove(SETTINGS_FILE)
    except Exception:
        pass
    _settings_cache.update(mtime=-1.0, data=None)
    return load_settings()


def save_settings(settings):
    global _settings_cache
    write_json(SETTINGS_FILE, settings)
    try:
        _settings_cache.update(mtime=os.path.getmtime(SETTINGS_FILE), data=copy.deepcopy(settings))
    except Exception:
        _settings_cache.update(mtime=-1.0, data=copy.deepcopy(settings))
    # compatibilidade com versoes anteriores
    try:
        write_json(PRESET_FILE, {"preset": settings["game"]["edition"]})
        write_json(PROFILE, {"id": settings["performance"]["profile"],
                             "options": options_for(settings)})
    except Exception:
        pass


def low_latency_kind(settings, hw=None):
    hw = hw or get_hardware()
    gpu = gpu_info(hw)
    up, video = settings["upscaling"], settings["video"]
    fg = up["frameGen"]
    wants = bool(video.get("lowLatency"))
    vendor = gpu["vendor"]
    if vendor == "nvidia":
        return "reflex" if (fg.startswith("dlss") or wants) else ""
    if vendor == "intel":
        return "xell" if (fg.startswith("xess") or wants) else ""
    if vendor == "amd":
        if fg == "fsr":
            return ""
        return "antilag" if wants else ""
    return ""


def build_switches(settings, mode="play", game=None):
    g, v, u, p = settings["game"], settings["video"], settings["upscaling"], settings["performance"]
    edition, up, fg = g["edition"], u["upscaler"], u["frameGen"]
    fsr_path = edition == "S" or up in ("fsr", "dlss", "xess")
    switches = []

    if game and game.get("folder"):
        switches += ["-Game", game["folder"]]
    if edition == "S":
        switches += ["-Fsr"]
    elif fsr_path and up != "title":
        switches += ["-FsrX", "-FsrQuality", u["quality"]]
    if up == "fsr":
        switches += ["-FsrVersion", u["fsrVersion"]]
    elif up == "dlss":
        switches += ["-Dlss", "-DlssModel", u["dlssModel"]]
    elif up == "xess":
        switches += ["-Xess"]
    if edition == "X":
        switches += ["-Output", v["resolution"]]

    if fsr_path and fg != "off":
        if fg == "fsr":
            switches += ["-FrameGen"]
        elif fg.startswith("dlss") and fg[4:].isdigit():
            switches += ["-DlssFrames", fg[4:]]
        elif fg.startswith("xess") and fg[4:].isdigit():
            switches += ["-XessFrames", fg[4:]]

    if v["fpsCap"]:
        switches += ["-FpsCap", str(v["fpsCap"])]
    kind = low_latency_kind(settings)
    if kind:
        switches += ["-LowLatency", kind]
    if p["hooks"]:
        switches += ["-Hooks"]
    if p["texTrim"] and p["hooks"]:
        switches += ["-TexTrim"]
    if p["memory"] in ("light", "verylight"):
        switches += ["-Memory", p["memory"]]
    if p["lowPerf"]:
        switches += ["-LowPerf"]
    if p["rayTracing"]:
        switches += ["-RayTracing"]
    for key, meta in EXPERIMENTAL.items():
        if p["experimental"].get(key):
            switches.append(meta["switch"])

    if mode == "bench":
        switches += ["-Bench", "-BenchLength", settings["bench"]["length"],
                     "-BenchPlayer", settings["bench"]["player"] or "anonymous"]
    elif g["start"] == "auto":
        switches += ["-AutoStart"]
    return [str(x) for x in switches]


def primary_monitor_index():
    """Indice do monitor principal na mesma ordem que o hardware/launcher usam."""
    for index, screen in enumerate(get_hardware().get("screens") or []):
        if screen.get("primary"):
            return index
    return 0


def options_for(settings, overrides=None):
    profile = PROFILES.get(settings["performance"]["profile"], PROFILES["estavel"])
    data = {}
    for item in BASE:
        key, _, value = item.partition("=")
        data[key] = value
    for option in OPTIONS:
        if option["k"] in profile["on"]:
            data[option["k"]] = option["v"]
    for key in profile["off"]:
        data.pop(key, None)

    flags = settings["performance"].get("flags") or {}
    for key, value in flags.items():
        if key not in ALLOWED_FLAGS:
            continue
        if value in (None, "", False):
            data.pop(key, None)
        else:
            data[key] = str(value)
    if overrides:
        for key, value in overrides.items():
            if key not in ALLOWED_FLAGS:
                continue
            if value in (None, "", False):
                data.pop(key, None)
            else:
                data[key] = str(value)

    video = settings["video"]
    # play.ps1 aplica as configuracoes antigas do launcher (janela/sem borda e monitor)
    # antes das opcoes -More. Omitir estas chaves faria a escolha antiga vencer sempre
    # que o cartao de tela pedisse janela ou o monitor principal; por isso vao sempre
    # explicitas. Em play.ps1, -More tem a ultima palavra (linha 509).
    data["KLBF_BORDERLESS"] = "1" if video["display"] == "borderless" else "0"
    monitor = video["monitor"] if video["monitor"] >= 0 else primary_monitor_index()
    data["KLBF_WINDOW_MONITOR"] = str(monitor)

    try:
        data.update(parse_launch_options(settings["performance"].get("launchOptions", "")))
    except Exception:
        pass
    return " ".join("%s=%s" % (k, x) for k, x in data.items() if x != "")


# ---------------------------------------------------------------------------
# Preflight, status e benchmarks
# ---------------------------------------------------------------------------

def runtime_version():
    for base in (KLBF, ROOT):
        path = os.path.join(base, "VERSION")
        try:
            if os.path.exists(path):
                with open(path, encoding="utf-8-sig") as f:
                    return f.read().strip()
        except Exception:
            pass
    return "dev"


def resolve_victory():
    candidates = [os.path.join(KLBF, "victory.exe"),
                  os.path.join(KLBF, "target", "diag", "victory.exe"),
                  os.path.join(KLBF, "target", "release", "victory.exe")]
    for path in candidates:
        if os.path.isfile(path):
            return path
    return ""


def cache_info():
    cache = os.path.join(KLBF_HOME, "cache")
    early = os.path.join(cache, "pipelines", "early-pipelines.txt")
    effects = 0
    try:
        if os.path.exists(early):
            with open(early, encoding="utf-8", errors="replace") as f:
                effects = sum(1 for _ in f)
    except Exception:
        pass
    return {"dir": cache, "effects": effects, "ready": effects >= 1000,
            "shaders": os.path.exists(os.path.join(cache, "scarlett-shaders-ahead.txt"))}


def component_info():
    build = os.path.dirname(resolve_victory()) or KLBF
    return {
        "agility": os.path.isfile(os.path.join(build, "D3D12", "D3D12Core.dll")),
        "ffx": os.path.isfile(os.path.join(build, "ffx", "amd_fidelityfx_upscaler_dx12.dll")),
        "streamline": os.path.isdir(os.path.join(build, "streamline")),
        "xess": os.path.isdir(os.path.join(build, "xess")),
    }


def preflight(settings=None):
    settings = settings or load_settings()
    game = pick_game(settings)
    victory = resolve_victory()
    cache = cache_info()
    components = component_info()
    up = settings["upscaling"]["upscaler"]
    fsr_path = settings["game"]["edition"] == "S" or up in ("fsr", "dlss", "xess")
    checks = [
        {"id": "game", "label": "Build do jogo", "ok": bool(game),
         "detail": (game["folder"] if game else "Não encontrada")},
        {"id": "runtime", "label": "Runtime KLBF Lab", "ok": bool(victory),
         "detail": (victory or "victory.exe não encontrado")},
        {"id": "cache", "label": "Cache de shaders", "ok": cache["ready"],
         "detail": ("%d efeitos preparados" % cache["effects"]) if cache["ready"] else
                   ("%d efeitos; propor acima de 1.000" % cache["effects"])},
        {"id": "agility", "label": "Agility SDK", "ok": components["agility"],
         "detail": "D3D12 pronto" if components["agility"] else "será baixado no primeiro start"},
        {"id": "upscaler", "label": "Upscaler", "ok": (not fsr_path) or components["ffx"],
         "detail": "arquivos FSR presentes" if components["ffx"] else "FSR será baixado no primeiro start"},
    ]
    if settings["upscaling"]["frameGen"].startswith("dlss"):
        checks.append({"id": "streamline", "label": "Streamline/DLSS", "ok": components["streamline"],
                       "detail": "pronto" if components["streamline"] else "será baixado no primeiro start"})
    if settings["upscaling"]["frameGen"].startswith("xess") or up == "xess":
        checks.append({"id": "xess", "label": "XeSS", "ok": components["xess"],
                       "detail": "pronto" if components["xess"] else "será baixado no primeiro start"})
    critical = {"game", "runtime"}
    ready = all(c["ok"] for c in checks if c["id"] in critical)
    warnings = []
    if not game:
        warnings.append("A build do jogo não foi encontrada. Defina a pasta abaixo.")
    if not victory:
        warnings.append("O runtime KLBF Lab não foi encontrado. Rode o setup novamente.")
    if not cache["ready"]:
        warnings.append("Cache frio: o primeiro start prepara shaders e o benchmark será aberto em modo jogo.")
    if fsr_path and not components["ffx"]:
        warnings.append("Os arquivos do FSR serão baixados no primeiro start; sem internet o upscaler interno será usado.")
    return {"ready": ready, "checks": checks, "warnings": warnings, "game": game,
            "cache": cache, "components": components, "victory": victory}


def cards():
    out = []
    for path in glob.glob(os.path.join(CARDS, "*.json")):
        try:
            data = read_json(path, {}) or {}
            fps = data.get("fps") or {}
            shown = data.get("fps_shown") or {}
            out.append({
                "serial": data.get("serial"),
                "date": data.get("date"),
                "player": data.get("player", ""),
                "avg": fps.get("avg"),
                "median": fps.get("median"),
                "low1": fps.get("low1"),
                "shown": shown.get("avg"),
                "freezes": data.get("freezes_over_200ms"),
                "draws": data.get("draws"),
                "vram_gb": data.get("vram_gb"),
                "gpu_busy": data.get("gpu_busy"),
                "experimental": data.get("experimental", ""),
                "duration_s": data.get("duration_s"),
                "version": data.get("version") or data.get("build"),
            })
        except Exception:
            pass
    out.sort(key=lambda item: item.get("date") or "", reverse=True)
    return out


def tail(path, count=80):
    if not path or not os.path.exists(path):
        return []
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            size = f.tell()
            f.seek(max(0, size - 2000000))
            text = f.read().decode("utf-8", "replace")
        return [strip_ansi(line) for line in text.splitlines()[-count:]]
    except Exception:
        return []


def latest_run_log():
    files = glob.glob(os.path.join(LOGDIR, "run-*.log"))
    if not files:
        return None
    path = max(files, key=os.path.getmtime)
    if _state.get("started") and os.path.getmtime(path) < _state["started"] - 5:
        return None
    return path


def status():
    settings = load_settings()
    caps = capabilities()
    with _lock:
        proc = _state["proc"]
        running = proc is not None and proc.poll() is None
        log = _state.get("log") or latest_run_log()
        # A cauda pode estar tomada por avisos de textura; 120 linhas escondiam
        # FPS e memoria. O recorte devolvido a UI continua sendo as 60 ultimas.
        lines = tail(log, 5000)
        fps = []
        for line in lines:
            match = FPS_RE.search(line)
            if match:
                fps.append({"fps": float(match.group(1)), "draws": int(match.group(2))})
        metrics = None
        for line in reversed(lines):
            match = MEMTREND_RE.search(line)
            if match:
                metrics = {"t": match.group(1).strip(), "ram_mb": int(match.group(2)),
                           "vram_mb": int(match.group(3)), "shared_mb": int(match.group(4)),
                           "fps": float(match.group(5)), "device": match.group(6)}
                if not fps:
                    fps.append({"fps": metrics["fps"], "draws": 0})
                break
        framegen = None
        for line in reversed(lines):
            match = FRAMEGEN_RE.search(line)
            if match:
                framegen = {"real": float(match.group(1)), "presented": float(match.group(2))}
                break
        started = _state.get("started")
        uptime = int(time.time() - started) if (running and started) else 0
        # O resumo deve refletir a sessao em execucao, nao o que estiver salvo
        # agora: alterar um cartao durante o jogo nao muda o runtime ja iniciado.
        if running and _state.get("settings"):
            settings = _state["settings"]
        summary = {
            "edition": settings["game"]["edition"],
            "editionLabel": EDITION_LABELS[settings["game"]["edition"]],
            "resolution": settings["video"]["resolution"],
            "upscaler": ("%s %s" % (UPSCALER_LABELS[settings["upscaling"]["upscaler"]],
                                     settings["upscaling"]["fsrVersion"])).strip()
                        if settings["upscaling"]["upscaler"] == "fsr"
                        else UPSCALER_LABELS[settings["upscaling"]["upscaler"]],
            "quality": QUALITY_LABELS.get(settings["upscaling"]["quality"], ""),
            "frameGen": FG_LABELS.get(settings["upscaling"]["frameGen"], "Desligado"),
            "profile": PROFILES[settings["performance"]["profile"]]["name"],
            "display": "Sem borda" if settings["video"]["display"] == "borderless" else "Janela",
        }
        return {
            "running": running,
            "mode": _state.get("mode") if running else None,
            "started": started,
            "uptime": uptime,
            "log": os.path.basename(log) if log else None,
            "lines": lines[-60:],
            "fps": fps[-60:],
            "metrics": metrics,
            "framegen": framegen,
            "session": _state.get("session") or (_log_state.get("session") if _log_state["enabled"] else ""),
            "logging": {k: k in _log_state["files"] for k in LOGKINDS} if _log_state["enabled"] else {},
            "exit": proc.poll() if proc and not running else None,
            "profile": settings["performance"]["profile"],
            "preset": settings["game"]["edition"],
            "summary": summary,
            "firstRun": _state.get("first_run", False),
            "launcher": {"version": LAUNCHER_VERSION, "runtime": runtime_version()},
            "gpu": caps["gpu"],
        }


def hardware_public():
    hw = get_hardware()
    caps = capabilities(hw)
    screens = hw.get("screens") or []
    monitors = []
    for index, screen in enumerate(screens[:16]):
        width, height = as_int(screen.get("width")), as_int(screen.get("height"))
        monitors.append({"index": index, "label": "Monitor %d%s" % (index + 1, " (principal)" if screen.get("primary") else ""),
                         "detail": "%dx%d" % (width, height), "primary": bool(screen.get("primary"))})
    if not monitors:
        monitors = [{"index": 0, "label": "Monitor principal", "detail": "", "primary": True}]
    return {
        "gpu": hw.get("gpu") or "Não detectada",
        "gpu_vendor": caps["gpu"]["vendor"],
        "gpu_generation": caps["gpu"]["generation"],
        "gpu_vram": hw.get("vram") or 0,
        "gpu_driver": hw.get("driver") or "",
        "cpu": hw.get("cpu") or "Não detectado",
        "cores": hw.get("cores") or 0,
        "threads": hw.get("threads") or 0,
        "ram_gb": hw.get("ram") or 0,
        "os": hw.get("os") or "",
        "width": as_int(hw.get("width")),
        "height": as_int(hw.get("height")),
        "hz": as_int(hw.get("hz")),
        "gpus": hw.get("gpus") or [],
        "monitors": monitors,
        "capabilities": caps,
    }


# ---------------------------------------------------------------------------
# Logs
# ---------------------------------------------------------------------------

def logs_config():
    cfg = {k: False for k in LOGKINDS}
    try:
        if os.path.exists(LOGCONFIG):
            cfg.update(read_json(LOGCONFIG, {}) or {})
    except Exception:
        pass
    return cfg


def save_logs_config(cfg):
    write_json(LOGCONFIG, {k: bool(cfg.get(k, False)) for k in LOGKINDS})


def classify(line):
    for name, regex in METRIC_RES:
        match = regex.search(line)
        if match:
            return {"kind": name, "values": [v for v in match.groups() if v is not None]}
    return None


def perf_sample(prev):
    try:
        out = subprocess.run(
            ["powershell", "-NoProfile", "-WindowStyle", "Hidden", "-Command",
             "$p=Get-Process victory -ErrorAction SilentlyContinue | Select-Object -First 1; "
             "if($p){ '{0} {1} {2}' -f $p.Id, $p.CPU.ToString('F3',[cultureinfo]::InvariantCulture), "
             "[math]::Round($p.WorkingSet64/1MB) }"],
            capture_output=True, text=True, errors="replace", timeout=8,
            creationflags=0x08000000).stdout.strip()
        parts = out.split()
        if len(parts) < 3:
            return None, prev
        pid, seconds, working = int(parts[0]), float(parts[1]), int(parts[2])
        cpu = None
        if prev and prev[2] == pid and seconds > prev[0]:
            elapsed = time.time() - prev[1]
            cores = os.cpu_count() or 1
            if elapsed > 0:
                cpu = round((seconds - prev[0]) / elapsed / cores * 100, 1)
        return {"cpu_pct": cpu, "ram_proc_mb": working}, (seconds, time.time(), pid)
    except Exception:
        return None, prev


def begin_log_session():
    cfg = logs_config()
    if not any(cfg.values()):
        _log_state.update(enabled=False, files={}, offset=0, path="", session="", cpu_prev=None)
        return None
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    sid = "%s_%s" % (stamp, _state.get("mode") or "session")
    files = {}
    for kind in LOGKINDS:
        if not cfg.get(kind):
            continue
        directory = os.path.join(LOGROOT, kind)
        os.makedirs(directory, exist_ok=True)
        path = os.path.join(directory, sid + ".log")
        with open(path, "w", encoding="utf-8") as f:
            f.write("# sessao %s | iniciada %s\n" % (sid, datetime.now().isoformat(timespec="seconds")))
        files[kind] = path
    _log_state.update(enabled=True, files=files, offset=0, path="", session=sid,
                      last_sample=0, cpu_prev=None)
    return sid


def write_log(kind, text):
    path = _log_state["files"].get(kind)
    if not path:
        return
    try:
        with open(path, "a", encoding="utf-8") as f:
            f.write(text.rstrip("\r\n") + "\n")
    except Exception:
        pass


def log_collector():
    while _log_state["enabled"]:
        time.sleep(1)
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
            line = strip_ansi(raw).strip()
            if not line:
                continue
            write_log("general", line)
            if ERROR_RE.search(line):
                write_log("errors", line)
            if EVENT_RE.search(line):
                write_log("events", line)
            metric = classify(line)
            if metric:
                write_log("metrics", "%s\t%s" % (metric["kind"], "\t".join(metric["values"])))
        if time.time() - _log_state["last_sample"] >= 10:
            sample, prev = perf_sample(_log_state["cpu_prev"])
            _log_state["cpu_prev"] = prev
            _log_state["last_sample"] = time.time()
            if sample:
                write_log("metrics", "proc\tcpu_pct={cpu_pct}\tram_proc_mb={ram_proc_mb}".format(**sample))


def log_sessions():
    out = {}
    for kind in LOGKINDS:
        directory = os.path.join(LOGROOT, kind)
        out[kind] = []
        if os.path.isdir(directory):
            for path in sorted(glob.glob(os.path.join(directory, "*.log")),
                               key=os.path.getmtime, reverse=True):
                out[kind].append({"name": os.path.basename(path), "size": os.path.getsize(path),
                                  "mtime": os.path.getmtime(path)})
    return out


# ---------------------------------------------------------------------------
# Inicio / parada
# ---------------------------------------------------------------------------

def stop():
    with _lock:
        proc = _state["proc"]
        if proc and proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(4)
            except Exception:
                proc.kill()
    subprocess.run(["taskkill", "/F", "/IM", "victory.exe"], capture_output=True)
    if _log_state["enabled"]:
        write_log("events", "end\t%s" % datetime.now().isoformat(timespec="seconds"))
        _log_state["enabled"] = False


def start_game(mode, settings):
    if mode not in ("play", "bench"):
        raise ValueError("Modo inválido.")
    settings = normalize_settings(settings, strict=True)
    save_settings(settings)
    stop()

    game = pick_game(settings)
    if not game:
        raise RuntimeError("Build do jogo não encontrada. Escolha a pasta que contém "
                           "game_scarlett_master.exe no cartão Versão do jogo.")
    victory = resolve_victory()
    if not victory:
        raise RuntimeError("victory.exe não encontrado. Rode o setup do KLBF Lab novamente.")

    first_run = False
    if mode == "bench" and not cache_info()["ready"]:
        mode = "play"
        first_run = True

    switches = build_switches(settings, mode, game)
    options = options_for(settings)
    cfg = os.path.join(ROOT, "_active-options.json")
    write_json(cfg, {"options": options})
    wrapper = os.path.join(ROOT, "launch-session.ps1")
    cmd = ["powershell", "-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", wrapper,
           "-Switches", "|".join(switches), "-OptionsFile", cfg, "-KlbfDir", KLBF]
    with _lock:
        before = set(glob.glob(os.path.join(LOGDIR, "run-*.log")))
        _state["proc"] = subprocess.Popen(cmd, cwd=KLBF, stdout=subprocess.DEVNULL,
                                          stderr=subprocess.DEVNULL,
                                          creationflags=0x08000000)
        _state["mode"] = mode
        _state["started"] = time.time()
        _state["cmd"] = " ".join(cmd)
        _state["log"] = None
        _state["first_run"] = first_run
        _state["settings"] = copy.deepcopy(settings)
    sid = begin_log_session()
    _state["session"] = sid or ""
    if sid:
        write_log("events", "session\t%s\tmode=%s\toptions=%s" % (sid, mode, options))
        threading.Thread(target=log_collector, daemon=True).start()

    def find_log():
        for _ in range(90):
            time.sleep(1)
            new = set(glob.glob(os.path.join(LOGDIR, "run-*.log"))) - before
            if new:
                path = max(new, key=os.path.getmtime)
                with _lock:
                    _state["log"] = path
                return

    threading.Thread(target=find_log, daemon=True).start()
    return {"mode": mode, "firstRun": first_run, "switches": switches, "options": options,
            "game": game, "victory": victory}


# ---------------------------------------------------------------------------
# Bootstrap
# ---------------------------------------------------------------------------

def bootstrap():
    settings = load_settings()
    hw = get_hardware()
    caps = capabilities(hw)
    games = scan_games()
    active = pick_game(settings)
    return {
        "launcher": {"version": LAUNCHER_VERSION, "runtime": runtime_version(), "port": PORT},
        "settings": settings,
        "catalog": {"options": OPTIONS, "profiles": PROFILES, "base": BASE, "notes": NOTES,
                    "experimental": EXPERIMENTAL, "fpsCaps": FPS_CAPS,
                    "benchLengths": BENCH_LENGTHS, "editionLabels": EDITION_LABELS,
                    "qualityLabels": QUALITY_LABELS, "upscalerLabels": UPSCALER_LABELS,
                    "fgLabels": FG_LABELS},
        "preview": {"switches": build_switches(settings), "options": options_for(settings),
                    "lowLatency": low_latency_kind(settings)},
        "capabilities": caps,
        "hardware": hardware_public(),
        "games": games,
        "activeGame": active,
        "cards": cards(),
        "status": status(),
        "preflight": preflight(settings),
        "logs": {"config": logs_config(), "sessions": log_sessions()},
        "paths": {"root": ROOT, "runtime": KLBF, "logs": LOGROOT, "settings": SETTINGS_FILE,
                  "cache": cache_info()["dir"]},
        "components": component_info(),
    }


# ---------------------------------------------------------------------------
# HTTP
# ---------------------------------------------------------------------------

class Handler(BaseHTTPRequestHandler):
    server_version = "KLBFLauncher/" + LAUNCHER_VERSION

    def _json(self, obj, code=200):
        data = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(data)

    def _html(self, path):
        try:
            with open(path, "rb") as f:
                data = f.read()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except Exception:
            self._json({"error": "not found"}, 404)

    def _body(self):
        length = int(self.headers.get("Content-Length", 0))
        if not length:
            return {}
        try:
            return json.loads(self.rfile.read(length).decode("utf-8"))
        except Exception:
            return {}

    def do_GET(self):
        try:
            self._route_get()
        except Exception as exc:
            try:
                self._json({"error": str(exc)}, 500)
            except Exception:
                pass

    def _route_get(self):
        parsed = urlparse(self.path)
        path = parsed.path
        if path in ("/", "/index.html", "/launcher"):
            self._html(os.path.join(ROOT, "launcher.html"))
        elif path == "/favicon.ico":
            self.send_response(204)
            self.end_headers()
        elif path == "/api/bootstrap":
            self._json(bootstrap())
        elif path == "/api/status":
            self._json(status())
        elif path == "/api/settings":
            self._json({"settings": load_settings()})
        elif path == "/api/games":
            query = parse_qs(parsed.query)
            games = scan_games(force=query.get("refresh", ["0"])[0] == "1")
            self._json({"games": games, "active": pick_game()})
        elif path == "/api/preflight":
            self._json(preflight())
        elif path == "/api/cards":
            self._json(cards())
        elif path == "/api/options":
            self._json({"options": OPTIONS, "profiles": PROFILES, "base": BASE, "notes": NOTES,
                        "capabilities": capabilities()})
        elif path == "/api/hardware":
            self._json(hardware_public())
        elif path == "/api/logs-config":
            self._json(logs_config())
        elif path == "/api/logs":
            self._json(log_sessions())
        elif path == "/api/logs/file":
            query = parse_qs(parsed.query)
            kind = query.get("kind", [""])[0]
            name = query.get("name", [""])[0]
            if kind in LOGKINDS and name and os.path.basename(name) == name:
                path_file = os.path.join(LOGROOT, kind, name)
                if os.path.exists(path_file):
                    with open(path_file, "rb") as f:
                        data = f.read()
                    self.send_response(200)
                    self.send_header("Content-Type", "text/plain; charset=utf-8")
                    self.send_header("Content-Disposition", 'attachment; filename="%s"' % name)
                    self.send_header("Content-Length", str(len(data)))
                    self.end_headers()
                    self.wfile.write(data)
                    return
            self._json({"error": "not found"}, 404)
        else:
            self._json({"error": "not found"}, 404)

    def do_POST(self):
        try:
            self._route_post()
        except ValueError as exc:
            self._json({"error": str(exc)}, 400)
        except RuntimeError as exc:
            self._json({"error": str(exc)}, 409)
        except Exception as exc:
            try:
                self._json({"error": str(exc)}, 500)
            except Exception:
                pass

    def _route_post(self):
        path = urlparse(self.path).path
        body = self._body()
        if path == "/api/settings":
            data = body.get("settings", body)
            settings = normalize_settings(data, strict=True)
            save_settings(settings)
            _games_cache["data"] = None
            self._json({"ok": True, "settings": settings, "preflight": preflight(settings),
                        "preview": {"switches": build_switches(settings),
                                    "options": options_for(settings),
                                    "lowLatency": low_latency_kind(settings)}})
        elif path == "/api/preview":
            saved = load_settings()
            patch = body.get("settings")
            merged = deep_merge(saved, patch) if isinstance(patch, dict) else saved
            settings = normalize_settings(merged, strict=True)
            mode = body.get("mode", "play")
            self._json({"ok": True, "settings": settings,
                        "switches": build_switches(settings, mode if mode in ("play", "bench") else "play"),
                        "options": options_for(settings),
                        "lowLatency": low_latency_kind(settings),
                        "preflight": preflight(settings)})
        elif path == "/api/start":
            saved = load_settings()
            patch = body.get("settings")
            merged = deep_merge(saved, patch) if isinstance(patch, dict) else saved
            # compatibilidade com o cliente antigo
            if "preset" in body and body["preset"] in ("S", "X"):
                merged["game"]["edition"] = body["preset"]
            if "presetS" in body:
                merged["game"]["edition"] = "S" if body["presetS"] else "X"
            if body.get("profile") in PROFILES:
                merged["performance"]["profile"] = body["profile"]
            if "fg" in body and body.get("fg") is not None:
                if not body["fg"]:
                    merged["upscaling"]["frameGen"] = "off"
            if body.get("benchPlayer") is not None:
                merged["bench"]["player"] = body["benchPlayer"]
            if body.get("benchLength") in BENCH_LENGTHS:
                merged["bench"]["length"] = body["benchLength"]
            settings = normalize_settings(merged, strict=True)
            if body.get("options") and not body.get("settings"):
                try:
                    tokens = parse_launch_options(body["options"])
                    extra = " ".join("%s=%s" % (k, v) for k, v in tokens.items())
                    settings["performance"]["launchOptions"] = (
                        (settings["performance"]["launchOptions"] + " " + extra).strip())
                    settings = normalize_settings(settings, strict=True)
                except ValueError:
                    pass
            result = start_game(body.get("mode", "play"), settings)
            self._json({"ok": True, "settings": settings, "result": result,
                        "preset": settings["game"]["edition"],
                        "firstRun": result["firstRun"]})
        elif path == "/api/settings/reset":
            settings = reset_settings()
            _games_cache["data"] = None
            self._json({"ok": True, "settings": settings, "preflight": preflight(settings),
                        "preview": {"switches": build_switches(settings),
                                    "options": options_for(settings),
                                    "lowLatency": low_latency_kind(settings)}})
        elif path == "/api/stop":
            stop()
            self._json({"ok": True})
        elif path == "/api/preset":
            preset = body.get("preset")
            if preset not in ("S", "X"):
                self._json({"error": "preset deve ser S ou X"}, 400)
                return
            settings = load_settings()
            settings["game"]["edition"] = preset
            save_settings(normalize_settings(settings))
            self._json({"ok": True, "preset": preset})
        elif path == "/api/logs-config":
            cfg = logs_config()
            for kind in LOGKINDS:
                if kind in body:
                    cfg[kind] = bool(body[kind])
            save_logs_config(cfg)
            self._json(cfg)
        else:
            self._json({"error": "not found"}, 404)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    os.makedirs(LOGROOT, exist_ok=True)
    print("KLBF Launcher %s em http://127.0.0.1:%d  (KLBF_DIR=%s)" % (LAUNCHER_VERSION, PORT, KLBF))
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
