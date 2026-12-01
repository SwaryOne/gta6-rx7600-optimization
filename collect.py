"""Espera o proximo cartao de bench e registra em battery-results.json.

Uso: python collect.py <rotulo> <lote> [minutos_de_espera]
Serve para nao perder uma rodada orfa (iniciada antes de um restart do servidor).
"""
import glob
import json
import os
import sys
import time

import battery

label = sys.argv[1] if len(sys.argv) > 1 else "orfao"
lote = sys.argv[2] if len(sys.argv) > 2 else "a"
minutes = float(sys.argv[3]) if len(sys.argv) > 3 else 10

out = battery.OUT
results = []
if os.path.exists(out):
    try:
        results = json.load(open(out, encoding="utf-8"))
    except Exception:
        results = []

before = battery.card_set()
print("cartoes antes: %d; esperando novo por ate %.0f min" % (len(before), minutes), flush=True)
deadline = time.time() + minutes * 60
found = None
while time.time() < deadline:
    time.sleep(10)
    new = [(f, os.path.getmtime(f)) for f in glob.glob(os.path.join(battery.CARDS, "*.json"))
           if os.path.basename(f) not in before]
    if new:
        new.sort(key=lambda x: x[1])
        found = new[-1][0]
        time.sleep(4)
        break

if not found:
    print("SEM CARTAO em %.0f min" % minutes, flush=True)
    sys.exit(1)

s = battery.summarize(found)
s.update(label=label, extra="(rodada orfa coletada)", lote=lote,
         when=time.strftime("%Y-%m-%d %H:%M:%S"))
results = [r for r in results if not (r.get("label") == label and r.get("lote") == lote)]
results.append(s)
json.dump(results, open(out, "w", encoding="utf-8"), indent=2, ensure_ascii=False)
print(json.dumps({k: s.get(k) for k in ("label", "avg", "shown", "median", "low1",
                                        "freezes", "draws", "gpu", "cpu", "vram_peak",
                                        "ram_peak", "reason", "stamp")}), flush=True)
