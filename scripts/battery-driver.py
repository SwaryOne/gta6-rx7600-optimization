"""Roda a bateria: lanca cada teste, espera o cartao, mata o powershell antes da janela reabrir."""
import subprocess, os, glob, json, time
ROOT = os.environ.get("KLBF_DIR", r"C:\Users\<you>\Downloads\GTA 6\KLBF-Lab-win64")
CARDS = os.path.join(ROOT, "bench-results")
TESTS = ["C2-gpudetile","C3-pageprotect","C4-widefirst","C5-cardlists","C6-reclaimearly","C7-askearly","C8-hash16","C1-base"]

def cards_for(name):
    out=[]
    for f in glob.glob(os.path.join(CARDS,"*.json")):
        try:
            d=json.load(open(f,encoding="utf-8-sig"))
            if d.get("player")==name: out.append((f,d))
        except Exception: pass
    return sorted(out,key=lambda x:os.path.getmtime(x[0]))

def kill_all():
    subprocess.run(["taskkill","/F","/IM","victory.exe"],capture_output=True)
    # mata powershell filhos que executam battery-one/battery/play, exceto este driver
    ps = subprocess.run(["powershell","-NoProfile","-Command",
        "Get-CimInstance Win32_Process -Filter \"name='powershell.exe'\" | Where-Object { $_.CommandLine -match 'battery|play.ps1' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"],
        capture_output=True,text=True)

for name in TESTS:
    print(f"\n=== INICIO {name} {time.strftime('%H:%M:%S')} ===",flush=True)
    before = {os.path.basename(f) for f,_ in cards_for(name)}
    p = subprocess.Popen(["powershell","-NoProfile","-ExecutionPolicy","Bypass","-File","battery-one.ps1",name],
                         cwd=ROOT, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
    deadline=time.time()+480
    found=None
    while time.time()<deadline:
        time.sleep(5)
        now=cards_for(name)
        new=[(f,d) for f,d in now if os.path.basename(f) not in before]
        if new:
            found=new[-1]; break
        if p.poll() is not None:
            print(f"  processo saiu sem cartao (code {p.returncode})",flush=True); break
    if found:
        f,d=found
        print(f"  CARTAO {os.path.basename(f)} avg={d['fps']['avg']} med={d['fps']['median']} "
              f"showed={d.get('fps_shown',{}).get('avg')} freezes={d.get('freezes_over_200ms')} "
              f"vram={d.get('gpu_vram_gb')} ram={d.get('ram_peak_mb')}",flush=True)
    else:
        print("  SEM CARTAO",flush=True)
    p.terminate(); kill_all()
    time.sleep(3)
print("\nBATTERY DONE",flush=True)
