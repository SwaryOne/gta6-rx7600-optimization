# KLBF Lab: the launcher's setup window and shader preparation, dot-sourced by play.ps1.
# Settings: <home>\launcher\settings.json (the current choice) and presets\<name>.json (KLBF_LAUNCHER_DIR
# moves that folder, for tests). <home> = Saved Games\KLBF Lab (Get-KlbfHome): data, cache, launcher,
# save-backups, bench-data.

# (v26.11.7) The output sizes: the title's modes plus ultrawide ones (21:9, 32:9), passed on as KLBF_X_OUTPUT
# (the engine takes only the title's modes so far: an ultrawide one needs its support, said in the window).
# Smallest to largest (pixels): the last that fits is the largest.
$script:KlbfModes = '1280x720', '1664x936', '1920x1080', '2560x1080', '2560x1440', '3840x1080', '3440x1440', '3840x1600', '5120x1440', '3840x2160', '5120x2160'
$script:KlbfWide = @{ '2560x1080' = '21:9'; '3440x1440' = '21:9'; '3840x1600' = '21:9'; '5120x2160' = '21:9'; '3840x1080' = '32:9'; '5120x1440' = '32:9' }
# The presets: play.ps1's -FsrQuality values (KLBF_UPSCALE_PRESET) and their names; each upscaler's own list.
# (v26.11.7) Native AA and Ultra Quality reach the engine as KLBF_UPSCALE_PRESET only: KLBF_X_FSR_QUALITY gets
# quality for them (at 1.0 the Profile X memory plan overflowed, victory-loader resolution.rs).
$script:KlbfPresets = [ordered]@{ native = 'Native AA'; ultraquality = 'Ultra Quality'; quality = 'Quality'; balanced = 'Balanced'; performance = 'Performance'; ultraperformance = 'Ultra Performance' }
$script:KlbfUpscalerPresets = @{
    fsr = 'native', 'quality', 'balanced', 'performance', 'ultraperformance'
    xess = 'native', 'ultraquality', 'quality', 'balanced', 'performance', 'ultraperformance'
    dlss = 'native', 'quality', 'balanced', 'performance', 'ultraperformance'
}
$script:KlbfUpscalerNames = [ordered]@{ title = 'Built-in (console)'; fsr = 'AMD FSR'; xess = 'Intel XeSS'; dlss = 'NVIDIA DLSS' }
# (v26.11.7, owner) Caps on the frames shown; the window lists those up to the chosen display's refresh rate
$script:KlbfFpsCaps = 0, 30, 40, 60, 90, 120, 144, 165, 240

# (v26.11.7) The aspect class of a size: 16 (up to 2:1, 16:10 and 4:3 too), 21 (21:9) or 32 (32:9).
function Get-KlbfAspect([string]$Size) {
    $w, $h = ($Size -split 'x') + @(0, 0) | Select-Object -First 2 | ForEach-Object { [double]$_ }
    if ($h -le 0) { return 16 }
    $r = $w / $h
    if ($r -ge 2.8) { 32 } elseif ($r -ge 2.0) { 21 } else { 16 }
}

# Offer 16:9 on every display and wide modes on wide displays. 4K is also available
# for downsampling because Console X uses that output for the title's HUD.
function Get-KlbfOutputModes([string]$Screen) {
    $a = Get-KlbfAspect $Screen
    $sw, $sh = ($Screen -split 'x') + @(0, 0) | Select-Object -First 2 | ForEach-Object { [int]$_ }
    $fit = @($script:KlbfModes | Where-Object {
            $w, $h = $_ -split 'x' | ForEach-Object { [int]$_ }
            $b = Get-KlbfAspect $_
            $_ -eq '3840x2160' -or (($b -eq 16 -or $a -gt 16) -and $w -le $sw -and $h -le $sh)
        })
    if (-not $fit) { $fit = @($script:KlbfModes | Where-Object { (Get-KlbfAspect $_) -eq $a } | Select-Object -First 1) }
    if (-not $fit) { $fit = @('1920x1080') }
    $fit
}

# The output a screen starts with: its own size when it is one of the modes, else the largest of its own
# aspect that fits it (an ultrawide one for an ultrawide screen), else the largest that fits.
function Get-KlbfDefaultOutput([string]$Screen) {
    $fit = @(Get-KlbfOutputModes $Screen)
    if ($Screen -in $fit) { return $Screen }
    $sw, $sh = ($Screen -split 'x') + @(0, 0) | Select-Object -First 2 | ForEach-Object { [int]$_ }
    $in = @($fit | Where-Object { $w, $h = $_ -split 'x' | ForEach-Object { [int]$_ }; $w -le $sw -and $h -le $sh })
    $own = @($in | Where-Object { (Get-KlbfAspect $_) -eq (Get-KlbfAspect $Screen) })
    if ($own) { $own[-1] } elseif ($in) { $in[-1] } else { $fit[-1] }
}

# (v26.11.7) The output suggested for a screen: 3840x2160 on a 16:9 one (the HUD's size), else Get-KlbfDefaultOutput.
function Get-KlbfSuggestedOutput([string]$Screen) { if ((Get-KlbfAspect $Screen) -eq 16) { '3840x2160' } else { Get-KlbfDefaultOutput $Screen } }

# "5120x1440 (32:9)"
function Get-KlbfModeText([string]$Mode) { if ($script:KlbfWide[$Mode]) { "$Mode ($($script:KlbfWide[$Mode]))" } else { $Mode } }

# (27/11) KLBF Lab's home: the Saved Games folder's "KLBF Lab" (KLBF_HOME overrides, for tests). Never
# AppData: a process started from a packaged (MSIX) app sees its own private AppData, and the player's saves
# split into two folders (27/11).
function Get-KlbfHome {
    if ($env:KLBF_HOME) { return $env:KLBF_HOME }
    $saved = $null
    try {
        if (-not ('KlbfKnown' -as [type])) {
            Add-Type -Namespace '' -Name KlbfKnown -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SHGetKnownFolderPath(ref Guid id, int flags, IntPtr token, out string path);'
        }
        $id = [Guid]'4C5C32FF-BB9D-43b0-B5B4-2D72E54EAAA4' # FOLDERID_SavedGames
        $p = ''
        if ([KlbfKnown]::SHGetKnownFolderPath([ref]$id, 0, [IntPtr]::Zero, [ref]$p) -eq 0) { $saved = $p }
    } catch {}
    if (-not $saved) { $saved = Join-Path $env:USERPROFILE 'Saved Games' }
    Join-Path $saved 'KLBF Lab'
}

# (29/11) A small C# helper (P/Invoke) compiled once into <launcher>\types\<name>-<hash>.dll and loaded from it
# on later starts: Add-Type compiled each one at every opening (about 0.15 s each, more while an antivirus scans
# the compiler). $Members: a class's members (as Add-Type -MemberDefinition), or $Source: the whole source. Any
# failure: compiled in memory, as before.
function Add-KlbfType([string]$Name, [string]$Members, [string]$Source = '') {
    if ($Name -as [type]) { return }
    if (-not $Source) { $Source = "using System; using System.Runtime.InteropServices;`npublic class $Name {`n$Members`n}" }
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        $h = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes("$Source|$($PSVersionTable.CLRVersion)"))).Replace('-', '').Substring(0, 12)
        $dir = Join-Path (Get-KlbfLauncherDir) 'types'; $dll = Join-Path $dir "$Name-$h.dll"
        if (-not (Test-Path -LiteralPath $dll)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null; Add-Type -TypeDefinition $Source -OutputAssembly $dll -OutputType Library }
        if (-not ($Name -as [type])) { Add-Type -LiteralPath $dll }
    } catch { if (-not ($Name -as [type])) { Add-Type -TypeDefinition $Source } }
}

function Get-KlbfLauncherDir {
    if ($env:KLBF_LAUNCHER_DIR) { return $env:KLBF_LAUNCHER_DIR }
    Join-Path (Get-KlbfHome) 'launcher'
}

# The folders an older launcher used (AppData's klbf-lab, and the copy a packaged app saw): KLBF_OLD_HOMES
# (';'-separated) for tests.
function Get-KlbfOldHomes {
    if ($null -ne $env:KLBF_OLD_HOMES) { return @($env:KLBF_OLD_HOMES -split ';' | Where-Object { $_ }) }
    @(Join-Path $env:LOCALAPPDATA 'klbf-lab') + @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Packages\*\LocalCache\Local\klbf-lab') -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
}

# The newest save file's time under a home's data folder, or $null without saves.
function Get-KlbfNewestSave([string]$Dir) {
    $r = Get-KlbfSavesRoot (Join-Path $Dir 'data')
    if (-not $r) { return $null }
    $s = @(Get-KlbfSaves $r)
    if (-not $s) { return $null }
    ($s | Sort-Object date -Descending | Select-Object -First 1).date
}

# (27/11) One-time move to the new home: COPIES (never moves or deletes) from the old folder with the newest
# save: data (saves and game settings), launcher settings and presets, save backups, and the shader cache
# unless -NoCache. Files already in the new home are never overwritten; nothing is copied into a data folder
# that already has saves. Returns what was done (one line), or '' when there was nothing to copy.
function Move-KlbfOldData([string]$To = (Get-KlbfHome), [string[]]$From = (Get-KlbfOldHomes), [switch]$NoCache) {
    $best = $null; $when = $null
    foreach ($h in $From) {
        if (-not (Test-Path -LiteralPath $h)) { continue }
        $n = Get-KlbfNewestSave $h
        if ($n -and (-not $when -or $n -gt $when)) { $best = $h; $when = $n }
    }
    if (-not $best) { return '' }
    $parts = @('launcher', 'save-backups') + @(if (-not $NoCache) { 'cache' })
    if (-not (Get-KlbfNewestSave $To)) { $parts = @('data') + $parts }
    $copied = @()
    foreach ($p in $parts) {
        $src = Join-Path $best $p
        if (-not (Test-Path -LiteralPath $src)) { continue }
        $n = 0
        foreach ($f in (Get-ChildItem -LiteralPath $src -Recurse -File -Force)) {
            $rel = $f.FullName.Substring($src.Length).TrimStart('\')
            if ($p -eq 'data' -and $rel -match '\\saves\\saves(\\|$)') { continue }
            $dst = Join-Path (Join-Path $To $p) $rel
            if (Test-Path -LiteralPath $dst) { continue }
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
            Copy-Item -LiteralPath $f.FullName -Destination $dst
            (Get-Item -LiteralPath $dst).LastWriteTime = $f.LastWriteTime
            $n++
        }
        # The game's empty folders too (a save container without files yet)
        foreach ($d in (Get-ChildItem -LiteralPath $src -Recurse -Directory -Force)) {
            $rel = $d.FullName.Substring($src.Length).TrimStart('\')
            if ($p -eq 'data' -and $rel -match '\\saves\\saves(\\|$)') { continue }
            New-Item -ItemType Directory -Force -Path (Join-Path (Join-Path $To $p) $rel) | Out-Null
        }
        if ($n) { $copied += "$p ($n files)" }
    }
    if (-not $copied) { return '' }
    "Copied from the older KLBF Lab folder (saves of $($when.ToString('yyyy-MM-dd HH:mm'))): $($copied -join ', '). The older folder is left as it was."
}

# (27/11) Before a start: the data folder has no saves while an older folder has some. The message to show
# (the game is not started), or ''.
function Test-KlbfLostSaves([string]$Data, [string[]]$From = (Get-KlbfOldHomes)) {
    $r = Get-KlbfSavesRoot $Data
    if ($r -and @(Get-KlbfSaves $r)) { return '' }
    foreach ($h in $From) {
        $n = Get-KlbfNewestSave $h
        if ($n) {
            return "No saves in the KLBF Lab data folder, but an older KLBF Lab folder has saves (newest $($n.ToString('yyyy-MM-dd HH:mm'))). The game was not started, so it does not begin a new game over them. Copy them once with: . .\launcher-menu.ps1; Move-KlbfOldData  (then start again)."
        }
    }
    ''
}

# The owner's setting: Profile X, FSR 4 Performance, 3840x2160, frame generation, hooks and texture trim
# (= -Tout -FsrQuality performance -Output 3840x2160).
function Get-KlbfDefaults {
    [ordered]@{ profile = 'X'; upscaler = 'fsr'; preset = 'performance'; output = '3840x2160'; frameGen = $true; advanced = $true; game = ''; shotsDir = ''; display = -1; borderless = $false
        # (KLBF Lab) Frame generation's kind: 'fsr' (AMD, x2) or NVIDIA DLSS 'dlss2' to 'dlss6'; a frame rate cap (0: none)
        fgType = 'fsr'; fpsCap = 0
        # (v26.11.11) The card maker's low latency (Reflex, XeLL), off; lowLatencyKind: what Play passes (play.ps1 -LowLatency)
        lowLatency = $false; lowLatencyKind = ''
        # (v26.11.7) The upscaler's version (KLBF_FSR_VERSION, KLBF_DLSS_MODEL), the graphics card (KLBF_ADAPTER,
        # '' = not picked yet: the one driving the main display)
        fsrVersion = '4'; dlssModel = '4'; adapter = ''
        # (low-end beta) Experimental switches, all off: Experimental tab, play.ps1's -HeapSkip and siblings
        heapSkip = $false; heapSkipVerify = $false; rebarUpload = $false; refreshCoalesce = $false; pagePool = $false; safe8gb = $false; emergencyReclaim = $false
        # (28/11) How Play starts: the game's menu, a new game, the autosave, or a save (Get-KlbfStartPlan)
        start = 'menu'
        # (28/11) Launch options, as on Steam: NAME=value pairs over everything above (ConvertFrom-KlbfLaunchOptions)
        launchOptions = ''
        # (Memory Light) The PC's memory: 'normal', 'light' (16 GB of RAM), 'verylight' (8 GB) (play.ps1 -Memory)
        memory = 'normal'
        # (29/11) The Low performance preset's lowered quality (play.ps1 -LowPerf, Get-KlbfLowPerfEnv); off elsewhere
        lowPerf = $false
        # (28/11, owner) Ask GitHub for a newer release when the window opens; off: no connection for it
        checkUpdates = $true
        # (29/11, owner) Offer pre-releases too (Get-KlbfUpdateCheck -PreReleases); off: the stable only
        preReleases = $false }
}

# (Memory Light, from vix0e0e/VIctory-LITE, GPL-3.0) The memory levels and their names. play.ps1 -Memory sets
# their lot of variables (Get-KlbfMemoryEnv); textures are capped in Very light only (softer image).
$script:KlbfMemoryLevels = [ordered]@{ normal = 'Normal'; light = 'Light (16 GB of RAM)'; verylight = 'Very light (softer textures)' }

# (Memory Light) The variables of a memory level, as VIctory-LITE's Play-4GB-VRAM.cmd sets them (Light: its
# 16 GB lot without the texture cap; Very light: that, its "8gb" lot, and the texture cap). Normal: none.
# (28/11) Without its KLBF_POOL_BLOCK_MB=4: Light crashed at the first uploads on an RX 9070 XT (a host list did
# not close, 0x80070057), most textures made of their own memory then took an aliasing barrier.
function Get-KlbfMemoryEnv([string]$Level) {
    $e = [ordered]@{}
    if ($Level -notin 'light', 'verylight') { return $e }
    $e.KLBF_LIBRARY_IDLE_MS = '15000'; $e.KLBF_SNAPSHOT_POOL_MB = '128'; $e.KLBF_EXACT_TRIM = '1'
    $e.KLBF_DSTORAGE_RAM_ACCOUNTING = '1'; $e.KLBF_SCRATCH_SPARE_MB = '32'; $e.KLBF_POOL_IDLE_BLOCKS = '2'
    $e.KLBF_STAGING_SPARES = '2'; $e.VICTORY_STAGING_PACK = '1'; $e.KLBF_TILE_IDLE_RELEASE = '1'
    $e.KLBF_WINDOW_IDLE_MS = '2500'; $e.VICTORY_SEND_SPARE_MB = '32'
    # (v26.11.10, #226) The lot of the first clean 16 GB run: copies and windows go once the game unmaps their
    # memory, idle lists after 30 s, burst-only room given back, and the emergency reclaim as a net (it never
    # had to run). There: 1.7 GB of RAM free instead of 0.7, 41 texture blocks instead of 115, no 0x8007000E.
    # Not in Normal: on a big PC the unmap release made twice the textures again (fox-port-C, run-104); idle
    # lists already go after 30 s there with the memory stack (KLBF_ALLOCATOR_TRIM).
    $e.VICTORY_UNMAP_EXACT = '1'; $e.VICTORY_WINDOW_UNMAP = '1'; $e.VICTORY_LIST_POOL_IDLE_S = '30'
    $e.KLBF_SHRINK_KEPT = '1'; $e.KLBF_EMERGENCY_RECLAIM = '1'
    if ($Level -eq 'verylight') {
        $e.VICTORY_DYNAMIC_SLOTS = '262144'; $e.VICTORY_TEXTURE_STAGE_MB = '64'; $e.VICTORY_CARD_BUFFERS_MB = '128'
        $e.KLBF_WINDOW_IDLE_MS = '1500'; $e.VICTORY_SEND_SPARE_MB = '16'
        $e.KLBF_TEXTURE_MAX_DIM = '512'; $e.KLBF_TEXTURE_MAX_DIM_AUX = '256'; $e.KLBF_TEXTURE_PRESSURE_CAP = '1'
    }
    $e
}

# (29/11, Low performance; idea from ToLIManl/VIctory-Hydra's Max-FPS preset) What the Low performance preset
# lowers, each a switch of ours that is off everywhere else (play.ps1 -LowPerf): name, value, what it lowers.
$script:KlbfLowPerf = [ordered]@{
    KLBF_S_RENDER_SCALE = @('0.5', 'render 1/2', 'render scale 1/2 instead of 2/3 (softer picture)')
    KLBF_LOD_SCALE = @('0.3', 'detail distance', 'world detail distance 0.3 (distant scenery simpler)')
    KLBF_SMALL_CULL = @('3', 'small objects', 'small distant objects hidden sooner')
    KLBF_VEHICLE_LOD_BIAS = @('1', 'vehicles', 'simpler vehicles sooner')
    KLBF_SHADOW_MAX = @('1024', 'shadows', 'shadow maps at most 1024 (softer shadows)')
}
function Get-KlbfLowPerfEnv([bool]$On) {
    $e = [ordered]@{}
    if ($On) { foreach ($k in $script:KlbfLowPerf.Keys) { $e[$k] = $script:KlbfLowPerf[$k][0] } }
    $e
}
# What it lowers: the short list under the presets, the long one in the button's tooltip.
function Get-KlbfLowPerfText([switch]$Long) { $i = if ($Long) { 2 } else { 1 }; (@($script:KlbfLowPerf.Values | ForEach-Object { $_[$i] }) -join ', ') }

# (low-end beta) The experimental choices: play.ps1 switch, environment variable, the tab's text and tooltip.
$script:KlbfExperimental = [ordered]@{
    heapSkip = @{ switch = 'HeapSkip'; text = 'Heap skip (KLBF_HEAP_SKIP)'; tip = 'Skips descriptor slots the game rewrote unchanged; may show a stale texture.' }
    heapSkipVerify = @{ switch = 'HeapSkipVerify'; text = 'Verify mode (slower, for testing)'; tip = 'Checks every skip anyway and writes any mismatch to the log.' }
    rebarUpload = @{ switch = 'RebarUpload'; text = 'ReBAR upload (KLBF_REBAR_UPLOAD), needs Resizable BAR / SAM'; tip = 'Uploads go straight into the card''s memory; no effect without Resizable BAR.' }
    refreshCoalesce = @{ switch = 'RefreshCoalesce'; text = 'Refresh coalesce (KLBF_REFRESH_COALESCE)'; tip = 'Joins buffer refreshes that touch into one.' }
    pagePool = @{ switch = 'PagePool'; text = '16 GB memory pool (VICTORY_PAGE_POOL)'; tip = 'Experimental, may freeze the game: shares texture memory pages to use less RAM. Suspected of a 5-minute freeze on a 16 GB PC; it now turns itself off when it stalls.' }
    safe8gb = @{ switch = 'Safe8GB'; text = '8 GB VRAM safe mode (KLBF_8GB_SAFE)'; tip = 'Stops texture uploads at 65% of the card budget instead of 90%, for 8 GB cards.' }
    emergencyReclaim = @{ switch = 'EmergencyReclaim'; text = 'Emergency memory reclaim (KLBF_EMERGENCY_RECLAIM)'; tip = 'Frees idle command memory when free commit is under 2.5 GB or shared GPU memory is at 88%.' }
}

# (KLBF Lab) Frame generation's kinds and their names: AMD FSR (x2, every card) and NVIDIA DLSS (x2 on RTX 40
# and 50; x3 and more, Multi Frame Generation, on RTX 50: the game asks for no more than the driver makes).
# (v26.11.7) Intel XeSS x2 to x4 on every card (x3 and x4 marked experimental off Intel Arc). KLBF_FG names
# them: fsr, xess2..4, dlss2..6 (the engine's choice.rs).
$script:KlbfFgTypes = [ordered]@{ fsr = 'AMD FSR x2'; xess2 = 'Intel XeSS x2'; xess3 = 'Intel XeSS x3'; xess4 = 'Intel XeSS x4'; dlss2 = 'NVIDIA DLSS x2'; dlss3 = 'NVIDIA DLSS x3'; dlss4 = 'NVIDIA DLSS x4'; dlss6 = 'NVIDIA DLSS x6' }

# (v26.11.7, owner's mock-up v2) The frame generation kinds a card runs, picked apart from the upscaler, with any
# upscaler that gives motion data (none with Built-in or AMD FSR 2): @(@{ key; native; text }). NVIDIA DLSS needs
# the hardware (x2 RTX 40 and 50, x3 and more RTX 50). Native pairs (AMD behind AMD FSR, XeSS behind XeSS, x3
# and x4 on Intel Arc only, DLSS behind DLSS) first; any other pair is offered, marked experimental (the
# engine's choice.rs says it in the log too).
function Get-KlbfFgChoices([string]$Gpu, [string]$Upscaler = 'fsr', [string]$FsrVersion = '') {
    $rtx = if ($Gpu -match 'RTX\s*(\d)0\d\d') { [int]$Matches[1] } else { 0 }
    $arc = $Gpu -match '\bArc\b'
    if ($Upscaler -eq 'title' -or ($Upscaler -eq 'fsr' -and $FsrVersion -eq '2')) { return }
    # (28/11) XeSS x3 and x4 refused off Intel Arc (code -4 on an RX 9070 XT, fell back to x2): offered on Arc only
    $keys = @('fsr', 'xess2') + @(if ($arc) { 'xess3', 'xess4' }) + @(if ($rtx -ge 4) { 'dlss2' }) + @(if ($rtx -ge 5) { 'dlss3', 'dlss4', 'dlss6' })
    # (v26.11.11) NVIDIA's own x2 (RTX 40, 50) and x3 / x4 (RTX 50) are never marked experimental, whatever the
    # upscaler (Profile S passes 'fsr'); x6 still is, behind any upscaler but DLSS
    $nat = { param($k) if ($k -eq 'fsr') { $Upscaler -eq 'fsr' } elseif ($k -like 'xess*') { $Upscaler -eq 'xess' -and ($k -eq 'xess2' -or $arc) } else { $Upscaler -eq 'dlss' -or $k -in 'dlss2', 'dlss3', 'dlss4' } }
    $all = foreach ($k in $keys) { $n = [bool](& $nat $k); @{ key = $k; native = $n; text = $script:KlbfFgTypes[$k] + $(if ($n) { '' } else { ' (experimental)' }) } }
    @($all | Where-Object { $_.native }) + @($all | Where-Object { -not $_.native })
}

# (v26.11.11) The card maker's low latency, one box beside the frame generation, named after the card's maker:
# @{ key (play.ps1 -LowLatency: reflex | xell | ''); text; enabled; forced (ticked and greyed: NVIDIA DLSS frame
# generation needs Reflex, Intel XeSS's needs XeLL); tip }. AMD Radeon Anti-Lag 2: not with AMD frame generation
# yet (greyed then). Radeon Boost is the driver's own, not ours to drive.
function Get-KlbfLowLatency([string]$Gpu, [string]$FgKey = '') {
    $what = 'Less delay between the controller and the picture, most useful with frame generation. It does not give more fps (it can cost a few).'
    if ($Gpu -match 'NVIDIA|GeForce') { $f = $FgKey -like 'dlss*'; $k = 'reflex'; $t = 'NVIDIA Reflex'; $need = ' On: NVIDIA DLSS frame generation needs it.' }
    elseif ($Gpu -match 'Intel|\bArc\b') { $f = $FgKey -like 'xess*'; $k = 'xell'; $t = 'Intel XeLL'; $need = ' On: Intel XeSS frame generation needs it.' }
    elseif ($Gpu -match 'AMD|Radeon') {
        if ($FgKey -eq 'fsr') { return @{ key = ''; text = 'AMD Radeon Anti-Lag 2'; enabled = $false; forced = $false; tip = "Not with AMD FSR frame generation yet. $what" } }
        $f = $false; $k = 'antilag'; $t = 'AMD Radeon Anti-Lag 2'; $need = ''
    }
    else { return @{ key = ''; text = 'Low latency'; enabled = $false; forced = $false; tip = "Not on this card. $what" } }
    @{ key = $k; text = $t; enabled = -not $f; forced = $f; tip = $what + $(if ($f) { $need } else { '' }) }
}

# (v26.11.7, mock-up v2) The upscaler made for a card: NVIDIA DLSS on RTX, Intel XeSS on Arc, AMD FSR 4 on RDNA 4,
# AMD FSR 3.1 elsewhere (the upscaler list's keys).
function Get-KlbfOwnUpscaler([string]$Gpu) {
    switch ((Get-KlbfGpuKind $Gpu).gen) { 'NVIDIA RTX' { 'dlss' } 'Intel Arc' { 'xess' } 'RDNA 4' { 'fsr:4' } default { 'fsr:3.1' } }
}

# (v26.11.7) The frame rate caps for a display (Hz, 0 unknown: all) and a frame generation (frames shown per
# rendered one, 1 none), @(@{ key; text }): none above the display, none under 15 rendered.
function Get-KlbfFpsCapChoices([int]$Hz, [int]$Mult = 1) {
    @{ key = 0; text = $(if ($Hz) { "Off ($Hz Hz)" } else { 'Off' }) }
    foreach ($v in @($script:KlbfFpsCaps | Where-Object { $_ -and (-not $Hz -or $_ -le $Hz) -and $_ / $Mult -ge 15 })) {
        @{ key = $v; text = "$v fps" + $(if ($Mult -gt 1) { " ($([math]::Round($v / $Mult)) rendered)" } else { '' }) }
    }
}

# (v26.11.7) The upscalers a card can pick (NVIDIA DLSS on GeForce RTX only) and each one's versions.
# (v26.11.7, owner) The upscalers a card can pick, one list (no FSR version list: each FSR is its own entry,
# KLBF_FSR_VERSION=4 | 3.1 | 2), @{ key = text }: NVIDIA DLSS on GeForce RTX only.
function Get-KlbfUpscalers([string]$Gpu) {
    $gen = (Get-KlbfGpuKind $Gpu).gen
    $u = [ordered]@{ title = 'Built-in (console)' }
    # (v26.11.7, owner) AMD FSR 4 on every card; off RDNA 4 it is heavy (#151: FSR 3.1 is recommended there)
    $u['fsr:4'] = if ($gen -eq 'RDNA 4') { 'AMD FSR 4' } else { 'AMD FSR 4 (experimental, heavy on this card)' }
    $u['fsr:3.1'] = 'AMD FSR 3.1'; $u['fsr:2'] = 'AMD FSR 2 (last resort)'; $u['xess'] = 'Intel XeSS'
    if ($gen -eq 'NVIDIA RTX') { $u['dlss'] = 'NVIDIA DLSS' }
    $u
}
# The version (model) list, only for NVIDIA DLSS and Intel XeSS.
function Get-KlbfUpscalerVersions([string]$Upscaler) {
    $v = [ordered]@{}
    switch ($Upscaler) {
        'xess' { $v['3'] = 'XeSS 3' }
        'dlss' { $v['4.5'] = 'DLSS 4.5 (2nd gen transformer)'; $v['4'] = 'DLSS 4 (transformer)'; $v['3.7'] = 'DLSS 3.7 (classic, CNN)' }
    }
    $v
}
function Get-KlbfPresetName([string]$Upscaler, [string]$Preset) { if ($Upscaler -eq 'dlss' -and $Preset -eq 'native') { 'DLAA (native)' } else { $script:KlbfPresets[$Preset] } }

# Any object (a parsed JSON) over the defaults: unknown or invalid values keep the default.
function ConvertTo-KlbfChoice($o) {
    $c = Get-KlbfDefaults
    if (-not $o) { return $c }
    if ($o.profile -in 'X', 'S') { $c.profile = [string]$o.profile }
    if ($o.upscaler -in 'fsr', 'title', 'dlss', 'xess') { $c.upscaler = [string]$o.upscaler }
    if ($o.fgType -in $script:KlbfFgTypes.Keys) { $c.fgType = [string]$o.fgType }
    if ($o.fpsCap -in $script:KlbfFpsCaps) { $c.fpsCap = [int]$o.fpsCap }
    if ($o.lowLatency -is [bool]) { $c.lowLatency = $o.lowLatency }
    if ($o.lowLatencyKind -in 'reflex', 'xell', 'antilag') { $c.lowLatencyKind = [string]$o.lowLatencyKind }
    if ($o.preset -in $script:KlbfPresets.Keys) { $c.preset = [string]$o.preset }
    # Ultra Quality is XeSS's only
    if ($c.preset -eq 'ultraquality' -and $c.upscaler -ne 'xess') { $c.preset = 'quality' }
    if ($o.fsrVersion -in '4', '3.1', '2') { $c.fsrVersion = [string]$o.fsrVersion }
    if ($o.dlssModel -in '4.5', '4', '3.7') { $c.dlssModel = [string]$o.dlssModel }
    if ($o.adapter -is [string]) { $c.adapter = $o.adapter }
    if ($o.output -in $script:KlbfModes) { $c.output = [string]$o.output }
    if ($o.frameGen -is [bool]) { $c.frameGen = $o.frameGen }
    if ($o.advanced -is [bool]) { $c.advanced = $o.advanced }
    if ($o.game -is [string]) { $c.game = $o.game }
    if ($o.shotsDir -is [string]) { $c.shotsDir = $o.shotsDir }
    if ($o.borderless -is [bool]) { $c.borderless = $o.borderless }
    if ($o.launchOptions -is [string]) { $c.launchOptions = $o.launchOptions.Trim() }
    if ($o.memory -in $script:KlbfMemoryLevels.Keys) { $c.memory = [string]$o.memory }
    if ($o.lowPerf -is [bool]) { $c.lowPerf = $o.lowPerf }
    if ($o.checkUpdates -is [bool]) { $c.checkUpdates = $o.checkUpdates }
    if ($o.preReleases -is [bool]) { $c.preReleases = $o.preReleases }
    if ($o.start -is [string] -and $o.start -match '^(menu|new|auto|SARC.*~[0-9a-f]{16})$') { $c.start = $o.start }
    foreach ($k in $script:KlbfExperimental.Keys) { if ($o.$k -is [bool]) { $c[$k] = $o.$k } }
    if (($o.display -is [int] -or $o.display -is [long]) -and $o.display -ge -1 -and $o.display -lt 16) { $c.display = [int]$o.display }
    $c
}

# (28/11) Launch options: "NAME=value NAME=value" as an ordered table. Names KLBF_ or VICTORY_ only, values
# without quotes, spaces or shell characters; anything else throws a message to show, and nothing starts.
function ConvertFrom-KlbfLaunchOptions([string]$Text) {
    $o = [ordered]@{}
    foreach ($t in ($Text -split '\s+' | Where-Object { $_ })) {
        if ($t -cnotmatch '^((KLBF|VICTORY)_[A-Z0-9_]+)=([A-Za-z0-9_.,:+/=\-]+)$') {
            throw "Launch option not used: $t. Write NAME=value, the name in capitals starting with KLBF_ or VICTORY_, the value with no quotes or special characters (example: KLBF_RAW_VIEW_FIX=0)."
        }
        $o[$Matches[1]] = $Matches[3]
    }
    $o
}

# (27/11) Where F8's screenshots go (KLBF_SHOTS_DIR): the folder chosen in Settings, else Pictures\KLBF Lab
# (made by the game on the first screenshot).
function Get-KlbfShotsDir($Choice) {
    if ($Choice -and $Choice.shotsDir) { return [string]$Choice.shotsDir }
    Join-Path ([Environment]::GetFolderPath('MyPictures')) 'KLBF Lab'
}

# (27/11) What play.ps1 does when the game ends with $Code: 10 (F10, Settings) opens the settings window,
# whose Play starts it again; 11 (F11, Restart) starts it again with the same settings; anything else stops.
# After a benchmark (whatever the exit): 'quick', the settings window on the Options tab with the new card.
# (28/11, owner) A game started from the settings window brings it back when it closes (as after a bench), crash
# included: results, Report a bug and Play again are right there. -NoMenu starts (tests, shortcuts) just end.
function Get-KlbfNextStart([int]$Code, [bool]$Bench = $false, [bool]$FromMenu = $false) {
    if ($Bench) { return 'quick' }
    switch ($Code) { 10 { 'settings' } 11 { 'restart' } default { if ($FromMenu) { 'settings' } else { '' } } }
}

# F11's start: play.ps1's own parameters again, without the settings window.
function Get-KlbfRestartArgs($Bound) {
    $a = @{}
    foreach ($k in $Bound.Keys) { if ($k -notin 'Setup', 'Quick') { $a[$k] = $Bound[$k] } }
    $a.NoMenu = [switch]$true
    $a
}

# (27/11) The desktop shortcut that starts this build: "KLBF Lab.cmd" (beside play.ps1, written when the
# shortcut is made), run minimized, starts PowerShell hidden on the folder's play.ps1 with -Setup (the settings
# window first; it shows itself, see Set-KlbfTheme). v26.11.3: a .cmd, not a .vbs, which Windows Defender's
# cloud heuristics flagged as a trojan (a script starting a hidden PowerShell).
function Get-KlbfShortcutSpec([string]$BuildDir = $PSScriptRoot, [string]$Victory = '') {
    $ico = Join-Path $BuildDir 'klbf-lab.ico'
    if (-not (Test-Path -LiteralPath $ico)) { $ico = Join-Path $BuildDir 'apps\victory\klbf-lab.ico' }
    # (v26.11.6) "KLBF Lab.exe" when the folder has it: no console flash
    $exe = Join-Path $BuildDir 'KLBF Lab.exe'
    $cmd = Join-Path $BuildDir 'KLBF Lab.cmd'
    @{
        target = $(if (Test-Path -LiteralPath $exe) { $exe } else { $cmd })
        arguments = ''
        workdir = $BuildDir
        icon = $ico
        starter = Join-Path $BuildDir 'KLBF Lab.cmd'
    }
}

# (27/11) The files of the launcher's folder lose the downloaded-from-the-internet mark (Mark of the Web) a
# zip extracted without "Unblock" gives them, which can stop the starter and warn on victory.exe. Silent, at
# every start (a file already unblocked costs nothing).
function Unblock-KlbfFolder([string]$Dir) {
    try { Get-ChildItem -LiteralPath $Dir -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue } catch {}
}

# (v26.11.3) A desktop shortcut made by v26.11.1/.2 runs wscript on "KLBF Lab.vbs", which an update moves
# away: pointed again at this folder's "KLBF Lab.cmd" (written if missing). Only our own shortcut is touched.
function Repair-KlbfShortcut([string]$BuildDir, [string]$Path = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'KLBF Lab.lnk')) {
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return }
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut($Path)
        $vbs = $s.TargetPath -like '*wscript.exe' -and $s.Arguments -like "*$BuildDir*KLBF Lab.vbs*"
        # (29/11, #155) A shortcut to another KLBF Lab folder holding an OLDER version (the one that made it): it now
        # starts this one. A tester who extracted a new version beside the old one and used the old shortcut was
        # still on the old version without knowing. Never to an older version (going back stays a choice).
        $dir = [string]$s.WorkingDirectory
        $stale = $false
        if ($dir -and $dir.TrimEnd([char]92) -ne $BuildDir.TrimEnd([char]92) -and (Test-Path -LiteralPath (Join-Path $dir 'play.ps1'))) {
            $num = { param($v) if ($v -match '^v(\d+\.\d+\.\d+)') { [version]$Matches[1] } else { $null } }
            $theirs = & $num (Get-KlbfVersion $dir); $mine = & $num (Get-KlbfVersion $BuildDir)
            $stale = $theirs -and $mine -and $mine -gt $theirs
        }
        if (-not ($vbs -or $stale)) { return }
        New-KlbfShortcut (Get-KlbfShortcutSpec $BuildDir) $Path | Out-Null
        if ($stale) { Add-KlbfLauncherLog "Desktop shortcut moved from $dir to this newer version" }
    } catch {}
}

# The starter script: the folder from its own place (%~dp0), PowerShell hidden, not waited for.
function Get-KlbfStarterText {
    @(
        '@echo off'
        'rem KLBF Lab: starts play.ps1 of this folder (double-click this file, or the desktop shortcut).'
        'start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0play.ps1" -Victory "%~dp0victory.exe" -Setup'
    ) -join "`r`n"
}

# (29/11, owner) The official components the release zip does not carry: components.json, the only list
# (Install-KlbfComponent, the window and tests\components.ps1 read it; a file victory.exe or the launcher loads that
# is not in it fails that test). Read from our repository over HTTPS ($script:KlbfComponentsUrl, refreshed once the
# window is open and kept in <launcher>\components.json), else the copy beside this script (the zip's, offline):
# the higher "revision" wins. So a version, a link or a new component needs no new launcher.
# Safety: an entry is taken only if every URL starts with one of the makers' own sites below (written here, never in
# the file), every file is a DLL with a plain name, its folder a plain name, and it has its SHA-256s (each file's,
# or the zip's as its maker publishes it); any other is refused and said. Install-KlbfComponent never puts a file
# whose SHA-256 does not match. Each entry: id, maker, name, version, purpose, for ('' or amd/nvidia/intel),
# source (shown), sizeMB, dir, zip or base, zipSha256, files (path, sha256), license (path in the zip, name here).
$script:KlbfComponentsUrl = 'https://raw.githubusercontent.com/PastiiJay/klbf-lab/main/components.json'
$script:KlbfComponentsBundled = Join-Path $PSScriptRoot 'components.json'
$script:KlbfComponentSites = @('https://www.nuget.org/api/v2/package/', 'https://api.nuget.org/', 'https://github.com/GPUOpen-LibrariesAndSDKs/',
    'https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/', 'https://github.com/NVIDIA-RTX/', 'https://github.com/NVIDIAGameWorks/', 'https://github.com/intel/')
$script:KlbfComponentListCache = $null

# Why an entry of components.json is refused ('' when it is taken).
function Test-KlbfComponentEntry($e, [string[]]$Sites = $script:KlbfComponentSites) {
    if ([string]$e.id -notmatch '^[a-z0-9]+$') { return 'no plain id' }
    foreach ($k in 'maker', 'name', 'version', 'source') { if (-not $e.$k) { return "no $k" } }
    if ([string]$e.dir -notmatch '^[A-Za-z0-9_]+$') { return 'no plain folder name' }
    $urls = @($e.zip, $e.base | Where-Object { $_ })
    if (-not $urls.Count) { return 'no URL' }
    foreach ($u in $urls) { $ok = @($Sites | Where-Object { ([string]$u).StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }).Count; if (-not $ok -or $u -match '\.\.|[\s@]' -or $u.Contains([string][char]92)) { return "not an official site: $u" } }
    if ($e.base -and $e.zip) { return 'both a zip and a base URL' }
    $files = @($e.files)
    if (-not $files.Count) { return 'no files' }
    foreach ($f in $files) {
        if ([string]$f.path -notmatch '^([A-Za-z0-9_.\-]+/)*[A-Za-z0-9_.\-]+\.dll$' -or $f.path -match '\.\.') { return "not a plain DLL: $($f.path)" }
        if (-not ($e.zipSha256 -match '^[0-9a-f]{64}$') -and [string]$f.sha256 -notmatch '^[0-9a-f]{64}$') { return "no SHA-256 for $($f.path)" }
    }
    if ($e.base -and @($files | Where-Object { [string]$_.sha256 -notmatch '^[0-9a-f]{64}$' }).Count) { return 'a file without its SHA-256' }
    if (@($e.license).Count -ne 2 -or [string]@($e.license)[1] -notmatch '^[A-Za-z0-9_.\-]+\.(txt|md)$' -or [string]@($e.license)[0] -match '\.\.') { return 'no license' }
    ''
}

# components.json's text as @{ revision; list = [ordered]@{ id = spec }; refused = @('id: why') } (specs as
# Install-KlbfComponent takes them), $null when it is not one.
function ConvertFrom-KlbfComponents([string]$Json) {
    $o = try { $Json | ConvertFrom-Json } catch { $null }
    if (-not $o -or $o.schema -ne 1 -or -not $o.components) { return $null }
    $list = [ordered]@{}; $refused = @()
    foreach ($e in @($o.components)) {
        $why = Test-KlbfComponentEntry $e
        if ($why) { $refused += "$($e.id): $why"; continue }
        $files = [ordered]@{}; foreach ($f in @($e.files)) { $files[[string]$f.path] = [string]$f.sha256 }
        $list[[string]$e.id] = @{ name = [string]$e.name; maker = [string]$e.maker; version = [string]$e.version; purpose = [string]$e.purpose; for = [string]$e.for
            source = [string]$e.source; sizeMB = [double]$e.sizeMB; dir = [string]$e.dir; zip = [string]$e.zip; base = [string]$e.base; zipSha = [string]$e.zipSha256
            files = $files; license = @([string]@($e.license)[0], [string]@($e.license)[1]) }
    }
    @{ revision = [int]$o.revision; list = $list; refused = $refused }
}

# The list in use: the downloaded copy or the bundled one, the higher revision (refused entries logged once).
function Get-KlbfComponentList {
    if ($script:KlbfComponentListCache) { return $script:KlbfComponentListCache.list }
    $best = $null
    foreach ($f in @((Join-Path (Get-KlbfLauncherDir) 'components.json'), $script:KlbfComponentsBundled)) {
        $c = try { ConvertFrom-KlbfComponents ([IO.File]::ReadAllText($f)) } catch { $null }
        if ($c -and $c.list.Count -and (-not $best -or $c.revision -gt $best.revision)) { $best = $c }
    }
    if (-not $best) { $best = @{ revision = 0; list = [ordered]@{}; refused = @('components.json missing or unreadable') } }
    foreach ($r in $best.refused) { Add-KlbfLauncherLog "Component refused: $r" }
    $script:KlbfComponentListCache = $best
    $best.list
}

# (29/11) components.json from our repository (HTTPS, 5 s at most), kept in <launcher>\components.json when it is
# readable and newer; @{ revision; list; refused } or $null (offline: the list in use stays).
function Update-KlbfComponentList([string]$Url = $script:KlbfComponentsUrl) {
    try {
        if (-not $Url.StartsWith('https://')) { return $null }
        $req = [Net.WebRequest]::Create($Url); $req.Timeout = 5000; if ($req -is [Net.HttpWebRequest]) { $req.ReadWriteTimeout = 5000; $req.UserAgent = 'KLBF-Lab-launcher' }
        $res = $req.GetResponse(); try { $text = (New-Object IO.StreamReader($res.GetResponseStream())).ReadToEnd() } finally { $res.Close() }
        $c = ConvertFrom-KlbfComponents $text
        if (-not $c -or -not $c.list.Count) { return $null }
        $now = $script:KlbfComponentListCache
        if ($now -and $c.revision -le $now.revision) { return $null }
        $d = Get-KlbfLauncherDir; New-Item -ItemType Directory -Force -Path $d | Out-Null
        [IO.File]::WriteAllText((Join-Path $d 'components.json'), $text)
        $script:KlbfComponentListCache = $c
        $c
    } catch { $null }
}

# Fetches one of them into the build folder, each file checked against its SHA-256 (or its zip against the zip's)
# before it is put in place, the license beside them. $true when all are there.
# (29/11, owner) Each component's folder keeps klbf-files.json: the list's version of it and every file's SHA-256
# (checked when it was put there), size and date. A start compares sizes and dates (milliseconds); -Verify (or a
# size or date that moved) hashes every file against it. Missing or changed: fetched again (damaged); another
# version in the list: fetched again (update), and if that fails while the old files are still whole, they are
# kept ($true, said). $Progress (a synchronized hashtable, Start-KlbfComponentJob): what is fetched, for the window.
function Install-KlbfComponent([string]$Name, [string]$BuildDir, [switch]$CheckOnly, [switch]$Verify, $Progress = $null) {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
    $c = (Get-KlbfComponentList)[$Name]
    if (-not $c) { throw "Unknown component: $Name" }
    $dst = Join-Path $BuildDir $c.dir
    # (27/11) Checked by hash, not only there: a newer launcher with other component versions fetches them again
    # (A file of a hash-checked zip: there, beside the zip's hash noted when it was taken out.)
    $stamp = Join-Path $dst 'zip.sha256'
    $have = { param($rel) $p = Join-Path $dst (Split-Path -Leaf $rel); (Test-Path -LiteralPath $p) -and $(if ($c.zipSha) { (Test-Path -LiteralPath $stamp) -and (Get-Content -LiteralPath $stamp -TotalCount 1) -eq $c.zipSha } else { (Get-FileHash -Algorithm SHA256 -LiteralPath $p).Hash -eq $c.files[$rel] }) }
    # The manifest: the version (the zip's hash, or the files' own) and each file's hash, size and date
    $version = if ($c.zipSha) { $c.zipSha } else { @($c.files.Values) -join ',' }
    $list = Join-Path $dst 'klbf-files.json'
    $leaves = @($c.files.Keys | ForEach-Object { Split-Path -Leaf $_ })
    $sha = { param($p) (Get-FileHash -Algorithm SHA256 -LiteralPath $p).Hash.ToLower() }
    # The manifest is also the list of what the launcher put there (files, license, stamp): the only files it removes
    $extra = @($c.license[1]) + @(if ($c.zipSha) { 'zip.sha256' })
    $write = {
        $o = @{ id = $Name; version = $version; files = @{}; extra = $extra }
        foreach ($l in $leaves) { $i = Get-Item -LiteralPath (Join-Path $dst $l); $o.files[$l] = @{ sha = (& $sha $i.FullName); length = $i.Length; ticks = $i.LastWriteTimeUtc.Ticks } }
        try { $o | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $list -Encoding ascii } catch {}
    }
    $m = try { Get-Content -LiteralPath $list -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }
    if ($m -and $m.version -eq $version) {
        $same = { param($l) $e = $m.files.$l; $i = Get-Item -LiteralPath (Join-Path $dst $l) -ErrorAction SilentlyContinue; $e -and $i -and $i.Length -eq [int64]$e.length -and $i.LastWriteTimeUtc.Ticks -eq [int64]$e.ticks }
        $whole = { param($l) $e = $m.files.$l; $p = Join-Path $dst $l; $e -and (Test-Path -LiteralPath $p -PathType Leaf) -and (& $sha $p) -eq $e.sha }
        if (-not $Verify -and @($leaves | Where-Object { -not (& $same $_) }).Count -eq 0) { return $true }
        # A size or date that moved, or -Verify: the files' hashes decide (the same content: the dates noted again)
        if (@($leaves | Where-Object { -not (& $whole $_) }).Count -eq 0) { & $write; return $true }
    } elseif (-not $m -and @($c.files.Keys | Where-Object { -not (& $have $_) }).Count -eq 0) {
        # Fetched by an older launcher (no manifest yet): its own check passed, the manifest is written now
        & $write; return $true
    }
    # Why it is fetched: another version in the list (update), files there but wrong (damaged), or none (new)
    $update = $m -and $m.version -ne $version
    $mode = if ($update) { 'update' } elseif (@($leaves | Where-Object { Test-Path -LiteralPath (Join-Path $dst $_) }).Count) { 'damaged' } else { 'new' }
    if ($Progress) { $Progress.mode[$Name] = $mode }
    if ($CheckOnly) { return $false }
    # An update that fails keeps the old files when they are still whole (their own manifest's hashes)
    $oldOk = $update -and @($m.files.PSObject.Properties | Where-Object { $p = Join-Path $dst $_.Name; -not ((Test-Path -LiteralPath $p -PathType Leaf) -and (& $sha $p) -eq $_.Value.sha) }).Count -eq 0 -and @($m.files.PSObject.Properties).Count
    if ($Progress) { $Progress.current = $Name; $Progress.mode[$Name] = $mode; $Progress.state[$Name] = 'fetching'; $Progress.fetching = $true; $Progress.done = 0; $Progress.total = 0; $Progress.part = '' }
    # A download in 256 KB steps, its bytes in $Progress (never a silent wait)
    $fetch = {
        param($url, $out)
        $req = [Net.WebRequest]::Create($url); $req.Timeout = 30000
        if ($req -is [Net.HttpWebRequest]) { $req.ReadWriteTimeout = 30000; $req.UserAgent = 'KLBF-Lab-launcher' }
        $res = $req.GetResponse()
        try {
            if ($Progress) { $Progress.done = 0; $Progress.total = [int64]$res.ContentLength }
            $in = $res.GetResponseStream(); $fs = [IO.File]::Create($out); $buf = New-Object byte[] 262144; $n = 0; $got = [int64]0
            try { while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) { $fs.Write($buf, 0, $n); $got += $n; if ($Progress) { $Progress.done = $got } } } finally { $fs.Dispose(); $in.Dispose() }
        } finally { $res.Close() }
    }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "klbf-$Name-$([guid]::NewGuid().ToString('N'))"
    $ok = @(& { try {
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        $all = @($c.files.Keys) + $c.license[0]
        $get = { param($rel) $out = Join-Path $tmp ($rel -replace '/', '_'); if ($Progress) { $Progress.part = "file $([array]::IndexOf($all, $rel) + 1) of $($all.Count)" }; & $fetch "$($c.base)/$rel" $out; $out }
        if ($c.zipSha) {
            $zip = Join-Path $tmp 'p.zip'
            & $fetch $c.zip $zip
            if ($Progress) { $Progress.part = 'checking' }
            if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash -ne $c.zipSha) { return $false }
            # Only the files named, each from its shortest path in the zip (bin/x64, not a sub-folder of it)
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $z = [IO.Compression.ZipFile]::OpenRead($zip)
            try {
                foreach ($rel in @($c.files.Keys) + $c.license[0]) {
                    $e = @($z.Entries | Where-Object { ('/' + $_.FullName.Replace([char]92, [char]47)) -like "*/$rel" } | Sort-Object { $_.FullName.Length })[0]
                    if (-not $e) { return $false }
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $tmp ($rel -replace '/', '_')), $true)
                }
            } finally { $z.Dispose() }
            $get = { param($rel) Join-Path $tmp ($rel -replace '/', '_') }
        } elseif ($c.zip) {
            & $fetch $c.zip (Join-Path $tmp 'p.zip')
            Expand-Archive -LiteralPath (Join-Path $tmp 'p.zip') -DestinationPath (Join-Path $tmp 'p')
            $get = { param($rel) Join-Path (Join-Path $tmp 'p') $rel }
        }
        $got = [ordered]@{}
        foreach ($rel in $c.files.Keys) {
            $f = & $get $rel
            if (-not $c.zipSha -and (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash -ne $c.files[$rel]) { return $false }
            $got[$rel] = $f
        }
        $lic = & $get $c.license[0]
        New-Item -ItemType Directory -Force -Path $dst | Out-Null
        foreach ($rel in $got.Keys) { Copy-Item -LiteralPath $got[$rel] -Destination (Join-Path $dst (Split-Path -Leaf $rel)) -Force }
        Copy-Item -LiteralPath $lic -Destination (Join-Path $dst $c.license[1]) -Force
        if ($c.zipSha) { Set-Content -LiteralPath $stamp -Value $c.zipSha -Encoding ascii }
        & $write
        # (29/11, owner) The new files checked and in place: what the old version put there and the new one does
        # not have goes (only names from its own manifest, inside this folder)
        if ($m) {
            $old = @(@($m.files.PSObject.Properties | ForEach-Object { $_.Name }) + @($m.extra) | Where-Object { $_ -and $_ -match '^[A-Za-z0-9_.\-]+$' -and $_ -notin $leaves -and $_ -notin $extra })
            foreach ($x in $old) { Remove-Item -LiteralPath (Join-Path $dst $x) -Force -ErrorAction SilentlyContinue }
        }
        $true
    } catch { $false } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue; if ($Progress) { $Progress.fetching = $false } } })[-1]
    if (-not $ok -and $oldOk) { if ($Progress) { $Progress.kept[$Name] = $true }; return $true }
    [bool]$ok
}

# (29/11, owner) A component's name as the window says it ("AMD FidelityFX SDK (FSR)"), from the list.
function Get-KlbfComponentName([string]$Name) { $c = (Get-KlbfComponentList)[$Name]; if ($c) { $c.name } else { $Name } }

# Components checked by their SHA-256 in this launcher run (the menu's check after the window opened): play.ps1
# then compares sizes and dates only; any other is hashed before the game starts (never a doubtful component).
$script:KlbfComponentsChecked = @{}
# The settings window's run of them (Show-KlbfMenu), which play.ps1 waits for before checking again
$script:KlbfComponentRun = @{ job = $null }

# (29/11) play.ps1's check before the game: each of $Names right (sizes and dates; hashed too unless the settings
# window's run hashed it), else the components window (Install / Update / Repair, then the progress). The
# window's run still going: waited for first. @{ name = $true|$false }.
function Confirm-KlbfComponents([string[]]$Names, [string]$BuildDir) {
    $run = $script:KlbfComponentRun.job
    if ($run -and -not $run.job.IsCompleted) { $st = Show-KlbfComponentProgress $run; foreach ($k in $st.result.Keys) { $script:KlbfComponentsChecked[$k] = $st.result[$k] } }
    $r = @{}; $need = @()
    foreach ($n in $Names) {
        if (Install-KlbfComponent $n $BuildDir -CheckOnly -Verify:(-not $script:KlbfComponentsChecked[$n])) { $r[$n] = $true; $script:KlbfComponentsChecked[$n] = $true } else { $need += $n }
    }
    if ($need) {
        $st = Show-KlbfComponentProgress (Start-KlbfComponentJob $need $BuildDir $true)
        foreach ($n in $need) { $r[$n] = [bool]$st.result[$n]; if ($r[$n]) { $script:KlbfComponentsChecked[$n] = $true } }
    }
    $r
}

# (29/11, owner) Folders beside victory.exe that the launcher filled (a klbf-files.json) for a component no longer
# in components.json: @(@{ dir; id }), offered for removal in the components window.
function Get-KlbfOldComponents([string]$BuildDir, $List = (Get-KlbfComponentList)) {
    $dirs = @($List.Values | ForEach-Object { $_.dir.ToLower() })
    @(foreach ($d in @(Get-ChildItem -LiteralPath $BuildDir -Directory -ErrorAction SilentlyContinue)) {
        $m = try { Get-Content -LiteralPath (Join-Path $d.FullName 'klbf-files.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }
        if ($m -and $d.Name.ToLower() -notin $dirs) { @{ dir = $d.FullName; id = $(if ($m.id) { [string]$m.id } else { $d.Name }) } }
    })
}

# Removes only what the launcher put in such a folder (its manifest's files, license, stamp, the manifest), then the
# folder if nothing else is left in it. Never another file.
function Remove-KlbfComponentFolder([string]$Dir) {
    $m = try { Get-Content -LiteralPath (Join-Path $Dir 'klbf-files.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch { return $false }
    $mine = @(@($m.files.PSObject.Properties | ForEach-Object { $_.Name }) + @($m.extra) + 'klbf-files.json' | Where-Object { $_ -and $_ -match '^[A-Za-z0-9_.\-]+$' })
    foreach ($x in $mine) { Remove-Item -LiteralPath (Join-Path $Dir $x) -Force -ErrorAction SilentlyContinue }
    if (-not @(Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $Dir -Force -ErrorAction SilentlyContinue }
    $true
}

# (29/11) What the player said no to (Not now, or unticked): @{ id = version }, in <launcher>\components-skipped.json.
# The settings window does not offer them again until their version changes (Play still asks when it needs one).
function Get-KlbfSkippedComponents { $o = try { Get-Content -LiteralPath (Join-Path (Get-KlbfLauncherDir) 'components-skipped.json') -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }; $h = @{}; if ($o) { foreach ($q in $o.PSObject.Properties) { $h[$q.Name] = [string]$q.Value } }; $h }
function Save-KlbfSkippedComponents($Skipped) { try { $d = Get-KlbfLauncherDir; New-Item -ItemType Directory -Force -Path $d | Out-Null; $Skipped | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $d 'components-skipped.json') -Encoding ascii } catch {} }

# (29/11) The components of $Names in a runspace of this process (no window): $Refresh first reads components.json
# from our repository (a newer one: every component of it checked); each one checked ($Verify: every file hashed);
# $Fetch: the ones to fetch (p.todo) fetched one by one. @{ ps; job; p; names; dir } with p the shared state: list
# (a newer list), names, todo, current, mode/state per component ('new'|'update'|'damaged'; 'waiting'|'fetching'|
# 'ok'|'kept'|'failed'), done/total bytes of the file being fetched, part, result per component.
function Start-KlbfComponentJob([string[]]$Names, [string]$BuildDir, [bool]$Verify = $false, [bool]$Fetch = $false, [bool]$Refresh = $false) {
    $null = Get-KlbfComponentList
    $p = [hashtable]::Synchronized(@{ list = $null; names = $Names; todo = $null; current = ''; fetching = $false; done = 0; total = 0; part = ''
            mode = [hashtable]::Synchronized(@{}); state = [hashtable]::Synchronized(@{}); kept = [hashtable]::Synchronized(@{}); result = [hashtable]::Synchronized(@{}) })
    $defs = (('Get-KlbfHome', 'Get-KlbfLauncherDir', 'Test-KlbfComponentEntry', 'ConvertFrom-KlbfComponents', 'Get-KlbfComponentList', 'Update-KlbfComponentList', 'Install-KlbfComponent') |
        ForEach-Object { "function $_ {$((Get-Item "function:$_").ScriptBlock)}" }) -join "`n"
    $ps = [powershell]::Create()
    $null = $ps.AddScript("param(`$Names, `$Dir, `$Verify, `$P, `$Fetch, `$Refresh, `$Cache, `$Sites, `$Url)`n$defs`n" + @'
$script:KlbfComponentListCache = $Cache; $script:KlbfComponentSites = $Sites
if ($Refresh) { $n = Update-KlbfComponentList $Url; if ($n) { $P.list = $n; $Names = @($n.list.Keys) } }
$list = Get-KlbfComponentList
$Names = @($Names | Where-Object { $list.Contains($_) }); $P.names = $Names
$todo = @(foreach ($n in $Names) { if (Install-KlbfComponent $n $Dir -CheckOnly -Verify:$Verify -Progress $P) { $P.result[$n] = $true } else { $n } })
foreach ($n in $todo) { $P.state[$n] = 'waiting' }
$P.todo = $todo
if ($Fetch) {
    foreach ($n in $todo) {
        $P.result[$n] = [bool](Install-KlbfComponent $n $Dir -Verify:$Verify -Progress $P)
        $P.state[$n] = if (-not $P.result[$n]) { 'failed' } elseif ($P.kept[$n]) { 'kept' } else { 'ok' }
    }
}
'@).AddArgument($Names).AddArgument($BuildDir).AddArgument($Verify).AddArgument($p).AddArgument($Fetch).AddArgument($Refresh).AddArgument($script:KlbfComponentListCache).AddArgument($script:KlbfComponentSites).AddArgument($script:KlbfComponentsUrl)
    @{ ps = $ps; job = $ps.BeginInvoke(); p = $p; names = $Names; dir = $BuildDir; fetch = $Fetch }
}

# (29/11, owner) The window's title: the makers of what is fetched, "Downloading Microsoft, AMD and NVIDIA files
# (first start only)"; "Updating ..." when every one is a new version, "first start only" only when none was there.
function Get-KlbfComponentTitle($P) {
    $list = Get-KlbfComponentList
    $makers = @(@($P.todo) | ForEach-Object { $list[$_].maker } | Select-Object -Unique)
    $who = if ($makers.Count -le 1) { "$makers" } else { (($makers[0..($makers.Count - 2)]) -join ', ') + ' and ' + $makers[-1] }
    $modes = @(@($P.todo) | ForEach-Object { $P.mode[$_] } | Where-Object { $_ })
    $verb = if ($modes.Count -and -not @($modes | Where-Object { $_ -ne 'update' }).Count) { 'Updating' } elseif (@($modes | Where-Object { $_ -eq 'damaged' }).Count) { 'Repairing' } else { 'Downloading' }
    $first = -not @($modes | Where-Object { $_ -ne 'new' }).Count
    "$verb $who files" + $(if ($verb -eq 'Downloading' -and $first) { ' (first start only)' } else { '' })
}

# (29/11, owner) A component's line: "AMD FidelityFX SDK (FSR) - file 2 of 4, 3.1 of 9.8 MB - from github.com/...",
# "Updating AMD FidelityFX SDK (FSR) to 2.4.0 (FSR 4.1.2) - ...", "... is damaged, downloading it again - ...",
# "... - waiting", "... - ready (checked)", "... could not be downloaded (offline, or the server is down)."
function Get-KlbfComponentLine($P, [string]$Name = $P.current) {
    $c = (Get-KlbfComponentList)[$Name]
    $d = [char]0x2014
    $what = switch ($P.mode[$Name]) { 'update' { "Updating $($c.name) to $($c.version)" } 'damaged' { "$($c.name) is damaged, downloading it again" } default { $c.name } }
    switch ($P.state[$Name]) {
        'waiting' { return "$what $d waiting" }
        'ok' { return "$($c.name) $($c.version) $d ready (checked)" }
        'kept' { return "$($c.name) could not be updated (offline, or the server is down): the installed version is kept." }
        'failed' { return "$($c.name) could not be downloaded (offline, or the server is down)." }
    }
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $size = if ($Name -ne $P.current) { '' } elseif ($P.total -gt 0) { [string]::Format($inv, '{0:0.0} of {1:0.0} MB', $P.done / 1MB, $P.total / 1MB) } elseif ($P.done -gt 0) { [string]::Format($inv, '{0:0.0} MB', $P.done / 1MB) } else { '' }
    $part = if ($Name -eq $P.current -and $P.part) { $P.part } else { '' }
    $bits = @(@($part, $size) | Where-Object { $_ }) -join ', '
    $out = $what; if ($bits) { $out += " $d $bits" }
    $out  # (29/11) the site is on the line below now
}

# (29/11, owner) The components window. First what is to do, each component ticked with its maker and name, version,
# size, official site, what it is for and, when it is for another make of card than this PC's, said so: "Install
# the components for your PC" (Install), "Component updates available: ..." (Update), "Damaged components: ..."
# (Repair), and Not now. Then a line per component (progress and source), a bar, "Official files from their makers,
# checked by SHA-256 before use. No game files.", and "Components ready" (closes by itself) or what failed with
# Retry. $Job: Start-KlbfComponentJob without -Fetch (the check). Modal unless $Owner is given (beside the settings
# window, shown only when there is something to do). $OnEnd gets the results. KLBF_NO_DIALOG=1 (or no desktop, an SSH
# session): no window, everything to do fetched and the same lines written. Returns @{ result; skipped }.
function Show-KlbfComponentProgress($Job, $Owner = $null, [scriptblock]$OnEnd = $null, [string]$Gpu = '') {
    $st = @{ job = $Job; result = @{}; form = $null }
    $setList = { param($c) if ($c) { $script:KlbfComponentListCache = $c } }
    if ($env:KLBF_NO_DIALOG -eq '1' -or $env:KLBF_MEASURE -eq '1' -or -not [Environment]::UserInteractive) {
        if ($Owner) { return $st }
        $null = $Job.job.AsyncWaitHandle.WaitOne()
        try { $null = $Job.ps.EndInvoke($Job.job) } catch {}
        & $setList $Job.p.list
        $todo = @($Job.p.todo | Where-Object { $_ })
        if ($todo.Count -and -not $Job.fetch) { $Job = Start-KlbfComponentJob $todo $Job.dir $true $true }
        $last = ''; $said = $false
        while (-not $Job.job.IsCompleted) {
            $p = $Job.p
            if ($p.todo -and -not $said) { Write-Host (Get-KlbfComponentTitle $p); $said = $true }
            $k = "$($p.current)|$($p.part)"
            if ($p.fetching -and $k -ne $last) { Write-Host "  $(Get-KlbfComponentLine $p)"; $last = $k }
            Start-Sleep -Milliseconds 200
        }
        try { $null = $Job.ps.EndInvoke($Job.job) } catch {}
        foreach ($n in @($Job.p.todo)) { if ($n) { Write-Host "  $(Get-KlbfComponentLine $Job.p $n)" } }
        foreach ($k in $Job.p.result.Keys) { $st.result[$k] = $Job.p.result[$k] }
        if ($OnEnd) { & $OnEnd $st.result }
        return $st
    }
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'KLBF Lab'; Set-KlbfTheme $f; $f.FormBorderStyle = 'FixedDialog'; $f.ShowInTaskbar = -not $Owner
    $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.StartPosition = 'CenterScreen'
    $f.ClientSize = New-Object System.Drawing.Size(560, 150)
    $title = New-Object System.Windows.Forms.Label; $title.Text = "Checking files$([char]0x2026)"; $title.SetBounds(16, 14, 528, 20); $title.Font = New-KlbfFont 10 'Bold'
    $f.Controls.Add($title)
    $rows = @(); $subs = @()
    $bar = New-Object System.Windows.Forms.ProgressBar; $bar.Maximum = 1000; $bar.Style = 'Marquee'
    $note = New-Object System.Windows.Forms.Label; $note.Text = 'Official files from their makers, checked by SHA-256 before use. No game files.'
    $note.ForeColor = Get-KlbfColor $script:KlbfTheme.soft; $note.Font = New-KlbfFont 8
    $act = New-Object System.Windows.Forms.Button; $act.Text = 'Install'; $act.Visible = $false
    $go = New-Object System.Windows.Forms.Button; $go.Text = 'Not now'; $go.Visible = $false
    Set-KlbfButton $act $true; Set-KlbfButton $go
    $f.Controls.AddRange(@($bar, $note, $act, $go))
    $place = {
        param([int]$n)
        $y = 42 + 44 * $n
        $bar.SetBounds(16, $y, 528, 12); $note.SetBounds(16, $y + 18, 528, 18)
        $act.SetBounds(336, $y + 42, 100, 28); $go.SetBounds(444, $y + 42, 100, 28)
        $f.ClientSize = New-Object System.Drawing.Size(560, ($y + 82))
    }.GetNewClosure()
    & $place 0
    $st.form = $f
    $fLine = ${function:Get-KlbfComponentLine}; $fTitle = ${function:Get-KlbfComponentTitle}; $fStart = ${function:Start-KlbfComponentJob}; $fName = ${function:Get-KlbfComponentName}
    $fList = ${function:Get-KlbfComponentList}; $fSkipped = ${function:Get-KlbfSkippedComponents}; $fSkip = ${function:Save-KlbfSkippedComponents}
    $fOld = ${function:Get-KlbfOldComponents}; $fRemove = ${function:Remove-KlbfComponentFolder}
    $soft = Get-KlbfColor $script:KlbfTheme.soft
    $ui = @{ rows = @(); subs = @(); phase = 'check' }
    $makeRows = {
        param($todo, $p, $old)
        $list = & $fList; $d = [char]0x2014; $i = 0
        # A component no longer in components.json: its folder offered for removal (only what the launcher put there)
        foreach ($o in @($old | Where-Object { $_ })) {  # (29/11, #155) an empty @() from an if is $null, @($null) one empty row
            $cb = New-Object System.Windows.Forms.CheckBox; $cb.Checked = $true; $cb.AutoEllipsis = $true; $cb.Tag = "remove:$($o.dir)"; $cb.SetBounds(16, 42 + 44 * $i, 528, 20)
            $cb.Text = "Remove $($o.id) $d no longer used by KLBF Lab"
            $sub = New-Object System.Windows.Forms.Label; $sub.SetBounds(34, 62 + 44 * $i, 510, 18); $sub.ForeColor = $soft; $sub.Font = New-KlbfFont 8
            $sub.Text = "Only the files KLBF Lab installed in $(Split-Path -Leaf $o.dir)\ are removed."
            $f.Controls.AddRange(@($cb, $sub)); $ui.rows += $cb; $ui.subs += $sub; $i++
        }
        foreach ($n in $todo) {
            $c = $list[$n]
            $cb = New-Object System.Windows.Forms.CheckBox; $cb.Checked = $true; $cb.AutoEllipsis = $true; $cb.Tag = $n; $cb.SetBounds(16, 42 + 44 * $i, 528, 20)
            $what = switch ($p.mode[$n]) { 'update' { "Update $($c.name) to $($c.version)" } 'damaged' { "Repair $($c.name) $($c.version) (damaged)" } default { "$($c.name) $($c.version)" } }
            # (29/11) the site on the line below: a line too long for the box was drawn empty (AMD FSR's)
            $cb.Text = "$what $d $($c.sizeMB) MB"
            $sub = New-Object System.Windows.Forms.Label; $sub.SetBounds(34, 62 + 44 * $i, 510, 18); $sub.ForeColor = $soft; $sub.Font = New-KlbfFont 8
            $other = $c.for -and $Gpu -and $Gpu -notmatch $(switch ($c.for) { 'nvidia' { 'NVIDIA|GeForce|RTX|GTX' } 'amd' { 'AMD|Radeon' } 'intel' { 'Intel|Arc' } default { '.' } })
            $sub.Text = "from $($c.source) $d $($c.purpose)" + $(if ($other) { " (not this PC's card)" } else { '' })
            $f.Controls.AddRange(@($cb, $sub)); $ui.rows += $cb; $ui.subs += $sub; $i++
        }
        & $place $i
    }.GetNewClosure()
    $tick = New-Object System.Windows.Forms.Timer; $tick.Interval = 200
    $tick.add_Tick({
        $j = $st.job; $p = $j.p
        if ($null -ne $st.closeAt) { if ((Get-Date) -ge $st.closeAt) { $tick.Stop(); $f.Close() }; return }
        if ($ui.phase -eq 'check') {
            if (-not $j.job.IsCompleted) { return }
            try { $null = $j.ps.EndInvoke($j.job) } catch {}
            & $setList $p.list
            foreach ($k in $p.result.Keys) { $st.result[$k] = $p.result[$k] }
            $todo = @($p.todo | Where-Object { $_ })
            # The settings window: what the player said no to is not offered again (same version)
            if ($Owner) { $sk = & $fSkipped; $list = & $fList; $todo = @($todo | Where-Object { $sk[$_] -ne $list[$_].version }) }
            $old = if ($Owner) { @(& $fOld $j.dir) } else { @() }
            if (-not $todo.Count -and -not $old.Count) { $tick.Stop(); if ($OnEnd) { & $OnEnd $st.result }; if ($f.Visible) { $f.Close() }; return }
            $tick.Stop()
            $modes = @($todo | ForEach-Object { $p.mode[$_] })
            $names = (@($todo | ForEach-Object { & $fName $_ }) -join ', ')
            if (-not $todo.Count) { $title.Text = 'Components no longer used'; $act.Text = 'Remove' }
            elseif ($modes -contains 'damaged') { $title.Text = "Damaged components: $names"; $act.Text = 'Repair' }
            elseif ($modes -contains 'update') { $title.Text = "Component updates available: $names"; $act.Text = 'Update' }
            else { $title.Text = 'Install the components for your PC'; $act.Text = 'Install' }
            & $makeRows $todo $p $old
            $bar.Visible = $false; $act.Visible = $true; $go.Visible = $true; $ui.phase = 'ask'
            if ($Owner -and -not $f.Visible) { $f.Show($Owner) }
            return
        }
        if ($ui.phase -ne 'fetch') { return }
        if ($p.todo) {
            $title.Text = & $fTitle $p
            foreach ($cb in $ui.rows) { if ($p.state[$cb.Tag]) { $cb.Text = & $fLine $p $cb.Tag } }
        }
        if (-not $j.job.IsCompleted) {
            if ($p.fetching -and $p.total -gt 0) { $bar.Style = 'Blocks'; $bar.Value = [int][math]::Min(1000, 1000 * $p.done / $p.total) } elseif ($p.fetching) { $bar.Style = 'Marquee' }
            return
        }
        try { $null = $j.ps.EndInvoke($j.job) } catch {}
        foreach ($k in $p.result.Keys) { $st.result[$k] = $p.result[$k] }
        foreach ($cb in $ui.rows) { if ($p.state[$cb.Tag]) { $cb.Text = & $fLine $p $cb.Tag } }
        $bad = @($j.names | Where-Object { -not $st.result[$_] })
        if ($OnEnd) { & $OnEnd $st.result }
        $bar.Style = 'Blocks'
        if (-not $bad.Count) {
            $title.Text = 'Components ready'; $bar.Value = 1000
            $st.closeAt = (Get-Date).AddSeconds($(if (@($p.kept.Keys).Count) { 6 } else { 1.5 }))
            return
        }
        $tick.Stop()
        $title.Text = 'Download failed'; $bar.Value = 0; $act.Text = 'Retry'; $go.Text = 'Continue'; $act.Visible = $true; $go.Visible = $true; $ui.phase = 'failed'
    }.GetNewClosure())
    $act.add_Click({
        $want = if ($ui.phase -eq 'ask') { @($ui.rows | Where-Object { $_.Checked } | ForEach-Object { [string]$_.Tag }) } else { @($st.job.names | Where-Object { -not $st.result[$_] }) }
        foreach ($x in @($want | Where-Object { $_ -like 'remove:*' })) { $null = & $fRemove $x.Substring(7) }
        $want = @($want | Where-Object { $_ -notlike 'remove:*' })
        foreach ($cb in @($ui.rows | Where-Object { ([string]$_.Tag) -like 'remove:*' })) { $cb.Enabled = $false }
        if ($ui.phase -eq 'ask') {
            $sk = & $fSkipped; $list = & $fList
            foreach ($cb in @($ui.rows | Where-Object { ([string]$_.Tag) -notlike 'remove:*' })) { if (-not $cb.Checked) { $sk[[string]$cb.Tag] = $list[[string]$cb.Tag].version } elseif ($sk.ContainsKey([string]$cb.Tag)) { $sk.Remove([string]$cb.Tag) } }
            & $fSkip $sk
            foreach ($cb in $ui.rows) { $cb.Enabled = $false; $cb.AutoCheck = $false }
        }
        if (-not $want.Count) { if ($OnEnd) { & $OnEnd $st.result }; $f.Close(); return }
        $act.Visible = $false; $go.Visible = $false; $bar.Visible = $true; $bar.Style = 'Marquee'; $ui.phase = 'fetch'
        $st.job = & $fStart $want $st.job.dir $true $true
        $tick.Start()
    }.GetNewClosure())
    $go.add_Click({
        if ($ui.phase -eq 'ask') { $sk = & $fSkipped; $list = & $fList; foreach ($cb in @($ui.rows | Where-Object { ([string]$_.Tag) -notlike 'remove:*' })) { $sk[[string]$cb.Tag] = $list[[string]$cb.Tag].version }; & $fSkip $sk }
        if ($OnEnd -and $ui.phase -eq 'ask') { & $OnEnd $st.result }
        $f.Close()
    }.GetNewClosure())
    $tick.Start()
    if (-not $Owner) { [void]$f.ShowDialog() }
    $st
}

# (27/11) Updates. This build's version: the VERSION file of the release zip ('' in a source checkout, which
# is never updated).
# (low-end beta) What the window shows for a VERSION: "low-end beta 1" for v26.11.3-lowend-beta1.
function Get-KlbfVersionText([string]$Version) {
    if (-not $Version) { 'dev' } elseif ($Version -match '-lowend-beta(\d+)$') { "low-end beta $($Matches[1])" } else { $Version }
}

function Get-KlbfVersion([string]$BuildDir = $PSScriptRoot) {
    $f = Join-Path $BuildDir 'VERSION'
    if (Test-Path -LiteralPath $f -PathType Leaf) {
        $line = Get-Content -LiteralPath $f -TotalCount 1
        if ($line) { return $line.Trim() }
    }
    ''
}

# (27/11) What GitHub's latest release says of $Current: @{ state = 'update'; update = @{ tag; page; zip; sha } }
# (sha from the release notes, '' if absent), 'latest' (nothing newer), 'unknown' (offline, rate limit, an
# unreadable answer) or 'none' (no version: a source checkout). $Url: a local JSON for tests.
# (29/11, owner) $PreReleases (Updates tab, channel "Stable and pre-releases"): GitHub's release list ($ListUrl) is read too,
# and the newest of the stable and the pre-releases is offered (update.prerelease true for a pre-release; a tie
# goes to the stable). Off: only /releases/latest, as before. Every answer but 'none'/'unknown' carries stable,
# the latest stable (Back to stable installs it even when older).
function Get-KlbfUpdateCheck([string]$Current, [string]$Url = $(if ($env:KLBF_UPDATE_URL) { $env:KLBF_UPDATE_URL } else { 'https://api.github.com/repos/PastiiJay/klbf-lab/releases/latest' }),
    [bool]$PreReleases = $false, [string]$ListUrl = $(if ($env:KLBF_UPDATE_LIST_URL) { $env:KLBF_UPDATE_LIST_URL } else { 'https://api.github.com/repos/PastiiJay/klbf-lab/releases?per_page=30' })) {
    $ver = { param($t) if ($t -match '^v(\d+\.\d+\.\d+)$') { [version]$Matches[1] } }
    # (low-end beta) A beta's VERSION (v26.11.3-lowend-beta1) counts as its stable number: the next stable is
    # offered. Only plain tags are offered, and /releases/latest never lists a pre-release.
    $have = & $ver ($Current -replace '-[a-z]+-beta\d+$', '')
    if (-not $have) { return @{ state = 'none' } }
    $get = { param($u) if ($u -notmatch '^https?://') { Get-Content -LiteralPath $u -Raw | ConvertFrom-Json } else {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            Invoke-RestMethod -UseBasicParsing -TimeoutSec 10 -Uri $u } }
    try { $r = & $get $Url } catch { return @{ state = 'unknown' } }
    if (-not (& $ver ([string]$r.tag_name))) { return @{ state = 'unknown' } }
    $stable = ConvertTo-KlbfRelease $r; $best = $stable
    if ($PreReleases) {
        # The list unreadable: the stable alone, as when off. ForEach: one array, not one item holding it (PS 5.1)
        $list = try { @(& $get $ListUrl | ForEach-Object { $_ }) } catch { @() }
        foreach ($x in $list) {
            if ($x.prerelease -ne $true -or $x.draft -eq $true) { continue }
            $p = ConvertTo-KlbfRelease $x
            if ($p -and (-not $best -or $p.ver -gt $best.ver)) { $best = $p }
        }
    }
    if (-not $best -or $best.ver -le $have) { return @{ state = 'latest'; stable = $stable } }
    @{ state = 'update'; update = $best; stable = $stable }
}

# The latest GitHub release when it is newer than $Current (Get-KlbfUpdateCheck's update), else $null.
function Get-KlbfUpdate([string]$Current, [string]$Url) {
    $r = Get-KlbfUpdateCheck @PSBoundParameters
    if ($r.state -eq 'update') { $r.update } else { $null }
}

# (29/11, owner) One GitHub release as the launcher uses it: @{ tag; page; zip; sha (from the notes, '' if absent);
# ver; prerelease; date }, $null without a plain vYY.MM.N tag or the win64 zip.
function ConvertTo-KlbfRelease($x) {
    if ([string]$x.tag_name -notmatch '^v(\d+\.\d+\.\d+)$') { return $null }
    $v = [version]$Matches[1]
    $a = @($x.assets | Where-Object { $_.name -eq 'KLBF-Lab-win64.zip' })[0]
    if (-not $a) { return $null }
    @{ tag = [string]$x.tag_name; page = [string]$x.html_url; zip = [string]$a.browser_download_url; ver = $v; prerelease = [bool]$x.prerelease
        date = $(try { if ($x.published_at) { ([datetime]$x.published_at).ToString('yyyy-MM-dd') } else { '' } } catch { '' })
        sha = $(if ([string]$x.body -match 'SHA-256 of the zip: ([0-9a-fA-F]{64})') { $Matches[1].ToLower() } else { '' }) }
}

# (29/11, owner) One page ($Page, from 1) of GitHub's release list, newest first: @{ state = 'ok'; items (from
# $From, v26.11.11: the first launcher with an Updates tab, older ones are not offered; drafts never); more (a full page: ask the next one) } or @{ state = 'limit'|'offline'; text }.
# $Url: {0} is the page number (a local JSON per page for tests).
function Get-KlbfReleasePage([int]$Page = 1, [string]$Url = $(if ($env:KLBF_RELEASES_URL) { $env:KLBF_RELEASES_URL } else { 'https://api.github.com/repos/PastiiJay/klbf-lab/releases?per_page=100&page={0}' }), [int]$PerPage = 100,
    [version]$From = '26.11.11') {
    $limit = @{ state = 'limit'; text = "GitHub refused the list (too many requests from this connection). Try again in an hour; nothing was changed." }
    $u = $Url -f $Page
    try {
        $r = if ($u -notmatch '^https?://') { Get-Content -LiteralPath $u -Raw | ConvertFrom-Json } else {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            Invoke-RestMethod -UseBasicParsing -TimeoutSec 15 -Uri $u }
    } catch {
        $code = try { [int]$_.Exception.Response.StatusCode } catch { 0 }
        if ($code -in 403, 429) { return $limit }
        return @{ state = 'offline'; text = "Couldn't reach GitHub (offline?). Only the version kept on this PC can be installed; nothing was changed." }
    }
    # ForEach: one array, not one item holding it (PS 5.1)
    $all = @($r | ForEach-Object { $_ })
    if ($all.Count -eq 1 -and -not $all[0].tag_name) {
        if ([string]$all[0].message -match 'rate limit') { return $limit }
        return @{ state = 'offline'; text = "GitHub's answer could not be read. Try again later; nothing was changed." }
    }
    $items = @($all | Where-Object { $_.draft -ne $true } | ForEach-Object { ConvertTo-KlbfRelease $_ } | Where-Object { $_ -and $_.ver -ge $From })
    # A page reaching below v26.11.11: nothing listed after it
    $older = @($all | Where-Object { [string]$_.tag_name -match '^v(\d+\.\d+\.\d+)$' -and [version]$Matches[1] -lt $From }).Count
    @{ state = 'ok'; items = $items; more = ($all.Count -ge $PerPage -and -not $older) }
}

# (29/11, owner) The versions an update kept aside in the build folder (.previous-<tag>, Switch-KlbfBuild) with
# their VERSION: installed again without the network (Install-KlbfUpdate). From v26.11.11 only, as the list.
function Get-KlbfKeptVersions([string]$BuildDir, [version]$From = '26.11.11') {
    if (-not $BuildDir -or -not (Test-Path -LiteralPath $BuildDir)) { return @() }
    @(Get-ChildItem -LiteralPath $BuildDir -Directory -Force -Filter '.previous-v*' | ForEach-Object {
            $t = $_.Name.Substring(10)
            if ($t -match '^v(\d+\.\d+\.\d+)$' -and [version]$Matches[1] -ge $From -and (Get-KlbfVersion $_.FullName) -eq $t) {
                @{ tag = $t; ver = [version]$Matches[1]; prerelease = $null; date = ''; page = ''; zip = ''; sha = ''; local = $true } } })
}

# (29/11, owner) The Updates tab's list from c.releases (GitHub's pages read so far) and c.kept: newest first,
# pre-releases shown when the box says so (the installed one always), "installed" on this version, "on this PC"
# on a kept one (listed even offline).
function Update-KlbfHistory($c) {
    $tags = @($c.releases | ForEach-Object { $_.tag })
    $rows = @(@($c.releases) + @($c.kept | Where-Object { $_.tag -notin $tags }) | Where-Object { $_ -and ($c.histPre.Checked -or $_.prerelease -ne $true -or $_.tag -eq $c.version) } | Sort-Object { $_.ver } -Descending)
    $keptTags = @($c.kept | ForEach-Object { $_.tag })
    $c.history.BeginUpdate(); $c.history.Items.Clear()
    foreach ($r in $rows) {
        $it = New-Object System.Windows.Forms.ListViewItem($r.tag); $it.Tag = $r
        $type = if ($null -eq $r.prerelease) { '' } elseif ($r.prerelease) { 'pre-release' } else { 'stable' }
        $state = if ($r.tag -eq $c.version) { 'installed' } elseif ($r.tag -in $keptTags) { 'on this PC' } else { '' }
        $notes = (@($(if ($r.page) { 'notes' }), $state) | Where-Object { $_ }) -join '   '
        foreach ($cell in @($type, $r.date, $notes)) { [void]$it.SubItems.Add([string]$cell) }
        if ($r.page) { $it.UseItemStyleForSubItems = $false; $it.SubItems[3].ForeColor = Get-KlbfColor 0xA78BFA }
        [void]$c.history.Items.Add($it)
    }
    $c.history.EndUpdate()
    $c.install.Enabled = $false; if ($c.selected) { $c.selected.Text = 'Selected: none' }
}

# The release of the selected row, $null when none.
function Get-KlbfHistoryPick($c) { $i = @($c.history.Items | Where-Object { $_.Selected })[0]; if ($i) { $i.Tag } else { $null } }

# (29/11, owner) The question before Install this version: an older one is said (going back is allowed), a
# pre-release too, and a kept one needs no download.
function Get-KlbfInstallQuestion($Rel, [string]$Current) {
    $have = if ($Current -replace '-[a-z]+-beta\d+$', '' -match '^v(\d+\.\d+\.\d+)$') { [version]$Matches[1] } else { $null }
    $t = "Install KLBF Lab $($Rel.tag)$(if ($Rel.prerelease) { ' (pre-release: untested, may crash)' })?"
    if ($have -and $Rel.ver -lt $have) { $t += "`r`nThis goes back to an older version than $Current." }
    $t += if ($Rel.local) { "`r`nIt is the version kept on this PC: no download needed, its files are checked first." } else { "`r`nThe zip is downloaded from GitHub and checked (SHA-256)." }
    $t + " $(if ($Current) { $Current } else { 'This version' }) is kept aside; your saves and settings are not touched. This window then opens again."
}

# (29/11, owner) A pre-release always starts from clean shaders. Every tag is born a pre-release and is promoted by
# hand, so its first start asks GitHub (releases/tags/<VERSION>, field prerelease): a pre-release clears the shader
# cache once (Clear-KlbfShaderCache: the list of effects stays; the saves are never in the cache), and the
# preparation then runs from scratch. Asked once per version: launcher\prerelease-clean.txt holds
# "<VERSION> prerelease|stable". Offline, an unknown answer or the game running: nothing cleared, asked again next
# start. KLBF_PRERELEASE_CLEAN=0: never. $Url: a local JSON for tests.
# (29/11, owner) Now only with KLBF_PRERELEASE_CLEAN=1 (forced). By default ('verify') nothing is cleared: every
# translation is keyed by the translator and the console shader, every compiled pipeline by its DXIL, root
# signature and state, byte for byte (victory-gpu pipeline::library, warm-made.txt), and the host refuses a
# library entry whose description differs: an old translation or pipeline can never serve a new one. The mark
# is still written (Back to stable, the purge's "keep the stable").
# 'cleared', 'prerelease' (kept, checked by content), 'stable', 'done' (asked before), 'off' (a source checkout
# too) or 'unknown'.
function Get-KlbfPrereleaseMark { $f = Join-Path (Get-KlbfLauncherDir) 'prerelease-clean.txt'; if (Test-Path -LiteralPath $f) { [string](Get-Content -LiteralPath $f -TotalCount 1) } else { '' } }
function Invoke-KlbfPrereleaseClean([string]$Version, [string]$Cache, [string]$BuildDir = '', [string]$Url = '') {
    if ($env:KLBF_PRERELEASE_CLEAN -eq '0' -or $Version -notmatch '^v\d+\.\d+\.\d+(-[a-z0-9-]+)?$') { return 'off' }
    if ((Get-KlbfPrereleaseMark) -like "$Version *") { return 'done' }
    if ($BuildDir -and (Test-KlbfRunning $BuildDir)) { return 'unknown' }
    if (-not $Url) { $Url = 'https://api.github.com/repos/PastiiJay/klbf-lab/releases/tags/' + $Version }
    try {
        $r = if ($Url -notmatch '^https?://') { Get-Content -LiteralPath $Url -Raw | ConvertFrom-Json } else {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            Invoke-RestMethod -UseBasicParsing -TimeoutSec 5 -Uri $Url }
    } catch { return 'unknown' }
    if ([string]$r.tag_name -ne $Version -or $r.prerelease -isnot [bool]) { return 'unknown' }
    $state = if ($r.prerelease) { 'prerelease' } else { 'stable' }
    # A throw (a locked file) leaves no mark: tried again next start
    $clear = $r.prerelease -and $env:KLBF_PRERELEASE_CLEAN -eq '1'
    if ($clear -and (Test-Path -LiteralPath (Get-KlbfCacheDir $Cache))) { Clear-KlbfShaderCache $Cache }
    New-Item -ItemType Directory -Force -Path (Get-KlbfLauncherDir) | Out-Null
    Set-Content -LiteralPath (Join-Path (Get-KlbfLauncherDir) 'prerelease-clean.txt') -Value "$Version $state" -Encoding ascii
    if ($clear) { Add-KlbfLauncherLog "Pre-release ${Version}: shader cache cleared, shaders prepared from scratch (KLBF_PRERELEASE_CLEAN=1)"; 'cleared' }
    elseif ($r.prerelease) { Add-KlbfLauncherLog "Pre-release ${Version}: shader cache kept, checked by content"; 'prerelease' } else { 'stable' }
}

# (27/11) The bottom-left line: "v26.11.1 - Up to date", "v26.11.1 - Couldn't check for updates", or
# "v26.11.1 -" followed by the update link (Set-KlbfUpdateLine); the version alone before the answer.
function Get-KlbfVersionLine([string]$Version, $Check) {
    $v = if ($Version) { $Version } else { 'dev' }
    $dot = [char]0xB7
    switch ([string]$Check.state) {
        'latest' { "$v $dot Up to date" }
        'unknown' { "$v $dot Couldn't check for updates" }
        'update' { "$v $dot" }
        'off' { "$v $dot Update check off" }
        default { $v }
    }
}

# SHA256SUMS.txt of a folder: name -> hash (plain names only, no folders), empty without the file.
function Read-KlbfSums([string]$Dir) {
    $h = @{}
    $f = Join-Path $Dir 'SHA256SUMS.txt'
    if (Test-Path -LiteralPath $f) {
        foreach ($l in Get-Content -LiteralPath $f) { if ($l -match '^([0-9a-fA-F]{64}) \*?([^\\/:*?"<>|]+)$') { $h[$Matches[2]] = $Matches[1].ToLower() } }
    }
    $h
}

# '' when every file of $Dir is listed in its SHA256SUMS.txt with the right hash and every listed file is
# there; else what is wrong.
function Test-KlbfSums([string]$Dir) {
    $sums = Read-KlbfSums $Dir
    if (-not $sums.Count) { return 'SHA256SUMS.txt is missing or empty' }
    foreach ($i in Get-ChildItem -LiteralPath $Dir -Force | Where-Object Name -ne 'SHA256SUMS.txt') {
        if ($i.PSIsContainer -or -not $sums.ContainsKey($i.Name)) { return "$($i.Name) is not listed in SHA256SUMS.txt" }
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $i.FullName).Hash.ToLower() -ne $sums[$i.Name]) { return "$($i.Name) does not match SHA256SUMS.txt" }
    }
    foreach ($n in $sums.Keys) { if (-not (Test-Path -LiteralPath (Join-Path $Dir $n) -PathType Leaf)) { return "$n is missing" } }
    ''
}

# (v10) The processes of THIS folder's victory.exe (Win32_Process: ProcessId, ExecutablePath, CommandLine):
# only the game (`victory.exe run ...`), or -Any of them (shaders, warm and their workers too). Any other exe of the
# folder (a zip extracted loose in Downloads or on the Desktop) and another launcher's victory.exe do not count.
function Get-KlbfGameProcess([string]$BuildDir, [switch]$Any) {
    $exe = [IO.Path]::GetFullPath((Join-Path $BuildDir 'victory.exe'))
    try {
        @(Get-CimInstance Win32_Process -Filter "Name = 'victory.exe'" -ErrorAction Stop | Where-Object {
                $_.ExecutablePath -and [string]::Equals([IO.Path]::GetFullPath($_.ExecutablePath), $exe, [StringComparison]::OrdinalIgnoreCase) -and
                ($Any -or [string]$_.CommandLine -match '^\s*("[^"]*"|\S+)\s+"?run"?(\s|$)') })
    } catch {
        # (#233, Proton/Wine: no CIM) this folder's victory.exe by its path; its command line is not known there
        @(Get-Process victory -ErrorAction SilentlyContinue | Where-Object {
                $_.Path -and [string]::Equals([IO.Path]::GetFullPath($_.Path), $exe, [StringComparison]::OrdinalIgnoreCase) } |
            ForEach-Object { [pscustomobject]@{ ProcessId = $_.Id; ExecutablePath = $_.Path; CommandLine = '' } })
    }
}

# Whether the game of the build folder runs (Get-KlbfGameProcess).
function Test-KlbfRunning([string]$BuildDir) { [bool](Get-KlbfGameProcess $BuildDir) }

# (v10) Force close the game: every game process of this folder (-Any: every victory.exe of it) and the processes
# it started, ended (Stop-KlbfTree). How many were ended.
function Stop-KlbfGame([string]$BuildDir, [switch]$Any) {
    $n = 0
    foreach ($p in (Get-KlbfGameProcess $BuildDir -Any:$Any)) { $null = Stop-KlbfTree ([int]$p.ProcessId); $n++ }
    $n
}

# The checked new files ($Stage) into the build folder: the files of the old and new SHA256SUMS.txt go to
# "<folder>.previous" (kept until the next update), the new ones move in; any failure puts everything back
# and throws. Other files stay (bench-results, D3D12, ffx, game-folder.txt).
function Switch-KlbfBuild([string]$Stage, [string]$BuildDir) {
    # (27/11) Inside the build folder, never beside it: a zip extracted loose on the Desktop made Desktop.previous
    $prev = Join-Path $BuildDir ".previous-$(if (Get-KlbfVersion $BuildDir) { Get-KlbfVersion $BuildDir } else { 'build' })"
    if (Test-Path -LiteralPath $prev) { Remove-Item -LiteralPath $prev -Recurse -Force }
    New-Item -ItemType Directory -Path $prev | Out-Null
    $new = @(@((Read-KlbfSums $Stage).Keys) + 'SHA256SUMS.txt')
    $old = @(@((Read-KlbfSums $BuildDir).Keys) + $new | Sort-Object -Unique | Where-Object { Test-Path -LiteralPath (Join-Path $BuildDir $_) -PathType Leaf })
    $out = New-Object Collections.ArrayList; $in = New-Object Collections.ArrayList
    try {
        foreach ($n in $old) { Move-Item -LiteralPath (Join-Path $BuildDir $n) -Destination (Join-Path $prev $n) -ErrorAction Stop; [void]$out.Add($n) }
        foreach ($n in $new) { Move-Item -LiteralPath (Join-Path $Stage $n) -Destination (Join-Path $BuildDir $n) -ErrorAction Stop; [void]$in.Add($n) }
    } catch {
        $e = $_
        foreach ($n in $in) { Move-Item -LiteralPath (Join-Path $BuildDir $n) -Destination (Join-Path $Stage $n) -Force -ErrorAction SilentlyContinue }
        foreach ($n in $out) { Move-Item -LiteralPath (Join-Path $prev $n) -Destination (Join-Path $BuildDir $n) -Force -ErrorAction SilentlyContinue }
        throw $e
    }
}

# The Update button: the release zip downloaded, checked against the release notes' SHA-256 and each file
# against its SHA256SUMS.txt and VERSION, then switched in (Switch-KlbfBuild). Never touches Saved Games.
# @{ ok; message }.
function Install-KlbfUpdate($Update, [string]$BuildDir) {
    $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
    $no = { param($m) @{ ok = $false; message = "Update not installed: $m" } }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "klbf-update-$([guid]::NewGuid().ToString('N'))"
    $stage = Join-Path $BuildDir ".new-$($Update.tag)"
    # (29/11, owner) The version an update kept aside (.previous-<tag>) with every file matching its SHA256SUMS.txt:
    # switched back in from there, no network. It stays on a failure; once in, its emptied folder goes.
    $kept = Join-Path $BuildDir ".previous-$($Update.tag)"
    $local = $Update.tag -and (Test-Path -LiteralPath $kept) -and (Get-KlbfVersion $kept) -eq $Update.tag -and -not (Test-KlbfSums $kept)
    $ok = $false
    try {
        if ($local) { $stage = $kept } else {
            if ($Update.sha -notmatch '^[0-9a-f]{64}$') { return & $no 'the release notes give no SHA-256 for the zip.' }
            New-Item -ItemType Directory -Force -Path $tmp | Out-Null
            $zip = Join-Path $tmp 'update.zip'
            try {
                if ($Update.zip -notmatch '^https?://') { Copy-Item -LiteralPath $Update.zip -Destination $zip }
                else {
                    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
                    Invoke-WebRequest -UseBasicParsing -TimeoutSec 300 -Uri $Update.zip -OutFile $zip
                }
            } catch { return & $no 'the download failed (offline?). Nothing was changed.' }
            if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLower() -ne $Update.sha) { return & $no 'the downloaded zip does not match the SHA-256 in the release notes. Nothing was changed.' }
            if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
            Expand-Archive -LiteralPath $zip -DestinationPath $stage
        }
        $bad = Test-KlbfSums $stage
        if ($bad) { return & $no "$bad. Nothing was changed." }
        if ((Get-KlbfVersion $stage) -ne $Update.tag) { return & $no "the zip's VERSION is not $($Update.tag). Nothing was changed." }
        if (Test-KlbfRunning $BuildDir) { return & $no 'the game is running. Close it (or Force close the game, Options tab), then click Update again.' }
        # (29/11, owner) Going back to an older version is not an update: "Switched to".
        $num = { param($t) if ($t -match '^v(\d+\.\d+\.\d+)') { [version]$Matches[1] } }
        $was = & $num (Get-KlbfVersion $BuildDir); $to = & $num $Update.tag
        $verb = if ($was -and $to -and $to -lt $was) { 'Switched' } else { 'Updated' }
        try { Switch-KlbfBuild $stage $BuildDir } catch { return & $no "a file could not be replaced ($($_.Exception.Message)). The previous version was put back." }
        $ok = $true
        @{ ok = $true; message = "$verb to $($Update.tag) $([char]0x2014) shaders will be prepared again" }
    } catch { & $no "$($_.Exception.Message). Nothing was changed." }
    finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
        if ($ok -or -not $local) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# (27/11) The Update link's timer tick: when the install ($Inst, a runspace job) has ended, the window closes
# to reopen on the new files, or says why not. Made here, not inside the link's handler: a closure made in a
# closure did not hold the handler's variables ($c was $null, "The property 'updating' cannot be found").
function Get-KlbfUpdateTick($c, $Inst, $Timer, $GameOk) {
    {
        if (-not $Inst.job.IsCompleted) { return }
        $Timer.Stop(); $c.updating = $false
        $r = try { @($Inst.ps.EndInvoke($Inst.job))[0] } catch { @{ ok = $false; message = "Update not installed: $_" } }
        if ($r.ok) { $env:KLBF_UPDATED = $r.message; $c.form.Tag = 'updated'; $c.form.Close(); return }
        $c.status.Text = $r.message; $c.update.Enabled = $true; if ($c.backToStable) { $c.backToStable.Enabled = $true }; $c.play.Enabled = $c.playIsUpdate -or (& $GameOk $c.gamePath)
        if (-not $c.quiet -and $env:KLBF_NO_DIALOG -ne '1') { [void][System.Windows.Forms.MessageBox]::Show($r.message, 'KLBF Lab', 'OK', 'Warning') }
    }.GetNewClosure()
}

# The update line beside the version: "Update available: v26.11.2 - Update   What's new" (two links).
function Set-KlbfUpdateLine($c, $Update) {
    $c.updateInfo = $Update
    $t = "Update available: $($Update.tag)$(if ($Update.prerelease) { ' (pre-release)' }) $([char]0x2014) "
    $c.update.Text = "${t}Update $([char]0xB7) What's new"
    $c.update.Links.Clear()
    [void]$c.update.Links.Add($t.Length, 6, 'update')
    [void]$c.update.Links.Add($t.Length + 9, 10, 'notes')
    # Right after "v26.11.1 -"
    if ($c.versionLabel) { $c.update.Left = $c.versionLabel.Right }
    $c.update.Visible = $true
    # (29/11) Its whole text, then the small Pre-releases box after it (the Start from note gives way)
    if ($c.placeMini) { $c.update.AutoSize = $true; $c.startNote.Visible = $false; & $c.placeMini }
    # (v26.11.4) A newer release found: the big Play button becomes Update (no playing an old build by mistake)
    $c.playIsUpdate = $true; $c.play.Text = 'Update'; $c.play.Enabled = $true
}

# Desktop\KLBF Lab.lnk (the Desktop known folder) from a spec; $Path for tests.
function New-KlbfShortcut($Spec, [string]$Path = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'KLBF Lab.lnk')) {
    if ($Spec.starter) { Set-Content -LiteralPath $Spec.starter -Value (Get-KlbfStarterText) -Encoding ascii }
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($Path)
    $s.TargetPath = $Spec.target; $s.Arguments = $Spec.arguments; $s.WorkingDirectory = $Spec.workdir; $s.WindowStyle = 7
    if (Test-Path -LiteralPath $Spec.icon) { $s.IconLocation = "$($Spec.icon),0" }
    $s.Save()
    $Path
}

# The button and the first-run offer: replaces an existing shortcut only after $Ask says yes. Its path, or ''.
function Set-KlbfShortcut($Spec, $Ask, [string]$Path = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'KLBF Lab.lnk')) {
    if ((Test-Path -LiteralPath $Path) -and -not (& $Ask 'Replace the KLBF Lab shortcut on the desktop with one for this build?')) { return '' }
    New-KlbfShortcut $Spec $Path
}

# Once, at the end of the first setup: "Create a desktop shortcut?" (the answer remembered beside the settings).
# What came of a yes, to say ("Desktop shortcut created." or why not); '' when nothing was asked or the
# answer was no. (27/11) The answer was remembered before the shortcut was made and play.ps1 swallowed any
# error: a "yes" with no shortcut, said nowhere. Now a failure is told and asked again at the next start.
function Invoke-KlbfShortcutOffer($Spec, $Ask, [string]$Path = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'KLBF Lab.lnk')) {
    $mark = Join-Path (Get-KlbfLauncherDir) 'shortcut-asked.txt'
    if (Test-Path -LiteralPath $mark) { return '' }
    # (27/11) a shortcut already made (by hand or the Options tab): no question
    if (Test-Path -LiteralPath $Path) { return '' }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $mark) | Out-Null
    if (-not (& $Ask 'Create a desktop shortcut for KLBF Lab?')) {
        Set-Content -LiteralPath $mark -Value 'no' -Encoding utf8
        return ''
    }
    $why = try { $made = New-KlbfShortcut $Spec $Path; if (Test-Path -LiteralPath $made) { '' } else { 'Windows did not write it' } } catch { $_.Exception.Message }
    if ($why) { return "Desktop shortcut not created: $why" }
    Set-Content -LiteralPath $mark -Value 'yes' -Encoding utf8
    'Desktop shortcut created.'
}

# (27/11) A line of the launcher's own (what it did outside the game) in <home>\logs\launcher.log.
function Add-KlbfLauncherLog([string]$Text) {
    try {
        $d = Get-KlbfLogDir
        New-Item -ItemType Directory -Force -Path $d | Out-Null
        Add-Content -LiteralPath (Join-Path $d 'launcher.log') -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $Text" -Encoding utf8
    } catch {}
}

# (29/11) The opening's times in launcher.log, a line per step: seconds since this PowerShell started and since
# the step before ("start  1.23s (+0.40s) hardware"). KLBF_MEASURE=1 prints them too and closes the window as
# soon as it is shown (the opening measured without a player, tests and benches).
$script:KlbfStartT0 = try { [Diagnostics.Process]::GetCurrentProcess().StartTime } catch { Get-Date }
$script:KlbfStartLast = $script:KlbfStartT0
function Add-KlbfStartStep([string]$Step, $At = (Get-Date)) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $line = [string]::Format($inv, 'start {0,6:0.00}s (+{1:0.00}s) {2}', ($At - $script:KlbfStartT0).TotalSeconds, ($At - $script:KlbfStartLast).TotalSeconds, $Step)
    $script:KlbfStartLast = $At
    Add-KlbfLauncherLog $line
    if ($env:KLBF_MEASURE -eq '1') { Write-Host $line }
}

# (27/11) This process groups with the game under one KLBF Lab taskbar button (the game sets the same id),
# shown with the windows' flask instead of PowerShell's icon.
function Set-KlbfAppId {
    try {
        Add-KlbfType KlbfAppId '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
        [KlbfAppId]::SetCurrentProcessExplicitAppUserModelID('PastiiJay.KLBFLab') -eq 0
    } catch { $false }
}

# Every key of KLBF Lab, as the Options tab's Help lists them, (v26.11.17) and where the options are.
function Get-KlbfShortcuts {
    @(
        'F7    Frame generation paused / on again (in the game, while it is on)'
        'F8    Screenshot (in the game): the game image, with a small KLBF Lab mark'
        'F10  Settings: closes the game and opens this window; Play starts it again'
        'F11  Restart: closes the game and starts it again with the same settings'
        'F10  during a benchmark: stops it (F7, F8 and F11 do nothing during a run)'
        'Alt+Enter  borderless fullscreen on and off (in the game)'
        'F9    lets the mouse go; a click in the game takes it again for the camera'
        'Shift  held while starting: opens these settings first'
        'Keyboard and mouse keys: Controls tab'
        'Launch options: Experimental tab, each one explained in its list'
    )
}

# (27/11) Keyboard and mouse: controls.json in KLBF Lab's home. The game makes it with its default keys at
# its first start (and fills the keys in when the file has none), and reads it at each start.
function Get-KlbfControlsPath { Join-Path (Get-KlbfHome) 'controls.json' }

# @{ enabled; sensitivity; invertY; keys = @(@(input, target)...) } from the file; the defaults without one.
function Read-KlbfControls([string]$Path = (Get-KlbfControlsPath)) {
    $r = @{ enabled = $true; sensitivity = 1.0; invertY = $false; keys = @() }
    $o = try { Get-Content -LiteralPath $Path -Raw -Encoding utf8 -ErrorAction Stop | ConvertFrom-Json } catch { $null }
    if (-not $o) { return $r }
    if ($o.enabled -is [bool]) { $r.enabled = $o.enabled }
    if ($o.invert_y -is [bool]) { $r.invertY = $o.invert_y }
    $n = $o.mouse_sensitivity -as [double]
    if ($null -ne $n -and $n -ge 0) { $r.sensitivity = [math]::Min($n, 20) }
    if ($o.keys) { $r.keys = @($o.keys.PSObject.Properties | ForEach-Object { , @($_.Name, [string]$_.Value) }) }
    $r
}

# Writes the three settings into the file, its keys kept (-ResetKeys: dropped, the game puts the defaults back).
function Save-KlbfControls([bool]$Enabled, [double]$Sensitivity, [bool]$InvertY, [string]$Path = (Get-KlbfControlsPath), [switch]$ResetKeys) {
    $o = try { Get-Content -LiteralPath $Path -Raw -Encoding utf8 -ErrorAction Stop | ConvertFrom-Json } catch { $null }
    if (-not $o -or $ResetKeys) { $o = New-Object psobject }
    $o | Add-Member -NotePropertyName enabled -NotePropertyValue $Enabled -Force
    $o | Add-Member -NotePropertyName mouse_sensitivity -NotePropertyValue ([math]::Round($Sensitivity, 2)) -Force
    $o | Add-Member -NotePropertyName invert_y -NotePropertyValue $InvertY -Force
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    [IO.File]::WriteAllText($Path, ($o | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
}

# Whether $Path is a game folder play.ps1 can start: it has game_scarlett_master.exe.
function Test-KlbfGameFolder([string]$Path) {
    [bool]($Path -and (Test-Path -LiteralPath (Join-Path $Path 'game_scarlett_master.exe') -PathType Leaf))
}

# Room on the drive of the cache. 10 GB measured 27/11: a full shader and pipeline cache 7.2 GB, saves and
# logs 11 MB, 10 save backups under 0.2 GB, plus margin for the cache to grow.
$script:KlbfSpaceGB = 10
# (27/11) The shader cache: about 7.2 GB once full (measured 27/11). Only ray tracing and -NoProbeRays
# (play.ps1 switches) change the translated shaders, so the cache grows again after one of them changes;
# none of the window's choices do (profile, upscaler, preset, output, frame generation, hooks).
$script:KlbfCacheFullGB = 7.2

function Get-KlbfCacheDir([string]$Cache) { if ($Cache) { $Cache } else { Join-Path (Get-KlbfHome) 'cache' } }

# Bytes in the cache folder (0 without one). (29/11) .NET's enumeration, not Get-ChildItem: a prepared cache
# holds some 200 000 files, and Get-ChildItem's pipeline took about a minute on them before the window opened.
function Get-KlbfCacheBytes([string]$Cache) {
    $d = Get-KlbfCacheDir $Cache
    if (-not (Test-Path -LiteralPath $d)) { return 0 }
    $sum = [int64]0
    try { foreach ($f in ([IO.DirectoryInfo]$d).EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) { $sum += $f.Length } } catch {}
    $sum
}

# (29/11) The shaders' line when the translator's fingerprint is not known yet (a new victory.exe: its first run
# can take seconds while an antivirus scans it): "Shaders: checking..." and the window opens; asked in a runspace,
# the line (and the cache tab's) then says ready or not. $Check: @{ victory; build; mark } (play.ps1).
function Start-KlbfShaderStatus($c, $Check) {
    $defs = (('Get-KlbfHome', 'Get-KlbfLauncherDir', 'Get-KlbfTranslatorId', 'Get-KlbfShaderStamp') | ForEach-Object { "function $_ {$((Get-Item "function:$_").ScriptBlock)}" }) -join "`n"
    $ps = [powershell]::Create()
    $null = $ps.AddScript("param(`$v, `$b, `$m)`n$defs`n`$script:KlbfTranslatorIds = @{}`n" + '(Test-Path -LiteralPath $m) -and ((Get-Content -LiteralPath $m -TotalCount 1) -eq (Get-KlbfShaderStamp $v $b ''1'' ''''))').AddArgument($Check.victory).AddArgument($Check.build).AddArgument($Check.mark)
    $job = $ps.BeginInvoke()
    $was = $c.status.Text
    $tick = New-Object System.Windows.Forms.Timer; $tick.Interval = 300
    $tick.add_Tick({
        if (-not $job.IsCompleted) { return }
        $tick.Stop()
        $ready = try { [bool]@($ps.EndInvoke($job))[0] } catch { $false }
        $ps.Dispose()
        $t = if ($ready) { 'Shaders: ready for this build.' } else { 'Shaders: not prepared yet (Play prepares them first).' }
        if ($c.cacheNote.Text -eq $was) { $c.cacheNote.Text = $t }
        if ($c.status.Text -eq $was) { $c.status.Text = $t }
    }.GetNewClosure())
    $tick.Start()
    $job
}

# (29/11) The Clear shader cache button's size, counted in a runspace once the window is up ("checking..."
# until then, the button off): the window never waits for the cache.
function Start-KlbfCacheSize($c, [string]$Cache) {
    $c.clearCache.Text = "Clear shader cache (checking$([char]0x2026))"; $c.clearCache.Enabled = $false
    $c.cacheBytes = 0; $c.cacheGB = 0
    $ps = [powershell]::Create()
    $null = $ps.AddScript("param(`$Cache)`nfunction Get-KlbfCacheDir {${function:Get-KlbfCacheDir}}`nfunction Get-KlbfCacheBytes {${function:Get-KlbfCacheBytes}}`nGet-KlbfCacheBytes `$Cache").AddArgument((Get-KlbfCacheDir $Cache))
    $job = $ps.BeginInvoke()
    $tick = New-Object System.Windows.Forms.Timer; $tick.Interval = 300
    $tick.add_Tick({
        if (-not $job.IsCompleted) { return }
        $tick.Stop()
        $b = try { [int64]@($ps.EndInvoke($job))[0] } catch { [int64]0 }
        $ps.Dispose()
        # Cleared or reset meanwhile: their own text stays
        if ($c.clearCache.Text -notlike '*checking*') { return }
        $c.cacheBytes = $b; $c.cacheGB = if ($b -gt 0) { [math]::Max(0.1, [math]::Round($b / 1GB, 1)) } else { 0 }
        $c.clearCache.Text = "Clear shader cache ($($c.cacheGB) GB)"; $c.clearCache.Enabled = $c.cacheGB -gt 0
    }.GetNewClosure())
    $tick.Start()
    $job
}

# Before Prepare shaders: what the cache still needs (the full size less what it holds) against the free
# room on its drive. $FreeGB (tests) stands for the drive's.
function Test-KlbfPrepareSpace([string]$Cache, $FreeGB = $null) {
    $have = (Get-KlbfCacheBytes $Cache) / 1GB
    $need = [math]::Round([math]::Max(0.0, $script:KlbfCacheFullGB - $have), 1)
    if ($null -eq $FreeGB) { $FreeGB = (Get-KlbfSpace $Cache).freeGB }
    @{ ok = $FreeGB -ge $need; needGB = $need; freeGB = $FreeGB }
}

# Clear shader cache: the cache folder's contents go, but the list of effects the game created
# (pipelines\known-pipelines.bin, what is made ahead next time) is kept. Refuses anything but a folder
# named "cache" (never a drive or a profile folder).
function Clear-KlbfShaderCache([string]$Cache, [switch]$All) {
    $d = Get-KlbfCacheDir $Cache
    if (-not (Test-Path -LiteralPath $d -PathType Container) -or (Split-Path -Leaf $d) -ne 'cache') { throw 'Not a KLBF Lab cache folder: nothing deleted.' }
    # (v10) -All (Reset settings): the list of effects goes too
    $keep = Join-Path $d 'pipelines\known-pipelines.bin'
    # (v26.11.6) Moved aside first (a rename on the same drive: instant), then deleted by a hidden process,
    # so the window never freezes on a cache of many GB.
    $trash = Join-Path (Split-Path -Parent $d) ('cache-cleared-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $trash -Force | Out-Null
    foreach ($i in (Get-ChildItem -LiteralPath $d -Force)) {
        if ($i.Name -eq 'pipelines' -and -not $All -and (Test-Path -LiteralPath $keep)) {
            $tp = New-Item -ItemType Directory -Path (Join-Path $trash 'pipelines') -Force
            Get-ChildItem -LiteralPath $i.FullName -Force | Where-Object Name -ne 'known-pipelines.bin' | Move-Item -Destination $tp.FullName -Force
        } else { Move-Item -LiteralPath $i.FullName -Destination $trash -Force }
    }
    Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList '/c', 'rd', '/s', '/q', "`"$trash`"" -WindowStyle Hidden
}

# (29/11) Old shader caches. The translations (cache\shaders) are keyed by the translator, so every build with a new
# translator adds a full set (about 7 GB) beside the old ones, which nothing reads again. A cache hit dates its
# entry as used (victory-pipeline), so after a preparation every entry of the current translator is dated after
# that preparation's start. cache\shader-generations.txt: "<translator id> <first preparation start, UTC ticks>
# <stable|prerelease|dev>", one line per translator. Removed: the entries of cache\shaders last used before the
# first preparation of every translator kept: the current one (the newest line, or $Id), and while it is a
# pre-release the newest stable's, so Back to stable does not prepare everything again. Nothing else is touched
# (saves, the list of effects, images); refuses anything but a folder named "cache". $Id/$Start/$Kind: record a
# finished preparation first (play.ps1); without them (Remove old shader caches) nothing is recorded.
# @{ files; bytes; text }, also in launcher.log when something went. KLBF_CACHE_PURGE=0: the automatic one never.
# ponytail: one cut-off date, so a pre-release's entries stay after Back to stable until the next new translator.
function Remove-KlbfOldShaderCaches([string]$Cache, [string]$Id = '', $Start = $null, [string]$Kind = 'dev') {
    $none = @{ files = 0; bytes = [int64]0; text = 'No old shader caches: nothing to remove.' }
    $d = Get-KlbfCacheDir $Cache
    if (-not (Test-Path -LiteralPath $d -PathType Container) -or (Split-Path -Leaf $d) -ne 'cache') { return $none }
    $f = Join-Path $d 'shader-generations.txt'
    $gens = [ordered]@{}
    if (Test-Path -LiteralPath $f) {
        foreach ($l in Get-Content -LiteralPath $f) { if ($l -match '^([0-9a-f]{16}) (\d+) (stable|prerelease|dev)$') { $gens[$Matches[1]] = @{ ticks = [int64]$Matches[2]; kind = $Matches[3] } } }
    }
    if ($Id) {
        if ($Id -notmatch '^[0-9a-f]{16}$' -or -not $Start) { return $none }
        # The first preparation of a translator stays its date (its runtime translations are later); the kind
        # follows, and the line goes last (the current one)
        $g = if ($gens.Contains($Id)) { $gens[$Id] } else { @{ ticks = ([datetime]$Start).ToUniversalTime().Ticks } }
        $g.kind = $Kind; $gens.Remove($Id); $gens[$Id] = $g
    }
    if (-not $gens.Count) { return @{ files = 0; bytes = [int64]0; text = 'Nothing known to be old yet: checked after the next shader preparation.' } }
    $cur = @($gens.Keys)[-1]
    $keep = @($cur)
    if ($gens[$cur].kind -eq 'prerelease') { $s = @($gens.Keys | Where-Object { $_ -ne $cur -and $gens[$_].kind -eq 'stable' }); if ($s) { $keep += $s[-1] } }
    $cut = New-Object DateTime ([int64](@($keep | ForEach-Object { $gens[$_].ticks } | Sort-Object)[0])), ([DateTimeKind]::Utc)
    # 5 minutes of margin: a FAT/exFAT drive dates files to 2 s, a clock can be set back a little
    $cut = $cut.AddMinutes(-5)
    $files = 0; [int64]$bytes = 0
    $sh = Join-Path $d 'shaders'
    if (Test-Path -LiteralPath $sh) {
        # .NET, not Get-ChildItem/Remove-Item: about 80 000 files per translator. A file in use stays.
        foreach ($x in ([IO.DirectoryInfo]$sh).EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) {
            if ($x.LastWriteTimeUtc -ge $cut) { continue }
            try { $n = $x.Length; $x.Delete(); $files++; $bytes += $n } catch {}
        }
    }
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    Set-Content -LiteralPath $f -Encoding ascii -Value @($gens.Keys | Where-Object { $_ -in $keep } | ForEach-Object { "$_ $($gens[$_].ticks) $($gens[$_].kind)" })
    if (-not $files) { return $none }
    $text = "Old shader caches removed: $files files, $([math]::Round($bytes / 1GB, 2)) GB freed (kept: translator $($keep -join ', '))"
    Add-KlbfLauncherLog $text
    @{ files = $files; bytes = $bytes; text = $text }
}

# (v10) Reset settings: back to a clean install's start, the player's own things kept. Ends every victory.exe of
# $BuildDir, deletes launcher\settings.json, the launch options of every saved profile (the profiles stay), the
# whole cache (the shaders are prepared again) and the folder's .previous-* and .new-* left by updates. Keeps data
# (saves), save-backups, logs and game-folder.txt; never the KLBF Lab folder itself (Move-KlbfOldData would copy
# the old settings back from %LOCALAPPDATA%\klbf-lab). What was done, one line (in launcher.log too).
function Reset-KlbfLauncher([string]$BuildDir, [string]$Cache) {
    $done = @()
    if ($BuildDir) { $n = Stop-KlbfGame $BuildDir -Any; if ($n) { $done += "$n game process(es) ended" } }
    $dir = Get-KlbfLauncherDir
    $f = Join-Path $dir 'settings.json'
    if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force; $done += 'settings' }
    $n = 0
    foreach ($p in @(Get-ChildItem -LiteralPath (Join-Path $dir 'presets') -Filter '*.json' -File -ErrorAction SilentlyContinue)) {
        $o = try { Get-Content -LiteralPath $p.FullName -Raw | ConvertFrom-Json } catch { $null }
        if ($o -and $o.launchOptions) { $o.launchOptions = ''; ($o | ConvertTo-Json) | Set-Content -LiteralPath $p.FullName -Encoding utf8; $n++ }
    }
    if ($n) { $done += "launch options of $n profile(s)" }
    if (Test-Path -LiteralPath (Get-KlbfCacheDir $Cache)) { try { Clear-KlbfShaderCache $Cache -All; $done += 'cache' } catch { $done += "cache kept ($($_.Exception.Message))" } }
    if ($BuildDir) {
        foreach ($x in @(Get-ChildItem -LiteralPath $BuildDir -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '.previous-*' -or $_.Name -like '.new-*' })) {
            try { Remove-Item -LiteralPath $x.FullName -Recurse -Force; $done += $x.Name } catch { $done += "$($x.Name) kept (in use)" }
        }
    }
    $line = 'Reset settings: ' + $(if ($done) { $done -join ', ' } else { 'nothing to reset' })
    Add-KlbfLauncherLog $line
    $line
}

function Get-KlbfSpace([string]$Cache) {
    if (-not $Cache) { $Cache = Get-KlbfCacheDir '' }
    $root = [IO.Path]::GetPathRoot($Cache)
    $free = try { [math]::Floor((New-Object IO.DriveInfo($root)).AvailableFreeSpace / 1GB) } catch { -1 }
    @{ drive = $root.TrimEnd('\'); needGB = $script:KlbfSpaceGB; freeGB = $free; ok = $free -ge $script:KlbfSpaceGB }
}

# The saved choice, or $null without a file (first run). A damaged file gives the defaults.
function Read-KlbfSettings([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try { ConvertTo-KlbfChoice (Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json) } catch { Get-KlbfDefaults }
}

function Save-KlbfSettings($Choice, [string]$Path) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    ([pscustomobject]$Choice | ConvertTo-Json) | Set-Content -LiteralPath $Path -Encoding utf8
}

function Get-KlbfPresetPath([string]$Name) {
    $safe = ($Name -replace '[^\w \-\.]', '').Trim().Trim('.')
    if (-not $safe) { return $null }
    Join-Path (Join-Path (Get-KlbfLauncherDir) 'presets') "$safe.json"
}

function Get-KlbfPresetNames {
    $dir = Join-Path (Get-KlbfLauncherDir) 'presets'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    @(Get-ChildItem -LiteralPath $dir -Filter *.json | Sort-Object Name | ForEach-Object { $_.BaseName })
}

# The play.ps1 parameters a choice stands for. Profile S is the title's FidelityFX path sent to the PC FSR
# (-Fsr): its render size and output are the title's. Frame generation is fed by the FSR upscale.
function Get-KlbfSwitches($Choice) {
    $on = [switch]$true
    $s = [ordered]@{}
    $fsr = $Choice.profile -eq 'S' -or $Choice.upscaler -in 'fsr', 'dlss', 'xess'
    if ($Choice.profile -eq 'S') {
        $s.Fsr = $on
    } else {
        if ($fsr) { $s.FsrX = $on; $s.FsrQuality = $Choice.preset }
        $s.Output = $Choice.output
    }
    # (KLBF Lab) NVIDIA DLSS (v26.11.7: and Intel XeSS) does the FSR path's upscale, at the preset's render size;
    # (v26.11.7, #tester RTX 3070 Ti) in Profile S too, behind the title's own FSR call (built-in there: its FSR)
    if ($Choice.upscaler -eq 'dlss') { $s.Dlss = $on; $s.DlssModel = $Choice.dlssModel }
    if ($Choice.upscaler -eq 'xess') { $s.Xess = $on }
    if ($Choice.upscaler -eq 'fsr') { $s.FsrVersion = $Choice.fsrVersion }
    if ($fsr -and $Choice.frameGen) {
        if ($Choice.fgType -match '^dlss(\d)$') { $s.DlssFrames = [int]$Matches[1] }
        elseif ($Choice.fgType -match '^xess(\d)$') { $s.XessFrames = [int]$Matches[1] }
        else { $s.FrameGen = $on }
    }
    if ($Choice.fpsCap) { $s.FpsCap = [int]$Choice.fpsCap }
    if ($Choice.lowLatencyKind) { $s.LowLatency = [string]$Choice.lowLatencyKind }
    if ($Choice.advanced) { $s.Hooks = $on; $s.TexTrim = $on }
    if ($Choice.adapter) { $s.Adapter = $Choice.adapter }
    if ($Choice.memory -in 'light', 'verylight') { $s.Memory = [string]$Choice.memory }
    if ($Choice.lowPerf) { $s.LowPerf = $on }
    foreach ($k in $script:KlbfExperimental.Keys) { if ($Choice.$k -and ($k -ne 'heapSkipVerify' -or $Choice.heapSkip)) { $s[$script:KlbfExperimental[$k].switch] = $on } }
    $s
}

# (27/11) The monitors in the order Windows lists them (KLBF_WINDOW_MONITOR's numbers): @{ primary; device;
# mode (the real mode, DPI-independent); adapter and hz (v26.11.7: the card driving it, its refresh rate); bounds; work = x, y, width, height of the work area }.
function Get-KlbfScreens {
    # (27/11, hotfix) Each step degrades on its own: the C# helper (compiled by Add-Type, which an antivirus or
    # a restricted PC can block) only adds each monitor's real mode; without it the bounds stand in, without
    # WinForms' list the primary screen alone. An empty list crashed the settings window on some PCs.
    try { Add-Type -AssemblyName System.Windows.Forms } catch {}
    try {
        if (-not ('KlbfDisplay' -as [type])) {
            Add-KlbfType KlbfDisplay '' @'
using System; using System.Runtime.InteropServices;
public static class KlbfDisplay {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields;
        public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels; public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplaySettings(string device, int mode, ref DEVMODE dm);
    public static string Mode(string device) {
        var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        return EnumDisplaySettings(device, -1, ref dm) ? dm.dmPelsWidth + "x" + dm.dmPelsHeight : "";
    }
    // (v26.11.7) The display's refresh rate (Hz), 0 unknown
    public static int Hz(string device) {
        var dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        return EnumDisplaySettings(device, -1, ref dm) && dm.dmDisplayFrequency > 1 ? dm.dmDisplayFrequency : 0;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool EnumDisplayDevices(string device, int i, ref DISPLAY_DEVICE dd, int flags);
    // (v26.11.7) The graphics card driving a display ("\\.\DISPLAY1"): its name, as the driver gives it
    public static string Adapter(string device) {
        var dd = new DISPLAY_DEVICE(); dd.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
        for (int i = 0; EnumDisplayDevices(null, i, ref dd, 0); i++) { if (dd.DeviceName == device) return dd.DeviceString; dd.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE)); }
        return "";
    }
}
'@
        }
    } catch {}
    $mode = { param($d) try { if ('KlbfDisplay' -as [type]) { [KlbfDisplay]::Mode($d) } else { '' } } catch { '' } }
    $rate = { param($d) try { if ('KlbfDisplay' -as [type]) { [KlbfDisplay]::Hz($d) } else { 0 } } catch { 0 } }
    $card = { param($d) try { if ('KlbfDisplay' -as [type]) { [KlbfDisplay]::Adapter($d) } else { '' } } catch { '' } }
    $one = { param($m) $w = $m.WorkingArea; @{ primary = $m.Primary; device = $m.DeviceName; mode = (& $mode $m.DeviceName); adapter = (& $card $m.DeviceName); hz = (& $rate $m.DeviceName); bounds = '{0}x{1}' -f $m.Bounds.Width, $m.Bounds.Height; work = @($w.X, $w.Y, $w.Width, $w.Height) } }
    $all = try { @([System.Windows.Forms.Screen]::AllScreens | ForEach-Object { & $one $_ }) } catch { @() }
    if (-not $all.Count) { $all = try { @(& $one ([System.Windows.Forms.Screen]::PrimaryScreen)) } catch { @() } }
    $all
}

# The PRIMARY monitor's real mode, where the game window opens by default; the first video controller's
# mode was another monitor's on a two-screen PC. $Screens (tests): as Get-KlbfScreens gives them.
function Get-KlbfScreenSize($Screens = $null) {
    if ($null -eq $Screens) { $Screens = Get-KlbfScreens }
    $p = @($Screens | Where-Object { $_.primary }) + @($Screens) | Select-Object -First 1
    if (-not $p) { return '1920x1080' }
    if ($p.mode) { $p.mode } else { $p.bounds }
}

# (27/11) Display: "Screen 1 (main) 5120x1440", "Screen 2 2560x1440" (no device names).
function Get-KlbfDisplayNames($Screens) {
    $i = 0
    foreach ($m in @($Screens)) { $i++; 'Screen {0}{1} {2}{3}' -f $i, $(if ($m.primary) { ' (main)' } else { '' }), $(if ($m.mode) { $m.mode } else { $m.bounds }), $(if ($m.hz) { " $($m.hz) Hz" } else { '' }) }
}

# The monitor a choice's display names (-1 or one that is gone: the main one), as an index in $Screens.
function Get-KlbfDisplayIndex($Choice, $Screens) {
    $list = @($Screens)
    $d = if ($Choice) { [int]$Choice.display } else { -1 }
    if ($d -ge 0 -and $d -lt $list.Count) { return $d }
    for ($i = 0; $i -lt $list.Count; $i++) { if ($list[$i].primary) { return $i } }
    0
}

# The top-left corner that centres a $Size (width, height) window on a work area (x, y, width, height),
# kept inside it when larger. Negative coordinates (a monitor left of the main one) are fine.
# (27/11, hotfix) No work area ($null or short): the primary screen's, else $null (the window is not moved).
# (v26.11.7.1, players on laptops) The window's size on a screen's working area: the full size when it fits, else
# as tall as the working area, a scroll bar's width wider, scrolling (Play and Prepare shaders were under the taskbar).
function Get-KlbfFitSize($Work, $Full, [int]$Bar = 17) {
    if (@($Work).Count -lt 4 -or $Work[3] -le 0 -or $Full[1] -le $Work[3]) { return @([int]$Full[0], [int]$Full[1], $false) }
    @([int]($Full[0] + $Bar), [int]$Work[3], $true)
}

function Get-KlbfCentre($Work, $Size) {
    if (@($Work).Count -lt 4) {
        $Work = try { $w = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea; @($w.X, $w.Y, $w.Width, $w.Height) } catch { $null }
        if (@($Work).Count -lt 4) { return $null }
    }
    $x = $Work[0] + [math]::Max(0, [math]::Floor(($Work[2] - $Size[0]) / 2))
    $y = $Work[1] + [math]::Max(0, [math]::Floor(($Work[3] - $Size[1]) / 2))
    @([int]$x, [int]$y)
}

function Test-KlbfShift {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        ([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Shift) -ne 0
    } catch { $false }
}

# What the translated shaders depend on that the launcher knows of: the translator, the build and the settings
# that change the translation. Of the window's choices none does (profile, upscaler, preset, output, frame
# generation, hooks and texture trim are not read by the translator); ray tracing and -NoProbeRays do.
# (28/11) The translator by its fingerprint (Get-KlbfTranslatorId): a new build with the same translator is not
# prepared again (10-20 min each time before); a build without it, by its size and date as before.
function Get-KlbfShaderStamp([string]$Victory, [string]$Build, $Probe, $Rays, $BigHeap = '') {
    $id = Get-KlbfTranslatorId $Victory
    if ($id) { $a = 'translator'; $b = $id } else { $built = Get-Item -LiteralPath $Victory; $a = $built.Length; $b = $built.LastWriteTimeUtc.Ticks }
    # (29/11) KLBF_BIG_VIEW_HEAP=1 only: the stamp of every other start is as before
    ('{0}|{1}|{2}|probe={3}|rays={4}' -f $a, $b, $Build, $Probe, $Rays) + $(if ($BigHeap -eq '1') { '|bigheap=1' } else { '' })
}

# `victory shader-fingerprint`: 16 hex digits, '' for a build without it (or that fails). No window; asked once
# per build file and launcher run. The shader cache keys each translation on the same sources and settings.
# (29/11) Kept on disk too (<launcher>\translator-ids.txt, "path|size|date=id"): a later start of the same
# victory.exe never runs it again (about a second each opening, more while an antivirus scans the exe); a new or
# changed exe has another key and is asked. A failure ('') is not kept. -CachedOnly: $null when it would run.
$script:KlbfTranslatorIds = @{}
$script:KlbfShaderCheck = $null
function Get-KlbfTranslatorId([string]$Victory, [switch]$CachedOnly) {
    $built = Get-Item -LiteralPath $Victory
    $key = '{0}|{1}|{2}' -f $built.FullName, $built.Length, $built.LastWriteTimeUtc.Ticks
    $file = Join-Path (Get-KlbfLauncherDir) 'translator-ids.txt'
    if (-not $script:KlbfTranslatorIds.ContainsKey($key)) {
        $kept = @(try { Get-Content -LiteralPath $file -ErrorAction Stop | Where-Object { $_.StartsWith("$key=") } } catch {})
        if ($kept) { $script:KlbfTranslatorIds[$key] = $kept[-1].Substring($key.Length + 1) }
    }
    if ($CachedOnly -and -not $script:KlbfTranslatorIds.ContainsKey($key)) { return $null }
    if (-not $script:KlbfTranslatorIds.ContainsKey($key)) {
        $id = ''
        try {
            $psi = New-Object System.Diagnostics.ProcessStartInfo($built.FullName)
            $psi.Arguments = 'shader-fingerprint'
            $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
            $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
            $p = [System.Diagnostics.Process]::Start($psi)
            $null = $p.StandardError.ReadToEndAsync()
            $out = $p.StandardOutput.ReadToEndAsync()
            if ($p.WaitForExit(15000)) {
                $line = @($out.Result -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[0-9a-f]{16}$' }) | Select-Object -Last 1
                if ($p.ExitCode -eq 0 -and $line) { $id = $line }
            } else { $p.Kill() }
        } catch {}
        $script:KlbfTranslatorIds[$key] = $id
        if ($id) { try { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $file) | Out-Null; Add-Content -LiteralPath $file -Value "$key=$id" -Encoding utf8 } catch {} }
    }
    $script:KlbfTranslatorIds[$key]
}

# Why shaders must be prepared again, from the stamp they were prepared for ($Have, '' if never).
function Get-KlbfPrepareReason([string]$Have, [string]$Want) {
    $build = { param($s) ($s -split '\|')[0..2] -join '|' }
    if ($Have -and (& $build $Have) -eq (& $build $Want)) {
        'You changed how the game is rendered: shaders must be prepared again. This takes a few minutes.'
    } else {
        'This build of KLBF Lab has not prepared its shaders yet. This takes a few minutes.'
    }
}

# Hardware and OS details are optional if the CIM provider is unavailable.
function Get-KlbfCimInfo([string]$ClassName) {
    try { Get-CimInstance -ClassName $ClassName -ErrorAction Stop } catch {}
}

# This PC: @{ gpu; vramGB; ramGB; screen; adapters }. The card's memory from the driver's registry entry
# (HardwareInformation.qwMemorySize; Win32_VideoController's AdapterRAM stops at 4 GB), the largest card.
# (v26.11.7) adapters: every card present, @(@{ name; vramGB }), the largest first (KLBF_ADAPTER's names).
# (29/11) What WMI and the memory call give is kept in <launcher>\hardware.json, keyed on the cards' driver
# entries, the cards Windows runs and its memory total: a later opening reads the registry only (WMI took seconds on some PCs); a new
# card, driver or memory asks again. The screen is always read anew.
function Get-KlbfHardware {
    $gpu = ''; $vram = 0; $cards = [ordered]@{}
    $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    $entries = @(foreach ($k in (Get-ChildItem -LiteralPath $class -ErrorAction SilentlyContinue | Where-Object PSChildName -match '^\d{4}$')) { Get-ItemProperty -LiteralPath $k.PSPath -ErrorAction SilentlyContinue })
    $total = try { Add-Type -AssemblyName Microsoft.VisualBasic; [math]::Round((New-Object Microsoft.VisualBasic.Devices.ComputerInfo).TotalPhysicalMemory / 1MB) } catch { 0 }
    # The cards Windows runs now (HARDWARE\DEVICEMAP\VIDEO, rewritten at each start): a removed card changes it
    $live = try { $v = Get-ItemProperty -LiteralPath 'HKLM:\HARDWARE\DEVICEMAP\VIDEO' -ErrorAction Stop; @($v.PSObject.Properties | Where-Object Name -like '\Device\Video*' | ForEach-Object { [string]$_.Value }) -join ',' } catch { '' }
    $key = (@($entries | ForEach-Object { '{0}|{1}|{2}' -f $_.DriverDesc, $_.DriverVersion, $_.MatchingDeviceId }) + "video=$live" + "mem=$total") -join ';'
    $file = Join-Path (Get-KlbfLauncherDir) 'hardware.json'
    $kept = try { Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }
    $hit = $kept -and $kept.key -eq $key
    $video = @(if (-not $hit) { Get-KlbfCimInfo Win32_VideoController })
    $present = if ($hit) { @($kept.present) } else { @($video | ForEach-Object { [string]$_.Name }) }
    foreach ($p in $entries) {
        $bytes = $p.'HardwareInformation.qwMemorySize'
        if ($bytes -is [byte[]]) { $bytes = [BitConverter]::ToUInt64($bytes, 0) }
        if ($p.DriverDesc -and $bytes -and [double]$bytes -gt $vram) { $gpu = [string]$p.DriverDesc; $vram = [double]$bytes }
        # A removed card keeps its registry entry: only the ones Windows lists now; no virtual or remote display
        $n = [string]$p.DriverDesc
        if ($n -and ($present.Count -eq 0 -or $n -in $present) -and $n -notmatch 'Microsoft|Basic Display|Remote|Virtual|Parsec|Indirect' -and -not $cards.Contains($n)) { $cards[$n] = [math]::Round([double]$bytes / 1GB) }
    }
    if (-not $gpu) {
        if ($hit) { $video = @(Get-KlbfCimInfo Win32_VideoController); $hit = $false }
        $v = $video | Sort-Object AdapterRAM -Descending | Select-Object -First 1
        if ($v) { $gpu = [string]$v.Name; $vram = [double]$v.AdapterRAM }
    }
    # Installed memory (Windows' total leaves out what is reserved: 31.2 GB on a 32 GB PC)
    $ram = if ($hit) { [double]$kept.ram } else { 0 }
    if (-not $ram) { try {
        Add-KlbfType KlbfMem '[DllImport("kernel32.dll")] public static extern bool GetPhysicallyInstalledSystemMemory(out ulong kb);'
        $kb = [uint64]0
        if ([KlbfMem]::GetPhysicallyInstalledSystemMemory([ref]$kb)) { $ram = [double]$kb * 1KB }
    } catch {} }
    if (-not $ram) { $ram = [double](Get-KlbfCimInfo Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum }
    if (-not $ram) { $ram = [double](Get-KlbfCimInfo Win32_ComputerSystem).TotalPhysicalMemory }
    if (-not $hit -and $total -and $ram -and $video.Count) {
        try { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $file) | Out-Null; @{ key = $key; present = @($present); ram = $ram } | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding utf8 } catch {}
    }
    $adapters = @($cards.Keys | ForEach-Object { @{ name = $_; vramGB = $cards[$_] } } | Sort-Object { - $_.vramGB })
    @{ gpu = $gpu; vramGB = [math]::Round($vram / 1GB); ramGB = [math]::Round($ram / 1GB); screen = Get-KlbfScreenSize; adapters = $adapters }
}

# The card's generation from its name (the title needs mesh shaders: RDNA 2 and later on AMD).
function Get-KlbfGpuKind([string]$Name) {
    if ($Name -match 'Radeon.*RX\s*(\d)\d{3}') {
        switch ($Matches[1]) {
            '9' { return @{ gen = 'RDNA 4'; level = 'ok'; text = 'supported' } }
            '7' { return @{ gen = 'RDNA 3'; level = 'ok'; text = 'supported, less tested' } }
            '6' { return @{ gen = 'RDNA 2'; level = 'warn'; text = 'experimental (a fix for the card stopping is in progress)' } }
            '5' { return @{ gen = 'RDNA 1'; level = 'bad'; text = 'not supported (no mesh shaders, which the title needs)' } }
        }
    }
    # (27/11, nuit/etude-nvidia.md) Other cards by what they can run: the title draws with mesh shaders
    $nomesh = 'not supported (no mesh shaders, which the title needs)'
    if ($Name -match 'RTX\s*(20|30|40|50)\d\d') { return @{ gen = 'NVIDIA RTX'; level = 'warn'; text = 'supported, Profile S recommended' } }
    if ($Name -match 'GTX\s*16\d\d') { return @{ gen = 'NVIDIA GTX 16'; level = 'warn'; text = 'not tested' } }
    if ($Name -match 'GTX|GeForce\s*\d{3}') { return @{ gen = ''; level = 'bad'; text = $nomesh } }
    if ($Name -match '\bArc\b') { return @{ gen = 'Intel Arc'; level = 'warn'; text = 'not tested' } }
    if ($Name -match 'Intel.*(UHD|Iris|HD Graphics)') { return @{ gen = ''; level = 'bad'; text = $nomesh } }
    if ($Name -match 'Radeon.*(RX\s*[45]\d0\b|Vega|R[579]\s)') { return @{ gen = ''; level = 'bad'; text = $nomesh } }
    @{ gen = ''; level = 'warn'; text = 'not known' }
}

# One verdict per line: @{ what; level = ok|warn|bad; text }.
function Get-KlbfVerdicts($Hw) {
    $k = Get-KlbfGpuKind $Hw.gpu
    # (v26.11.11) The kind in brackets only when the name does not say its maker ("NVIDIA GeForce RTX 5080 (NVIDIA RTX)" was cut)
    $name = if ($Hw.gpu) { $Hw.gpu + $(if ($k.gen -and $Hw.gpu -notmatch [regex]::Escape(($k.gen -split ' ')[0])) { " ($($k.gen))" } else { '' }) } else { 'not found' }
    @(
        @{ what = 'Graphics card'; level = $k.level; text = "$name - $($k.text)" }
        $(if ($Hw.vramGB -ge 16) { @{ what = 'Video memory'; level = 'ok'; text = "$($Hw.vramGB) GB" } }
          elseif ($Hw.vramGB -ge 12) { @{ what = 'Video memory'; level = 'warn'; text = "$($Hw.vramGB) GB - 16 GB recommended" } }
          else { @{ what = 'Video memory'; level = 'bad'; text = "$($Hw.vramGB) GB - under 12 GB: Profile S recommended" } })
        $(if ($Hw.ramGB -ge 32) { @{ what = 'Memory'; level = 'ok'; text = "$($Hw.ramGB) GB" } }
          elseif ($Hw.ramGB -ge 24) { @{ what = 'Memory'; level = 'warn'; text = "$($Hw.ramGB) GB - 32 GB recommended" } }
          else { @{ what = 'Memory'; level = 'bad'; text = "$($Hw.ramGB) GB - may run out of memory (the game uses about 21 GB)" } })
        @{ what = 'Screen'; level = 'ok'; text = $Hw.screen }
    )
}

# (v26.11.17, idea from trustno1-coder/VIctory-NVIDIA's launcher, scripts/play-rig.ps1) Pipelines the driver
# compiled while that game ran, from its run log: the last "host pipelines all made" line's made= (since the
# start, not loaded from the library) less the static-sampler ones the switch makes every run. 0 without a
# pipeline library (Intel Arc, a Wine that refuses it): everything is made every run there, a preload changes nothing.
function Get-KlbfCompiledInPlay([string]$Log) {
    $made = 0; $every = 0
    $pat = 'host pipelines all made', 'kept out of the library by the switch', 'no pipeline library on', 'no host pipeline library'
    foreach ($m in @(Select-String -LiteralPath $Log -Pattern $pat -SimpleMatch -ErrorAction SilentlyContinue)) {
        $l = $m.Line -replace '\x1b\[[0-9;]*m', ''
        if ($l -match 'no (host )?pipeline library') { return 0 }
        if ($l -cmatch ' made=(\d+)') { $made = [int]$Matches[1] } elseif ($l -match 'of them (\d+) kept out') { $every = [int]$Matches[1] }
    }
    [math]::Max(0, $made - $every)
}

# (v26.11.17, after trustno1-coder/VIctory-NVIDIA's launcher) What Your PC advises before Play, discreetly: each
# @{ text; tip; button; fix = 'memory' | 'prepare' }, its button applying it (callers wrap them in @()); the first shown.
# ponytail: 20 compiled pipelines as the line, a guess; a few are made again by every game anyway.
function Get-KlbfPlayAdvice([double]$RamGB, [string]$Memory, [int]$Compiled = 0) {
    $a = @()
    if ($RamGB -gt 0 -and $RamGB -le 16 -and $Memory -notin 'light', 'verylight') {
        $a += @{ fix = 'memory'; button = 'Use it'; text = "$RamGB GB of RAM: Memory Light recommended"
            tip = 'Memory Light: idle copies, pools and staging memory go back to Windows sooner, same image (Memory, Graphics card).' }
    }
    if ($Compiled -ge 20) {
        $a += @{ fix = 'prepare'; button = 'Prepare'; text = "Shader preload recommended ($Compiled compiled in play)"
            tip = "The last game compiled $Compiled pipelines while playing (stutters). Prepare shaders makes them ahead." }
    }
    $a
}

# The upscaler's name on this card: what ran last time if the game said (klbf-upscaler.txt in the cache,
# written from the DLL's provider version), else AMD FSR 4 on RDNA 4 and AMD FSR 3.1 elsewhere (the DLL
# falls back to FSR 3.1 without RDNA 4).
function Get-KlbfUpscalerName($Hw, [string]$Cache) {
    if (-not $Cache) { $Cache = Join-Path $env:LOCALAPPDATA 'klbf-lab\cache' }
    $ran = Join-Path $Cache 'klbf-upscaler.txt'
    if (Test-Path -LiteralPath $ran) { $t = (Get-Content -LiteralPath $ran -TotalCount 1).Trim(); if ($t -match '^AMD FSR [\d.]+$') { return $t } }
    if ((Get-KlbfGpuKind $Hw.gpu).gen -eq 'RDNA 4') { 'AMD FSR 4' } else { 'AMD FSR 3.1' }
}

# (28/11, owner) The first start's setting (and Reset settings'): the Console S preset.
function Get-KlbfUniversal($Hw) { Get-KlbfConsolePreset 'S' $Hw }

# (28/11, owner) A 16:9 size at the screen's own height, no wider than it: 5120x1440 -> 2560x1440,
# 1920x1080 and 3840x2160 kept; no screen found: 1920x1080.
function Get-KlbfScreen169([string]$Screen) {
    $sw, $sh = ($Screen -split 'x') + @(0, 0) | Select-Object -First 2 | ForEach-Object { [int]$_ }
    if ($sw -le 0 -or $sh -le 0) { return '1920x1080' }
    $w = [int][math]::Round($sh * 16 / 9)
    if ($w -gt $sw) { $w = $sw; $sh = [int][math]::Round($sw * 9 / 16) }
    "${w}x$sh"
}

# (28/11, owner) The three presets of the Your PC panel, nothing picked from the hardware. Only these keys are
# applied; the rest of the window stays.
# - Console S (the default): Profile S, the built-in (console) upscaler, AMD FSR x2 frame generation, output
#   16:9 at the screen's height (39-41 fps shown on foot on the owner's PC, against 25-30 on Profile X FSR 4).
# - Console X: closest to the console's own picture. Profile X, built-in upscaler (FSR's motion data gave black
#   flashes around the character), output 3840x2160 on every screen (below it the title's HUD and menus get
#   too big), no frame generation, hooks and texture trim.
# - Low spec: Profile S with Memory Light, no frame generation, for small PCs.
# - (29/11) Low performance: Console S, plus lowPerf (Get-KlbfLowPerfEnv): the title's quality lowered for frames.
#   lowPerf is a preset key, so the three others turn it off.
$script:KlbfPresetKeys = @('profile', 'upscaler', 'preset', 'output', 'frameGen', 'fgType', 'advanced', 'fpsCap', 'memory', 'lowPerf') + @($script:KlbfExperimental.Keys)
function Get-KlbfConsolePreset([string]$Name, $Hw) {
    $c = Get-KlbfDefaults
    $c.upscaler = 'title'; $c.preset = 'ultraperformance'; $c.frameGen = $false; $c.advanced = $true; $c.output = '3840x2160'
    if ($Name -eq 'X') { return $c }
    $c.profile = 'S'; $c.output = Get-KlbfScreen169 ([string]$Hw.screen)
    if ($Name -eq 'low') { $c.memory = 'light' } else { $c.frameGen = $true; $c.fgType = 'fsr' }
    if ($Name -eq 'lowperf') { $c.lowPerf = $true }
    $c
}

function New-KlbfFont([float]$Size = 9, [string]$Style = 'Regular') {
    New-Object System.Drawing.Font('Segoe UI', $Size, [System.Drawing.FontStyle]::$Style)
}

# KLBF Lab's colours, as on the game window's frame (victory-gpu shell.rs set_colors): violet border,
# near-black caption, white text.
# Violet only for accents (the Play button, the header line); the rest in neutral greys.
$script:KlbfTheme = @{ back = 0x15101F; field = 0x2A2A30; line = 0x55555E; violet = 0x7C3AED; text = 0xFFFFFF; soft = 0xB8B8C0 }

function Get-KlbfColor([int]$Rgb) {
    [System.Drawing.Color]::FromArgb(($Rgb -shr 16) -band 255, ($Rgb -shr 8) -band 255, $Rgb -band 255)
}

# Our icon: beside this script (a version folder) or in the repository (apps\victory\klbf-lab.ico).
function Get-KlbfIconPath {
    foreach ($p in (Join-Path $PSScriptRoot 'klbf-lab.ico'), (Join-Path $PSScriptRoot 'apps\victory\klbf-lab.ico')) {
        if (Test-Path -LiteralPath $p) { return $p }
    }
}

# The icon's largest picture: its PNG frame when it has one (Icon.ToBitmap garbles those), else 48 x 48.
function Get-KlbfLogo([string]$Ico) {
    $b = [IO.File]::ReadAllBytes($Ico)
    $best = $null; $size = 0
    for ($i = 0; $i -lt [BitConverter]::ToUInt16($b, 4); $i++) {
        $e = 6 + 16 * $i
        $w = if ($b[$e] -eq 0) { 256 } else { $b[$e] }
        $len = [BitConverter]::ToInt32($b, $e + 8); $at = [BitConverter]::ToInt32($b, $e + 12)
        if ($w -gt $size -and $b[$at] -eq 0x89 -and $b[$at + 1] -eq 0x50) { $size = $w; $best = @($at, $len) }
    }
    if ($best) { return [System.Drawing.Image]::FromStream((New-Object IO.MemoryStream($b, $best[0], $best[1]))) }
    (New-Object System.Drawing.Icon($Ico, 48, 48)).ToBitmap()
}

# A form in KLBF Lab's colours and icon; on Windows 11 its frame too (violet border, dark caption).
function Set-KlbfTheme($Form) {
    $Form.BackColor = Get-KlbfColor $script:KlbfTheme.back
    $Form.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $Form.Font = New-KlbfFont
    $ico = Get-KlbfIconPath
    if ($ico) { $Form.Icon = New-Object System.Drawing.Icon($ico) }
    # (27/11) Started hidden (Start-Process -WindowStyle Hidden, a scheduled task), the process's first
    # ShowWindow takes the hidden state from its STARTUPINFO: the form never appeared and the launcher waited
    # forever. Shown again here (a second ShowWindow is not overridden) and brought to the front.
    $Form.add_Shown({
        param($sender)
        try {
            # Every dialog (bench guide, Prepare now/Later, the shaders' progress...): centred on the chosen
            # display; the settings window places itself (Manual).
            if ($sender.StartPosition -eq 'CenterScreen') {
                try {
                    $scr = @(Get-KlbfScreens)
                    if ($scr.Count) {
                        $i = Get-KlbfDisplayIndex (Read-KlbfSettings (Join-Path (Get-KlbfLauncherDir) 'settings.json')) $scr
                        $xy = Get-KlbfCentre $scr[$i].work @($sender.Width, $sender.Height)
                        if ($xy) { $sender.Location = New-Object System.Drawing.Point($xy[0], $xy[1]) }
                    }
                } catch {}
            }
            if (-not ('KlbfShow2' -as [type])) {
                Add-KlbfType KlbfShow2 @'
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint f);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
'@
            }
            $h = $sender.Handle
            [void][KlbfShow2]::ShowWindow($h, 1) # SW_SHOWNORMAL, a second time: the first one may have been hidden
            # Topmost once then back (brought in front of everything, not kept there), then focused
            [void][KlbfShow2]::SetWindowPos($h, [IntPtr](-1), 0, 0, 0, 0, 0x43) # HWND_TOPMOST, NOMOVE|NOSIZE|SHOWWINDOW
            [void][KlbfShow2]::SetWindowPos($h, [IntPtr](-2), 0, 0, 0, 0, 0x43) # HWND_NOTOPMOST
            [void][KlbfShow2]::SetForegroundWindow($h)
            $sender.Activate()
        } catch { try { $sender.Activate() } catch {} } # (hotfix) no P/Invoke helper: still brought forward
    })
    $Form.add_HandleCreated({
        param($sender)
        try {
            if (-not ('KlbfDwm' -as [type])) {
                Add-KlbfType KlbfDwm '[DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr h, int a, ref int v, int n);'
            }
            # The game window's exact values (victory-gpu shell.rs set_colors): DWMWA_BORDER_COLOR 34 = 0x7C3AED,
            # CAPTION_COLOR 35 = 0x15101F, TEXT_COLOR 36 = 0xFFFFFF, as COLORREF (0x00BBGGRR)
            foreach ($a in @(@(34, 0xED3A7C), @(35, 0x1F1015), @(36, 0xFFFFFF))) { $v = $a[1]; [void][KlbfDwm]::DwmSetWindowAttribute($sender.Handle, $a[0], [ref]$v, 4) }
        } catch {}
    })
}

function Set-KlbfButton($Button, [bool]$Main = $false) {
    $Button.FlatStyle = 'Flat'
    $Button.FlatAppearance.BorderColor = Get-KlbfColor $(if ($Main) { $script:KlbfTheme.violet } else { $script:KlbfTheme.line })
    $Button.BackColor = Get-KlbfColor $(if ($Main) { $script:KlbfTheme.violet } else { $script:KlbfTheme.field })
    $Button.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $Button.UseVisualStyleBackColor = $false
}

$script:KlbfRepo = 'https://github.com/PastiiJay/klbf-lab'

# ---- Saves: the title's containers in <data>\<title id>\saves\<provider>\<user>\<name>~<hash>\v<N>\ ----
# (victory-hle xgamesave.rs). A version holds `manifest` (u32-prefixed strings: name, display name, blob
# names) and one file per blob: 0 the save, 1 its header, whose title (UTF-16 at 0x24) the menu shows.

function Get-KlbfSavesRoot([string]$Data) {
    if (-not $Data) { $Data = Join-Path (Get-KlbfHome) 'data' }
    Get-ChildItem -LiteralPath $Data -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'saves' } | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}

function Get-KlbfBackupDir { if ($env:KLBF_LAUNCHER_DIR) { Join-Path (Split-Path -Parent $env:KLBF_LAUNCHER_DIR) 'save-backups' } else { Join-Path (Get-KlbfHome) 'save-backups' } }

function Read-KlbfManifest([string]$Path) {
    $b = [IO.File]::ReadAllBytes($Path); $at = 0; $out = @()
    while ($at + 4 -le $b.Length) {
        $n = [BitConverter]::ToUInt32($b, $at); $at += 4
        if ($at + $n -gt $b.Length) { return $null }
        $out += [Text.Encoding]::UTF8.GetString($b, $at, $n); $at += $n
    }
    , $out
}

function Write-KlbfManifest([string]$Path, [string[]]$Names) {
    $ms = New-Object IO.MemoryStream
    foreach ($s in $Names) { $u = [Text.Encoding]::UTF8.GetBytes($s); $ms.Write([BitConverter]::GetBytes([uint32]$u.Length), 0, 4); $ms.Write($u, 0, $u.Length) }
    [IO.File]::WriteAllBytes($Path, $ms.ToArray())
}

# The game's saves (not the profile's settings containers), as its Load menu lists them: the autosave first,
# then the newest first. Seen in the game (25/11), not read from the title: the menu sorts by date.
function Get-KlbfSaves([string]$SavesRoot) {
    if (-not $SavesRoot -or -not (Test-Path -LiteralPath $SavesRoot)) { return @() }
    $list = foreach ($dir in (Get-ChildItem -Path (Join-Path $SavesRoot '*\*\*') -Directory -ErrorAction SilentlyContinue | Where-Object Name -match '^SARC.*~[0-9a-f]{16}$')) {
        $v = Get-ChildItem -LiteralPath $dir.FullName -Directory | Where-Object { $_.Name -match '^v(\d+)$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'manifest')) } |
            Sort-Object { [int]($_.Name.Substring(1)) } -Descending | Select-Object -First 1
        if (-not $v) { continue }
        $names = Read-KlbfManifest (Join-Path $v.FullName 'manifest')
        $title = ''
        $head = Join-Path $v.FullName '1'
        if (Test-Path -LiteralPath $head) {
            $h = [IO.File]::ReadAllBytes($head)
            if ($h.Length -gt 0x26) { $title = ([Text.Encoding]::Unicode.GetString($h, 0x24, [math]::Min(128, $h.Length - 0x24)) -split [char]0)[0] }
        }
        $data = Get-Item -LiteralPath (Join-Path $v.FullName '0') -ErrorAction SilentlyContinue
        [pscustomobject]@{
            name = $names[0]; display = $names[1]; blobs = @($names | Select-Object -Skip 2); title = $title
            auto = $title -like '(Auto)*'; date = $data.LastWriteTime; size = $data.Length; dir = $dir.FullName; version = $v.FullName; slot = ''
        }
    }
    $sorted = @(@($list | Where-Object auto | Sort-Object date -Descending) + @($list | Where-Object { -not $_.auto } | Sort-Object date -Descending))
    $n = 0
    foreach ($s in $sorted) { $s.slot = if ($s.auto) { 'Autosave' } else { $n++; "Slot $n" } }
    $sorted
}

# (v26.11.7, owner) Saves made with other launchers: the folders where they keep them (known places only, never a
# whole drive): %LOCALAPPDATA%\victory\data and klbf-lab\data first, a VICTORY_DATA_DIR in a starter beside the
# game, %LOCALAPPDATA%'s XCL, AnyXboxX, Palmwave and the like, Saved Games' other folders, the game
# folder and the two above it, and launcher folders up to 2 levels in Downloads, Desktop and Documents.
function Get-KlbfOtherSaveRoots([string]$Game) {
    $roots = @()
    if ($env:LOCALAPPDATA) {
        # VIctory and its forks' default (victory-core config.rs), and our older home: first. The engine copies
        # from them only without VICTORY_DATA_DIR, which play.ps1 sets.
        foreach ($n in 'victory\data', 'klbf-lab\data') { $p = Join-Path $env:LOCALAPPDATA $n; if (Test-Path -LiteralPath $p) { $roots += @{ path = $p; depth = 5 } } }
        $roots += @(Get-ChildItem -LiteralPath $env:LOCALAPPDATA -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'victory|xcl|anyxbox|palmwave|scarlett|xbox' -and $_.Name -ne 'victory' } | ForEach-Object { @{ path = $_.FullName; depth = 6 } })
    }
    $sg = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Saved Games'
    $roots += @(Get-ChildItem -LiteralPath $sg -Directory -ErrorAction SilentlyContinue | Where-Object Name -ne 'KLBF Lab' | ForEach-Object { @{ path = $_.FullName; depth = 6 } })
    if ($Game) {
        $p = $Game.TrimEnd('\')
        foreach ($i in 0..2) {
            if ($p -and (Split-Path -Parent $p) -and (Test-Path -LiteralPath $p)) {
                $roots += @{ path = $p; depth = 7 - $i }
                # Another launcher's own data folder, when its starter says it (VICTORY_DATA_DIR=...)
                foreach ($f in @(Get-ChildItem -LiteralPath $p -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.cmd', '.bat', '.ps1' -and $_.Length -lt 1MB })) {
                    foreach ($mm in [regex]::Matches([IO.File]::ReadAllText($f.FullName), 'VICTORY_DATA_DIR\s*=\s*[''"]?([A-Za-z]:\\[^''"\r\n;]+)')) {
                        $d = $mm.Groups[1].Value.Trim(); if (Test-Path -LiteralPath $d) { $roots = @(@{ path = $d; depth = 5 }) + $roots }
                    }
                }
            }
            $p = Split-Path -Parent $p
        }
    }
    foreach ($k in 'Desktop', 'MyDocuments') { $d = [Environment]::GetFolderPath($k); if ($d) { $roots += @{ path = $d; depth = 7 } } }
    $dl = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads'
    if (Test-Path -LiteralPath $dl) { $roots += @{ path = $dl; depth = 7 } }
    $roots
}

# The game's save folders (SARC...~<16 hex>, under a "saves" folder) found in $Roots (@{ path; depth }), ours
# ($Exclude) left out: @(@{ dir; id; rest = the path under saves; date; root }), one per name, the newest.
function Find-KlbfOtherSaves($Roots, [string]$Exclude = (Get-KlbfHome)) {
    $found = @{}
    foreach ($r in @($Roots)) {
        foreach ($d in @(Get-ChildItem -LiteralPath $r.path -Directory -Recurse -Depth $r.depth -Filter 'SARC*' -ErrorAction SilentlyContinue | Where-Object Name -match '^SARC.*~[0-9a-f]{16}$')) {
            if ($Exclude -and $d.FullName.StartsWith($Exclude.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }
            $parts = $d.FullName -split '\\'
            $at = [array]::LastIndexOf([string[]]$parts, 'saves')
            if ($at -lt 1) { continue }
            $rest = ($parts[($at + 1)..($parts.Count - 1)]) -join '\'
            $date = @(Get-ChildItem -LiteralPath $d.FullName -File -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
            $key = "$($parts[$at - 1])\$rest".ToLower()
            if (-not $found.Contains($key) -or $date -gt $found[$key].date) { $found[$key] = @{ dir = $d.FullName; id = $parts[$at - 1]; rest = $rest; date = $date; root = $r.path } }
        }
    }
    @($found.Values)
}

# Copies (never moves) the saves Find-KlbfOtherSaves found into <home>\data\<id>\saves, never over a folder of the
# same name; our saves zipped first. @{ copied; skipped; from = the folders they came from }.
function Import-KlbfOtherSaves($Found, [string]$Data = (Join-Path (Get-KlbfHome) 'data')) {
    $copied = 0; $skipped = 0; $from = @()
    $ours = Get-KlbfSavesRoot $Data
    if ($ours -and @(Get-KlbfSaves $ours).Count) { $null = Backup-KlbfSaves $ours }
    foreach ($s in @($Found)) {
        $to = Join-Path (Join-Path (Join-Path $Data $s.id) 'saves') $s.rest
        if (Test-Path -LiteralPath $to) { $skipped++; continue }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
        Copy-Item -LiteralPath $s.dir -Destination $to -Recurse
        $copied++; if ($s.root -notin $from) { $from += $s.root }
    }
    @{ copied = $copied; skipped = $skipped; from = $from }
}

# What the Saves tab says of an import ($Game hidden as <game folder>, the profile as %USERPROFILE%).
function Get-KlbfImportNote($Result, [string]$Game) {
    if (-not $Result -or -not $Result.copied) { return '' }
    ("Found $($Result.copied) save$(if ($Result.copied -gt 1) { 's' }) from $(($Result.from) -join ', '), copied. Originals untouched." +
        $(if ($Result.skipped) { " ($($Result.skipped) already here, left as they are.)" } else { '' })) | Hide-KlbfPaths -Game $Game
}

# A zip of the saves folder in save-backups\<date>.zip; the last $Keep are kept. Its path, or $null.
# (27/11) A "saves" folder inside it (left by an old copy into an existing folder) is not the game's: left out.
function Backup-KlbfSaves([string]$SavesRoot, [string]$Dir = (Get-KlbfBackupDir), [int]$Keep = 10) {
    if (-not $SavesRoot -or -not (Test-Path -LiteralPath $SavesRoot)) {
        # (27/11) Said, never silent: an empty folder here hid the saves being in another folder
        Write-Warning "No saves to back up$(if ($SavesRoot) { " in $SavesRoot" } else { ' (no saves folder yet)' })."
        return $null
    }
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    New-Item -ItemType Directory -Force -Path $Dir | Out-Null
    $zip = Join-Path $Dir ((Get-Date -Format 'yyyy-MM-dd_HH-mm-ss-fff') + '.zip')
    $root = (Get-Item -LiteralPath $SavesRoot).FullName.TrimEnd('\') + '\'
    $a = [IO.Compression.ZipFile]::Open($zip, 'Create')
    try {
        foreach ($f in (Get-ChildItem -LiteralPath $root -Recurse -Force)) {
            $rel = $f.FullName.Substring($root.Length)
            if ($rel -eq 'saves' -or $rel -like 'saves\*') { continue }
            if (-not $f.PSIsContainer) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($a, $f.FullName, $rel.Replace('\', '/')) }
            elseif (-not (Get-ChildItem -LiteralPath $f.FullName -Force)) { [void]$a.CreateEntry($rel.Replace('\', '/') + '/') }
        }
    } finally { $a.Dispose() }
    Get-ChildItem -LiteralPath $Dir -Filter *.zip | Sort-Object Name -Descending | Select-Object -Skip $Keep | Remove-Item
    $zip
}

# Puts a backup back: the current saves are backed up first, then replaced by the zip's.
function Restore-KlbfSaves([string]$Zip, [string]$SavesRoot, [string]$Dir = (Get-KlbfBackupDir)) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $before = Backup-KlbfSaves $SavesRoot $Dir
    if (Test-Path -LiteralPath $SavesRoot) {
        if (-not $before) { throw 'No backup of the current saves: nothing restored.' }
        Remove-Item -LiteralPath $SavesRoot -Recurse -Force
    }
    [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $SavesRoot)
    $before
}

# Slot $From's save into slot $To (both existing saves): every save backed up first, then a new version of
# $To with $From's files and $To's own names, committed as the game commits one (v<N>.new renamed to v<N>).
function Copy-KlbfSave($From, $To, [string]$SavesRoot, [string]$Dir = (Get-KlbfBackupDir)) {
    if (-not $From -or -not $To -or $From.dir -eq $To.dir) { throw 'Pick two different slots.' }
    $backup = Backup-KlbfSaves $SavesRoot $Dir
    if (-not $backup) { throw 'No backup: nothing copied.' }
    $n = 1 + (Get-ChildItem -LiteralPath $To.dir -Directory | Where-Object Name -match '^v(\d+)$' | ForEach-Object { [int]$_.Name.Substring(1) } | Measure-Object -Maximum).Maximum
    $new = Join-Path $To.dir "v$n.new"
    New-Item -ItemType Directory -Force -Path $new | Out-Null
    Get-ChildItem -LiteralPath $From.version -File | Where-Object Name -ne 'manifest' | Copy-Item -Destination $new
    Write-KlbfManifest (Join-Path $new 'manifest') (@($To.name, $To.display) + $From.blobs)
    Rename-Item -LiteralPath $new -NewName "v$n"
    $backup
}

# (28/11) A save one place up ($By -1) or down (+1) in the game's Load list. The game is given every save
# with its manifest's date and lists the manual ones newest first (the autosave first, never moved): so the
# two saves trade dates, each place keeping its own, a second apart at least (the game reads whole seconds).
function Move-KlbfSave([string]$SavesRoot, $Save, [int]$By) {
    $list = @(Get-KlbfSaves $SavesRoot | Where-Object { -not $_.auto })
    $i = [array]::IndexOf(@($list | ForEach-Object dir), $Save.dir); $j = $i + $By
    if ($Save.auto -or $i -lt 0 -or $j -lt 0 -or $j -ge $list.Count) { throw 'That save cannot move there.' }
    $dates = @($list | ForEach-Object { $_.date.AddTicks(-($_.date.Ticks % 10000000)) })
    $list[$i], $list[$j] = $list[$j], $list[$i]
    $prev = $null
    for ($k = 0; $k -lt $list.Count; $k++) {
        $d = $dates[$k]; if ($prev -and $d -ge $prev) { $d = $prev.AddSeconds(-1) }; $prev = $d
        foreach ($f in (Get-ChildItem -LiteralPath $list[$k].version -File)) { $f.LastWriteTime = $d }
    }
}

# (28/11) The menu presses VICTORY_AUTO_INPUT plays: Continue with saves (the bench's, which loads the newest
# save), and through the start screens into a new game with no save (-AutoStart's).
# (28/11) Continue: A every 2 s on the start screens until the first loading screen, then, back on the
# menus, A every 2 s (Continue, its question) until the world; 'final': the first screen that is not a
# menu (loading or world) stops it. The game lands taps on menu screens only (9 to 200 draws), 12 at most.
# The old screen thresholds (d>=20, d>=35, Op-lite's) never held here: our menus draw 11 to 16.
$script:KlbfKeys = @{
    continue = 'rep(A,2,d<9),d>=9,final,rep(A,2,d>200)'
    newGame = 'd>=15,rep(A,1,d<10),w3,d>=20,w1,rep(A,1,d>=35),w1.5,Down,w7,Down,w0.6,A,w1.5,A,w0.7,Down,w0.5,A,w0.7,Down,w0.5,A'
}

# (28/11) What Play does with Settings' Start ($Start: 'menu', 'new', 'auto' or a save's folder name):
# @{ keys (VICTORY_AUTO_INPUT, '' = the game's menu for the player); save (to make the newest first); note }.
# A save is loaded by making it the newest (Set-KlbfNewestSave), then Continue. New game is pressed only with
# no save at all: with saves the menu's New game place is not known yet, so the player picks it.
function Get-KlbfStartPlan([string]$Start, [string]$SavesRoot) {
    $saves = @(Get-KlbfSaves $SavesRoot)
    if ($Start -eq 'new') {
        if (-not $saves) { return @{ keys = $script:KlbfKeys.newGame; save = $null; note = 'Start: new game.' } }
        return @{ keys = ''; save = $null; note = 'Start: new game. You have saves: pick New game in the game''s menu.' }
    }
    $s = if ($Start -eq 'auto') { $saves | Where-Object auto | Select-Object -First 1 } elseif ($Start -and $Start -ne 'menu') { $saves | Where-Object { (Split-Path -Leaf $_.dir) -eq $Start } | Select-Object -First 1 }
    if ($s) { return @{ keys = $script:KlbfKeys.continue; save = $s; note = "Start: $(Get-KlbfSaveName $s), made the newest, then Continue." } }
    @{ keys = ''; save = $null; note = $(if ($Start -and $Start -ne 'menu') { 'Start: that save is gone, the game''s menu instead.' } else { '' }) }
}

# The save dated now (its version's files: the game dates a save by its manifest, the Saves tab by its data).
function Set-KlbfNewestSave($Save) {
    $now = Get-Date
    foreach ($f in (Get-ChildItem -LiteralPath $Save.version -File)) { $f.LastWriteTime = $now }
}

# ---- Run logs, report a bug and the bench ----

# (27/11) The game's logs: <home>\logs (Saved Games\KLBF Lab\logs): run-<date>.log for each start (the last
# 20 kept, v26.11.7) and the title's crashes.log (KLBF_LOG_DIR). Started from the desktop shortcut nothing shows the
# console, so everything the game says goes there.
function Get-KlbfLogDir { Join-Path (Get-KlbfHome) 'logs' }

# The run logs of $Dir beyond the newest $Keep, removed.
function Remove-KlbfOldLogs([string]$Dir, [int]$Keep = 20) {
    Get-ChildItem -LiteralPath $Dir -Filter 'run-*.log' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending |
        Select-Object -Skip $Keep | Remove-Item -Force -ErrorAction SilentlyContinue
}

# (v26.11.7, owner) This PC as the run log and the report zip say it: @{ version; cards = @(@{ name; vramGB;
# driver }); cpu; ramGB; windows; screens }. Asked of Windows once (tests give their own).
function Get-KlbfSystemInfo([string]$Victory = '') {
    $hw = try { Get-KlbfHardware } catch { @{ adapters = @(); ramGB = 0 } }
    $vc = @(try { Get-CimInstance Win32_VideoController -ErrorAction Stop } catch {})
    $os = try { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { $null }
    $cpu = try { (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Name.Trim() } catch { '' }
    @{ version = $(if ($Victory) { Get-KlbfVersion (Split-Path -Parent $Victory) } else { Get-KlbfVersion })
        cards = @(foreach ($a in @($hw.adapters)) { @{ name = $a.name; vramGB = $a.vramGB; driver = [string](@($vc | Where-Object Name -eq $a.name)[0].DriverVersion) } })
        cpu = $cpu; ramGB = $hw.ramGB
        windows = $(if ($os) { "$($os.Caption) $($os.Version) (build $($os.BuildNumber))" } else { '' })
        screens = @(try { Get-KlbfScreens } catch {}) }
}

# (v26.11.7, owner) The summary at the top of every run log and in the report zip's system-info.txt: one
# "KLBF summary | key: value" line per thing, paths hidden (Hide-KlbfPaths). $Sent: what play.ps1 sets
# (KLBF_UPSCALER, KLBF_FG, ...), shown as sent.
function Get-KlbfSummary($Choice, $Sys, [bool]$Bench = $false, $Sent = $null) {
    $ch = if ($Choice) { $Choice } else { Get-KlbfDefaults }
    $scr = @($Sys.screens); $m = if ($scr.Count) { $scr[(Get-KlbfDisplayIndex $ch $scr)] } else { $null }
    $on = @(if ($ch.advanced) { 'memory hooks and texture trim' }
        foreach ($k in $script:KlbfExperimental.Keys) { if ($ch.$k) { $script:KlbfExperimental[$k].switch } })
    $up = switch ($ch.upscaler) { 'title' { 'built-in' } 'fsr' { "AMD FSR $($ch.fsrVersion)" } 'xess' { 'Intel XeSS' } 'dlss' { 'NVIDIA DLSS' } default { [string]$ch.upscaler } }
    $rows = [ordered]@{
        'KLBF Lab' = $(if ($Sys.version) { $Sys.version } else { 'unknown' })
        'graphics cards' = $((@($Sys.cards) | ForEach-Object { "$($_.name) ($($_.vramGB) GB, driver $(if ($_.driver) { $_.driver } else { 'unknown' }))" }) -join '; ')
        'card chosen' = $(if ($ch.adapter) { $ch.adapter } else { 'the main display''s' })
        'CPU' = $Sys.cpu
        'RAM' = "$($Sys.ramGB) GB"
        'Windows' = $Sys.windows
        'display' = $(if ($m) { "$(if ($m.primary) { 'main' } else { 'other' }) $(if ($m.mode) { $m.mode } else { $m.bounds }) $(if ($m.hz) { "$($m.hz) Hz" } else { '' }), $(if ($ch.borderless) { 'borderless fullscreen' } else { 'window' })" } else { 'unknown' })
        'profile' = $ch.profile
        'output' = $(if ($ch.profile -eq 'S') { "the title's" } else { $ch.output })
        'upscaler' = $up
        'preset' = $(if ($ch.upscaler -eq 'title' -or $ch.profile -eq 'S') { 'none' } else { Get-KlbfPresetName $ch.upscaler $ch.preset })
        'model' = $(if ($ch.upscaler -eq 'dlss') { "DLSS $($ch.dlssModel)" } else { 'none' })
        'frame generation' = $(if ($ch.frameGen) { $script:KlbfFgTypes[$ch.fgType] } else { 'off' })
        'fps cap' = $(if ($ch.fpsCap) { "$($ch.fpsCap) fps" } else { 'off' })
        'boxes on' = $(if ($on) { $on -join ', ' } else { 'none' })
        'start' = $(if ($ch.start) { $ch.start } else { 'menu' })
        'launch options' = $(if ($ch.launchOptions) { $ch.launchOptions } else { 'none' })
        'memory' = $script:KlbfMemoryLevels[[string]$(if ($ch.memory) { $ch.memory } else { 'normal' })]
        'bench' = $(if ($Bench) { 'yes' } else { 'no' })
    }
    if (-not $Choice) { $rows['settings'] = 'given as switches (see sent)' }
    if ($Sent) { $rows['sent'] = (@($Sent.Keys | Where-Object { $_ -like 'KLBF_*' } | Sort-Object | ForEach-Object { "$_=$($Sent[$_])" }) -join ' ') }
    (@($rows.Keys | ForEach-Object { "KLBF summary | ${_}: $($rows[$_])" }) -join "`r`n") | Hide-KlbfPaths -Game $ch.game
}

# Runs $Exe with $ArgList, every line it writes (output and errors) shown as before and written to a new
# run-<date>.log in $Dir as it comes (a crash keeps what was said). Its exit code.
function Invoke-KlbfLogged([string]$Exe, [string[]]$ArgList, [string]$Dir, [string]$Note = '', [string]$Summary = '', [ref]$LogPath) {
    New-Item -ItemType Directory -Force -Path $Dir | Out-Null
    $log = Join-Path $Dir ('run-{0:yyyy-MM-dd_HH-mm-ss}.log' -f (Get-Date))
    Remove-KlbfOldLogs $Dir 19
    $w = New-Object System.IO.StreamWriter($log, $false, (New-Object System.Text.UTF8Encoding($false)))
    if ($null -ne $LogPath) { $LogPath.Value = $log }
    $w.AutoFlush = $true
    # PowerShell 5.1 turns each error line of a program into an error record: with 'Stop' the first one
    # would end the script.
    $eap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        # (v26.11.7) The summary first (Get-KlbfSummary), then the run
        if ($Summary) { $w.WriteLine($Summary); $w.WriteLine('') }
        $w.WriteLine("KLBF Lab run, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'): $(Split-Path -Leaf $Exe) $($ArgList[0])")
        if ($Note) { $w.WriteLine($Note) }
        & $Exe @ArgList 2>&1 | ForEach-Object { $l = "$_"; $w.WriteLine($l); $l } | Out-Host
        $code = $LASTEXITCODE
        $w.WriteLine("exit code $code")
    } finally { $ErrorActionPreference = $eap; $w.Dispose() }
    $code
}

# (27/11) The game window may take the foreground (and the keyboard) from this launcher: started hidden
# through the shortcut, Windows' foreground lock otherwise kept it until a click in the game.
function Grant-KlbfForeground {
    try {
        Add-KlbfType KlbfForeground '[DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int process);'
        [KlbfForeground]::AllowSetForegroundWindow(-1)
    } catch { $false }
}

# The newest log to attach: a run log or crashes.log of the logs folder, else an older crash log beside the
# data; ''.
function Get-KlbfLatestLog([string]$Data, [string]$LogDir = '') {
    if (-not $LogDir) { $LogDir = Get-KlbfLogDir }
    if (-not $Data) { $Data = Join-Path (Get-KlbfHome) 'data' }
    $l = @(Get-ChildItem -Path (Join-Path $LogDir '*.log') -File -ErrorAction SilentlyContinue) + @(Get-ChildItem -Path (Join-Path $Data '*\crashes.log') -ErrorAction SilentlyContinue) |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($l) { $l.FullName } else { '' }
}

# The block "Report a bug" copies: build, settings, this PC, Windows, the log to attach. Nothing goes in a URL.
function Get-KlbfBugReport($Choice, $Hw, [string]$Victory, [string]$Log, [string]$Windows) {
    $k = Get-KlbfGpuKind $Hw.gpu
    $version = ''
    $build = if ($Victory -and (Test-Path -LiteralPath $Victory -PathType Leaf)) {
        $e = Get-Item -LiteralPath $Victory
        $version = Get-KlbfVersion $e.DirectoryName
        $label = if ($version) { $version } else { $e.Directory.Name }
        '{0} (victory.exe of {1:yyyy-MM-dd HH:mm})' -f $label, $e.LastWriteTime
    } else { 'unknown' }
    $git = Join-Path $PSScriptRoot '.git'
    $up = if ($Choice.profile -eq 'S') { "the title's FSR (Profile S)" } elseif ($Choice.upscaler -eq 'dlss') { 'NVIDIA DLSS ' + $script:KlbfPresets[$Choice.preset] } elseif ($Choice.upscaler -eq 'xess') { 'Intel XeSS ' + $script:KlbfPresets[$Choice.preset] } elseif ($Choice.upscaler -eq 'fsr') { "AMD FSR $($Choice.fsrVersion) " + $script:KlbfPresets[$Choice.preset] } else { "the title's own" }
    if (-not $version -and (Test-Path -LiteralPath $git)) { try { $build += ', commit ' + (git -C $PSScriptRoot rev-parse --short HEAD 2>$null) } catch {} }
    @(
        '### System (KLBF Lab Settings)'
        "- KLBF Lab: $build"
        "- Profile: $($Choice.profile)"
        "- Upscaler: $up"
        "- Output: $(if ($Choice.profile -eq 'S') { "the title's" } else { $Choice.output })"
        "- Frame generation: $(if ($Choice.frameGen -and ($Choice.profile -eq 'S' -or $Choice.upscaler -in 'fsr', 'dlss', 'xess')) { $script:KlbfFgTypes[$Choice.fgType] } else { 'off' })"
        "- Frame rate cap: $(if ($Choice.fpsCap) { "$($Choice.fpsCap) fps" } else { 'none' })"
        "- Memory hooks and texture trim: $(if ($Choice.advanced) { 'on' } else { 'off' })"
        "- Graphics card: $(if ($Choice.adapter) { $Choice.adapter } else { 'automatic' })"
        "- Graphics card: $($Hw.gpu)$(if ($k.gen) { " ($($k.gen))" }), $($Hw.vramGB) GB"
        "- Memory: $($Hw.ramGB) GB"
        "- Screen: $($Hw.screen)"
        "- Windows: $Windows"
        if ($Choice.game) {
            foreach ($name in 'appdata0.rpf', 'common.rpf') {
                $item = try { Get-Item -LiteralPath (Join-Path $Choice.game $name) -ErrorAction Stop } catch { $null }
                $size = if ($item -is [IO.FileInfo]) { "$($item.Length) bytes" } else { 'unavailable' }
                "- ${name}: $size"
            }
        }
        "- Log to attach: $(if ($Log) { $Log } else { 'none found yet' })"
        "- Logs folder: $(Get-KlbfLogDir) (the newest run-*.log, and crashes.log if there is one)"
    ) -join "`r`n" | Hide-KlbfPaths -Game $Choice.game
}

# (v26.11.7, owner) Every launch option, for the Experimental tab's list: launch-options.json beside the launcher
# (the release zip), else the repository's docs\klbf\launch-options.json. An array of { name, values, default,
# category, summary, expect, risk = safe | experimental | debug }; @() when missing or unreadable.
function Read-KlbfLaunchOptionList([string]$Path = '') {
    if (-not $Path) { $Path = @((Join-Path $PSScriptRoot 'launch-options.json'), (Join-Path $PSScriptRoot 'docs\klbf\launch-options.json')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1 }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return @() }
    try { @((Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json) | Where-Object { $_.name -match '^(KLBF|VICTORY)_[A-Z0-9_]+$' }) } catch { @() }
}

# The launch options' text with NAME=Value in it: the value replaced when NAME is there, else added at the end.
# (v10) Launch options without the risky ones of the list ($List: Read-KlbfLaunchOptionList's): a name marked
# "debug only" or "experimental" goes, a safe one or one the list does not know stays. @{ text; removed = names }.
function Remove-KlbfRiskyLaunchOptions([string]$Text, $List) {
    $risky = @($List | Where-Object { $_.risk -ne 'safe' } | ForEach-Object { [string]$_.name })
    $keep = @(); $removed = @()
    foreach ($p in @($Text -split '\s+' | Where-Object { $_ })) { if (($p -split '=', 2)[0] -in $risky) { $removed += ($p -split '=', 2)[0] } else { $keep += $p } }
    @{ text = $keep -join ' '; removed = $removed }
}

# (v10) The first start of a new version (launcher\version.txt says another, or nothing after an older launcher):
# the saved launch options lose the risky ones (Remove-KlbfRiskyLaunchOptions), said in launcher.log. A click in
# v26.11.7's list kept NAME=default for good, over everything, and some made the next versions close at start.
# The line written, or ''. A source checkout (no VERSION) is left alone.
function Update-KlbfLaunchOptionsForVersion([string]$Version, [string]$SettingsFile, $List = (Read-KlbfLaunchOptionList)) {
    if (-not $Version) { return '' }
    $mark = Join-Path (Split-Path -Parent $SettingsFile) 'version.txt'
    $was = if (Test-Path -LiteralPath $mark) { (Get-Content -LiteralPath $mark -TotalCount 1).Trim() } else { '' }
    if ($was -eq $Version) { return '' }
    $line = ''
    $choice = Read-KlbfSettings $SettingsFile
    if ($choice -and $choice.launchOptions) {
        $r = Remove-KlbfRiskyLaunchOptions $choice.launchOptions $List
        if ($r.removed) {
            $choice.launchOptions = $r.text; Save-KlbfSettings $choice $SettingsFile
            $line = "New version $Version$(if ($was) { " (was $was)" }): launch options taken out (diagnostic or experimental): $($r.removed -join ', ')"
            Add-KlbfLauncherLog $line
        }
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $mark) | Out-Null
    Set-Content -LiteralPath $mark -Value $Version -Encoding ascii
    $line
}

function Add-KlbfLaunchOption([string]$Text, [string]$Name, [string]$Value) {
    $pair = "$Name=$Value"
    $parts = @($Text -split '\s+' | Where-Object { $_ })
    $i = [array]::FindIndex([string[]]$parts, [Predicate[string]] { param($p) $p -like "$Name=*" })
    if ($i -ge 0) { $parts[$i] = $pair } else { $parts += $pair }
    $parts -join ' '
}

# (v26.11.7, owner) Report a bug's zip, to drag into the issue: KLBF-Lab-report-<yyyyMMdd-HHmm>.zip in $Out (KLBF
# Lab's home): system-info.txt ($Text), the 2 newest run logs, crashes.log, the newest bench JSON, every text
# with Hide-KlbfPaths; the newest crash dump only while the zip stays under 20 MB (GitHub takes 25 MB a file).
# @{ zip; dump = 'added' | 'too big' | 'none' }.
function New-KlbfReportZip([string]$Text, [string]$Game, [string]$Victory, [string]$LogDir = (Get-KlbfLogDir), [string]$Data = (Join-Path (Get-KlbfHome) 'data'), [string]$Out = (Get-KlbfHome), [long]$MaxBytes = 20MB) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    New-Item -ItemType Directory -Force -Path $Out | Out-Null
    $zip = Join-Path $Out ('KLBF-Lab-report-{0:yyyyMMdd-HHmm}.zip' -f (Get-Date))
    $newest = { param($dir, $filter, $n = 1) @(Get-ChildItem -Path (Join-Path $dir $filter) -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First $n) }
    $texts = [ordered]@{ 'system-info.txt' = $Text }
    foreach ($f in (& $newest $LogDir 'run-*.log' 2)) { $texts[$f.Name] = [IO.File]::ReadAllText($f.FullName) }
    $crash = @(& $newest $LogDir 'crashes.log') + @(& $newest $Data '*\crashes.log') | Select-Object -First 1
    if ($crash) { $texts['crashes.log'] = [IO.File]::ReadAllText($crash.FullName) }
    if ($Victory) { foreach ($f in (& $newest (Join-Path (Split-Path -Parent $Victory) 'bench-results') 'KLBF-Bench-*.json')) { $texts[$f.Name] = [IO.File]::ReadAllText($f.FullName) } }
    $write = { param($path, $dump)
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        $z = [IO.Compression.ZipFile]::Open($path, 'Create')
        try {
            foreach ($k in $texts.Keys) {
                $w = New-Object IO.StreamWriter(($z.CreateEntry($k, [IO.Compression.CompressionLevel]::Optimal)).Open(), (New-Object Text.UTF8Encoding($false)))
                try { $w.Write(($texts[$k] | Hide-KlbfPaths -Game $Game)) } finally { $w.Dispose() }
            }
            if ($dump) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $dump.FullName, $dump.Name, [IO.Compression.CompressionLevel]::Optimal) }
        } finally { $z.Dispose() }
    }
    & $write $zip $null
    # The crash dump: the logs folder, the data folder, Windows' CrashDumps (victory*.dmp)
    $dmp = @(@(& $newest $LogDir '*.dmp') + @(Get-ChildItem -Path $Data -Filter '*.dmp' -File -Recurse -Depth 3 -ErrorAction SilentlyContinue) +
        @(if ($env:LOCALAPPDATA) { & $newest (Join-Path $env:LOCALAPPDATA 'CrashDumps') 'victory*.dmp' }) | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
    $dump = 'none'
    if ($dmp) {
        $try = "$zip.part"
        & $write $try $dmp[0]
        if ((Get-Item -LiteralPath $try).Length -lt $MaxBytes) { Move-Item -LiteralPath $try -Destination $zip -Force; $dump = 'added' }
        else { Remove-Item -LiteralPath $try -Force; $dump = 'too big' }
    }
    @{ zip = $zip; dump = $dump }
}

# (27/11, privacy) A text with no path of this PC: the game folder as <game folder>, the user's profile as
# %USERPROFILE%, the computer's and the user's names out.
function Hide-KlbfPaths([Parameter(ValueFromPipeline)][string]$Text, [string]$Game) {
    # Rust debug strings and benchmark JSON escape each backslash. Match their spelling too.
    foreach ($entry in @(@($Game, '<game folder>'), @($env:USERPROFILE, '%USERPROFILE%'))) {
        if (-not $entry[0]) { continue }
        $path = $entry[0].TrimEnd('\')
        if (-not $path) { continue }
        $pattern = [regex]::Escape($path.Replace('\', '\\')) + '|' + [regex]::Escape($path)
        $Text = [regex]::Replace($Text, $pattern, $entry[1], 'IgnoreCase, CultureInvariant')
    }
    foreach ($n in $env:COMPUTERNAME, $env:USERNAME) { if ($n -and $n.Length -gt 2) { $Text = [regex]::Replace($Text, '\b' + [regex]::Escape($n) + '\b', '<hidden>') } }
    $Text
}

# What the bench window says (KLBF Lab Bench BM-v1, docs/klbf/BENCH-BM-V1.md). No save is shipped: the
# player makes his own, at the point below.
function Get-KlbfBenchGuide {
    @(
        'KLBF Lab Bench BM-v1: 5 minutes wherever you like, measured by the build itself.'
        ''
        'Once, before the first bench:'
        '1. Play about 10 minutes with this build, so its shaders and effects are prepared (the bench does not start before).'
        '2. Pick below the save the bench loads (any save, any place). Optional: say where you are, it goes on the card.'
        ''
        'Each bench:'
        '3. Close other heavy programs. Press Start bench, then touch nothing: after 5 seconds in the world the controller and keyboard are ignored until 5:00.'
        '   F10 stops the run early (the card then says PARTIAL).'
        '4. The result card covers the screen at the end; a button closes it and the game.'
        ''
        'Results: the bench-results folder beside victory.exe (card PNG, JSON, text).'
        "Post them: $script:KlbfRepo/issues/new?template=bench-bm-v1.yml"
        'All your saves are backed up before the run (Saves tab).'
    ) -join "`r`n"
}

# The newest bench result beside victory.exe (bench-results\*.png and its .json): @{ png; json } or $null.
function Get-KlbfLastBench([string]$Victory) {
    if (-not $Victory) { return $null }
    $dir = Join-Path (Split-Path -Parent $Victory) 'bench-results'
    $png = Get-ChildItem -LiteralPath $dir -Filter 'KLBF-Bench-*.png' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $png) { return $null }
    $json = [IO.Path]::ChangeExtension($png.FullName, '.json')
    @{ png = $png.FullName; json = $(if (Test-Path -LiteralPath $json) { $json } else { '' }) }
}

# (27/11) A short text to paste anywhere about a bench result (its JSON): figures, settings, card generation
# and memory, the verdict, the build's commit and the repository. Nothing that names the player or the PC:
# no player, paths, serial, share line, computer or user names.
function Get-KlbfBenchShareText($Result) {
    # (29/11, owner) The game's own share line (since v26.11.11: version, exact card and CPU, settings, base and shown
    # FPS, busiest CPU thread and GPU use). The short text below only for older results without it.
    if ($Result.share) { return [string]$Result.share }
    $fps = $Result.fps.avg; $set = $Result.settings
    $en = [Globalization.CultureInfo]::InvariantCulture
    $fg = [bool]$set.frame_generation
    $head = if ($fg) { [string]::Format($en, '{0:0} FPS (base {1:0})', $fps * 2, $fps) } else { [string]::Format($en, '{0:0.0} FPS', $fps) }
    $up = switch ($set.upscaler_kind) {
        'fsr' {
            $v = [string]$set.upscaler_version
            $name = if ($v -match '^(4|5)\.') { "AMD FSR $($Matches[1])" } elseif ($v -match '^(\d+)\.(\d+)') { "AMD FSR $($Matches[1]).$($Matches[2])" } else { 'AMD FSR' }
            ($name, $set.upscaler_preset | Where-Object { $_ }) -join ' '
        }
        'title' { 'Built-in (console) upscaler' }
        default { 'Native' }
    }
    $rows = { param($wh) if (-not $wh) { return '' }; $h = [int](($wh -split 'x')[1]); if ($h -eq 2160) { '4K' } else { "${h}p" } }
    $res = if ($set.render_size -and $set.render_size -ne $set.output_size) { "$(& $rows $set.render_size) -> $(& $rows $set.output_size)" } else { & $rows $set.output_size }
    $k = Get-KlbfGpuKind ([string]$Result.gpu)
    $card = if ($k.gen) { $k.gen } else { 'GPU' }
    @(
        "KLBF Lab Bench BM-v1$(if ($Result.where) { " ($($Result.where))" }): $head, 1% low $([string]::Format($en, '{0:0.0}', $Result.fps.low_1pct))"
        (@("Profile $($set.profile)", $up, $res, "frame generation $(if ($fg) { 'on' } else { 'off' })") | Where-Object { $_ }) -join ' - '
        "$card, $([math]::Round([double]$Result.gpu_vram_gb)) GB VRAM, $([math]::Round([double]$Result.ram_gb)) GB RAM"
        "$($Result.stamp) - KLBF Lab $($Result.sha)"
        $script:KlbfRepo
    ) -join "`r`n"
}

# (29/11, owner) A bench report holds nothing that names the player or the PC: Hide-KlbfPaths (the game folder,
# the profile, the computer's and the user's names, backslashes escaped or not), then the game folder's name, any
# other folder, a save's folder name ("ABCD0005~0123abcd..."; the short save ID stays) and IP addresses.
function Hide-KlbfBenchPrivate([Parameter(ValueFromPipeline)][string]$Text, [string]$Game) {
    $Text = $Text | Hide-KlbfPaths -Game $Game
    $names = @($(if ($Game) { Split-Path -Leaf $Game.TrimEnd('\', '/') }), $(if ($env:USERPROFILE) { Split-Path -Leaf $env:USERPROFILE.TrimEnd('\') }))
    foreach ($n in $names) { if ($n -and $n.Length -gt 2) { $Text = [regex]::Replace($Text, '(?<![\w])' + [regex]::Escape($n) + '(?![\w])', '<hidden>') } }
    # A folder: from a drive, %USERPROFILE%, <game folder> or \\server up to the end of its field
    $Text = [regex]::Replace($Text, '(?:(?:(?<![\w])[A-Za-z]:|%USERPROFILE%|<game folder>)(?:\\\\|[\\/])|(?<![\w\\])(?:\\\\){1,2}[\w.$-]+\\)[^\r\n"|,;]*?(?=\s+[A-Z][A-Z0-9_]*=|[\r\n"|,;]|$)', '<folder>')
    $Text = [regex]::Replace($Text, '(?<![\w])[A-Z]{2,}\d+~[0-9a-fA-F]{8,}', '<save>')
    $Text = [regex]::Replace($Text, '(?<![\w.])(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?![\w.])', '<ip>')
    [regex]::Replace($Text, '(?<![\w:])(?:[0-9a-fA-F]{1,4}:){4,7}[0-9a-fA-F]{1,4}(?![\w:])', '<ip>')
}

# (29/11, owner) "Copy report": the bench result for a GitHub issue, Markdown. The share line, the run log's summary
# (this PC, the settings and what was sent), the run log's last lines on where the time goes during the run (the
# submitting thread, waits for the card, refreshes, pipelines being made, memory), the result's JSON; all through
# Hide-KlbfBenchPrivate. The run log is the newest of $LogDir with the result's serial; none: $Sys (Get-KlbfSystemInfo's).
function Get-KlbfBenchReport([string]$Json, [string]$LogDir = (Get-KlbfLogDir), $Sys = $null, [string]$Game = '') {
    $r = $Json | ConvertFrom-Json
    $log = if ($r.serial) {
        Get-ChildItem -Path (Join-Path $LogDir 'run-*.log') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 6 |
            Where-Object { Select-String -LiteralPath $_.FullName -SimpleMatch -Pattern $r.serial -List -Quiet } | Select-Object -First 1
    }
    $summary = @(); $time = @()
    if ($log) {
        # One line each, its last during the measured run: the summary blocks the runtime writes every few seconds
        $kinds = 'host: preparing per frame', 'copystat:   thread \d+ submitted', 'host: [\d.]+ fps, ', 'copystat: frame account per frame', 'copystat:   waiting for the card per frame',
            'host: of the waiting for the card in settles', 'host: waited for flights, per frame', 'host: texture refreshes per frame', 'copystat: copies per frame', 'copystat: recording per frame',
            'pipeline::make: pipelines pending', 'copystat: memory: ', 'host: video memory as the system counts it', 'memtrend'
        $last = [ordered]@{}; foreach ($k in $kinds) { $last[$k] = $null }
        $any = 'victory_gpu::(?:' + ($kinds -join '|') + ')'
        $measuring = $false
        foreach ($line in [IO.File]::ReadLines($log.FullName)) {
            $l = $line -replace '\x1b\[[0-9;]*m', ''
            if ($l.StartsWith('KLBF summary | ')) { $summary += $l; continue }
            if (-not $measuring) { $measuring = $l -match 'KLBF Lab Bench \S+: measuring'; continue }
            if ($l -match 'KLBF Lab Bench: results saved') { break }
            if ($l -notmatch $any) { continue }
            foreach ($k in $kinds) { if ($l -match "victory_gpu::$k") { $last[$k] = ($l -replace '^\S+\s+(INFO|WARN)\s+victory_gpu::', '').Trim(); break } }
        }
        $time = @($last.Values | Where-Object { $_ } | ForEach-Object { if ($_.Length -gt 700) { $_.Substring(0, 700) + '...' } else { $_ } })
    }
    if (-not $summary) {
        if (-not $Sys) { $Sys = Get-KlbfSystemInfo }
        $summary = @("KLBF summary | KLBF Lab: $(if ($Sys.version) { $Sys.version } else { 'unknown' })"
            "KLBF summary | graphics cards: $((@($Sys.cards) | ForEach-Object { "$($_.name) ($($_.vramGB) GB, driver $(if ($_.driver) { $_.driver } else { 'unknown' }))" }) -join '; ')"
            "KLBF summary | CPU: $($Sys.cpu)", "KLBF summary | RAM: $($Sys.ramGB) GB", "KLBF summary | Windows: $($Sys.windows)", 'KLBF summary | (the run log of this result was not found: this PC now)')
    }
    # Folders sent (logs, screenshots, components) and the save's folder name say nothing about speed
    $summary = @($summary | ForEach-Object { if ($_ -match '^KLBF summary \| sent: (.*)$') { 'KLBF summary | sent: ' + ((@($Matches[1] -split '\s+(?=[A-Z][A-Z0-9_]*=)') | Where-Object { $_ -notmatch '^(KLBF_NEWEST_SAVE|[A-Z0-9_]+_(DIR|HOME))=' }) -join ' ') } else { $_ } })
    $fence = '```'
    @(
        "### KLBF Lab bench report ($($r.test_id), serial $($r.serial))"
        ''
        "Share line: $($r.share)"
        ''
        '#### This PC and the settings (run log summary, "sent" is what the launcher set)'
        "${fence}text"; $summary; $fence
        ''
        '#### Where the time goes (the run log''s last summary lines during the run)'
        "${fence}text"; $(if ($time) { $time } else { '(not in the run log)' }); $fence
        ''
        '#### Result JSON'
        "${fence}json"; $Json.Trim(); $fence
    ) -join "`r`n" | Hide-KlbfBenchPrivate -Game $Game
}

# The play.ps1 switches of a bench run: the player's settings, then -Bench (and -BenchPlayer).
function Get-KlbfBenchSwitches($Choice, [string]$Player) {
    $s = Get-KlbfSwitches $Choice
    $s.Bench = [switch]$true
    $s.BenchPlayer = if ($Player.Trim()) { $Player.Trim() } else { 'anonymous' }
    $s
}

# The data folder of a bench run (27/11): a copy of $Data in which the chosen save is the only save, so
# Continue can only load that one; the player's own saves are never opened by the run. Rebuilt each run.
function New-KlbfBenchData([string]$Data, $Save, [string]$Dest = (Join-Path (Split-Path -Parent (Get-KlbfLauncherDir)) 'bench-data')) {
    if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
    # The folder's CONTENTS into a new folder (Copy-Item of a folder into an existing one nests it)
    New-Item -ItemType Directory -Force -Path $Dest | Out-Null
    foreach ($i in (Get-ChildItem -LiteralPath $Data -Force)) { Copy-Item -LiteralPath $i.FullName -Destination (Join-Path $Dest $i.Name) -Recurse }
    $root = Get-KlbfSavesRoot $Dest
    if ($root -and (Test-Path -LiteralPath (Join-Path $root 'saves'))) { Remove-Item -LiteralPath (Join-Path $root 'saves') -Recurse -Force }
    foreach ($s in (Get-KlbfSaves $root)) {
        if ((Split-Path -Leaf $s.dir) -ne (Split-Path -Leaf $Save.dir)) { Remove-Item -LiteralPath $s.dir -Recurse -Force }
    }
    $Dest
}

# How the card names a save: "#2 <in-game name>" (the Saves tab's number), "Autosave <name>".
# (27/11, public rule) A save by its number only ("#2", "Autosave"): in-game names are the title's mission
# names, never on a card, a screenshot or a post. KLBF_BENCH_SAVE carries this.
function Get-KlbfSaveLabel($Save) {
    if ($Save.auto) { 'Autosave' } else { '#' + ($Save.slot -replace '^Slot ', '') }
}

# (v26.11.4) The bench card's "Save ID": the first 8 hex digits of the SHA-256 of the save's data file. Same ID,
# same starting point (players may share a save among themselves; we never ship one). Never a name or a path.
function Get-KlbfSaveId($Save) {
    $f = Join-Path ([string]$Save.version) '0'
    if (-not $Save.version -or -not (Test-Path -LiteralPath $f)) { return '' }
    (Get-FileHash -Algorithm SHA256 -LiteralPath $f).Hash.Substring(0, 8).ToLower()
}

# "Slot 2" / "Autosave", with the in-game name after it only when $Show (the Saves tab's Show names).
function Get-KlbfSaveName($Save, [bool]$Show = $false) {
    $n = if ($Save.auto) { 'Autosave' } else { $Save.slot }
    if ($Show -and $Save.title) { "$n ($($Save.title))" } else { $n }
}

# The bench window: the guide, the save to load (the most recent by default), a GitHub login box,
# Start bench / Cancel. @{ player; save } or $null.
function Show-KlbfBenchGuide($Saves, $Pick = $null) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'KLBF Lab Bench'; Set-KlbfTheme $f; $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.StartPosition = 'CenterParent'
    $f.ClientSize = New-Object System.Drawing.Size(520, 492)
    $t = New-Object System.Windows.Forms.Label; $t.Text = Get-KlbfBenchGuide; $t.SetBounds(16, 12, 488, 300)
    $sl = New-Object System.Windows.Forms.Label; $sl.Text = 'Save the bench loads:'; $sl.SetBounds(16, 358, 200, 20)
    $pick = New-Object System.Windows.Forms.ComboBox; $pick.DropDownStyle = 'DropDownList'; $pick.ForeColor = [System.Drawing.Color]::Black; $pick.SetBounds(216, 355, 288, 24)
    foreach ($s in $Saves) { [void]$pick.Items.Add("$(Get-KlbfSaveName $s) ($($s.date.ToString('yyyy-MM-dd HH:mm')))") }
    # (v26.11.7) The save of Start from, else the newest
    if ($Saves) { $pick.SelectedIndex = [math]::Max(0, [array]::IndexOf(@($Saves), $(if ($Pick) { $Pick } else { @($Saves) | Sort-Object date -Descending | Select-Object -First 1 }))) }
    # (v10) Already chosen in Start from: shown, not asked again
    if ($Pick -and $pick.SelectedIndex -ge 0) { $pick.Enabled = $false; $sl.Text = 'Save (from Start from):' }
    $l = New-Object System.Windows.Forms.Label; $l.Text = 'Your GitHub login (on the card; empty: anonymous):'; $l.SetBounds(16, 322, 300, 20)
    $box = New-Object System.Windows.Forms.TextBox; $box.SetBounds(316, 319, 188, 24)
    $box.BackColor = Get-KlbfColor $script:KlbfTheme.field; $box.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    # (v26.11.4) Players bench wherever they want: an optional note of where, on the card
    $wl = New-Object System.Windows.Forms.Label; $wl.Text = 'Where were you? (optional, e.g. city driving):'; $wl.SetBounds(16, 394, 300, 20)
    $where = New-Object System.Windows.Forms.TextBox; $where.MaxLength = 40; $where.SetBounds(316, 391, 188, 24)
    $where.BackColor = Get-KlbfColor $script:KlbfTheme.field; $where.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $go = New-Object System.Windows.Forms.Button; $go.Text = 'Start bench'; $go.DialogResult = 'OK'; $go.SetBounds(296, 440, 100, 34)
    $no = New-Object System.Windows.Forms.Button; $no.Text = 'Cancel'; $no.DialogResult = 'Cancel'; $no.SetBounds(404, 440, 100, 34)
    $go.Enabled = [bool]$Saves
    Set-KlbfButton $go $true; Set-KlbfButton $no
    $f.Controls.AddRange(@($t, $l, $box, $sl, $pick, $wl, $where, $go, $no)); $f.AcceptButton = $go; $f.CancelButton = $no
    if ($f.ShowDialog() -eq 'OK') { @{ player = $box.Text; save = @($Saves)[$pick.SelectedIndex]; where = $where.Text.Trim() } } else { $null }
}

# The setup window, not shown: @{ form; c (its controls) }. $Hardware: Get-KlbfHardware's; $Info: @{ victory;
# data; windows } (all injected by tests). $ShaderStatus: one line under the tabs.
function New-KlbfMenuForm($Choice, $Hardware, [string]$ShaderStatus = '', $Info = @{}) {
    $Screen = $Hardware.screen
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'KLBF Lab Settings'
    if ((Get-KlbfVersion) -match '-lowend-beta') { $f.Text += " $([char]0x2014) $(Get-KlbfVersionText (Get-KlbfVersion))" }
    Set-KlbfTheme $f
    $f.FormBorderStyle = 'FixedDialog'; $f.MaximizeBox = $false; $f.MinimizeBox = $false
    # (27/11) Centred on the chosen display (moved when Display changes), not on the main one
    $f.StartPosition = 'Manual'
    $f.ClientSize = New-Object System.Drawing.Size(520, 958)
    $soft = Get-KlbfColor $script:KlbfTheme.soft
    $back = Get-KlbfColor $script:KlbfTheme.back
    $c = @{ info = $Info; hw = $Hardware; openUrl = { param($u) Start-Process $u }
        showFile = { param($p) Start-Process explorer.exe -ArgumentList "/select,`"$p`"" }
        clipboard = { param($t) [System.Windows.Forms.Clipboard]::SetText($t) }; clipboardImage = { param($i) [System.Windows.Forms.Clipboard]::SetImage($i) } }
    $add = { param($parent, $ctl, $x, $y, $w, $h) $ctl.SetBounds($x, $y, $w, $h); $parent.Controls.Add($ctl); $ctl }
    $label = { param($parent, $text, $x, $y, $w, $h = 20) $l = New-Object System.Windows.Forms.Label; $l.Text = $text; & $add $parent $l $x $y $w $h }
    $radio = { param($parent, $text, $x, $y, $w) $r = New-Object System.Windows.Forms.RadioButton; $r.Text = $text; & $add $parent $r $x $y $w 22 }
    $group = { param($parent, $text, $y, $h) $g = New-Object System.Windows.Forms.GroupBox; $g.Text = $text; $g.ForeColor = $soft; & $add $parent $g 6 $y 480 $h }
    # Controls inside a group: white text (the group's caption is soft grey)
    $white = { param($ctl) $ctl.ForeColor = Get-KlbfColor $script:KlbfTheme.text; $ctl }
    $combo = { param($parent, $x, $y, $w)
        # Windows draws a drop-down list in its own light colours: black text on it
        $cb = New-Object System.Windows.Forms.ComboBox; $cb.DropDownStyle = 'DropDownList'; $cb.ForeColor = [System.Drawing.Color]::Black
        & $add $parent $cb $x $y $w 24 }
    $btn = { param($parent, $text, $x, $y, $w, $h = 28) $b = New-Object System.Windows.Forms.Button; $b.Text = $text; Set-KlbfButton $b; & $add $parent $b $x $y $w $h }

    # Header: our logo, the name, the question, the GitHub link
    $ico = Get-KlbfIconPath
    if ($ico) {
        $logo = New-Object System.Windows.Forms.PictureBox
        $logo.Image = Get-KlbfLogo $ico
        $logo.SizeMode = 'Zoom'
        [void](& $add $f $logo 16 12 48 48)
    }
    $c.version = Get-KlbfVersion
    $title = & $label $f 'KLBF Lab' 74 10 200 30
    $title.Font = New-KlbfFont 16 'Bold'
    $sub = & $label $f 'How do you want to play?' 76 40 220 20
    $sub.ForeColor = $soft
    $c.link = New-Object System.Windows.Forms.LinkLabel
    $c.link.Text = 'github.com/PastiiJay/klbf-lab'; $c.link.TextAlign = 'MiddleRight'
    $c.link.LinkColor = $soft; $c.link.ActiveLinkColor = Get-KlbfColor $script:KlbfTheme.text
    [void](& $add $f $c.link 280 40 224 20)
    $rule = New-Object System.Windows.Forms.Panel; $rule.BackColor = Get-KlbfColor $script:KlbfTheme.violet
    [void](& $add $f $rule 16 70 488 2)

    $tabs = New-Object System.Windows.Forms.TabControl
    [void](& $add $f $tabs 12 80 496 722)
    $c.tabs = $tabs
    $page = New-Object System.Windows.Forms.TabPage; $page.Text = 'Play'; $page.BackColor = $back; $page.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $savesPage = New-Object System.Windows.Forms.TabPage; $savesPage.Text = 'Saves'; $savesPage.BackColor = $back; $savesPage.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $quickPage = New-Object System.Windows.Forms.TabPage; $quickPage.Text = 'Options'; $quickPage.BackColor = $back; $quickPage.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $controlsPage = New-Object System.Windows.Forms.TabPage; $controlsPage.Text = 'Controls'; $controlsPage.BackColor = $back; $controlsPage.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $expPage = New-Object System.Windows.Forms.TabPage; $expPage.Text = 'Experimental'; $expPage.BackColor = $back; $expPage.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $bugPage = New-Object System.Windows.Forms.TabPage; $bugPage.Text = 'Report a bug'; $bugPage.BackColor = $back; $bugPage.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    # (29/11, owner's mock-up) Updates: before Report a bug
    $updatesPage = New-Object System.Windows.Forms.TabPage; $updatesPage.Text = 'Updates'; $updatesPage.BackColor = $back; $updatesPage.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $c.updatesPage = $updatesPage
    $tabs.TabPages.AddRange(@($page, $savesPage, $quickPage, $controlsPage, $expPage, $updatesPage, $bugPage))

    # (v26.11.7, owner's mock-up v2) One grid on every tab: groups 480 wide, 8 px apart; inside, a label column
    # (x 12, 96 wide) and a field column (x 112, 356 wide); rows every 28 px from y 20, controls 24 high.
    $LX = 12; $LW = 96; $FX = 112; $FW = 356
    $rowY = { param($i) 20 + 28 * $i }
    $rowLabel = { param($parent, $text, $x, $y, $w) & $white (& $label $parent $text $x ($y + 3) $w 20) }
    $c.tips = New-Object System.Windows.Forms.ToolTip

    # Game folder: where the player's copy is; checked, and the room the cache needs on its drive
    $g = & $group $page 'Game folder' 4 96
    # (27/11, privacy) The path is hidden until Show, every time the window opens (screenshots get posted)
    $c.game = New-Object System.Windows.Forms.TextBox; $c.game.ReadOnly = $true
    $c.game.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.game.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    [void](& $add $g $c.game $LX 20 272 24)
    $c.showPath = $false
    $c.show = & $btn $g 'Show' 292 20 80 24
    $c.browse = & $btn $g "Browse$([char]0x2026)" 380 20 88 24
    $c.gameDot = & $label $g ([string][char]0x25CF) $LX 52 18 18
    $c.gameText = & $white (& $label $g '' 30 52 438 18)
    $c.spaceDot = & $label $g ([string][char]0x25CF) $LX 70 18 18
    $c.space = Get-KlbfSpace $Info.cache
    $c.spaceText = & $white (& $label $g ('Needs about {0} GB (cache, logs, backups); {1} GB free on that drive' -f $c.space.needGB, $c.space.freeGB) 30 70 438 18)
    $c.spaceDot.ForeColor = Get-KlbfColor $(if ($c.space.ok) { 0x22C55E } else { 0xF59E0B })

    # (v26.11.7) Your PC follows the card and the screen picked below (Update-KlbfPcPanel): the verdicts.
    # (28/11, owner) Then the three presets (Get-KlbfConsolePreset), none picked for you, and a hint.
    $g = & $group $page 'Your PC' 108 146
    $c.pc = @{}; $c.pcDot = @{}
    $y = 20
    foreach ($v in (Get-KlbfVerdicts $Hardware)) {
        $c.pcDot[$v.what] = & $label $g ([string][char]0x25CF) $LX $y 18 18
        $c.pc[$v.what] = & $white (& $label $g '' 30 $y 438 18)
        $y += 18
    }
    # (v10, owner) Lightest to heaviest: Low spec, Low performance, Console S, Console X
    $c.presetLow = & $btn $g 'Low spec' $LX 94 111 24
    $c.presetPerf = & $btn $g 'Low performance' ($LX + 115) 94 111 24
    $c.presetS = & $btn $g 'Console S' ($LX + 230) 94 111 24
    $c.presetX = & $btn $g 'Console X' ($LX + 345) 94 111 24
    $c.tips.SetToolTip($c.presetPerf, 'More frames, plainer picture: Console S, and it lowers ' + (Get-KlbfLowPerfText -Long) + '. The other presets turn it off.')
    $c.tips.SetToolTip($c.presetX, 'Closest to the console''s own picture: Profile X, built-in upscaler, no frame generation.')
    $c.tips.SetToolTip($c.presetS, 'The default: Profile S, built-in upscaler, AMD FSR x2 frame generation, output fitted to your screen.')
    $c.tips.SetToolTip($c.presetLow, 'The lightest: Profile S, Memory Light, no frame generation, for small PCs.')
    $c.presetHint = & $white (& $label $g 'Small PC? Try Low spec.' $LX 122 372 18)
    # (v26.11.17) The advice of Get-KlbfPlayAdvice over the hint, and its button (Update-KlbfPcPanel)
    $c.adviceFix = & $btn $g 'Apply' 388 119 80 22
    $c.adviceFix.Visible = $false
    $c.lowPerf = [bool]$Choice.lowPerf

    # (v26.11.7, owner) The graphics card (KLBF_ADAPTER) and the display, each picked freely: the cards as they
    # are (name, memory), the one driving the main display picked first, then kept.
    $g = & $group $page 'Graphics card' 262 110
    [void](& $rowLabel $g 'Card:' $LX (& $rowY 0) $LW)
    $c.adapters = @($(if (@($Hardware.adapters).Count) { $Hardware.adapters } else { @{ name = $Hardware.gpu; vramGB = $Hardware.vramGB } }))
    $c.adapter = & $combo $g $FX (& $rowY 0) $FW
    $c.adapterKeys = @($c.adapters | ForEach-Object { $_.name })
    foreach ($a in $c.adapters) { [void]$c.adapter.Items.Add(('{0} ({1} GB)' -f $a.name, $a.vramGB)) }
    $c.adapter.Enabled = $c.adapters.Count -gt 1
    $c.tips.SetToolTip($c.adapter, 'Pick any card: the one your main display is plugged into is selected first.')
    [void](& $rowLabel $g 'Profile:' $LX (& $rowY 1) $LW)
    $c.profX = & $white (& $radio $g 'Profile X' $FX (& $rowY 1) 180)
    $c.profS = & $white (& $radio $g 'Profile S' ($FX + 188) (& $rowY 1) 168)
    # (Memory Light) The PC's memory: a lot of the engine's settings at once (Get-KlbfMemoryLevels, play.ps1 -Memory)
    [void](& $rowLabel $g 'Memory:' $LX (& $rowY 2) $LW)
    $c.memory = & $combo $g $FX (& $rowY 2) $FW
    foreach ($k in $script:KlbfMemoryLevels.Keys) { [void]$c.memory.Items.Add($script:KlbfMemoryLevels[$k]) }
    $c.memory.SelectedIndex = [Math]::Max(0, @($script:KlbfMemoryLevels.Keys).IndexOf([string]$Choice.memory))
    $c.tips.SetToolTip($c.memory, 'Normal: as before. Light (16 GB of RAM): idle copies, pools and staging memory go back to Windows sooner, same image. Very light: Light plus smaller descriptor and upload budgets, and world textures capped at 512 (256 for normal maps): softer textures. Very light needs a 32-40 GB page file on an SSD.')

    # The display, its mode, and the output sizes it takes (ultrawide ones on an ultrawide display)
    $g = & $group $page 'Display' 380 116
    [void](& $rowLabel $g 'Screen:' $LX (& $rowY 0) $LW)
    $c.screens = @(if ($null -ne $Info.screens) { $Info.screens } else { Get-KlbfScreens })
    $c.display = & $combo $g $FX (& $rowY 0) 220
    # (27/11) Window or borderless fullscreen on the chosen display (Alt+Enter switches in the game)
    $c.mode = & $combo $g ($FX + 228) (& $rowY 0) 128
    [void]$c.mode.Items.Add('Window'); [void]$c.mode.Items.Add('Borderless fullscreen')
    $c.mode.SelectedIndex = [int][bool]$Choice.borderless
    $c.tips.SetToolTip($c.mode, 'Borderless fullscreen covers the chosen display, the picture kept in shape. Alt+Enter switches in the game.')
    foreach ($n in (Get-KlbfDisplayNames $c.screens)) { [void]$c.display.Items.Add($n) }
    $c.primaryIndex = Get-KlbfDisplayIndex $null $c.screens
    if ($c.display.Items.Count) { $c.display.SelectedIndex = Get-KlbfDisplayIndex $Choice $c.screens }
    $c.tips.SetToolTip($c.display, 'The monitor the game window (and this window) opens on, centred.')
    [void](& $rowLabel $g 'Output:' $LX (& $rowY 1) $LW)
    $c.output = & $combo $g $FX (& $rowY 1) $FW
    $c.outputKeys = @()
    $c.outputNote = & $label $g '' $FX ((& $rowY 2) - 2) $FW 32
    $c.outputNote.ForeColor = $soft

    # (v26.11.7, owner's mock-up v2) Upscaler and frame generation side by side, each picked apart: Upscaler |
    # Frame generation, Model | FPS cap, Preset. Frame generation lists every kind the card runs (Off first);
    # a kind not made for the upscaler is marked experimental; Built-in and FSR 2: Off only.
    $g = & $group $page 'Upscaler and frame generation' 504 164
    $C2 = 246; $CW = 222
    $cap = { param($t, $x, $y) & $white (& $label $g $t $x $y $CW 18) }
    [void](& $cap 'Upscaler' $LX 20)
    $c.upscaler = & $combo $g $LX 38 $CW
    $c.upKeys = @()
    $c.tips.SetToolTip($c.upscaler, "Built-in: the game's own, every card, softer, no frame generation. AMD FSR 4 (RX 9000), 3.1 and 2 (every card), Intel XeSS (every card, downloaded once from Intel), NVIDIA DLSS (GeForce RTX, downloaded once from NVIDIA): sharper, presets.")
    [void](& $cap 'Frame generation' $C2 20)
    $c.fgType = & $combo $g $C2 38 $CW
    $c.fgKeys = @()
    $c.fgTip = 'AMD FSR x2 and Intel XeSS x2 run on every card with any upscaler but Built-in and AMD FSR 2. A kind not made for the chosen upscaler (or XeSS x3/x4 off Intel Arc) is experimental. NVIDIA DLSS x2 needs an RTX 40 or 50, x3 and more an RTX 50.'
    $c.upVersionLabel = & $cap 'Model' $LX 66
    $c.upVersion = & $combo $g $LX 84 $CW
    $c.upVersionKeys = @()
    $c.presetLabel = & $cap 'Preset' $LX 112
    $c.preset = & $combo $g $LX 130 $CW
    $c.presetKeys = @()
    [void](& $cap 'FPS cap' $C2 66)
    $c.fpsCap = & $combo $g $C2 84 $CW
    $c.fpsKeys = @()
    $c.tips.SetToolTip($c.fpsCap, 'Frame rate cap (frames shown, never above the screen): steadier frame pacing.')
    # (v26.11.11) The card maker's low latency, named after it (Get-KlbfLowLatency, Update-KlbfForm)
    $c.lowLat = New-Object System.Windows.Forms.CheckBox
    [void](& $white (& $add $g $c.lowLat $C2 110 $CW 20))
    $c.lowLatKey = ''
    $n = & $label $g '(experimental): offered because it may work on this card, not guaranteed.' $C2 132 $CW 30
    $n.ForeColor = $soft
    $c.upscalerGroup = $g; $c.optionsGroup = $g

    # (low-end beta) Experimental tab: untested switches, each off by default, one per run for A/B
    # (v26.11.7) Memory: the hooks (left the Play tab, same setting kept). Every box reaches a variable the
    # engine reads (tests\launcher-settings.ps1): Keep textures ready and Fewer green vehicles were taken out.
    $g = & $group $expPage 'Memory' 4 54
    $c.adv = New-Object System.Windows.Forms.CheckBox
    $c.adv.Text = 'Memory hooks and texture trim (faster, uses less RAM)'
    [void](& $white (& $add $g $c.adv $LX (& $rowY 0) 456 24))
    $g = & $group $expPage 'Experimental (untested, all off by default)' 66 210
    $c.exp = @{}
    $y = 20
    foreach ($k in $script:KlbfExperimental.Keys) {
        $e = $script:KlbfExperimental[$k]
        $x = if ($k -eq 'heapSkipVerify') { 32 } else { $LX }
        $c.exp[$k] = New-Object System.Windows.Forms.CheckBox; $c.exp[$k].Text = $e.text
        [void](& $white (& $add $g $c.exp[$k] $x $y (468 - $x) 24))
        $c.tips.SetToolTip($c.exp[$k], $e.tip)
        $y += 26
    }
    $note = & $label $expPage 'Turn on one at a time and compare with all off: same save, same route, same length.' 6 284 480 18
    $note.ForeColor = $soft
    # (28/11) Launch options, as on Steam: environment values for the game, over the boxes above
    [void](& $rowLabel $expPage 'Launch options:' 6 312 100)
    $c.launchOptions = & $add $expPage (New-Object System.Windows.Forms.TextBox) ($FX + 6) 312 $FW 24
    $c.launchOptions.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.launchOptions.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    $c.tips.SetToolTip($c.launchOptions, 'NAME=value, separated by spaces (KLBF_ or VICTORY_ names). Applied when the game starts, over the boxes above. Example: KLBF_RAW_VIEW_FIX=0 VICTORY_VIEW_BYTES=1')
    $c.launchNote = & $label $expPage '' ($FX + 6) 342 $FW 48
    $c.launchNote.ForeColor = Get-KlbfColor 0xF59E0B
    # (v26.11.7, owner) All launch options, by category (launch-options.json): a click on one puts NAME=default
    # in Launch options; what it does, its values, its default and what to expect under the list
    [void](& $rowLabel $expPage 'All launch options (click one to add it):' 6 392 480)
    $c.optList = New-Object System.Windows.Forms.TreeView
    $c.optList.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.optList.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    [void](& $add $expPage $c.optList 6 418 480 176)
    $c.optInfo = & $label $expPage '' 6 598 480 64
    $c.optInfo.ForeColor = $soft
    $c.options = @(Read-KlbfLaunchOptionList $Info.launchOptionsJson)
    foreach ($cat in @($c.options | ForEach-Object { [string]$_.category } | Select-Object -Unique)) {
        $node = $c.optList.Nodes.Add($(if ($cat) { $cat } else { 'Other' }))
        foreach ($o in @($c.options | Where-Object { [string]$_.category -eq $cat })) {
            $n = $node.Nodes.Add(('{0}  [{1}]  {2}' -f $o.name, $(if ($o.risk) { $o.risk } else { 'experimental' }), $o.summary))
            $n.Tag = $o; $n.ToolTipText = [string]$o.expect
        }
    }
    $c.optList.ShowNodeToolTips = $true
    if (-not $c.options.Count) { [void]$c.optList.Nodes.Add('No list of launch options beside the launcher (launch-options.json).') }

    # (v26.11.7, owner's mock-up v2) Report a bug tab: every troubleshooting tool, six frames of one text line
    # and their buttons (Report a bug and Clear shader cache left the bottom of the window)
    $frames = @(); $y = 4
    foreach ($t in 'Report a bug', 'Logs', 'Shader cache', 'Saves and settings', 'Check the files', 'Help') { $frames += & $group $bugPage $t $y 96; $y += 104 }
    $txt = { param($g, $t) $l = & $label $g $t $LX 20 456 32; $l.ForeColor = $soft }
    $bY = 58
    & $txt $frames[0] 'Makes one small zip (logs, settings, system info; paths hidden), compressed to the maximum, and opens a new GitHub issue: attach the zip to it.'
    $c.bug = & $btn $frames[0] 'Report a bug' $LX $bY 148
    $c.showZip = & $btn $frames[0] 'Show the zip' ($LX + 156) $bY 148
    $c.showZip.Enabled = $false
    $c.bugNote = & $label $frames[0] 'No report yet.' ($LX + 312) ($bY - 2) 144 32
    $c.bugNote.ForeColor = $soft; $c.bugNote.Font = New-KlbfFont 8
    & $txt $frames[1] 'The game writes one log per start; the last 20 are kept.'
    $c.openLogs = & $btn $frames[1] 'Open logs folder' $LX $bY 148
    $c.copyLog = & $btn $frames[1] 'Copy last log' ($LX + 156) $bY 148
    $c.copyInfo = & $btn $frames[1] 'Copy system info' ($LX + 312) $bY 144
    & $txt $frames[2] 'Shaders are prepared once per build. Clearing them makes the next start prepare them again (a few minutes).'
    # (27/11) Clear shader cache, with its size (no path)
    $c.clearCache = & $btn $frames[2] 'Clear shader cache' $LX $bY 226
    $c.cacheJob = Start-KlbfCacheSize $c $Info.cache
    $c.cacheNote = & $white (& $label $frames[2] $ShaderStatus ($LX + 238) ($bY + 4) 218 20)
    $c.cacheNote.ForeColor = $soft
    & $txt $frames[3] 'All saves are backed up before every launch and every bench. Reset settings is on the Options tab (your saves and profiles are kept).'
    $c.openBackups = & $btn $frames[3] 'Open save backups' $LX $bY 148
    & $txt $frames[4] "Compares this version's files with the release checksums: finds a broken or blocked download."
    $c.checkFiles = & $btn $frames[4] 'Check files' $LX $bY 148
    $c.checkNote = & $white (& $label $frames[4] 'Not checked yet.' ($LX + 156) ($bY + 4) 300 20)
    $c.checkNote.ForeColor = $soft
    & $txt $frames[5] 'Known issues and their fixes are listed on GitHub: worth a look before reporting.'
    $c.knownIssues = & $btn $frames[5] 'Known issues' $LX $bY 148
    $c.openGithub = & $btn $frames[5] 'Open GitHub' ($LX + 156) $bY 148

    # Saves tab
    $c.savesRoot = Get-KlbfSavesRoot $Info.data
    $c.savesList = New-Object System.Windows.Forms.ListView
    $c.savesList.View = 'Details'; $c.savesList.FullRowSelect = $true; $c.savesList.HeaderStyle = 'Nonclickable'
    $c.savesList.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.savesList.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    # (27/11) In-game names (the title's mission names) hidden until Show names, every time the window opens
    foreach ($h in @(@('Slot', 80), @('Name in the game', 150), @('Date', 115), @('Size', 70))) { [void]$c.savesList.Columns.Add($h[0], $h[1]) }
    $c.showNames = $false
    [void](& $add $savesPage $c.savesList 6 8 420 250)
    # (28/11) Beside the clicked slot: move it up or down the game's list (Move-KlbfSave); not the autosave
    $c.moveUp = & $btn $savesPage ([string][char]0x25B2) 430 8 26 22
    $c.moveDown = & $btn $savesPage ([string][char]0x25BC) 460 8 26 22
    $c.moveUp.Visible = $c.moveDown.Visible = $false
    $note = & $label $savesPage ("Numbered as the game's Load menu lists them: the autosave first, then the newest first. " +
        'All saves are backed up before every launch and every bench (the last 10 are kept).') 6 264 480 54
    $note.ForeColor = $soft
    $c.backup = & $btn $savesPage 'Back up all' 6 322 150
    $c.restore = & $btn $savesPage "Restore a backup$([char]0x2026)" 166 322 170
    $c.showNamesBtn = & $btn $savesPage "Show names" 346 322 140
    $g = & $group $savesPage 'Copy a save over another (all saves are backed up first)' 362 64
    $c.copyFrom = & $combo $g 12 26 170
    [void](& $white (& $label $g 'over' 190 30 36))
    $c.copyTo = & $combo $g 230 26 140
    $c.copy = & $btn $g 'Copy' 380 24 88
    $c.savesNote = & $white (& $label $savesPage '' 6 436 480 60)
    # (v26.11.7, owner) Saves of other launchers: looked for on the first start (Show-KlbfMenu), again here; nothing
    # found: a folder picked by hand
    $c.lookSaves = & $btn $savesPage 'Look for saves again' 6 500 200

    # Options tab: the card image, short share text, and original JSON for the results board
    # (27/11) Heights from the content, top to bottom (nothing overlaps whatever the number of shortcut lines)
    # (29/11, owner) Copy report: the result, the settings sent, where the time went and this PC, for GitHub;
    # the note under the buttons
    $g = & $group $quickPage 'Last benchmark' 4 246
    $c.benchPic = New-Object System.Windows.Forms.PictureBox; $c.benchPic.SizeMode = 'Zoom'
    [void](& $add $g $c.benchPic 12 22 456 140)
    $c.benchInfo = & $white (& $label $g '' 12 166 456 20)
    $c.copyImage = & $btn $g 'Copy image' 12 188 92
    $c.copyText = & $btn $g 'Copy summary' 108 188 102
    $c.copyJson = & $btn $g 'Copy JSON' 214 188 86
    $c.copyReport = & $btn $g 'Copy report' 304 188 100
    $c.tips.SetToolTip($c.copyJson, 'Copy the full result for the benchmark issue form.')
    $c.tips.SetToolTip($c.copyReport, 'Copy the bench report for GitHub: the result, the settings sent, where the time went and this PC (no names, no folders).')
    $c.quickNote = & $white (& $label $g '' 12 220 456 20)
    # (27/11) Shortcuts: every key, and the in-game actions here (the game is not running: Restart is Play
    # with the settings this window opened with; Settings is this window)
    $lines = @(Get-KlbfShortcuts)
    $g = & $group $quickPage 'Help: keys and options' 256 (20 + 18 * $lines.Count + 4 + 28 + 10)
    $y = 20
    foreach ($line in $lines) { [void](& $white (& $label $g $line 12 $y 460 18)); $y += 18 }
    $c.quickRestart = & $btn $g 'Restart (F11)' 12 ($y + 4) 130
    $c.quickSettings = & $btn $g 'Settings (F10)' 147 ($y + 4) 130
    $c.shortcut = & $btn $g 'Create desktop shortcut' 282 ($y + 4) 186
    $c.tips.SetToolTip($c.quickRestart, 'Play with the settings this window opened with.')
    $g = & $group $quickPage 'Screenshots (F8)' (256 + $g.Height + 6) 84
    $c.shots = New-Object System.Windows.Forms.TextBox; $c.shots.ReadOnly = $true
    $c.shots.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.shots.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    [void](& $white (& $label $g 'Folder:' 12 25 50))
    [void](& $add $g $c.shots 64 22 214 24)
    $c.showShots = $false
    $c.shotsShow = & $btn $g 'Show' 284 20 72
    $c.shotsChange = & $btn $g "Change$([char]0x2026)" 362 20 106
    $c.shotsOpen = & $btn $g 'Open folder' 12 50 150
    $c.shotsNote = & $white (& $label $g '' 172 54 300)
    # (v26.11.7, mock-up v2) Saved profiles: here from the Play tab. Save overwrites the selected profile, Save
    # as... makes a new one; the loaded one shows "name *" once the settings differ from it.
    $g = & $group $quickPage 'Saved profiles' ($g.Top + $g.Height + 8) 54
    $c.saved = & $combo $g 12 20 164
    foreach ($n in (Get-KlbfPresetNames)) { [void]$c.saved.Items.Add($n) }
    if ($c.saved.Items.Count) { $c.saved.SelectedIndex = 0 }
    $c.load = & $btn $g 'Load' 184 20 64 24
    $c.save = & $btn $g 'Save' 254 20 64 24
    $c.saveAs = & $btn $g "Save as$([char]0x2026)" 324 20 70 24
    $c.delete = & $btn $g 'Delete' 400 20 68 24
    $c.save.Enabled = $null -ne $c.saved.SelectedItem
    # (v10) The repairs: Force close the game (still running, or "game is running" when it is not) and Reset
    # settings (Reset-KlbfLauncher); (29/11) the shader cache's size and Remove old shader caches. The update
    # settings moved to the Updates tab (29/11, owner). The page scrolls: it is taller than the tab.
    $quickPage.AutoScroll = $true
    $g = & $group $quickPage 'Repair' ($g.Top + $g.Height + 8) 102
    $c.forceClose = & $btn $g 'Force close the game' 12 20 186 24
    $c.tips.SetToolTip($c.forceClose, 'Ends the game of this folder and everything it started, when it is stuck or no longer shows.')
    $c.resetSettings = & $btn $g 'Reset settings' 206 20 150 24
    $c.tips.SetToolTip($c.resetSettings, 'Back to a clean install: settings, launch options and shader cache. Saves, backups, logs and profiles are kept.')
    $c.cacheSize = & $white (& $label $g "Shader cache: $($c.cacheGB) GB" 12 54 236 18)
    $c.removeOld = & $btn $g 'Remove old shader caches' 254 50 214 24
    $c.tips.SetToolTip($c.removeOld, 'Removes the shaders translated for older versions. The current ones and your saves are kept.')
    $c.repairNote = & $white (& $label $g '' 12 78 456 18)
    # (29/11, owner's validated mock-up) Updates tab: Automatic updates (on by default; off, nothing asked at start,
    # Check now asks), Which versions to offer (Stable only by default), Version history: every published version
    # from v26.11.11 (Update-KlbfHistory, a page of GitHub's list at a time), any installed like an update, and Back
    # to stable on a pre-release.
    $fHist = ${function:Update-KlbfHistory}; $fHistPick = ${function:Get-KlbfHistoryPick}
    $g = & $group $updatesPage 'Automatic updates' 4 80
    $c.checkUpdates = New-Object System.Windows.Forms.CheckBox; $c.checkUpdates.Text = 'Check for updates automatically at start'
    [void](& $white (& $add $g $c.checkUpdates $LX 20 456 24))
    $c.tips.SetToolTip($c.checkUpdates, 'Off: the launcher never asks GitHub for a newer version at start; Check now still does.')
    [void](& $rowLabel $g 'Status:' $LX 48 50)
    $c.checkNote = & $white (& $label $g '' 64 51 292 18)
    $c.checkNow = & $btn $g 'Check now' 362 48 106 24
    $g = & $group $updatesPage 'Which versions to offer' 92 76
    $c.stableOnly = New-Object System.Windows.Forms.RadioButton; $c.stableOnly.Text = 'Stable only (recommended, tested)'
    [void](& $white (& $add $g $c.stableOnly $LX 20 456 24))
    $c.preReleases = New-Object System.Windows.Forms.RadioButton; $c.preReleases.Text = 'Stable and pre-releases (untested builds, may crash)'
    [void](& $white (& $add $g $c.preReleases $LX 46 456 24))
    $c.tips.SetToolTip($c.preReleases, 'The newest build is offered, pre-release or not; Back to stable returns to the latest stable.')
    $g = & $group $updatesPage 'Version history' 176 500
    $c.histPre = New-Object System.Windows.Forms.CheckBox; $c.histPre.Text = 'Show pre-releases'
    [void](& $white (& $add $g $c.histPre $LX 20 200 24))
    $older = & $label $g 'Older than v26.11.11 are not offered' 228 24 240 18; $older.ForeColor = $soft; $older.TextAlign = 'TopRight'
    $c.history = New-Object System.Windows.Forms.ListView
    $c.history.View = 'Details'; $c.history.FullRowSelect = $true; $c.history.MultiSelect = $false; $c.history.HideSelection = $false; $c.history.HeaderStyle = 'Nonclickable'
    $c.history.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.history.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    foreach ($col in @(@('Version', 120), @('Type', 100), @('Date', 100), @('Notes', 130))) { [void]$c.history.Columns.Add($col[0], $col[1]) }
    [void](& $add $g $c.history $LX 48 456 300)
    $c.tips.SetToolTip($c.history, 'Newest first. "notes" opens the release page on GitHub.')
    $c.selected = & $white (& $label $g 'Selected: none' $LX 360 160 18)
    $c.loadMore = & $btn $g 'Load older versions' 176 356 144 24; $c.loadMore.Visible = $false
    $c.install = & $btn $g 'Install this version' 326 356 142 24; $c.install.Enabled = $false
    Set-KlbfButton $c.install $true
    $c.backNote = & $white (& $label $g 'You are on a pre-release. Go back to the latest stable in one click.' $LX 394 330 18); $c.backNote.Visible = $false
    $c.backToStable = & $btn $g 'Back to stable' 348 390 120 24; $c.backToStable.Visible = $false
    $c.tips.SetToolTip($c.backToStable, 'Installs the latest stable release in place of this pre-release, even when its number is lower.')
    $c.histNote = & $white (& $label $g 'The list is read from GitHub when this tab opens.' $LX 424 456 36)
    $keptNote = & $label $g 'Saves and settings are kept. Only the shaders that changed are prepared again.' $LX 466 456 18; $keptNote.ForeColor = $soft
    $c.releases = @(); $c.kept = @()
    $c.histPre.add_CheckedChanged({ & $fHist $c }.GetNewClosure())
    $c.history.add_SelectedIndexChanged({ $r = & $fHistPick $c; $c.selected.Text = "Selected: $(if ($r) { $r.tag } else { 'none' })"; $c.install.Enabled = [bool]($r -and $r.tag -ne $c.version -and -not $c.updating) }.GetNewClosure())
    $c.history.add_MouseClick({
        param($s, $e)
        $h = $c.history.HitTest($e.Location)
        if ($h.Item -and $h.Item.SubItems.IndexOf($h.SubItem) -eq 3 -and $h.Item.Tag.page) { & $c.openUrl $h.Item.Tag.page }
    }.GetNewClosure())
    Set-KlbfShotsPath $c $Choice.shotsDir
    $c.lastBench = Get-KlbfLastBench $Info.victory
    $c.copyJson.Enabled = [bool]$c.lastBench.json
    $c.copyReport.Enabled = $c.copyJson.Enabled
    if ($c.lastBench) {
        $c.benchPic.Image = [System.Drawing.Image]::FromStream((New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($c.lastBench.png))))
        $c.benchInfo.Text = 'The newest card from the bench-results folder.'
    } else {
        $c.benchInfo.Text = 'No benchmark yet: Run benchmark makes one.'
        $c.copyImage.Enabled = $false; $c.copyText.Enabled = $false
    }

    # (27/11) Controls tab: keyboard and mouse on or off, the mouse's settings, the keys (controls.json)
    $c.controlsPath = if ($Info.controls) { $Info.controls } else { Get-KlbfControlsPath }
    $ctl = Read-KlbfControls $c.controlsPath
    $g = & $group $controlsPage 'Keyboard and mouse' 4 112
    $c.kbmOn = New-Object System.Windows.Forms.CheckBox; $c.kbmOn.Text = 'Keyboard and mouse: on (works together with a controller)'
    [void](& $white (& $add $g $c.kbmOn 12 18 460 22))
    [void](& $white (& $label $g 'Mouse sensitivity:' 12 50 120))
    $c.kbmSens = New-Object System.Windows.Forms.NumericUpDown
    $c.kbmSens.DecimalPlaces = 1; $c.kbmSens.Increment = 0.1; $c.kbmSens.Minimum = 0.1; $c.kbmSens.Maximum = 20
    [void](& $add $g $c.kbmSens 134 47 70 24)
    $c.kbmInvert = New-Object System.Windows.Forms.CheckBox; $c.kbmInvert.Text = 'Invert mouse up and down'
    [void](& $white (& $add $g $c.kbmInvert 230 48 240 22))
    [void](& $white (& $label $g 'Click in the game to use the mouse as the camera; F9 lets it go (so does leaving the window).' 12 76 460 32))
    $c.kbmOn.Checked = $ctl.enabled; $c.kbmInvert.Checked = $ctl.invertY
    $c.kbmSens.Value = [decimal][math]::Max(0.1, [math]::Min(20, $ctl.sensitivity))
    $g = & $group $controlsPage 'Keys' 122 500
    $c.kbmKeys = New-Object System.Windows.Forms.ListView
    $c.kbmKeys.View = 'Details'; $c.kbmKeys.FullRowSelect = $true; $c.kbmKeys.HeaderStyle = 'Nonclickable'
    $c.kbmKeys.BackColor = Get-KlbfColor $script:KlbfTheme.field; $c.kbmKeys.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    [void]$c.kbmKeys.Columns.Add('Key or mouse', 160); [void]$c.kbmKeys.Columns.Add('Controller', 270)
    [void](& $add $g $c.kbmKeys 12 20 456 370)
    foreach ($k in $ctl.keys) { $it = New-Object System.Windows.Forms.ListViewItem($k[0]); [void]$it.SubItems.Add($k[1]); [void]$c.kbmKeys.Items.Add($it) }
    $c.kbmNote = & $white (& $label $g ('Letters are key positions on a QWERTY keyboard (W A S D is Z Q S D on AZERTY). ' +
        'To change a key, edit controls.json (its first line lists every name), then start the game.') 12 396 456 50)
    if (-not $ctl.keys) { $c.kbmNote.Text = 'The keys appear here after the first start of the game (it makes controls.json with the defaults: W A S D move, mouse camera, left click fire, right click aim).' }
    $c.kbmOpen = & $btn $g 'Open controls.json' 12 452 170
    $c.kbmReset = & $btn $g 'Reset keys to defaults' 188 452 180
    $c.kbmOpen.Enabled = Test-Path -LiteralPath $c.controlsPath

    # (v26.11.7, owner's mock-up v2) Under the tabs: the shaders' line and a small Prepare shaders, then Start
    # from, then Play and Run benchmark side by side, both starting from the save picked in Start from.
    $c.status = & $label $f $ShaderStatus 16 817 300 20
    $c.status.ForeColor = $soft
    $c.prepare = & $btn $f 'Prepare shaders' 384 814 120 24
    $sep = New-Object System.Windows.Forms.Panel; $sep.BackColor = Get-KlbfColor 0x3A3446
    [void](& $add $f $sep 16 845 488 1)
    $startLabel = & $label $f 'Start from:' 16 857 80 20
    $startLabel.ForeColor = Get-KlbfColor $script:KlbfTheme.text
    # (28/11) How it starts (Get-KlbfStartPlan), filled with the saves by Update-KlbfSavesTab
    $c.startList = & $combo $f 100 854 404
    $c.tips.SetToolTip($c.startList, 'Play and Run benchmark both start here. Game menu: as usual. New game, Autosave or a slot (numbered as the game''s menu): the save is made the newest, then Continue is pressed for you. Saves are backed up first.')
    $c.play = & $btn $f 'Play' 16 888 240 44
    Set-KlbfButton $c.play $true
    $c.play.Font = New-KlbfFont 12 'Bold'
    $c.bench = & $btn $f 'Run benchmark' 264 888 240 44
    $c.bench.Font = New-KlbfFont 12 'Bold'
    # (27/11) Bottom left: the version (small, grey), and the update line when Show-KlbfMenu's check finds a
    # newer release (Set-KlbfUpdateLine); on the right, what Start from means for the two buttons
    $c.versionLabel = & $label $f (Get-KlbfVersionText $c.version) 16 938 84 16
    $c.versionLabel.ForeColor = $soft; $c.versionLabel.Font = New-KlbfFont 8; $c.versionLabel.AutoSize = $true
    $c.update = New-Object System.Windows.Forms.LinkLabel; $c.update.Visible = $false; $c.update.Font = New-KlbfFont 8
    $c.update.ForeColor = Get-KlbfColor $script:KlbfTheme.text; $c.update.LinkColor = Get-KlbfColor 0xA78BFA
    $c.update.ActiveLinkColor = Get-KlbfColor $script:KlbfTheme.text
    [void](& $add $f $c.update 100 938 180 16)
    # (29/11, owner) Beside that line, a small Pre-releases box: the same channel as the Updates tab, in one click
    $c.preMini = New-Object System.Windows.Forms.CheckBox; $c.preMini.Text = 'Pre-releases'; $c.preMini.Font = New-KlbfFont 8; $c.preMini.ForeColor = $soft
    [void](& $add $f $c.preMini 100 936 100 18)
    $c.tips.SetToolTip($c.preMini, 'Also offer pre-releases (untested builds, may crash). The same as Updates tab, Channel.')
    $c.placeMini = { $c.preMini.Left = $(if ($c.update.Visible) { $c.update.Right } else { $c.versionLabel.Right }) + 6 }.GetNewClosure()
    $c.versionLabel.add_SizeChanged({ & $c.placeMini }.GetNewClosure())
    $c.preMini.add_CheckedChanged({ if ($c.preMini.Checked) { $c.preReleases.Checked = $true } else { $c.stableOnly.Checked = $true } }.GetNewClosure())
    $c.preReleases.add_CheckedChanged({ $c.preMini.Checked = $c.preReleases.Checked }.GetNewClosure())
    $c.startNote = & $label $f '' 280 938 224 16
    $c.startNote.ForeColor = $soft; $c.startNote.Font = New-KlbfFont 8; $c.startNote.TextAlign = 'TopRight'

    $f.AcceptButton = $c.play

    $c.form = $f
    Set-KlbfGamePath $c $(if ($Choice.game) { $Choice.game } else { [string]$Info.game })
    Set-KlbfFormChoice $c $Choice
    Update-KlbfSavesTab $c
    # A closure sees variables, not this file's functions: they go in as variables.
    $fUpdate = ${function:Update-KlbfForm}; $fSet = ${function:Set-KlbfFormChoice}; $fGet = ${function:Get-KlbfFormChoice}
    $fPath = ${function:Get-KlbfPresetPath}; $fRead = ${function:Read-KlbfSettings}; $fSave = ${function:Save-KlbfSettings}
    $fSaves = ${function:Update-KlbfSavesTab}; $fMoveButtons = ${function:Update-KlbfMoveButtons}; $fBackup = ${function:Backup-KlbfSaves}; $fRestore = ${function:Restore-KlbfSaves}
    $fCopy = ${function:Copy-KlbfSave}; $fSaveName = ${function:Get-KlbfSaveName}; $fReport = ${function:Get-KlbfBugReport}; $fSummary = ${function:Get-KlbfSummary}; $fSys = if ($c.sysInfo) { $c.sysInfo } else { ${function:Get-KlbfSystemInfo} }; $fHide = ${function:Hide-KlbfPaths}; $fLogDir = ${function:Get-KlbfLogDir}; $fZip = ${function:New-KlbfReportZip}; $fHome = ${function:Get-KlbfHome}; $fLog = ${function:Get-KlbfLatestLog}
    $fGamePath = ${function:Set-KlbfGamePath}; $fGuide = ${function:Show-KlbfBenchGuide}; $repo = $script:KlbfRepo; $backupDir = Get-KlbfBackupDir
    # (v26.11.7) Update-KlbfForm refills the lists (c.filling): their events wait until it is done
    $update = { if (-not $c.filling) { & $fUpdate $c } }.GetNewClosure()
    foreach ($r in @($c.profX, $c.profS)) { $r.add_CheckedChanged($update) }
    $fMark = ${function:Update-KlbfProfileMark}; $fKey = ${function:Get-KlbfProfileKey}
    $markIt = { if (-not $c.filling) { & $fMark $c } }.GetNewClosure()
    $c.upscaler.add_SelectedIndexChanged({ if (-not $c.filling -and $c.upscaler.SelectedIndex -ge 0) { $c.want.up = $c.upKeys[$c.upscaler.SelectedIndex]; & $update; & $markIt } }.GetNewClosure())
    foreach ($r in @($c.profX, $c.profS, $c.adv)) { $r.add_CheckedChanged($markIt) }
    $c.exp.heapSkip.add_CheckedChanged($update)
    $c.fpsCap.add_SelectedIndexChanged({ if (-not $c.filling -and $c.fpsCap.SelectedIndex -ge 0) { $c.want.fpsCap = [int]$c.fpsKeys[$c.fpsCap.SelectedIndex]; & $markIt } }.GetNewClosure())
    $c.lowLat.add_CheckedChanged({ if (-not $c.filling -and $c.lowLat.Enabled) { $c.want.lowLatency = $c.lowLat.Checked; & $markIt } }.GetNewClosure())
    # What the player picks in a list is kept (c.want), also when another card or screen does not offer it
    $c.upVersion.add_SelectedIndexChanged({
        if ($c.filling -or $c.upVersion.SelectedIndex -lt 0) { return }
        if ($c.want.up -eq 'dlss') { $c.want.dlssModel = $c.upVersionKeys[$c.upVersion.SelectedIndex] }; $null = $c.upVersionKeys[$c.upVersion.SelectedIndex]; & $update; & $markIt }.GetNewClosure())
    $c.preset.add_SelectedIndexChanged({ if (-not $c.filling -and $c.preset.SelectedIndex -ge 0) { $c.want.preset = $c.presetKeys[$c.preset.SelectedIndex]; & $markIt } }.GetNewClosure())
    $c.fgType.add_SelectedIndexChanged({ if (-not $c.filling -and $c.fgType.SelectedIndex -ge 0) { $c.want.fgType = $c.fgKeys[$c.fgType.SelectedIndex]; & $update; & $markIt } }.GetNewClosure())
    $c.output.add_SelectedIndexChanged({ if (-not $c.filling -and $c.output.SelectedIndex -ge 0) { $c.want.output = $c.outputKeys[$c.output.SelectedIndex]; & $update; & $markIt } }.GetNewClosure())
    # (v26.11.7, mock-up v2) Another card: the upscaler and frame generation made for it picked, the lists follow;
    # memory hooks on at 8 GB or less
    $fOwn = ${function:Get-KlbfOwnUpscaler}; $fFg = ${function:Get-KlbfFgChoices}; $fCard = ${function:Get-KlbfCardInUse}
    $c.adapter.add_SelectedIndexChanged({
        if ($c.filling) { return }
        $card = & $fCard $c
        $u = & $fOwn $card.name; $c.want.up = $u
        $nat = @(& $fFg $card.name ($u -replace ':.*$', '') ($u -replace '^fsr:', '') | Where-Object { $_.native })
        if ($nat -and $c.want.fgType -ne 'off') { $c.want.fgType = $nat[0].key }
        $c.filling = $true
        if ($card.vramGB -le 8) { $c.adv.Checked = $true }
        $c.filling = $false
        & $update; & $markIt }.GetNewClosure())
    $fCentre = ${function:Get-KlbfCentre}
    $fFit = ${function:Get-KlbfFitSize}
    $c.place = {
        if ($c.display.SelectedIndex -lt 0 -or $c.display.SelectedIndex -ge @($c.screens).Count) { return }
        if (-not $c.fullSize) { $c.fullSize = @($c.form.Width, $c.form.Height) }
        $fit = & $fFit $c.screens[$c.display.SelectedIndex].work $c.fullSize ([System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth)
        $c.form.AutoScroll = $fit[2]
        $c.form.Size = New-Object System.Drawing.Size($fit[0], $fit[1])
        $xy = & $fCentre $c.screens[$c.display.SelectedIndex].work @($c.form.Width, $c.form.Height)
        if ($xy) { $c.form.Location = New-Object System.Drawing.Point($xy[0], $xy[1]) }
    }.GetNewClosure()
    $c.display.add_SelectedIndexChanged({ & $c.place; & $update; & $markIt }.GetNewClosure())
    $c.memory.add_SelectedIndexChanged($markIt)
    # (v26.11.17) The advice's button: Memory Light picked, or Prepare shaders clicked (its own checks run).
    # A closure sees variables, not the script's: the levels and the panel's function copied in.
    $fPc = ${function:Update-KlbfPcPanel}; $memKeys = @($script:KlbfMemoryLevels.Keys)
    $c.memory.add_SelectedIndexChanged({ if (-not $c.filling) { & $fPc $c } }.GetNewClosure())
    $c.adviceFix.add_Click({
        if ($c.advice.fix -eq 'memory') { $c.memory.SelectedIndex = [array]::IndexOf($memKeys, 'light') }
        elseif ($c.advice.fix -eq 'prepare' -and $c.prepare.Enabled) { [System.Windows.Forms.Control].GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic, Instance').Invoke($c.prepare, @([EventArgs]::Empty)) }
    }.GetNewClosure())
    $c.saved.add_SelectedIndexChanged({ $c.save.Enabled = $null -ne $c.saved.SelectedItem }.GetNewClosure())
    $c.load.add_Click({
        if (-not $c.saved.SelectedItem) { return }
        $name = $c.saved.SelectedItem -replace ' \*$', ''
        $c.loaded = $null
        & $fSet $c (& $fRead (& $fPath $name))
        $c.loaded = $name; $c.loadedKey = & $fKey (& $fGet $c)
        & $fMark $c
    }.GetNewClosure())
    $c.save.add_Click({
        if (-not $c.saved.SelectedItem) { return }
        $name = $c.saved.SelectedItem -replace ' \*$', ''
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Question') -eq 'Yes' } }
        if (-not (& $ask "Replace '$name' with the current settings?")) { return }
        & $fSave (& $fGet $c) (& $fPath $name)
        $c.loaded = $name; $c.loadedKey = & $fKey (& $fGet $c)
        & $fMark $c
    }.GetNewClosure())
    $c.saveAs.add_Click({
        Add-Type -AssemblyName Microsoft.VisualBasic
        $name = [Microsoft.VisualBasic.Interaction]::InputBox('Name of this profile:', 'KLBF Lab', '')
        $path = & $fPath $name
        if (-not $path) { return }
        & $fSave (& $fGet $c) $path
        $base = [IO.Path]::GetFileNameWithoutExtension($path)
        if ($c.loaded) { $c.loaded = $null; & $fMark $c }
        if (-not $c.saved.Items.Contains($base)) { [void]$c.saved.Items.Add($base) }
        $c.saved.SelectedItem = $base
        $c.loaded = $base; $c.loadedKey = & $fKey (& $fGet $c)
    }.GetNewClosure())
    $c.delete.add_Click({
        if (-not $c.saved.SelectedItem) { return }
        $name = $c.saved.SelectedItem -replace ' \*$', ''
        if ($c.loaded -eq $name) { $c.loaded = $null }
        $path = & $fPath $name
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
        $c.saved.Items.Remove($c.saved.SelectedItem)
        if ($c.saved.Items.Count) { $c.saved.SelectedIndex = 0 }
        $c.save.Enabled = $null -ne $c.saved.SelectedItem
    }.GetNewClosure())
    # (28/11) A preset: its keys ($KlbfPresetKeys), the rest of the window as it is
    $fPreset = ${function:Get-KlbfConsolePreset}; $presetKeys = $script:KlbfPresetKeys
    foreach ($p in @(@($c.presetS, 'S'), @($c.presetX, 'X'), @($c.presetLow, 'low'), @($c.presetPerf, 'lowperf'))) {
        $name = $p[1]
        $p[0].add_Click({
            $now = & $fGet $c; $want = & $fPreset $name $c.hw
            foreach ($k in $presetKeys) { $now.$k = $want.$k }
            & $fSet $c $now
        }.GetNewClosure())
    }
    $c.link.add_LinkClicked({ & $c.openUrl $repo }.GetNewClosure())
    $c.bug.add_Click({
        $text = & $fReport (& $fGet $c) $c.hw $c.info.victory (& $fLog $c.info.data) $c.info.windows
        $c.lastReport = $text
        try { & $c.clipboard $text } catch {}
        # (v26.11.7) And a zip of the logs, shown selected in Explorer, to drag into the issue
        $sum = try { & $fSummary (& $fGet $c) (& $fSys $c.info.victory) $false } catch { '' }
        $r = try { & $fZip ($(if ($sum) { "$sum`r`n`r`n" } else { '' }) + $text) ([string](& $fGet $c).game) $c.info.victory -Data $(if ($c.info.data) { $c.info.data } else { Join-Path (& $fHome) 'data' }) } catch { $null }
        $c.lastZip = $r
        $c.bugNote.Text = if (-not $r) { 'System info copied: paste it in the issue and attach the log.' }
            elseif ($r.dump -eq 'too big') { 'Report zip ready: drag it into the issue. (Crash dump left out: too big.)' }
            else { 'Report zip ready: drag it into the issue.' }
        if ($r) { & $c.showFile $r.zip; $c.showZip.Enabled = $true }
        & $c.openUrl "$repo/issues/new"
    }.GetNewClosure())
    # (v26.11.7, mock-up v2) The other tools of the Report a bug tab
    $c.showZip.add_Click({ if ($c.lastZip -and (Test-Path -LiteralPath $c.lastZip.zip)) { & $c.showFile $c.lastZip.zip } }.GetNewClosure())
    $c.openLogs.add_Click({ $d = & $fLogDir; New-Item -ItemType Directory -Force -Path $d | Out-Null; & $c.openUrl $d }.GetNewClosure())
    $c.copyLog.add_Click({
        $l = & $fLog $c.info.data
        if (-not $l) { $c.bugNote.Text = 'No log yet.'; return }
        try { & $c.clipboard ([IO.File]::ReadAllText($l) | & $fHide -Game ([string](& $fGet $c).game)); $c.bugNote.Text = 'Last log copied (paths hidden).' } catch { $c.bugNote.Text = 'Could not copy the log.' }
    }.GetNewClosure())
    $c.copyInfo.add_Click({
        $text = & $fReport (& $fGet $c) $c.hw $c.info.victory (& $fLog $c.info.data) $c.info.windows
        $c.lastReport = $text
        try { & $c.clipboard $text; $c.bugNote.Text = 'System info copied.' } catch { $c.bugNote.Text = 'Could not copy.' }
    }.GetNewClosure())
    $c.openBackups.add_Click({ New-Item -ItemType Directory -Force -Path $backupDir | Out-Null; & $c.openUrl $backupDir }.GetNewClosure())
    # Reset settings: the first start's (Get-KlbfUniversal), the game folder, saves and profiles kept.
    # (v10) And the files of a clean install (Reset-KlbfLauncher): older settings and launch options kept since .6
    # crashed the game at start.
    $fUniversal = ${function:Get-KlbfUniversal}; $fReset = ${function:Reset-KlbfLauncher}
    $resetDir = if ($Info.victory) { Split-Path -Parent $Info.victory } else { '' }
    $c.resetSettings.add_Click({
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Warning') -eq 'Yes' } }
        if (-not (& $ask ("Reset KLBF Lab as a clean install?`r`n`r`n- The game is closed if it still runs.`r`n- Settings and the launch options of your profiles go back to the start's.`r`n" +
                    "- The shader cache is deleted: the shaders are prepared again before the next start (a few minutes).`r`n- Files left by updates go.`r`n`r`nKept: your saves, save backups, logs, profiles and game folder."))) { return }
        $c.repairNote.Text = & $fReset $resetDir $c.info.cache
        $u = & $fUniversal $c.hw; $u.game = $c.gamePath; $u.shotsDir = $c.shotsDir; $u.checkUpdates = [bool]$c.checkUpdates.Checked
        & $fSet $c $u
        $c.cacheGB = 0; $c.clearCache.Text = 'Clear shader cache (0 GB)'; $c.clearCache.Enabled = $false; $c.cacheSize.Text = 'Shader cache: 0 GB'
        $c.status.Text = $c.cacheNote.Text = 'Settings reset. Shaders: not prepared yet (Play prepares them first).'
    }.GetNewClosure())
    $fSums = ${function:Test-KlbfSums}; $here2 = $PSScriptRoot
    $c.checkFiles.add_Click({
        $dir = if ($c.info.victory) { Split-Path -Parent $c.info.victory } else { $here2 }
        $bad = try { & $fSums $dir } catch { "$_" }
        $c.checkNote.Text = if (-not $bad) { 'All files match this version.' } else { "Problem: $bad. Download the zip again." }
    }.GetNewClosure())
    $c.knownIssues.add_Click({ & $c.openUrl "$repo/blob/main/CHANGELOG.md" }.GetNewClosure())
    $c.openGithub.add_Click({ & $c.openUrl $repo }.GetNewClosure())
    # (v26.11.7) A launch option clicked: its details shown, NAME=default put in Launch options
    $fAddOpt = ${function:Add-KlbfLaunchOption}
    $c.pickOption = { param($o)
        if (-not $o) { return }
        $vals = (@($o.values) | ForEach-Object { [string]$_ }) -join ', '
        $c.optInfo.Text = "$($o.name) [$($o.risk)]: $($o.summary)`r`nValues: $vals. Default: $($o.default).`r`nWhat to expect: $($o.expect)"
        $c.launchOptions.Text = & $fAddOpt $c.launchOptions.Text ([string]$o.name) ([string]$o.default)
    }.GetNewClosure()
    $c.optList.add_NodeMouseClick({ param($sender, $e) & $c.pickOption $e.Node.Tag }.GetNewClosure())
    $fStart = ${function:Update-KlbfStartNote}; $fOk = ${function:Test-KlbfGameFolder}
    $c.startList.add_SelectedIndexChanged({ & $fStart $c (& $fOk $c.gamePath); & $markIt }.GetNewClosure())
    # (v26.11.7, mock-up v2) Run benchmark loads the save picked in Start from (the bench window asks the rest)
    $c.bench.add_Click({
        $i = $c.startList.SelectedIndex
        $pick = if ($i -ge 2) { @($c.saves)[$i - 2] } else { $null }
        if (-not @($c.saves).Count) { return }
        $r = if ($c.benchGuide) { & $c.benchGuide $c.saves $pick } else { & $fGuide $c.saves $pick }
        if ($null -eq $r) { return }
        $c.benchPlayer = $r.player; $c.benchSave = $r.save; $c.benchWhere = $r.where; $c.form.Tag = 'bench'; $c.form.Close()
    }.GetNewClosure())
    $c.browse.add_Click({
        $d = New-Object System.Windows.Forms.FolderBrowserDialog
        $d.Description = 'The folder of your copy of the game (the one with game_scarlett_master.exe)'
        if ($c.gamePath) { $d.SelectedPath = $c.gamePath }
        $picked = if ($c.pickFolder) { & $c.pickFolder } elseif ($d.ShowDialog() -eq 'OK') { $d.SelectedPath }
        if ($picked) { & $fGamePath $c $picked; & $fUpdate $c }
    }.GetNewClosure())
    $c.show.add_Click({ $c.showPath = -not $c.showPath; & $fGamePath $c $c.gamePath }.GetNewClosure())
    $c.backup.add_Click({
        $z = & $fBackup $c.savesRoot
        $c.savesNote.Text = $(if ($z) { 'Backed up (KLBF-Lab save-backups folder).' } else { 'No saves yet.' })
    }.GetNewClosure())
    $c.restore.add_Click({
        $d = New-Object System.Windows.Forms.OpenFileDialog
        $d.InitialDirectory = $backupDir
        $d.Filter = 'Save backups (*.zip)|*.zip'
        if ($d.ShowDialog() -ne 'OK') { return }
        $ok = [System.Windows.Forms.MessageBox]::Show("Replace all your saves with this backup?`r`nYour current saves are backed up first.", 'KLBF Lab', 'YesNo', 'Question')
        if ($ok -ne 'Yes') { return }
        $z = & $fRestore $d.FileName $c.savesRoot
        & $fSaves $c
        $c.savesNote.Text = 'Restored. The saves before it are backed up too.' 
    }.GetNewClosure())
    $c.copy.add_Click({
        $from = if ($c.copyFrom.SelectedIndex -ge 0) { $c.saves[$c.copyFrom.SelectedIndex] }
        $to = if ($c.copyTo.SelectedIndex -ge 0) { $c.saves[$c.copyTo.SelectedIndex] }
        if (-not $from -or -not $to -or $from.dir -eq $to.dir) { $c.savesNote.Text = 'Pick two different saves.'; return }
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Warning') -eq 'Yes' } }
        if (-not (& $ask "Copy $(& $fSaveName $from $c.showNames) over $(& $fSaveName $to $c.showNames)?`r`nAll saves are backed up first.")) { return }
        $z = & $fCopy $from $to $c.savesRoot
        & $fSaves $c
        $c.savesNote.Text = 'Copied. The saves before it are backed up.' 
    }.GetNewClosure())
    $c.copyJson.add_Click({
        try {
            $json = [IO.File]::ReadAllText($c.lastBench.json)
            & $c.clipboard $json
            $c.quickNote.Text = 'JSON copied for the issue form.'
        } catch { $c.quickNote.Text = 'Could not copy the result JSON.' }
    }.GetNewClosure())
    $fShare = ${function:Get-KlbfBenchShareText}
    # (29/11, owner) The bench report for GitHub (Get-KlbfBenchReport): nothing that names the player or the PC
    $fReport = ${function:Get-KlbfBenchReport}; $fLogDir = ${function:Get-KlbfLogDir}
    $c.copyReport.add_Click({
        try {
            & $c.clipboard (& $fReport ([IO.File]::ReadAllText($c.lastBench.json)) (& $fLogDir) $c.reportSys $c.gamePath)
            $c.quickNote.Text = 'Report copied: paste it in the bench issue (Bench report box).'
        } catch { $c.quickNote.Text = 'Could not make the bench report.' }
    }.GetNewClosure())
    $fRoots = ${function:Get-KlbfOtherSaveRoots}; $fFind = ${function:Find-KlbfOtherSaves}; $fImport = ${function:Import-KlbfOtherSaves}; $fImpNote = ${function:Get-KlbfImportNote}; $fSavesRoot = ${function:Get-KlbfSavesRoot}
    $c.lookSaves.add_Click({
        $data = if ($c.info.data) { $c.info.data } else { Join-Path (& $fHome) 'data' }
        $found = @(& $fFind (& $fRoots $c.gamePath))
        if (-not $found.Count) {
            $d = New-Object System.Windows.Forms.FolderBrowserDialog
            $d.Description = 'No saves found where other launchers keep them. The folder of the other launcher (or its saves):'
            $picked = if ($c.pickSavesFolder) { & $c.pickSavesFolder } elseif ($d.ShowDialog() -eq 'OK') { $d.SelectedPath }
            if ($picked) { $found = @(& $fFind @(@{ path = $picked; depth = 8 })) }
        }
        $r = & $fImport $found $data
        $c.savesRoot = & $fSavesRoot $data
        & $fSaves $c
        $c.savesNote.Text = if ($r.copied) { & $fImpNote $r $c.gamePath } elseif ($found.Count) { 'Those saves are here already: nothing copied.' } else { 'No saves found.' }
    }.GetNewClosure())
    $c.showNamesBtn.add_Click({ $c.showNames = -not $c.showNames; & $fSaves $c }.GetNewClosure())
    $c.savesList.add_SelectedIndexChanged({ & $fMoveButtons $c }.GetNewClosure())
    $fRunning = ${function:Test-KlbfRunning}; $gameDir = if ($Info.victory) { Split-Path -Parent $Info.victory } else { $PSScriptRoot }
    $c.running = { & $fRunning $gameDir }.GetNewClosure()
    $fStopGame = ${function:Stop-KlbfGame}; $fAddLog = ${function:Add-KlbfLauncherLog}
    $c.forceClose.add_Click({
        if (-not (& $c.running)) { $c.repairNote.Text = 'The game is not running.'; return }
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Warning') -eq 'Yes' } }
        if (-not (& $ask "Force close the game?`r`nWhat was not saved in the game is lost.")) { return }
        $n = & $fStopGame $gameDir
        $c.repairNote.Text = if (& $c.running) { 'Still running: restart Windows.' } else { 'Game closed.' }
        & $fAddLog "Force close the game: $n process(es) ended"
    }.GetNewClosure())
    $fMove = ${function:Move-KlbfSave}
    $c.moveBy = { param($by)
        $i = if ($c.savesList.SelectedIndices.Count) { $c.savesList.SelectedIndices[0] } else { -1 }
        if ($i -lt 0) { return }
        if (& $c.running) { $c.savesNote.Text = 'The game is running: close it, then move the save.'; return }
        # All saves backed up once, before the first move in this window
        if (-not $c.movedBackup) { $c.movedBackup = & $fBackup $c.savesRoot; if (-not $c.movedBackup) { $c.savesNote.Text = 'No backup: nothing moved.'; return } }
        $s = $c.saves[$i]
        try { & $fMove $c.savesRoot $s $by } catch { $c.savesNote.Text = "$_"; return }
        $c.keepSelected = $s.dir
        & $fSaves $c
        $c.savesNote.Text = "Moved: now $(& $fSaveName (@($c.saves | Where-Object dir -eq $s.dir)[0]) $false). All saves were backed up first."
    }.GetNewClosure()
    $c.moveUp.add_Click({ & $c.moveBy -1 }.GetNewClosure())
    $c.moveDown.add_Click({ & $c.moveBy 1 }.GetNewClosure())
    $c.copyImage.add_Click({
        try { & $c.clipboardImage $c.benchPic.Image; $c.quickNote.Text = 'Card copied: paste it anywhere.' } catch { $c.quickNote.Text = 'Could not copy the image.' }
    }.GetNewClosure())
    $c.copyText.add_Click({
        if (-not $c.lastBench.json) { $c.quickNote.Text = 'No result file beside this card.'; return }
        $text = & $fShare (Get-Content -LiteralPath $c.lastBench.json -Raw | ConvertFrom-Json)
        $c.lastShare = $text
        try { & $c.clipboard $text; $c.quickNote.Text = 'Text copied: paste it anywhere.' } catch { $c.quickNote.Text = 'Could not copy the text.' }
    }.GetNewClosure())
    $fLaunch = ${function:ConvertFrom-KlbfLaunchOptions}
    # (28/11) Launch options that would be refused: said on their tab, nothing starts
    $c.launchOk = { try { $null = & $fLaunch $c.launchOptions.Text; $true } catch { $c.launchNote.Text = "$_"; $c.tabs.SelectedTab = $c.launchOptions.Parent; $false } }.GetNewClosure()
    $c.play.add_Click({
        if ($c.playIsUpdate -and $c.startUpdate) { [void](& $c.startUpdate); return }
        if (-not (& $c.launchOk)) { return }
        $c.form.Tag = 'play'; $c.form.Close()
    }.GetNewClosure())
    $opened = $Choice; $fShots = ${function:Set-KlbfShotsPath}; $fShotsDir = ${function:Get-KlbfShotsDir}
    $c.quickRestart.add_Click({ if ($c.playIsUpdate -and $c.startUpdate) { [void](& $c.startUpdate); return }; & $fSet $c $opened; $c.form.Tag = 'play'; $c.form.Close() }.GetNewClosure())
    $c.quickSettings.add_Click({ $c.tabs.SelectedIndex = 0 }.GetNewClosure())
    $fShortcut = ${function:Set-KlbfShortcut}; $fSpec = ${function:Get-KlbfShortcutSpec}; $here = $PSScriptRoot
    $c.shortcut.add_Click({
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Question') -eq 'Yes' } }
        $spec = & $fSpec $here $c.info.victory
        $done = if ($c.shortcutPath) { & $fShortcut $spec $ask $c.shortcutPath } else { & $fShortcut $spec $ask }
        if ($done) { $c.shotsNote.Text = 'Desktop shortcut made.' }
    }.GetNewClosure())
    $c.shotsShow.add_Click({ $c.showShots = -not $c.showShots; & $fShots $c $c.shotsDir }.GetNewClosure())
    $c.shotsChange.add_Click({
        $d = New-Object System.Windows.Forms.FolderBrowserDialog
        $d.Description = 'The folder for screenshots (F8 in the game)'
        $d.SelectedPath = & $fShotsDir @{ shotsDir = $c.shotsDir }
        $picked = if ($c.pickShotsFolder) { & $c.pickShotsFolder } elseif ($d.ShowDialog() -eq 'OK') { $d.SelectedPath }
        if ($picked) { & $fShots $c $picked; $c.shotsNote.Text = 'Saved when you press Play.' }
    }.GetNewClosure())
    $c.shotsOpen.add_Click({
        $dir = & $fShotsDir @{ shotsDir = $c.shotsDir }
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        & $c.openUrl $dir
    }.GetNewClosure())
    $fSaveCtl = ${function:Save-KlbfControls}
    $saveCtl = { & $fSaveCtl $c.kbmOn.Checked ([double]$c.kbmSens.Value) $c.kbmInvert.Checked $c.controlsPath }.GetNewClosure()
    $c.kbmOn.add_CheckedChanged($saveCtl); $c.kbmInvert.add_CheckedChanged($saveCtl); $c.kbmSens.add_ValueChanged($saveCtl)
    $c.kbmOpen.add_Click({ Start-Process notepad.exe -ArgumentList ('"{0}"' -f $c.controlsPath) }.GetNewClosure())
    $c.kbmReset.add_Click({
        & $fSaveCtl $c.kbmOn.Checked ([double]$c.kbmSens.Value) $c.kbmInvert.Checked $c.controlsPath -ResetKeys
        $c.kbmKeys.Items.Clear(); $c.kbmNote.Text = 'The default keys come back at the next start of the game.'
    }.GetNewClosure())
    $fPrepSpace = ${function:Test-KlbfPrepareSpace}; $fClear = ${function:Clear-KlbfShaderCache}
    $c.tips.SetToolTip($c.prepare, 'About 7.2 GB once done. It grows again only after a change of ray tracing or probe rays; none of the choices here change the shaders.')
    $c.prepare.add_Click({
        $sp = & $fPrepSpace $c.info.cache $c.freeGB
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Warning') -eq 'Yes' } }
        if (-not $sp.ok -and -not (& $ask "Only $($sp.freeGB) GB free on the cache's drive; the shaders need about $($sp.needGB) GB more.`r`nPrepare anyway?")) { return }
        $c.form.Tag = 'prepare'; $c.form.Close()
    }.GetNewClosure())
    $c.clearCache.add_Click({
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Warning') -eq 'Yes' } }
        if (-not (& $ask "Delete the shader cache ($($c.cacheGB) GB)?`r`nThe shaders are prepared again before the next start (a few minutes).")) { return }
        try { & $fClear $c.info.cache; $c.cacheGB = 0; $c.clearCache.Text = 'Clear shader cache (0 GB)'; $c.clearCache.Enabled = $false; $c.cacheSize.Text = 'Shader cache: 0 GB'; $c.status.Text = $c.cacheNote.Text = 'Shaders: not prepared yet (Play offers it).' }
        catch { $c.status.Text = "$_" }
    }.GetNewClosure())
    # (29/11) Remove old shader caches: the translations of older translators (Remove-KlbfOldShaderCaches)
    $fOld = ${function:Remove-KlbfOldShaderCaches}; $fBytes = ${function:Get-KlbfCacheBytes}
    $c.removeOld.add_Click({
        if (& $c.running) { $c.repairNote.Text = 'The game is running: close it, then remove old shader caches.'; return }
        $c.form.Cursor = 'WaitCursor'
        try { $r = & $fOld $c.info.cache; $c.repairNote.Text = $r.text } catch { $c.repairNote.Text = "Not removed: $_" } finally { $c.form.Cursor = 'Default' }
        $b = & $fBytes $c.info.cache; $c.cacheGB = if ($b -gt 0) { [math]::Max(0.1, [math]::Round($b / 1GB, 1)) } else { 0 }
        $c.cacheSize.Text = "Shader cache: $($c.cacheGB) GB"; $c.clearCache.Text = "Clear shader cache ($($c.cacheGB) GB)"; $c.clearCache.Enabled = $c.cacheGB -gt 0
    }.GetNewClosure())
    if ($c.screens.Count) { & $c.place } else { $f.StartPosition = 'CenterScreen' }
    @{ form = $f; c = $c }
}

# The Saves tab from the saves folder.
function Update-KlbfSavesTab($c) {
    $c.saves = @(Get-KlbfSaves $c.savesRoot)
    $c.savesList.Items.Clear(); $c.copyFrom.Items.Clear(); $c.copyTo.Items.Clear()
    foreach ($s in $c.saves) {
        $it = New-Object System.Windows.Forms.ListViewItem((Get-KlbfSaveName $s))
        [void]$it.SubItems.Add($(if ($c.showNames) { $s.title } else { ([string][char]0x2022) * 8 + ' (hidden)' })); [void]$it.SubItems.Add($s.date.ToString('yyyy-MM-dd HH:mm')); [void]$it.SubItems.Add('{0:N0} KB' -f ($s.size / 1KB))
        [void]$c.savesList.Items.Add($it)
        [void]$c.copyFrom.Items.Add((Get-KlbfSaveName $s)); [void]$c.copyTo.Items.Add((Get-KlbfSaveName $s))
    }
    # (28/11) The moved save stays selected
    if ($c.keepSelected) { $k = [array]::IndexOf(@($c.saves | ForEach-Object dir), $c.keepSelected); if ($k -ge 0) { $c.savesList.Items[$k].Selected = $true; $c.savesList.Items[$k].EnsureVisible() }; $c.keepSelected = $null }
    Update-KlbfMoveButtons $c
    $c.showNamesBtn.Text = "$(if ($c.showNames) { 'Hide names' } else { 'Show names' })" 
    if (-not $c.saves) { $c.savesNote.Text = $(if ($c.savesRoot) { 'No saves yet.' } else { 'No saves folder yet: it appears after the first save in the game.' }) }
    # Start beside Play: the game menu, a new game, the autosave, then every slot (a gone save: the game menu)
    if (-not $c.startList) { return }
    $want = if ($c.startList.SelectedIndex -ge 0) { $c.startValues[$c.startList.SelectedIndex] } else { [string]$c.startWant }
    $c.startValues = @('menu', 'new'); $c.startList.Items.Clear(); [void]$c.startList.Items.AddRange(@('Game menu', 'New game'))
    foreach ($s in $c.saves) { $c.startValues += $(if ($s.auto) { 'auto' } else { Split-Path -Leaf $s.dir }); [void]$c.startList.Items.Add((Get-KlbfSaveName $s)) }
    $c.startList.SelectedIndex = [math]::Max(0, [array]::IndexOf($c.startValues, $want))
}

# (28/11) The up and down buttons on the selected slot's row; none for the autosave or no selection.
function Update-KlbfMoveButtons($c) {
    $i = if ($c.savesList.SelectedIndices.Count) { $c.savesList.SelectedIndices[0] } else { -1 }
    $s = if ($i -ge 0) { $c.saves[$i] }
    $c.moveShown = [bool]($s -and -not $s.auto) # (Visible reads false while the window is hidden)
    $c.moveUp.Visible = $c.moveDown.Visible = $c.moveShown
    if (-not $c.moveShown) { return }
    $manual = @($c.saves | Where-Object { -not $_.auto })
    $c.moveUp.Enabled = $manual[0].dir -ne $s.dir; $c.moveDown.Enabled = $manual[-1].dir -ne $s.dir
    $r = $c.savesList.GetItemRect($i)
    $y = $c.savesList.Top + [math]::Max(0, [math]::Min($r.Top - 3, $c.savesList.Height - 22))
    $c.moveUp.Top = $c.moveDown.Top = $y
}

# The game folder kept in $c.gamePath; the box shows it only after Show ("(hidden)" otherwise).
function Set-KlbfGamePath($c, [string]$Path) {
    $c.gamePath = $Path
    $c.game.Text = if (-not $Path) { '' } elseif ($c.showPath) { $Path } else { ([string][char]0x2022) * 8 + ' (hidden)' }
    $c.show.Text = if ($c.showPath) { 'Hide' } else { 'Show' }
}

# The screenshot folder kept in $c.shotsDir ('' = Pictures\KLBF Lab); the box shows it only after Show.
function Set-KlbfShotsPath($c, [string]$Path) {
    $c.shotsDir = $Path
    $c.shots.Text = if ($c.showShots) { Get-KlbfShotsDir @{ shotsDir = $Path } } else { ([string][char]0x2022) * 8 + ' (hidden)' }
    $c.shotsShow.Text = if ($c.showShots) { 'Hide' } else { 'Show' }
}

# What a saved profile holds of a choice, to compare (the game and screenshot folders apart).
function Get-KlbfProfileKey($Choice) {
    ($Choice.profile, $Choice.upscaler, $Choice.preset, $Choice.output, $Choice.frameGen, $Choice.advanced, $Choice.fgType, $Choice.fpsCap,
        $Choice.fsrVersion, $Choice.dlssModel, $Choice.adapter) -join '|'
}

# The loaded profile's entry in the list: "name", or "name *" when the settings differ from it.
function Update-KlbfProfileMark($c) {
    for ($i = 0; $i -lt $c.saved.Items.Count; $i++) {
        $plain = [string]$c.saved.Items[$i] -replace ' \*$', ''
        $want = if ($c.loaded -eq $plain -and (Get-KlbfProfileKey (Get-KlbfFormChoice $c)) -ne $c.loadedKey) { "$plain *" } else { $plain }
        if ([string]$c.saved.Items[$i] -ne $want) { $sel = $c.saved.SelectedIndex; $c.saved.Items[$i] = $want; $c.saved.SelectedIndex = -1; $c.saved.SelectedIndex = $sel }
    }
}

function Set-KlbfFormChoice($c, $Choice) {
    if ($Choice.game) { Set-KlbfGamePath $c $Choice.game }
    $c.filling = $true
    $c.profX.Checked = $Choice.profile -ne 'S'; $c.profS.Checked = $Choice.profile -eq 'S'
    # (v26.11.7) What the lists show comes from c.want (Update-KlbfForm): kept when a card or screen lacks it
    $c.want = @{ fpsCap = [int]$Choice.fpsCap; lowLatency = [bool]$Choice.lowLatency; preset = $Choice.preset; fsrVersion = $Choice.fsrVersion; dlssModel = $Choice.dlssModel; fgType = $Choice.fgType; output = $Choice.output }
    # The saved card, else the one driving the main display, else the largest (the list's first). (29/11) On a laptop
    # with two cards the built-in screen is driven by the processor's own graphics: the main display's card, or a
    # saved one, with less than half the largest card's memory gives way to the largest (2-3 fps on a Ryzen 5600H
    # laptop with an RTX 3060). KLBF_ADAPTER in Launch options still picks any card.
    $main = @($c.screens | Where-Object { $_.primary -and $_.adapter }) | Select-Object -First 1
    $small = { param($i) $i -ge 0 -and 2 * [double]@($c.adapters)[$i].vramGB -lt [double]@($c.adapters)[0].vramGB }
    $ai = [array]::IndexOf($c.adapterKeys, [string]$Choice.adapter)
    if ($ai -lt 0 -and $main) { $ai = [array]::IndexOf($c.adapterKeys, [string]$main.adapter) }
    if (& $small $ai) { $ai = 0 }
    $c.adapter.SelectedIndex = [math]::Max(0, $ai)
    $c.want.up = if ($Choice.upscaler -eq 'fsr') { "fsr:$($Choice.fsrVersion)" } else { [string]$Choice.upscaler }

    $c.want.fgType = if ($Choice.frameGen) { $Choice.fgType } else { 'off' }
    $c.adv.Checked = $Choice.advanced
    # (#151) Display mode and display too: a loaded profile left them as they were
    $c.mode.SelectedIndex = [int][bool]$Choice.borderless
    if ($c.display.Items.Count) { $c.display.SelectedIndex = Get-KlbfDisplayIndex $Choice $c.screens }
    foreach ($k in $c.exp.Keys) { $c.exp[$k].Checked = [bool]$Choice.$k }
    $c.launchOptions.Text = [string]$Choice.launchOptions
    $c.memory.SelectedIndex = [Math]::Max(0, @($script:KlbfMemoryLevels.Keys).IndexOf([string]$Choice.memory))
    $c.checkUpdates.Checked = $Choice.checkUpdates -ne $false
    # (29/11, owner) The channel: two radio buttons (setting one unticks the other), the small box follows
    if ($Choice.preReleases -eq $true) { $c.preReleases.Checked = $true } else { $c.stableOnly.Checked = $true }
    $c.exp.heapSkipVerify.Enabled = $c.exp.heapSkip.Checked
    $c.startWant = [string]$Choice.start
    # (29/11) Low performance: on from its preset only; the line under the presets lists what it lowers
    $c.lowPerf = [bool]$Choice.lowPerf
    if ($c.startValues) { $c.startList.SelectedIndex = [math]::Max(0, [array]::IndexOf($c.startValues, $c.startWant)) }
    $c.filling = $false
    Update-KlbfForm $c
}

# (v26.11.7) The card the game runs on, the one picked: @{ name; vramGB }.
function Get-KlbfCardInUse($c) { @($c.adapters)[[math]::Max(0, $c.adapter.SelectedIndex)] }

# The chosen display's size ('' when none).
function Get-KlbfChosenScreen($c) {
    $m = if ($c.display.SelectedIndex -ge 0) { @($c.screens)[$c.display.SelectedIndex] }
    if (-not $m) { '' } elseif ($m.mode) { $m.mode } else { $m.bounds }
}

# Fills a list with @(keys) and their texts, selecting $Want (else the first key); returns the keys.
function Set-KlbfList($Combo, [string[]]$Keys, [string[]]$Texts, [string]$Want) {
    $Combo.Items.Clear()
    foreach ($t in $Texts) { [void]$Combo.Items.Add($t) }
    if ($Keys.Count) { $Combo.SelectedIndex = [math]::Max(0, [array]::IndexOf($Keys, $Want)) }
    , $Keys
}

# (v26.11.7) Your PC for the card and the screen picked: the verdicts.
function Update-KlbfPcPanel($c) {
    $card = Get-KlbfCardInUse $c
    $hw = @{} + $c.hw
    $hw.gpu = $card.name; $hw.vramGB = $card.vramGB
    $scr = Get-KlbfChosenScreen $c
    if ($scr) { $hw.screen = $scr + $(if ($script:KlbfWide[$scr]) { " ($($script:KlbfWide[$scr]))" } elseif ((Get-KlbfAspect $scr) -eq 32) { ' (32:9)' } elseif ((Get-KlbfAspect $scr) -eq 21) { ' (21:9)' } else { '' }) }
    foreach ($v in (Get-KlbfVerdicts $hw)) {
        if (-not $c.pc[$v.what]) { continue }
        $c.pc[$v.what].Text = '{0}: {1}' -f $v.what, $v.text
        $c.pcDot[$v.what].ForeColor = Get-KlbfColor @{ ok = 0x22C55E; warn = 0xF59E0B; bad = 0xEF4444 }[$v.level]
    }
    # (v26.11.17) Under the presets: the first advice and its button, else what Low performance lowers, else the hint
    $mem = [string]@($script:KlbfMemoryLevels.Keys)[[Math]::Max(0, $c.memory.SelectedIndex)]
    $c.advice = @(Get-KlbfPlayAdvice ([double]$c.hw.ramGB) $mem ([int]$c.info.compiled)) | Select-Object -First 1
    $c.adviceFix.Visible = [bool]$c.advice
    $c.presetHint.ForeColor = Get-KlbfColor $(if ($c.advice) { 0xF59E0B } else { $script:KlbfTheme.text })
    $c.presetHint.Text = if ($c.advice) { $c.advice.text } elseif ($c.lowPerf) { 'Lowered: ' + (Get-KlbfLowPerfText) } else { 'Small PC? Try Low spec.' }
    if ($c.advice) { $c.adviceFix.Text = $c.advice.button; $c.tips.SetToolTip($c.adviceFix, $c.advice.tip) }
    $c.tips.SetToolTip($c.presetHint, $(if ($c.advice) { $c.advice.tip } else { '' }))
}

function Get-KlbfFormChoice($c) {
    $pick = { param($combo, $keys, $want) if ($combo.Enabled -and $combo.SelectedIndex -ge 0 -and $combo.SelectedIndex -lt @($keys).Count -and @($keys)[$combo.SelectedIndex] -ne '') { @($keys)[$combo.SelectedIndex] } else { $want } }
    $upk = [string](& $pick $c.upscaler $c.upKeys $c.want.up)
    if (-not $upk) { $upk = 'title' }
    if ($upk -like 'fsr:*') { $c.want.fsrVersion = $upk -replace '^fsr:', '' }
    ConvertTo-KlbfChoice ([pscustomobject]@{
        profile = $(if ($c.profS.Checked) { 'S' } else { 'X' })
        upscaler = ($upk -replace ':.*$', '')
        fgType = (& $pick $c.fgType $c.fgKeys $c.want.fgType)
        fpsCap = [int](& $pick $c.fpsCap $c.fpsKeys $c.want.fpsCap)
        # (v26.11.11) The player's own tick is kept; a forced one (DLSS frame generation) is passed, not saved
        lowLatency = [bool]$c.want.lowLatency
        lowLatencyKind = $(if ($c.lowLat.Checked) { [string]$c.lowLatKey } else { '' })
        preset = (& $pick $c.preset $c.presetKeys $c.want.preset)
        fsrVersion = $(if ($upk -like 'fsr:*') { $upk -replace '^fsr:', '' } else { $c.want.fsrVersion })
        dlssModel = $(if ($upk -eq 'dlss') { & $pick $c.upVersion $c.upVersionKeys $c.want.dlssModel } else { $c.want.dlssModel })
        output = (& $pick $c.output $c.outputKeys $c.want.output)
        # Passed on with more than one card only (one card: the game takes it anyway)
        adapter = $(if ($c.adapterKeys.Count -gt 1) { [string]$c.adapterKeys[[math]::Max(0, $c.adapter.SelectedIndex)] } else { '' })
        # (v26.11.7) A greyed control is not passed on (frame generation with FSR 2 or Built-in, Keep textures
        # ready under 12 GB): its own value, not the one kept for later
        frameGen = [bool]((& $pick $c.fgType $c.fgKeys 'off') -ne 'off')
        advanced = [bool]$c.adv.Checked
        game = [string]$c.gamePath
        shotsDir = [string]$c.shotsDir
        borderless = [bool]($c.mode.SelectedIndex -eq 1)
        heapSkip = [bool]$c.exp.heapSkip.Checked; heapSkipVerify = [bool]$c.exp.heapSkipVerify.Checked
        rebarUpload = [bool]$c.exp.rebarUpload.Checked; refreshCoalesce = [bool]$c.exp.refreshCoalesce.Checked; pagePool = [bool]$c.exp.pagePool.Checked
        safe8gb = [bool]$c.exp.safe8gb.Checked; emergencyReclaim = [bool]$c.exp.emergencyReclaim.Checked
        display = $(if ($c.display.SelectedIndex -lt 0 -or $c.display.SelectedIndex -eq $c.primaryIndex) { -1 } else { [int]$c.display.SelectedIndex })
        launchOptions = [string]$c.launchOptions.Text
        memory = [string]@($script:KlbfMemoryLevels.Keys)[[Math]::Max(0, $c.memory.SelectedIndex)]
        checkUpdates = [bool]$c.checkUpdates.Checked
        preReleases = [bool]$c.preReleases.Checked
        lowPerf = [bool]$c.lowPerf
        start = $(if ($c.startList -and $c.startList.SelectedIndex -ge 0) { [string]$c.startValues[$c.startList.SelectedIndex] } else { [string]$c.startWant })
    })
}

# (27/11) The line under Output: why 3840x2160 on a smaller screen, the HUD issue below it. (29/11) KLBF_UI_FIT=1,
# the HUD sized for a 16:9 output below 4K, is offered there to try; 3840x2160 stays the suggestion.
# (29/11) Whether Windows' Hardware-accelerated GPU scheduling is off (HwSchMode 1; 2 is on; absent: not known, $false).
function Test-KlbfHagsOff {
    try { (Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction Stop).HwSchMode -eq 1 } catch { $false }
}

function Get-KlbfOutputNote([bool]$ProfileS, [string]$Output, [string]$Screen) {
    if ($ProfileS) { return 'Profile S: the title sets its own size, always 16:9. Ultrawide (21:9, 32:9): Profile X only, for now.' }
    if ($Output -and (Get-KlbfAspect $Output) -gt 16) { return "Ultrawide: the game's HUD can look stretched or too big (known issue)." }
    if ($Output -ne '3840x2160') { return "Below 3840x2160 the game's HUD gets bigger (known issue). To try: KLBF_UI_FIT=1 in Launch options." }
    $sw, $sh = ($Screen -split 'x') + @(0, 0) | Select-Object -First 2 | ForEach-Object { [int]$_ }
    if ($Screen -and $sh -lt 2160) { return "3840x2160 recommended: the game's HUD is sized for 4K, scaled down to your $Screen screen. To try: a smaller Output with KLBF_UI_FIT=1 in Launch options." }
    '3840x2160 recommended: the size the game''s HUD is made for.'
}

# What applies to what: Profile S has the title's FSR, render size and output; frame generation needs an
# upscaler. (v26.11.7) The lists follow the card in use (upscalers, versions, frame generation) and the
# chosen display (output sizes); Your PC follows both.
function Update-KlbfForm($c) {
    $was = $c.filling; $c.filling = $true
    $card = (Get-KlbfCardInUse $c).name
    $s = $c.profS.Checked
    $ups = Get-KlbfUpscalers $card
    $uk = @($ups.Keys)
    # A choice this card lacks (FSR 4 off RDNA 4, DLSS off RTX): AMD FSR 3.1
    $uw = if ($c.want.up -in $uk) { $c.want.up } else { 'fsr:3.1' }
    # (v26.11.7, owner) The one made for the card marked (Get-KlbfOwnUpscaler: FSR 4 on RX 9000, FSR 3.1 on
    # other AMD and older cards, never FSR 2)
    $own = Get-KlbfOwnUpscaler $card
    $c.upKeys = Set-KlbfList $c.upscaler $uk @($uk | ForEach-Object { $ups[$_] + $(if ($_ -eq $own) { ' (recommended)' } else { '' }) }) $uw
    # (v26.11.7) Active in Profile S too: the title's FSR call goes to the one picked (Built-in: the title's FSR)
    $c.upscaler.Enabled = $true
    if ($s) { $c.upscaler.Items[[array]::IndexOf($c.upKeys, 'title')] = "The game's FSR (Profile S)" }
    $upk = [string]$c.upKeys[[math]::Max(0, $c.upscaler.SelectedIndex)]
    $up = $upk -replace ':.*$', ''
    $fsr = $s -or $up -ne 'title'
    $v = Get-KlbfUpscalerVersions $up
    # (v26.11.7, mock-up v2) Model: DLSS and XeSS; the others show their own name, greyed (nothing to pick)
    if ($v.Count) { $c.upVersionKeys = Set-KlbfList $c.upVersion @($v.Keys) @($v.Values) $c.want.dlssModel }
    else { $c.upVersionKeys = Set-KlbfList $c.upVersion @('') @($(if ($s -and $up -eq 'title') { 'Set by the game (Profile S)' } else { "$($ups[$upk]): no model to pick" })) '' }
    $c.upVersion.Enabled = $c.upVersionLabel.Enabled = $v.Count -gt 1
    $pk = @($script:KlbfUpscalerPresets[$(if ($up -eq 'title') { 'fsr' } else { $up })])
    $pw = if ($c.want.preset -in $pk) { $c.want.preset } elseif ($c.want.preset -eq 'ultraquality') { 'quality' } else { $c.want.preset }
    if ($s -or $up -eq 'title') { $c.presetKeys = Set-KlbfList $c.preset @('') @($(if ($s) { 'Set by the game (Profile S)' } else { 'Needs an upscaler' })) '' }
    else { $c.presetKeys = Set-KlbfList $c.preset $pk @($pk | ForEach-Object { Get-KlbfPresetName $up $_ }) $pw }
    $c.preset.Enabled = $c.presetLabel.Enabled = -not $s -and $up -ne 'title'
    $fv = if ($upk -like 'fsr:*') { $upk -replace '^fsr:', '' } else { '' }
    # Frame generation, apart from the upscaler: Off first, then what the card runs (Get-KlbfFgChoices)
    $fgc = @(Get-KlbfFgChoices $card $(if ($s -and $up -eq 'title') { 'fsr' } else { $up }) $fv)
    if ($fgc.Count) { $c.fgKeys = Set-KlbfList $c.fgType (@('off') + @($fgc | ForEach-Object { $_.key })) (@('Off') + @($fgc | ForEach-Object { $_.text })) $c.want.fgType }
    else { $c.fgKeys = Set-KlbfList $c.fgType @('off') @('Off (needs an upscaler but FSR 2)') 'off' }
    $c.fgType.Enabled = $fgc.Count -gt 0
    $scr = Get-KlbfChosenScreen $c
    $modes = @(Get-KlbfOutputModes $(if ($scr) { $scr } else { $c.hw.screen }))
    $ow = if ($c.want.output -in $modes) { $c.want.output } else { Get-KlbfSuggestedOutput $(if ($scr) { $scr } else { $c.hw.screen }) }
    $c.outputKeys = Set-KlbfList $c.output $modes @($modes | ForEach-Object { Get-KlbfModeText $_ }) $ow
    $c.output.Enabled = -not $s
    $c.outputNote.Text = Get-KlbfOutputNote $s ([string]$c.outputKeys[[math]::Max(0, $c.output.SelectedIndex)]) $scr
    # (v26.11.7) The cap counts frames shown: up to the display's refresh rate, the rendered ones said beside
    $hz = 0
    if ($c.display.SelectedIndex -ge 0) { $hz = [int]@($c.screens)[$c.display.SelectedIndex].hz }
    $fk = if ($c.fgType.Enabled -and $c.fgType.SelectedIndex -gt 0) { [string]$c.fgKeys[$c.fgType.SelectedIndex] } else { '' }
    $mult = if ($fk -match '(\d)$') { [int]$Matches[1] } elseif ($fk) { 2 } else { 1 }
    # (29/11) NVIDIA DLSS frame generation does not start without HAGS: said before Play, over the output's note
    if ($fk -like 'dlss*' -and (Test-KlbfHagsOff)) { $c.outputNote.Text = 'DLSS frame generation needs Hardware-accelerated GPU scheduling: Windows Settings > Display > Graphics' }
    $ll = Get-KlbfLowLatency $card $fk
    $c.lowLat.Text = $ll.text; $c.lowLat.Enabled = $ll.enabled; $c.lowLatKey = $ll.key
    $c.lowLat.Checked = $ll.forced -or ($ll.enabled -and $c.want.lowLatency)
    $c.tips.SetToolTip($c.lowLat, $ll.tip)
    $caps = @(Get-KlbfFpsCapChoices $hz $mult)
    $c.fpsKeys = Set-KlbfList $c.fpsCap @($caps | ForEach-Object { [string]$_.key }) @($caps | ForEach-Object { $_.text }) ([string]$c.want.fpsCap)
    Update-KlbfPcPanel $c
    # Verify mode needs Heap skip
    $c.exp.heapSkipVerify.Enabled = $c.exp.heapSkip.Checked
    $c.filling = $was
    $c.tips.SetToolTip($c.fgType, $(if ($c.fgType.Enabled) { $c.fgTip } else { 'Frame generation is fed by an upscaler (AMD FSR 4 or 3.1, Intel XeSS or NVIDIA DLSS): pick one to use it.' }))
    $c.tips.SetToolTip($c.upscalerGroup, $(if ($s) { 'Profile S: the game sets its render size, output and preset; the upscaler and frame generation picked here replace its FSR.' } else { '' }))
    $c.tips.SetToolTip($c.output, $(if ($s) { 'Set by the game in Profile S.' } else { '' }))
    # Play, bench and shaders need the game files; Run benchmark a save too (Start from)
    $ok = Test-KlbfGameFolder $c.gamePath
    $c.gameDot.ForeColor = Get-KlbfColor $(if ($ok) { 0x22C55E } else { 0xEF4444 })
    $c.gameText.Text = if ($ok) { 'Game files found' } elseif ($c.gamePath) { 'This folder does not contain the game files' } else { 'Choose the folder where your copy of the game is installed (Browse...)' }
    foreach ($b in $c.play, $c.prepare) { $b.Enabled = $ok }
    Update-KlbfStartNote $c $ok
    if ($c.playIsUpdate) { $c.play.Enabled = $true }
}

# (v26.11.7, mock-up v2) Play and Run benchmark start from the save in Start from: the benchmark needs one
# (greyed on Game menu and New game, the reason said under the buttons and in its tooltip).
function Update-KlbfStartNote($c, [bool]$GameOk = $true) {
    $k = if ($c.startList -and $c.startList.SelectedIndex -ge 0 -and $c.startValues) { [string]$c.startValues[$c.startList.SelectedIndex] } else { 'menu' }
    $save = $k -notin 'menu', 'new'
    # (v10) The bench needs a save, not one picked here: on Game menu and New game its window picks one (the newest)
    $any = @($c.saves).Count -gt 0
    $c.bench.Enabled = $GameOk -and $any
    $c.tips.SetToolTip($c.bench, $(if ($save) { 'The benchmark starts from the save chosen in Start from.' } elseif ($any) { 'The benchmark window picks the save (the newest first).' } else { 'The benchmark needs a save: play once first.' }))
    $c.startNote.Text = if ($save) { 'Play and Run benchmark both start from this save.' } elseif ($any) { 'Run benchmark picks its save in its window.' } else { 'Run benchmark needs a save: play once first.' }
}

# (27/11) Updates: GitHub's latest release asked in a runspace (never blocking); the answer beside the version,
# the Update link when newer. (28/11, owner) Not asked at all when the choice says checkUpdates false: the line
# says "Update check off". Returns the check's runspace, $null when none was started.
function Start-KlbfUpdateCheck($m, [string]$dir, $Choice) {
    $c = $m.c
    if (-not $c.version) { $c.histNote.Text = 'A build made from the sources (no VERSION file) is never updated.'; return $null }
    $off = $Choice.checkUpdates -eq $false
    if ($off) { $c.versionLabel.Text = Get-KlbfVersionLine $c.version @{ state = 'off' }; $c.checkNote.Text = 'not checked at start: Check now asks GitHub' }
    if (-not $dir) { return $null }
    $defs = (('Get-KlbfVersion', 'ConvertTo-KlbfRelease', 'Get-KlbfUpdateCheck', 'Get-KlbfUpdate', 'Get-KlbfReleasePage', 'Read-KlbfSums', 'Test-KlbfSums', 'Get-KlbfGameProcess', 'Test-KlbfRunning', 'Switch-KlbfBuild', 'Install-KlbfUpdate') |
        ForEach-Object { "function $_ {$((Get-Item "function:$_").ScriptBlock)}" }) -join "`n"
    $run = { param($script, $a, $b) $p = [powershell]::Create(); $null = $p.AddScript("param(`$a, `$b)`n$defs`n$script").AddArgument($a).AddArgument($b); @{ ps = $p; job = $p.BeginInvoke() } }.GetNewClosure()
    $fLine = ${function:Set-KlbfUpdateLine}; $fGameOk = ${function:Test-KlbfGameFolder}; $fVer = ${function:Get-KlbfVersionLine}; $fTick = ${function:Get-KlbfUpdateTick}
    $fHist = ${function:Update-KlbfHistory}; $fHistPick = ${function:Get-KlbfHistoryPick}; $fAsk = ${function:Get-KlbfInstallQuestion}
    # Never closed while the files are being replaced
    $c.form.add_FormClosing({ param($s, $e) if ($c.updating -and $c.form.Tag -ne 'updated') { $e.Cancel = $true } }.GetNewClosure())
    # (29/11, owner) This version is a pre-release (the mark its first start left, Invoke-KlbfPrereleaseClean):
    # Back to stable is offered once the check names the latest stable
    $c.installedPre = (Get-KlbfPrereleaseMark) -eq "$($c.version) prerelease"
    # (29/11, owner) A version picked on the Updates tab older than the newest (launcher\pinned-version.txt): a
    # newer one is still said beside the version, but Play stays Play (it was chosen on purpose)
    $pinFile = Join-Path (Get-KlbfLauncherDir) 'pinned-version.txt'
    $c.pinned = if (Test-Path -LiteralPath $pinFile) { [string](Get-Content -LiteralPath $pinFile -TotalCount 1) } else { '' }
    $uTick = New-Object System.Windows.Forms.Timer; $uTick.Interval = 500
    $uTick.add_Tick({
        if (-not $c.check.job.IsCompleted) { return }
        $uTick.Stop()
        # An install already started (Back to stable): its line and buttons stay as they are
        if ($c.updating) { return }
        # (27/11) The answer beside the version, whatever it is (never a popup)
        $r = try { @($c.check.ps.EndInvoke($c.check.job))[0] } catch { @{ state = 'unknown' } }
        if (-not $r) { $r = @{ state = 'unknown' } }
        $c.versionLabel.Text = & $fVer "$($c.version)$(if ($c.installedPre) { ' (pre-release)' })" $r
        if ($r.state -eq 'update' -and $r.update.tag) {
            & $fLine $c $r.update
            if ($c.pinned -eq $c.version) { $c.playIsUpdate = $false; $c.play.Text = 'Play'; $c.play.Enabled = & $fGameOk $c.gamePath }
        } elseif ($c.update.Visible -and $r.state -eq 'latest') {
            # Pre-releases unticked: the pre-release offered before is no longer
            $c.update.Visible = $false; $c.startNote.Visible = $true; & $c.placeMini
            $c.playIsUpdate = $false; $c.play.Text = 'Play'; $c.play.Enabled = & $fGameOk $c.gamePath
        }
        $c.checkNote.Text = switch ([string]$r.state) {
            'latest' { 'checked: you have the newest version' }
            'update' { "$($r.update.tag)$(if ($r.update.prerelease) { ' (pre-release)' }) available: Update, bottom left" }
            default { "couldn't check: offline, or GitHub refused (too many requests)" }
        }
        $c.stableInfo = $r.stable
        $c.backToStable.Visible = $c.backNote.Visible = [bool]($c.installedPre -and $r.stable -and $r.stable.tag -and $r.stable.tag -ne $c.version)
    }.GetNewClosure())
    $c.runCheck = { $c.checkNote.Text = "checking$([char]0x2026)"; $c.check = & $run 'Get-KlbfUpdateCheck $a -PreReleases $b' $c.version ([bool]$c.preReleases.Checked); $uTick.Start() }.GetNewClosure()
    $c.checkNow.add_Click({ if (-not $c.updating) { $uTick.Stop(); & $c.runCheck } }.GetNewClosure())
    # The channel changed (Updates tab or the small box): asked again, unless nothing was asked yet (check off)
    $c.preReleases.add_CheckedChanged({ if (-not $c.updating -and $c.check) { $uTick.Stop(); & $c.runCheck } }.GetNewClosure())
    if (-not $off) { & $c.runCheck }
    # The Update link and the Play button turned Update (Set-KlbfUpdateLine) both start it; Back to stable and
    # Install this version with their own question ($Text)
    $c.startUpdate = {
        param([string]$Text)
        $u = $c.updateInfo
        $ask = if ($c.confirm) { $c.confirm } else { { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Question') -eq 'Yes' } }
        if (-not $Text) { $Text = "Update KLBF Lab to $($u.tag)$(if ($u.prerelease) { ' (pre-release: untested, may crash)' })?`r`nThe zip is downloaded from GitHub and checked; your saves and settings are not touched. This window then opens again." }
        if (-not (& $ask $Text)) { return $false }
        $c.update.Enabled = $false; $c.play.Enabled = $false; $c.backToStable.Enabled = $false; $c.install.Enabled = $false; $c.updating = $true
        $c.status.Text = "Installing $($u.tag)$([char]0x2026)"
        $inst = & $run 'Install-KlbfUpdate $a $b' $u $dir
        $iTick = New-Object System.Windows.Forms.Timer; $iTick.Interval = 500
        $iTick.add_Tick((& $fTick $c $inst $iTick $fGameOk))
        $iTick.Start()
        $true
    }.GetNewClosure()
    # (29/11, owner) Back to stable: the latest stable installed over this pre-release, even with a lower number
    # (the same install as an update); the channel back to Stable only. Shaders: kept when its translator is the same.
    $c.backToStable.add_Click({
        $s = $c.stableInfo
        if (-not $s) { return }
        $was = $c.updateInfo; $c.updateInfo = $s
        if (& $c.startUpdate "Go back to the stable $($s.tag)?`r`nIt replaces this pre-release ($($c.version)); your saves and settings are kept, and pre-releases are no longer offered. The shaders are prepared again only if that version translates them differently. This window then opens again.") {
            $c.stableOnly.Checked = $true
        } else { $c.updateInfo = $was }
    }.GetNewClosure())
    $c.update.add_LinkClicked({
        param($s, $e)
        if ($e.Link.LinkData -eq 'notes') { & $c.openUrl $c.updateInfo.page; return }
        [void](& $c.startUpdate)
    }.GetNewClosure())

    # (29/11, owner) All versions: GitHub's list read a page at a time (Get-KlbfReleasePage) when the tab first
    # opens, never at start; the versions kept on this PC listed even offline. A refusal or no network: said, the
    # list keeps what it has, Try again asks the same page.
    $c.kept = @(Get-KlbfKeptVersions $dir); $c.histPage = 0
    & $fHist $c
    $hTick = New-Object System.Windows.Forms.Timer; $hTick.Interval = 300
    $hTick.add_Tick({
        if (-not $c.hist.job.IsCompleted) { return }
        $hTick.Stop()
        $r = try { @($c.hist.ps.EndInvoke($c.hist.job))[0] } catch { $null }
        if (-not $r) { $r = @{ state = 'offline'; text = "GitHub's list could not be read. Nothing was changed." } }
        if ($r.state -eq 'ok') {
            $c.releases = @(@($c.releases) + @($r.items)); $c.histPage++
            $c.loadMore.Text = 'Load older versions'; $c.loadMore.Visible = [bool]$r.more
            $c.histNote.Text = if (@($c.releases).Count -le 1) { "Only $(@($c.releases)[0].tag) so far: older versions are not offered (they have no Updates tab)." } else { 'Older versions than v26.11.11 are not offered (they have no Updates tab).' }
            if (-not @($c.releases).Count) { $c.histNote.Text = 'No version listed yet: older versions are not offered (they have no Updates tab).' }
        } else { $c.histNote.Text = $r.text; $c.loadMore.Text = 'Try again'; $c.loadMore.Visible = $true }
        $c.loadMore.Enabled = $true
        & $fHist $c
    }.GetNewClosure())
    $c.loadPage = { $c.loadMore.Enabled = $false; $c.histNote.Text = "Reading the list from GitHub$([char]0x2026)"; $c.hist = & $run 'Get-KlbfReleasePage $a' ($c.histPage + 1) $null; $hTick.Start() }.GetNewClosure()
    $c.loadMore.add_Click({ & $c.loadPage }.GetNewClosure())
    $c.tabs.add_SelectedIndexChanged({ if ($c.tabs.SelectedTab -eq $c.updatesPage -and -not $c.hist) { & $c.loadPage } }.GetNewClosure())
    if ($c.tabs.SelectedTab -eq $c.updatesPage) { & $c.loadPage }
    # Install this version: the same install as an update (going back allowed); one older than the newest listed
    # is pinned (Play stays Play when a newer one is found)
    $c.install.add_Click({
        $rel = & $fHistPick $c
        if (-not $rel -or $rel.tag -eq $c.version -or $c.updating) { return }
        $was = $c.updateInfo; $c.updateInfo = $rel
        if (& $c.startUpdate (& $fAsk $rel $c.version)) {
            $newest = @($c.releases | Where-Object { $c.histPre.Checked -or -not $_.prerelease } | Sort-Object { $_.ver } -Descending)[0]
            if ($newest -and $rel.ver -lt $newest.ver) { New-Item -ItemType Directory -Force -Path (Split-Path -Parent $pinFile) | Out-Null; Set-Content -LiteralPath $pinFile -Value $rel.tag -Encoding ascii }
            else { Remove-Item -LiteralPath $pinFile -ErrorAction SilentlyContinue }
        } else { $c.updateInfo = $was }
    }.GetNewClosure())
    $c.check
}

# (29/11) "Microsoft Windows 11 Pro (build 26200)" from the registry, as WMI's caption said it (WMI took seconds on
# some PCs before the window). The registry's name says Windows 10 on Windows 11: the build tells them apart.
function Get-KlbfWindowsName {
    try {
        $v = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        $name = [string]$v.ProductName
        if ([int]$v.CurrentBuild -ge 22000) { $name = $name -replace 'Windows 10', 'Windows 11' }
        "Microsoft $name (build $($v.CurrentBuild))"
    } catch { '' }
}

# Shows the window: @{ action = 'play'|'prepare'|'bench'; choice; benchPlayer; benchSave } or $null if closed.
function Show-KlbfMenu($Choice, [string]$ShaderStatus = '', [string]$Victory = '', [string]$Data = '', [string]$Game = '', [string]$Cache = '', [int]$Tab = 0) {
    $info = @{ victory = $Victory; data = $Data; game = $Game; cache = $Cache; windows = Get-KlbfWindowsName }
    Add-KlbfStartStep 'Windows version'
    # (v26.11.7, owner) No saves of ours yet: the other launchers' copied in first, said on the Saves tab
    $import = $null
    try {
        if (-not @(Get-KlbfSaves (Get-KlbfSavesRoot $Data)).Count) {
            $found = @(Find-KlbfOtherSaves (Get-KlbfOtherSaveRoots $Game))
            if ($found.Count) { $import = Import-KlbfOtherSaves $found $(if ($Data) { $Data } else { Join-Path (Get-KlbfHome) 'data' }) }
        }
    } catch { Add-KlbfLauncherLog "Saves of other launchers not copied: $_" }
    Add-KlbfStartStep 'other saves looked for'
    $hw = Get-KlbfHardware
    Add-KlbfStartStep 'hardware'
    # (v26.11.17) Runs wrote down pipelines since the last preparation: how many the last game compiled in play
    $cd = Get-KlbfCacheDir $Cache
    if (Test-KlbfWarmNeeded (Join-Path $cd 'pipelines\known-pipelines.bin') (Get-KlbfWarmMark $cd)) {
        $last = Get-ChildItem -LiteralPath (Get-KlbfLogDir) -Filter 'run-*.log' -File -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
        if ($last) { $info.compiled = Get-KlbfCompiledInPlay $last.FullName }
        Add-KlbfStartStep 'last game''s compiles read'
    }
    $m = New-KlbfMenuForm $Choice $hw $ShaderStatus $info
    Add-KlbfStartStep 'window built'
    $m.c.tabs.SelectedIndex = $Tab
    if ($import -and $import.copied) { $m.c.savesNote.Text = Get-KlbfImportNote $import $Game; Add-KlbfLauncherLog $m.c.savesNote.Text }
    # (27/11) Just updated (the older launcher set it before starting these new files)
    if ($env:KLBF_UPDATED) { $ShaderStatus = $env:KLBF_UPDATED; $m.c.status.Text = $ShaderStatus; $env:KLBF_UPDATED = $null }
    # (v10) The game ended with an error (play.ps1): said on the status line; the crash message's Report a bug or
    # Reset settings done once the window shows (Reset asks first)
    if ($env:KLBF_LAST_EXIT) { $ShaderStatus = $env:KLBF_LAST_EXIT; $m.c.status.Text = $ShaderStatus; $env:KLBF_LAST_EXIT = $null }
    $then = [string]$env:KLBF_CRASH_ACTION; $env:KLBF_CRASH_ACTION = $null
    if ($then -in 'report', 'reset') {
        $mc = $m.c
        $m.form.add_Shown({
                $b = if ($then -eq 'report') { $mc.tabs.SelectedTab = $mc.bug.Parent.Parent; $mc.bug } else { $mc.tabs.SelectedIndex = 2; $mc.resetSettings }
                # its Click handlers, as a click runs them (PerformClick needs the button already drawn)
                [System.Windows.Forms.Control].GetMethod('OnClick', [Reflection.BindingFlags]'NonPublic, Instance').Invoke($b, @([EventArgs]::Empty))
            }.GetNewClosure())
    }
    # (27/11) Updates: Start-KlbfUpdateCheck (installed only on its Update link)
    $dir = if ($Victory) { Split-Path -Parent $Victory } else { '' }
    if ($dir) { Repair-KlbfShortcut $dir }
    [void](Start-KlbfUpdateCheck $m $dir $Choice)
    Add-KlbfStartStep 'shortcut, update check started'
    # (27/11) A first start from the release zip: the official components fetched while the window is open, in a
    # runspace of this process. (29/11, owner) Once the window is shown: components.json read again from our
    # repository, every component of it checked (files hashed), and if any is missing, damaged, has a new version or
    # is no longer listed, the components window beside it says so with Install / Update / Repair / Remove (never a
    # silent download). Play waits for nothing: play.ps1 checks what this did not.
    $dir = if ($Victory) { Split-Path -Parent $Victory } else { '' }
    if ($dir) {
        $names = @((Get-KlbfComponentList).Keys); $gpu = [string]$hw.gpu
        $fJob = ${function:Start-KlbfComponentJob}; $fShow = ${function:Show-KlbfComponentProgress}; $fName = ${function:Get-KlbfComponentName}
        $checked = $script:KlbfComponentsChecked; $run = $script:KlbfComponentRun; $mc = $m.c; $form = $m.form
        $m.form.add_Shown({
                # (29/11, #251 #252) A closure made inside this one sees only its locals: copied here, else $checked is
                # $null in OnEnd ("Cannot index into a null array" at every tick once the download ends).
                $checked = $checked; $mc = $mc; $fName = $fName
                $job = & $fJob $names $dir $true $false $true
                $run.job = $job
                $null = & $fShow $job $form {
                    param($r)
                    foreach ($k in $r.Keys) { $checked[$k] = [bool]$r[$k] }
                    $bad = @($r.Keys | Where-Object { -not $r[$_] })
                    if ($bad) { $mc.status.Text = (@($bad | ForEach-Object { & $fName $_ }) -join ', ') + ' not installed: Play asks again when it needs it.' }
                }.GetNewClosure() $gpu
            }.GetNewClosure())
    }
    if ($script:KlbfShaderCheck) { $m.c.shaderJob = Start-KlbfShaderStatus $m.c $script:KlbfShaderCheck }
    Add-KlbfStartStep 'components checked'
    $m.form.add_Shown({ Add-KlbfStartStep 'window shown' })
    # KLBF_MEASURE=1: shown and closed at once (Show, not ShowDialog: an SSH session has no interactive desktop)
    if ($env:KLBF_MEASURE -eq '1') { $m.form.Show(); [System.Windows.Forms.Application]::DoEvents(); $m.form.Close(); return $null }
    [void]$m.form.ShowDialog()
    if (-not $m.form.Tag) { return $null }
    @{ action = [string]$m.form.Tag; choice = Get-KlbfFormChoice $m.c; benchPlayer = $m.c.benchPlayer; benchSave = $m.c.benchSave; benchWhere = $m.c.benchWhere }
}

# "You changed how the game is rendered..." with Prepare now / Later: $true for Prepare now.
function Confirm-KlbfPrepare([string]$Text) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'KLBF Lab'; Set-KlbfTheme $f; $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.StartPosition = 'CenterScreen'
    $f.ClientSize = New-Object System.Drawing.Size(420, 130)
    $l = New-Object System.Windows.Forms.Label; $l.Text = $Text; $l.SetBounds(16, 14, 388, 56); $f.Controls.Add($l)
    $now = New-Object System.Windows.Forms.Button; $now.Text = 'Prepare now'; $now.DialogResult = 'Yes'; $now.SetBounds(196, 84, 100, 30)
    $later = New-Object System.Windows.Forms.Button; $later.Text = 'Later'; $later.DialogResult = 'No'; $later.SetBounds(304, 84, 100, 30)
    Set-KlbfButton $now $true; Set-KlbfButton $later
    $f.Controls.AddRange(@($now, $later)); $f.AcceptButton = $now; $f.CancelButton = $later
    $f.ShowDialog() -eq 'Yes'
}

# (v10) A game that ended on its own with an error code within its first 60 s (not F10 / F11, not a bench): the
# settings window used to come back silently, so "the game window closes at once" said nothing.
function Test-KlbfEarlyCrash([int]$Code, [double]$Seconds, [bool]$Bench = $false) {
    -not $Bench -and $Code -notin 0, 10, 11 -and $Seconds -lt 60
}

# (v10) What the launcher says of such an end: the code and the two ways out.
function Get-KlbfCrashText([int]$Code, [double]$Seconds) {
    ("The game closed {0:0} s after it started, with error code {1} (0x{2:X8})." -f $Seconds, $Code, $Code) + "`r`n`r`n" +
    'Report a bug makes the report zip (logs, settings, this PC; paths hidden) and opens a new GitHub issue to drag it into. ' +
    'Settings kept from an older version can cause this: Reset settings puts a clean install''s back (your saves are kept).'
}

# (v10) The crash message with its buttons: 'report', 'reset', or '' (back to the settings). KLBF_NO_DIALOG=1: ''.
function Show-KlbfCrashChoice([string]$Text) {
    if ($env:KLBF_NO_DIALOG -eq '1') { return '' }
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $f = New-Object System.Windows.Forms.Form
        $f.Text = 'KLBF Lab'; Set-KlbfTheme $f; $f.FormBorderStyle = 'FixedDialog'; $f.TopMost = $true
        $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.StartPosition = 'CenterScreen'
        $f.ClientSize = New-Object System.Drawing.Size(460, 170)
        $l = New-Object System.Windows.Forms.Label; $l.Text = $Text; $l.SetBounds(16, 14, 428, 104); $f.Controls.Add($l)
        $b = foreach ($x in @(@('Report a bug', 'Yes', 16), @('Reset settings', 'No', 172), @('Back', 'Cancel', 328))) {
            $o = New-Object System.Windows.Forms.Button; $o.Text = $x[0]; $o.DialogResult = $x[1]; $o.SetBounds($x[2], 126, 116, 30); Set-KlbfButton $o ($x[1] -eq 'Yes'); $o
        }
        $f.Controls.AddRange(@($b)); $f.AcceptButton = $b[0]; $f.CancelButton = $b[2]
        switch ($f.ShowDialog()) { 'Yes' { 'report' } 'No' { 'reset' } default { '' } }
    } catch { '' }
}

# (v10) While the game runs: its window gone for 5 s while its process ($Parent's victory.exe child) stays (the
# title destroyed it without ending, seen 29/11 with a WM_CLOSE): that process and what it started are ended.
# A runspace of this process (no window); Stop-KlbfCloseWatch says whether it ended the game.
function Start-KlbfCloseWatch([int]$Parent = $PID) {
    $p = [powershell]::Create()
    $null = $p.AddScript("param(`$Parent)`nfunction Stop-KlbfTree {${function:Stop-KlbfTree}}`n" + {
            $id = 0; $had = $false; $gone = $null
            while ($true) {
                Start-Sleep -Milliseconds 1000
                # (#233) without CIM (Proton/Wine) the watch only waits
                if (-not $id) { $id = try { [int](@(Get-CimInstance Win32_Process -Filter "ParentProcessId = $Parent AND Name = 'victory.exe'" -ErrorAction Stop)[0].ProcessId) } catch { 0 }; if (-not $id) { continue } }
                $g = Get-Process -Id $id -ErrorAction SilentlyContinue
                if (-not $g) { return '' }
                if ($g.MainWindowHandle -ne [IntPtr]::Zero) { $had = $true; $gone = $null }
                elseif ($had -and -not $gone) { $gone = Get-Date }
                elseif ($gone -and ((Get-Date) - $gone).TotalSeconds -ge 5) { $null = Stop-KlbfTree $id; return 'ended' }
            }
        }.ToString()).AddArgument($Parent)
    @{ ps = $p; job = $p.BeginInvoke() }
}

# (v10) The watch stopped: $true when it ended the game (the window was gone, the process stayed).
function Stop-KlbfCloseWatch($Watch) {
    if (-not $Watch) { return $false }
    $ended = $false
    # It sees the game gone within a second (or is still ending it): waited for that long
    try { if ($Watch.job.AsyncWaitHandle.WaitOne(3000)) { $ended = @($Watch.ps.EndInvoke($Watch.job)) -contains 'ended' } else { $Watch.ps.Stop() } } catch {}
    $Watch.ps.Dispose()
    $ended
}

# Progress of `victory shaders` from its lines: "N shaders found in <file>" (the total, summed over files),
# "N shaders in the cache, S s" every 1000. @{ total; done } updated in place.
function Update-KlbfPrepareProgress($State, [string]$Line) {
    if ($Line -match '^(\d+) shaders found in ') { $State.total += [int]$Matches[1] }
    elseif ($Line -match '^(\d+) shaders in the cache') { $State.done = [int]$Matches[1] }
}

# (27/11) Progress of `victory warm` from its lines: "... ; M to make, J processes" (the total), "N of M, S s"
# every 100. @{ total; done } updated in place.
function Update-KlbfWarmProgress($State, [string]$Line) {
    if ($Line -match '; (\d+) to make, \d+ processes') { $State.total = [int]$Matches[1] }
    elseif ($Line -match '^(\d+) of (\d+), \d+ s') {
        $State.done = [int]$Matches[1]; $State.total = [int]$Matches[2]
        # (29/11) Pipelines whose DXIL is the same byte for byte as one made before: not compiled again
        if ($Line -match ', (\d+) reused$') { $State.reused = [int]$Matches[1] }
    }
    elseif ($Line -match '^\d+ compiled \(\d+ reused\)$') { $State.summary = $Line }
    # (#276) A pipeline whose process ended, or the step stopped: the first ones (and the stop) go to
    # launcher.log through $State.note, so a report says why the count stood still
    elseif ($Line -match '^(pipeline \d+ \S+: |stopped: )') {
        $State.ended++
        if ($State.ended -le 3 -or $Line -like 'stopped: *') { $State.note = $Line }
    }
}

# (29/11) The progress line: "Preparing pipelines: 300 of 5000, 20 to compile (280 reused)".
function Get-KlbfPrepareLine([string]$What, $State) {
    $t = '{0}: {1} of {2}' -f $What, $State.done, $State.total
    if ($State.reused) { $t += ', {0} to compile ({1} reused)' -f [math]::Max(0, $State.total - $State.reused), $State.reused }
    $t
}

# The overall bar (0..1000) from the phases' weights, the phase running and how far it is (0..1).
function Get-KlbfPrepareBar([double[]]$Weights, [int]$Phase, [double]$Fraction) {
    $sum = ($Weights | Measure-Object -Sum).Sum
    if ($sum -le 0) { return 0 }
    $before = if ($Phase -gt 0) { ($Weights[0..($Phase - 1)] | Measure-Object -Sum).Sum } else { 0 }
    [int][math]::Round(1000 * ($before + $Weights[$Phase] * [math]::Min(1.0, [math]::Max(0.0, $Fraction))) / $sum)
}

# A process and every process it started (victory's workers, theirs too), ended: the whole tree is listed
# first (a child outlives its parent), then each ended. The number still running after up to 3 s (0: all gone).
function Stop-KlbfTree([int]$Id) {
    try {
        $all = @(Get-CimInstance Win32_Process -ErrorAction Stop | Select-Object ProcessId, ParentProcessId)
    } catch {
        # PowerShell 7 exposes Parent without CIM. A process may already have exited.
        $all = @(foreach ($p in (Get-Process -ErrorAction SilentlyContinue)) {
            try {
                if ($parent = $p.Parent) { [pscustomobject]@{ ProcessId = $p.Id; ParentProcessId = $parent.Id } }
            } catch {}
        })
    }
    $tree = New-Object System.Collections.Generic.List[int]
    $tree.Add($Id)
    for ($i = 0; $i -lt $tree.Count; $i++) {
        foreach ($p in $all) { if ($p.ParentProcessId -eq $tree[$i] -and -not $tree.Contains([int]$p.ProcessId)) { $tree.Add([int]$p.ProcessId) } }
    }
    foreach ($p in $tree) { Stop-Process -Id $p -Force -ErrorAction SilentlyContinue }
    $left = $tree
    for ($t = 0; $t -lt 30; $t++) {
        $left = @($tree | Where-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue })
        if (-not $left) { return 0 }
        Start-Sleep -Milliseconds 100
    }
    $left.Count
}

# (27/11) The whole preparation in one window, from 0 to done, before Play or the bench: 1. translating the
# shaders (`victory shaders <rpf>`, unless -NoTranslate), 2. making the pipelines of earlier runs
# (`victory warm` and its workers, when $Book exists). One bar (translation 30 %, pipelines 70 %), the step
# and its count under it; Cancel ends every worker. $true when the translation finished (or was not asked).
# (27/11) Whether the pipelines step has anything to make: the book ($Book, what runs wrote down) changed
# since the last finished pipelines step ($Mark, written then). Without it the step ran at every start from
# the window, Play and the bench alike ("prepared again"); the bench and Play share one cache and one stamp.
function Test-KlbfWarmNeeded([string]$Book, [string]$Mark) {
    if (-not (Test-Path -LiteralPath $Book)) { return $false }
    if (-not (Test-Path -LiteralPath $Mark)) { return $true }
    (Get-Item -LiteralPath $Book).LastWriteTimeUtc -gt (Get-Item -LiteralPath $Mark).LastWriteTimeUtc
}

# The mark of the last finished pipelines step, in the cache.
function Get-KlbfWarmMark([string]$Cache) { Join-Path $Cache 'pipelines\warmed.txt' }
function Set-KlbfWarmed([string]$Cache) {
    $m = Get-KlbfWarmMark $Cache
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $m) | Out-Null
    Set-Content -LiteralPath $m -Value (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') -Encoding ascii
}

# (27/11) The preparation's steps: translating (unless $NoTranslate), then the pipelines whenever earlier runs
# wrote some down ($Book). Nothing else (display mode, bench) changes them. A first start has no book yet: its
# pipelines are written down while it plays and made here from the next start.
function Get-KlbfPreparePhases([string]$Rpf, [string]$Book = '', [switch]$NoTranslate) {
    $phases = @()
    if (-not $NoTranslate) { $phases += @{ args = 'shaders "' + $Rpf + '"'; weight = 0.3; what = 'Translating shaders'; parse = ${function:Update-KlbfPrepareProgress} } }
    if ($Book -and (Test-Path -LiteralPath $Book)) { $phases += @{ args = 'warm'; weight = 0.7; what = 'Preparing pipelines'; parse = ${function:Update-KlbfWarmProgress} } }
    $phases
}

# $Note: the head line instead of the usual one (a pre-release's first preparation).
function Show-KlbfPrepare([string]$Victory, [string]$Rpf, [string]$Book = '', [switch]$NoTranslate, [string]$Note = '') {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $phases = @(Get-KlbfPreparePhases $Rpf $Book -NoTranslate:$NoTranslate)
    if (-not $phases) { return $true }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'KLBF Lab'; Set-KlbfTheme $f; $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox = $false; $f.MinimizeBox = $false; $f.StartPosition = 'CenterScreen'
    $f.ClientSize = New-Object System.Drawing.Size(460, 140)
    $head = New-Object System.Windows.Forms.Label; $head.Text = if ($Note) { $Note } else { 'Preparing the game (once per build; Play starts when it is done)...' }; $head.SetBounds(16, 12, 428, 20)
    $bar = New-Object System.Windows.Forms.ProgressBar; $bar.SetBounds(16, 38, 428, 22); $bar.Maximum = 1000
    $last = New-Object System.Windows.Forms.Label; $last.SetBounds(16, 66, 428, 20)
    $cancel = New-Object System.Windows.Forms.Button; $cancel.Text = 'Cancel'; $cancel.SetBounds(344, 98, 100, 30)
    Set-KlbfButton $cancel
    $f.Controls.AddRange(@($head, $bar, $last, $cancel))
    $st = @{ i = 0; total = 0; done = 0; read = $null; ok = $true; p = $null; cancelled = $false }
    $weights = [double[]]@($phases | ForEach-Object { $_.weight })
    $fBar = ${function:Get-KlbfPrepareBar}; $fStop = ${function:Stop-KlbfTree}; $fLine = ${function:Get-KlbfPrepareLine}
    $logPhase = ${function:Add-KlbfLauncherLog}
    $start = {
        $ph = $phases[$st.i]
        $psi = New-Object System.Diagnostics.ProcessStartInfo($Victory)
        $psi.Arguments = $ph.args
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $st.total = 0; $st.done = 0; $st.reused = 0; $st.summary = ''; $st.ended = 0; $st.note = ''
        $st.p = [System.Diagnostics.Process]::Start($psi)
        & $logPhase "$($ph.what) started (PID $($st.p.Id))"
        $null = $st.p.StandardError.ReadToEndAsync()
        $st.read = $st.p.StandardOutput.ReadLineAsync()
        $last.Text = "$($ph.what)..."
    }.GetNewClosure()
    $timer = New-Object System.Windows.Forms.Timer; $timer.Interval = 200
    $timer.add_Tick({
        $ph = $phases[$st.i]
        while ($st.read -and $st.read.IsCompleted) {
            $line = $st.read.Result
            if ($null -eq $line) { $st.read = $null; break }
            & $ph.parse $st $line
            if ($st.note) { & $logPhase "$($ph.what): $($st.note)"; $st.note = '' }
            $st.read = $st.p.StandardOutput.ReadLineAsync()
        }
        $frac = if ($st.total -gt 0) { $st.done / $st.total } else { 0 }
        $bar.Value = & $fBar $weights $st.i $frac
        if ($st.total -gt 0) { $last.Text = & $fLine $ph.what $st }
        if (-not $st.read -and $st.p.HasExited) {
            if ($st.summary) { & $logPhase "$($ph.what): $($st.summary)" }
            if ($st.p.ExitCode -ne 0) {
                $progress = if ($st.total -gt 0) { "$($st.done) of $($st.total)" } else { 'no progress reported' }
                & $logPhase ('{0} (PID {1}) exited with 0x{2:X8} ({3})' -f $ph.what, $st.p.Id, $st.p.ExitCode, $progress)
            }
            # The translation must succeed; pipelines left over are made while playing.
            if ($ph.args -ne 'warm' -and $st.p.ExitCode -ne 0) { $st.ok = $false }
            if ($st.ok -and $st.i + 1 -lt $phases.Count) { $st.i++; & $start } else { $st.finished = $st.ok; $bar.Value = 1000; $f.Close() }
        }
    }.GetNewClosure())
    $cancel.add_Click({ $st.cancelled = $true; $st.ok = $false; $f.Close() }.GetNewClosure())
    $f.add_Shown({ & $start; $timer.Start() }.GetNewClosure())
    $f.add_FormClosing({ $timer.Stop(); if ($st.p -and -not $st.p.HasExited) { & $fStop $st.p.Id } }.GetNewClosure())
    [void]$f.ShowDialog()
    # (v26.11.8, owner) Done only when the last step ended: the window's X (or Alt+F4) mid-way is a Cancel too, never
    # a game on shaders half prepared; the next Play goes on where it stopped (cached shaders, warm's only-new pipelines).
    [bool]$st.finished
}
