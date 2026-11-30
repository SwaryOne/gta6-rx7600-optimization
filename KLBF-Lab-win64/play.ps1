# KLBF Lab: starts the title in Profile X with the settings of Op-lite/victory-scarlett's
# scripts\play-scarlett.ps1 (same set; only the cache and save folders are KLBF Lab's own).
#
#   .\play.ps1 -Game 'D:\Games\MyDump'
#
# Started with no settings switch, a setup window asks how to play (profile, upscaler and preset, output,
# frame generation; saved profiles) on the first start, and the choice is reused on later starts without it.
# -Setup (or holding Shift while it starts) opens it again. -NoMenu skips it (the saved choice, else the
# default: Profile X, FSR 4 Performance, 3840x2160, frame generation, hooks and texture trim). Any switch
# below but -Game, -Build, -Victory, -Cache, -Data and -FfxDir skips it too and runs exactly what is asked.
# -PrintEnv prints what would be run (settings and environment) and stops, without starting anything.
#
# -Game        your own dump: the folder with game_scarlett_master.exe (or that file itself).
#              Remembered in game-folder.txt next to the repository's README, so later starts need no -Game.
# -Build       diag (default: the build all measurements are of) or release
# -Victory     another victory.exe than target\<Build>\victory.exe
# -Cache       shader and pipeline caches (default: Saved Games\KLBF Lab\cache). A first run fills them
#              and is slow; faces can be missing in that first run and are right from the second.
# -Data        saves (default: Saved Games\KLBF Lab\data)
# -RayTracing  the title's own ray tracing (VICTORY_BVH_BUILDER=1): better light, much slower. Off by default.
# -Fsr        Profile S with AMD FSR 4 (the title's own upscaler, sent to the PC's FSR DLL in -FfxDir).
# -FsrX       Profile X with AMD FSR 4 (KLBF_X_FSR=1): the title is made to use its FidelityFX path, sent to
#              the PC's FSR DLL in -FfxDir. -FsrQuality quality (default, 1/1.5 of the output) | balanced (1/1.7)
#              | performance (1/2) | ultraperformance (1/3), AMD's presets. -Output 2560x1440 sets the title's output (one of its modes; 3840x2160 without).
# -FrameGen    AMD FSR frame generation on top (KLBF_FRAMEGEN=1), with -FsrX or -Fsr only: two frames shown per
#              real one. AMD recommends a base of 60 fps; at ~16 real fps it adds latency and artifacts.
# -Dlss        NVIDIA DLSS Super Resolution in place of AMD FSR's upscale (KLBF_DLSS=1), with -FsrX or -Fsr:
#              GeForce RTX. -DlssFrames 2..6 NVIDIA DLSS frame generation instead of AMD's (KLBF_DLSS_FG): frames
#              shown per real one, 2 on RTX 40/50, 3 and more on RTX 50 (no more than the driver makes).
#              NVIDIA Streamline 2.14.16 is fetched once into streamline\ beside victory.exe from NVIDIA's
#              GitHub release (276 MB, SHA-256 checked). Whatever cannot run on this PC falls back to AMD FSR.
#              -DlssModel 4.5 | 4 | 3.7: the DLSS model (KLBF_DLSS_MODEL).
# -Xess        Intel XeSS in place of AMD FSR's upscale (KLBF_UPSCALER=xess), with -FsrX or -Fsr. -XessFrames 2..4: Intel
#              XeSS frame generation (KLBF_FG=xess2..4). -FsrVersion 4 | 3.1 | 2: the FSR version (KLBF_FSR_VERSION).
#              (v26.11.7) KLBF_UPSCALER (title|fsr|xess|dlss), KLBF_UPSCALE_PRESET (-FsrQuality, native and
#              ultraquality too) and KLBF_FG (fsr, xess2..4, dlss2..6) are set on every start for the engine.
# -Adapter     the graphics card to run on, its exact name (KLBF_ADAPTER).
# -FpsCap      30, 40, 60, 90, 120, 144, 165 or 240: a cap of the frames shown (KLBF_FPS_CAP); with frame
#              generation the title renders the cap divided by its multiplier.
# -LowLatency  reflex, xell or antilag: the card maker's low latency (KLBF_LOW_LATENCY=1; NVIDIA Reflex through
#              Streamline, Intel XeLL through the XeSS kit, each fetched once like DLSS and XeSS; AMD Radeon Anti-Lag 2
#              through AMD's driver). Less delay from the pad to the
#              screen, no more frames.
# -FfxDir      the folder with AMD's signed FidelityFX DLLs (SDK 2.4.0, FSR 4.1.2). Default: ffx\ beside
#              victory.exe, fetched there once from AMD's GitHub (hash-checked). Without them FSR is turned off: the built-in upscaler is used.
# -Bench      KLBF Lab Bench BM-v1 (5 min, hands-off; any save, your most recent one): Continue pressed for you.
#              -BenchPlayer <GitHub login> names you on the card (else anonymous).
#              -BenchLength Short (5 min, the board's test) | Medium (15) | Long (30) | Marathon (60), or the minutes: -BenchLength 60. Same place, longer.
# -AutoStart   presses through the start screens by itself, for a fresh start with no save
# -SkipMovies  skips the opening movies (off by default): all or open (none opens), end (each jumps to its
#              last frame), fast (decoded without waiting). VICTORY_SKIP_MOVIES, by zocram4cc.
# -NoProbeRays the base's picture with ray tracing off: bushes, trees and palms glow violet. By default the
#              title's light probes are activated and every ray misses, as with an empty ray-tracing
#              structure (no cost measured); the first start after a change of this re-translates shaders.
# -Hooks       with the memory hooks: faster, but they can show a few small textures with old contents for a
#              moment. Off by default until that is fixed.
# -TexTrim     KLBF_TEX_TRIM=1: pool pages of textures whose card copy is alive are given back while RAM is low
#              (needs -Hooks).
# -Tout        everything at once, for a test: -FsrX (quality unless -FsrQuality), -FrameGen, -Hooks and -TexTrim,
#              with the DLLs of -FfxDir. Each switch stays usable alone for A/B.
# -HeapSkip (KLBF_HEAP_SKIP=1, -HeapSkipVerify adds KLBF_HEAP_SKIP_VERIFY=1), -RebarUpload (KLBF_REBAR_UPLOAD=1),
#              -RefreshCoalesce (KLBF_REFRESH_COALESCE=1), -PagePool (VICTORY_PAGE_POOL=1), -Safe8GB (KLBF_8GB_SAFE=1),
#              -EmergencyReclaim (KLBF_EMERGENCY_RECLAIM=1): the low-end beta's
#              experimental switches (Settings, Experimental tab), untested, each off unless given.
# -Memory light|verylight  (Memory Light, from VIctory-LITE) the lot of Get-KlbfMemoryEnv: idle memory goes back
#              sooner (light, 16 GB of RAM; with #226's lot: copies and windows go when the game unmaps them, and
#              the emergency reclaim); verylight (8 GB) adds smaller budgets and capped world textures.
# -LowPerf     (29/11) the Low performance preset's lot (Get-KlbfLowPerfEnv): the title's render scale on Profile S,
#              detail distance, small object culling, vehicle detail and shadow size lowered. Off unless given.
# -NoPrecompile  skip the step below
# -OnlyPrecompile  do the step below and stop, without starting the game
# -More        other settings, last word: -More @{ VICTORY_LOG = 'warn' }
#
# Before the game starts, the game's shaders are translated ahead (victory.exe shaders <shaders.rpf>) whenever
# that is needed: on the first start, after a new build of victory.exe, and after a change of a setting that
# changes the translation (-RayTracing, -NoProbeRays). It takes a few minutes and is remembered in the cache
# folder, so later starts go straight to the game. Without it the first session translates while playing:
# slow, and faces can be drawn wrong for that session.
#
# Run it from a normal window, not as administrator.
param(
    [string]$Game = '',
    [ValidateSet('diag', 'release')][string]$Build = 'diag',
    [string]$Victory = '',
    [string]$Cache = '',
    [string]$Data = '',
    [switch]$RayTracing,
    [switch]$Fsr,
    [switch]$FsrX,
    [switch]$FrameGen,
    [switch]$Dlss,
    [ValidateSet(0, 2, 3, 4, 5, 6)][int]$DlssFrames = 0,
    [ValidateSet('', '4.5', '4', '3.7')][string]$DlssModel = '',
    [switch]$Xess,
    [ValidateSet(0, 2, 3, 4)][int]$XessFrames = 0,
    [ValidateSet('', '4', '3.1', '2')][string]$FsrVersion = '',
    [ValidateSet(0, 30, 40, 60, 90, 120, 144, 165, 240)][int]$FpsCap = 0,
    [ValidateSet('', 'reflex', 'xell', 'antilag')][string]$LowLatency = '',
    [ValidateSet('native', 'ultraquality', 'quality', 'balanced', 'performance', 'ultraperformance')][string]$FsrQuality = 'quality',
    [ValidateSet('', '1280x720', '1664x936', '1920x1080', '2560x1080', '2560x1440', '3840x1080', '3440x1440', '3840x1600', '5120x1440', '3840x2160', '5120x2160')][string]$Output = '',
    [string]$Adapter = '',
    [string]$FfxDir = '',
    [switch]$AutoStart,
    [switch]$Bench,
    [string]$BenchPlayer = 'anonymous',
    [ValidateSet('Short', 'Medium', 'Long', 'Marathon', '5', '15', '30', '60')]
    [string]$BenchLength = 'Short',
    [ValidateSet('open', 'end', 'fast', 'all')][string]$SkipMovies = '',
    [switch]$NoProbeRays,
    [switch]$ProbeRays,
    [switch]$Hooks,
    [switch]$NoHooks,
    [switch]$TexTrim,
    [switch]$HeapSkip,
    [switch]$HeapSkipVerify,
    [switch]$RebarUpload,
    [switch]$RefreshCoalesce,
    [switch]$PagePool,
    [switch]$Safe8GB,
    [switch]$EmergencyReclaim,
    [ValidateSet('', 'normal', 'light', 'verylight')][string]$Memory = '',
    [switch]$LowPerf,
    [switch]$Tout,
    [switch]$NoPrecompile,
    [switch]$OnlyPrecompile,
    [hashtable]$More = @{},
    [switch]$Setup,
    [switch]$NoMenu,
    [switch]$PrintEnv,
    [switch]$Quick,
    [switch]$Cancelled,
    [switch]$SkipShaderCheck
)
$klbfPsReady = Get-Date
$ErrorActionPreference = 'Stop'
# Started from PowerShell 7 (a terminal, a script, a tool), Windows PowerShell 5.1 inherits PS7's module
# folders in PSModulePath and then cannot load Microsoft.PowerShell.Utility/Archive: Get-FileHash and
# Expand-Archive are "not recognized" and the launcher stops at its first file check. Use 5.1's own folders.
if ($PSVersionTable.PSEdition -eq 'Desktop' -and $env:PSModulePath -match '\\PowerShell\\7|\\powershell\\Modules') {
    $env:PSModulePath = @((Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Modules'),
        (Join-Path $env:ProgramFiles 'WindowsPowerShell\Modules'), (Join-Path $PSHOME 'Modules')) -join ';'
}
function Show-KlbfErrorMessage([string]$msg, [switch]$Dialog) {
    Write-Host $msg
    if ($Dialog -and $env:KLBF_NO_DIALOG -ne '1') {
        $shown = $false
        try {
            Add-Type -AssemblyName System.Windows.Forms
            # DefaultDesktopOnly: in front of every window, even from a hidden process
            $null = [System.Windows.Forms.MessageBox]::Show($msg, 'KLBF Lab', 'OK', 'Error', 'Button1', 'DefaultDesktopOnly'); $shown = $true
        } catch {}
        # Constrained language (AppLocker, WDAC) allows no WinForms: Windows' own popup (16 error, 4096 on top)
        if (-not $shown) { try { $null = (New-Object -ComObject WScript.Shell).Popup($msg, 0, 'KLBF Lab', 4112) } catch {} }
    }
}

# (27/11) Started hidden (KLBF Lab.cmd, the shortcut), a failure showed nothing: any error that stops
# this script is written to Saved Games\KLBF Lab\logs\launcher-error.txt with what helps to understand it
# (PowerShell's version, execution policy, language mode, files still carrying the internet mark), and shown
# in a message box in front of everything. Self-contained: it works even if launcher-menu.ps1 does not load.
# Exit code 3: said already. KLBF_NO_DIALOG=1: no box (tests).
trap {
    $err = $_
    $file = ''
    try {
        $home_ = if ($env:KLBF_HOME) { $env:KLBF_HOME } else { Join-Path $env:USERPROFILE 'Saved Games\KLBF Lab' }
        $dir = Join-Path $home_ 'logs'
        $marked = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -ErrorAction SilentlyContinue | Where-Object { Get-Item -LiteralPath $_.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue } | ForEach-Object { $_.Name })
        $policy = try { "$(Get-ExecutionPolicy) (this process: $(Get-ExecutionPolicy -Scope Process))" } catch { 'unknown' }
        $text = @(
            "KLBF Lab could not start ($(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))"
            "Error: $err"
            "Where: $($err.InvocationInfo.ScriptName):$($err.InvocationInfo.ScriptLineNumber)"
            "PowerShell: $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
            "Execution policy: $policy"
            "Language mode: $($ExecutionContext.SessionState.LanguageMode)"
            "Files with the internet mark: $(if ($marked) { $marked -join ', ' } else { 'none' })"
            "Windows: $([Environment]::OSVersion.Version)"
            "Folder: $PSScriptRoot"
        ) -join "`r`n"
        if ($env:USERPROFILE) { $text = $text.Replace($env:USERPROFILE, '%USERPROFILE%') }
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $file = Join-Path $dir 'launcher-error.txt'
        Set-Content -LiteralPath $file -Value $text -Encoding utf8
    } catch {}
    $msg = "KLBF Lab could not start:`r`n`r`n$err`r`n`r`n" + $(if ($file) { "Details: $($file.Replace($env:USERPROFILE, '%USERPROFILE%'))`r`n(attach it to a bug report)" } else { '' })
    Show-KlbfErrorMessage $msg -Dialog
    exit 3
}
. (Join-Path $PSScriptRoot 'launcher-menu.ps1')
Add-KlbfStartStep 'PowerShell ready' $klbfPsReady
Add-KlbfStartStep 'scripts loaded'
if (-not $env:KLBF_LAUNCHER_DIR) { $null = Set-KlbfAppId }
# (27/11) This folder's files without the internet mark of an extracted zip (silent)
Unblock-KlbfFolder $PSScriptRoot
Add-KlbfStartStep 'app id, files unblocked'
# (27/11) First start with the Saved Games home: the older AppData folder's saves, settings, backups and
# cache are COPIED into it once (the older folder is left as it was).
if (-not $PrintEnv -and -not (Test-Path -LiteralPath (Get-KlbfHome))) {
    try { $moved = Move-KlbfOldData; if ($moved) { Write-Host $moved } } catch { Write-Warning "Older KLBF Lab folder not copied: $_" }
}
# (v10) Started without -Victory (right-click, Run with PowerShell, as the README says): the release folder's own
# victory.exe, beside this script, before target\<Build> (a source checkout has none here). The update check and
# the shaders' status follow it.
if (-not $Victory -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'victory.exe') -PathType Leaf)) { $Victory = Join-Path $PSScriptRoot 'victory.exe' }
# The setup window's choice (launcher-menu.ps1), only when no settings switch is given.
$menuAction = ''
$passOn = @{}
foreach ($k in 'Game', 'Build', 'Victory', 'Cache', 'Data', 'FfxDir', 'SkipShaderCheck') { if ($PSBoundParameters.ContainsKey($k)) { $passOn[$k] = $PSBoundParameters[$k] } }
$notSettings = @($passOn.Keys) + @('Setup', 'NoMenu', 'PrintEnv', 'Quick', 'Cancelled', 'SkipShaderCheck')
$explicit = @($PSBoundParameters.Keys | Where-Object { $_ -notin $notSettings })
# (29/11) First start of a pre-release: marked (Back to stable); its shader cache cleared once only with
# KLBF_PRERELEASE_CLEAN=1, before the window says whether shaders are ready (by default kept: checked by content)
if (-not $PrintEnv) {
    try { if ((Invoke-KlbfPrereleaseClean (Get-KlbfVersion $PSScriptRoot) $Cache $PSScriptRoot) -eq 'cleared') { Write-Host 'Pre-release: shader cache cleared, the shaders are prepared from scratch.' } }
    catch { Write-Warning "Shader cache not cleared for the pre-release (tried again next start): $_" }
}
if (-not $explicit) {
    $settingsFile = Join-Path (Get-KlbfLauncherDir) 'settings.json'
    # (v10) First start of a new version: the risky launch options kept from an older one taken out (logged)
    if (-not $PrintEnv) { try { $cleaned = Update-KlbfLaunchOptionsForVersion (Get-KlbfVersion $PSScriptRoot) $settingsFile; if ($cleaned) { Write-Host $cleaned } } catch { Write-Warning "Launch options not checked: $_" } }
    $choice = Read-KlbfSettings $settingsFile
    $ask = -not $NoMenu -and -not $PrintEnv -and ($Setup -or -not $choice -or (Test-KlbfShift))
    Add-KlbfStartStep 'settings read'
    # (27/11) No settings yet: the window starts from the setting that works for everyone (built-in upscaler,
    # output fitting the screen); -NoMenu keeps the owner's setting, so scripts and benches are unchanged
    if (-not $choice) { $choice = if ($ask) { try { Get-KlbfUniversal (Get-KlbfHardware) } catch { Get-KlbfDefaults } } else { Get-KlbfDefaults }; Add-KlbfStartStep 'first settings (hardware)' }
    if ($ask) {
        # One line on the shaders: prepared for this build or not (the window's choices do not change them).
        $status = ''
        try {
            $v = if ($Victory) { $Victory } else { Join-Path $PSScriptRoot "target\$Build\victory.exe" }
            $m = Join-Path (Get-KlbfCacheDir $Cache) 'scarlett-shaders-ahead.txt'
            # (29/11) A victory.exe whose fingerprint is not known yet: asked once the window is open (Start-KlbfShaderStatus)
            $later = (Test-Path -LiteralPath $m) -and -not $Cancelled -and (Test-Path -LiteralPath $v) -and $null -eq (Get-KlbfTranslatorId $v -CachedOnly)
            if ($later) { $script:KlbfShaderCheck = @{ victory = $v; build = $Build; mark = $m } }
            $ready = -not $later -and (Test-Path -LiteralPath $m) -and ((Get-Content -LiteralPath $m -TotalCount 1) -eq (Get-KlbfShaderStamp $v $Build '1' ''))
            $status = if ($later) { "Shaders: checking$([char]0x2026)" } elseif ($Cancelled) { "Preparation cancelled $([char]0x2014) shaders not ready (Play will offer it again)." } elseif ($ready) { 'Shaders: ready for this build.' } else { 'Shaders: not prepared yet (Play prepares them first).' }
        } catch {}
        Add-KlbfStartStep 'shader status'
        $known = if ($Game) { $Game } elseif (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'game-folder.txt')) { (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'game-folder.txt') -TotalCount 1).Trim() } else { '' }
        $picked = Show-KlbfMenu $choice $status $v $(if ($Data) { $Data } else { Join-Path (Get-KlbfHome) 'data' }) $known $Cache $(if ($Quick) { 2 } else { 0 })
        if (-not $picked) { exit 0 }
        $choice = $picked.choice; $menuAction = $picked.action
        Save-KlbfSettings $choice $settingsFile
        # (27/11) Updated: the settings window again, from the new files of this folder
        if ($menuAction -eq 'updated') { & $PSCommandPath -Setup @passOn; exit $LASTEXITCODE }
        # (27/11) Once, after the first setup: a desktop shortcut for this build
        if ($menuAction -eq 'play') {
            # (27/11) What came of it is said and logged (a failure is asked again at the next start)
            $made = try { Invoke-KlbfShortcutOffer (Get-KlbfShortcutSpec $PSScriptRoot $Victory) { param($t) [System.Windows.Forms.MessageBox]::Show($t, 'KLBF Lab', 'YesNo', 'Question') -eq 'Yes' } } catch { "Desktop shortcut not created: $_" }
            if ($made) {
                Write-Host $made; Add-KlbfLauncherLog $made
                # (29/11, owner) "Desktop shortcut created." is not shown in a box any more (one click for nothing); a failure still is
                if ($made -like '*not created*') { try { $null = [System.Windows.Forms.MessageBox]::Show($made, 'KLBF Lab', 'OK', 'Warning') } catch {} }
            }
        }
    }
    # "Run benchmark": the player's settings and -Bench (-BenchPlayer from the bench window)
    $switches = if ($menuAction -eq 'bench') { Get-KlbfBenchSwitches $choice $picked.benchPlayer } else { Get-KlbfSwitches $choice }
    foreach ($kv in $switches.GetEnumerator()) { Set-Variable -Name $kv.Key -Value $kv.Value }
    # The game folder chosen in the window, unless -Game says another
    if (-not $PSBoundParameters.ContainsKey('Game') -and $choice.game) { $Game = $choice.game }
}
if ($Tout) { $FsrX = [switch]$true; $FrameGen = [switch]$true; $Hooks = [switch]$true; $TexTrim = [switch]$true }
$root = $PSScriptRoot
$remembered = Join-Path $root 'game-folder.txt'

if (-not $Game -and (Test-Path -LiteralPath $remembered)) { $Game = (Get-Content -LiteralPath $remembered -TotalCount 1) }
if (-not $Game) { throw "Say where your dump is: .\play.ps1 -Game 'D:\Games\MyDump'" }
$Game = $Game.Trim().Trim('"')
if ((Test-Path -LiteralPath $Game -PathType Leaf) -and $Game.EndsWith('.exe')) { $Game = Split-Path -Parent $Game }
$exe = Join-Path $Game 'game_scarlett_master.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "No game_scarlett_master.exe in $Game. -Game is the folder of your dump." }
Set-Content -LiteralPath $remembered -Value $Game -Encoding utf8

if (-not $Victory) { $Victory = Join-Path $root "target\$Build\victory.exe" }
if (-not (Test-Path -LiteralPath $Victory -PathType Leaf)) {
    throw "No $Victory. Build it first: cargo build --profile diag -p victory --features diagnostics --locked"
}
# The exe asks for the DirectX 12 Agility SDK 1.620.2 in D3D12\ beside it (Windows' own runtime is older).
# The release zip and a source build have no such folder: fetched once from Microsoft's NuGet package
# (27/11, #82), hash-checked (Install-KlbfComponent).
$buildDir = Split-Path -Parent $Victory
# (29/11) Confirm-KlbfComponents: checked against its manifest, else fetched in the progress window (never silent).
if (-not (Confirm-KlbfComponents agility $buildDir).agility) { throw 'The DirectX 12 Agility SDK could not be downloaded (offline, or the file did not match). Connect to the internet and start KLBF Lab again.' }
# (27/11) AMD FSR: ffx\ beside the exe, fetched once from AMD's GitHub (hash-checked). Offline or a mismatch:
# FSR and frame generation off, the built-in upscaler used, and said.
if (-not $FfxDir) {
    $FfxDir = Join-Path $buildDir 'ffx'
    # (29/11, #264) No fallback to our own D:\KLBF-Lab\ffx-4.1.2 any more: Join-Path on a PC without a D: drive
    # threw "Cannot find drive" and the launcher closed.
    if (($FsrX -or $Fsr -or $FrameGen) -and -not (Confirm-KlbfComponents ffx $buildDir).ffx) {
        $FsrX = $Fsr = $FrameGen = [switch]$false
        $msg = 'AMD FSR could not be downloaded (offline, or the file did not match): this game runs with the built-in upscaler. Start KLBF Lab again online to get FSR.'
        Write-Warning $msg
        try { Add-Type -AssemblyName System.Windows.Forms; $null = [System.Windows.Forms.MessageBox]::Show($msg, 'KLBF Lab', 'OK', 'Information') } catch {}
    }
}
# (KLBF Lab) NVIDIA DLSS: streamline\ beside the exe, fetched once from NVIDIA's GitHub release (hash-checked).
# Offline or a mismatch: AMD FSR, as before, and said in the log.
$slDir = Join-Path $buildDir 'streamline'
if (($Dlss -or $DlssFrames) -and -not (Confirm-KlbfComponents streamline $buildDir).streamline) {
    Write-Warning 'NVIDIA DLSS could not be downloaded (offline, or the file did not match): AMD FSR is used.'
    if ($DlssFrames -and ($FsrX -or $Fsr) -and -not $FrameGen) {
        $loader = Join-Path $FfxDir 'amd_fidelityfx_loader_dx12.dll'
        $generator = Join-Path $FfxDir 'amd_fidelityfx_framegeneration_dx12.dll'
        $FrameGen = [switch]((Test-Path -LiteralPath $loader -PathType Leaf) -and (Test-Path -LiteralPath $generator -PathType Leaf))
        if ($FrameGen) { Write-Warning 'Using AMD FSR x2 frame generation.' }
        else { Write-Warning 'Frame generation is off because the AMD frame generation files are unavailable.' }
    }
    $Dlss = [switch]$false; $DlssFrames = 0
}
if (-not $Cache) { $Cache = Get-KlbfCacheDir '' }
if (-not $Data) { $Data = Join-Path (Get-KlbfHome) 'data' }
# (27/11) Never a new game over saves left in an older folder: said, and nothing starts
if (-not $PrintEnv -and -not $Bench) { $lost = Test-KlbfLostSaves $Data; if ($lost) { throw $lost } }
New-Item -ItemType Directory -Force -Path $Cache, $Data | Out-Null
# (27/11) A bench from the window loads the save picked there: the run gets a copy of the data folder in which
# that save is the only one (Continue can load nothing else), and the player's own saves are not opened.
$benchLabel = ''; $benchId = ''
if ($menuAction -eq 'bench' -and $picked.benchSave) {
    try {
        $zip = Backup-KlbfSaves (Get-KlbfSavesRoot $Data)
        if ($zip) { Write-Host "Saves backed up: $zip" }
    } catch { Write-Warning "Saves not backed up: $_" }
    $benchLabel = Get-KlbfSaveLabel $picked.benchSave
    $benchId = try { Get-KlbfSaveId $picked.benchSave } catch { '' }
    $Data = New-KlbfBenchData $Data $picked.benchSave
    Write-Host "KLBF Lab Bench: save $benchLabel, alone in a copy of your data ($Data)"
}
# (28/11) Settings' Launch options (Experimental tab): read now, so a refused one starts nothing
$launchOptions = if (-not $explicit) { ConvertFrom-KlbfLaunchOptions $choice.launchOptions } else { [ordered]@{} }
# (28/11) Settings' Start beside Play: a new game, the autosave or a slot, pressed for you (Get-KlbfStartPlan)
$startPlan = if (-not $explicit -and -not $Bench) { Get-KlbfStartPlan $choice.start (Get-KlbfSavesRoot $Data) } else { $null }
if ($startPlan.note) { Write-Host $startPlan.note }

# Settings left in this window by an earlier start go: only what is below counts.
Get-ChildItem Env: | Where-Object { $_.Name -like 'VICTORY_*' -and $_.Name -ne 'VICTORY_HALF_VIEWS' -and $_.Name -ne 'VICTORY_AUTO_INPUT' } | ForEach-Object { Remove-Item "Env:$($_.Name)" }
Get-ChildItem Env: | Where-Object { $_.Name -in 'KLBF_X_FSR', 'KLBF_X_FSR_QUALITY', 'KLBF_X_OUTPUT', 'KLBF_FRAMEGEN', 'KLBF_DLSS', 'KLBF_DLSS_FG', 'KLBF_STREAMLINE_DIR', 'KLBF_XESS_DIR', 'KLBF_FPS_CAP', 'KLBF_LOW_LATENCY', 'KLBF_UPSCALER', 'KLBF_FSR_VERSION', 'KLBF_DLSS_MODEL', 'KLBF_UPSCALE_PRESET', 'KLBF_FG', 'KLBF_ADAPTER', 'KLBF_KEEP_TEXTURES', 'KLBF_OPLITE_VEHICLES', 'KLBF_TEX_TRIM', 'KLBF_BENCH_SAVE', 'KLBF_BENCH_WHERE', 'KLBF_BENCH_SAVE_ID', 'KLBF_BENCH_VERSION', 'KLBF_HEAP_SKIP', 'KLBF_HEAP_SKIP_VERIFY', 'KLBF_REBAR_UPLOAD', 'KLBF_REFRESH_COALESCE' } | ForEach-Object { Remove-Item "Env:$($_.Name)" }
Get-ChildItem Env: | Where-Object { $_.Name -in @($script:KlbfLowPerf.Keys) + 'KLBF_BIG_VIEW_HEAP' } | ForEach-Object { Remove-Item "Env:$($_.Name)" }

$set = [ordered]@{
    VICTORY_GAME_DIR  = $Game
    VICTORY_CACHE_DIR = $Cache
    VICTORY_DATA_DIR  = $Data
    # (27/11) The exe keeps its menu bar, F10 / F11 and leaves its built-in settings to this set
    KLBF_LAUNCHER     = 'play.ps1'

    # The standing set of this fork's runs (some names come from its older tree and are ignored here)
    VICTORY_JOIN_COPIES = '1'; VICTORY_REFRESH_ONCE = '1'; VICTORY_CARD_REHASH_RUNS = '1'; VICTORY_BACK_OWN_VIEW = '1'
    VICTORY_WIDE_MERGE = '1'; VICTORY_MIRROR_FAST = '1'; VICTORY_FRAME_LOG = '1'; VICTORY_CARD_METER = '1'
    VICTORY_PIPELINE_WAIT_MS = '500'; VICTORY_ASYNC_SUBMIT = '1'; VICTORY_QUEUE2 = '1'; VICTORY_INDIRECT_WINDOW = '1'
    VICTORY_TEXTURE_NO_WAIT = '1'; VICTORY_COPY_PLAIN = '1'; VICTORY_WIDE_TEXTURES = '1'; VICTORY_INDIRECT_GATHER = '1'
    VICTORY_LATE_WAIT_LISTS = '1024'; VICTORY_CARD_FILLS_BATCH = '0'; VICTORY_GATHER_DISPATCH = '0'

    # cool_fox's launcher set, without Series S, VICTORY_THIN and the stand-in ambient light; the keep-busy loop off
    VICTORY_RELAY = '2'; VICTORY_WIDE_BACK = '1'; VICTORY_RELAY_COPY = '1'; VICTORY_CARD_STEPS = '2'
    VICTORY_INDIRECT_BATCH = '2'; VICTORY_MAP_THREADS = '1'; VICTORY_CARD_AWAKE = '0'; VICTORY_SHOW_AFTER = '1'
    VICTORY_JOIN_PARTS = '8'; VICTORY_UPLOAD_AHEAD = '1'; VICTORY_CARD_BUFFERS_MIN_KB = '64'

    # Textures keep only the levels their views show (the base's default; cool_fox's launcher turned it off)
    VICTORY_LEVELS_ON_DEMAND = '0'

    # This fork's memory and upload switches
    VICTORY_POOL_DISCARD = '1'; VICTORY_FILL_TITLE = '1'; VICTORY_PARTIAL_DELTA = '1'; VICTORY_BAKE_DELTA = '1'
    VICTORY_MAP_LOCK_FINE = '1'; VICTORY_POOL_CAP = '1'

    # Draw set-up: table entries done earlier in a list are not done again; an aliased texture's copy follows its
    # source's writes within a list (a stale read in the base)
    VICTORY_TABLE_MEMO = '1'; VICTORY_LIST_ALIAS_EXACT = '1'

    # (KLBF Lab v12, 27/11) Every descriptor slot the title writes is passed on in the same frame (Yaekai's
    # 8 GB caps left textures black and roads dark on a 16 GB card)
    VICTORY_HEAP_CHANGED_MAX = '0'; VICTORY_HEAP_PASS_MAX = '0'

    # (KLBF Lab, 27/11) Every pipeline the title creates is written down, so the launcher makes them ahead next time
    VICTORY_PIPELINE_BOOK = '1'

    # (v26.11.7, 28/11) The memory stack, seen in real play: objects no longer vanish (off in the exe itself).
    # Its KLBF_ALLOCATOR_TRIM only on small PCs, below.
    KLBF_SLOT_EVICT = '1'; KLBF_BUDGET_PACK = '1'

    # (KLBF Lab v12, 27/11) Left off after a real play session showed characters in a T-pose, black textures
    # and missing buildings with them on, and a clean picture with them off (one of them is the cause; being
    # narrowed down): VICTORY_LIST_HOLD, VICTORY_WINDOWS_BAR_MB, VICTORY_PORT_CONSTANTS, VICTORY_SOFT_VIEWS,
    # VICTORY_SAMPLERS_MADE, VICTORY_TABLE_NAMED_ONLY, VICTORY_QUEUE_MARKS

    # Picture: the title's character bake waits up to 10 s for its textures (1.5 s by default), and a draw
    # waits up to 500 ms for a pipeline still being made (above) instead of being dropped after 20 ms
    VICTORY_BAKE_TEXTURES_MS = '10000'

    # Picture: the material-class depth plane is current before the title's tiling pass reads it (the base
    # gave it last frame's)
    VICTORY_PLANE_NOW = '1'
}
if ($Hooks -and -not $NoHooks) {
    # The memory hooks
    $set.VICTORY_GPU_ONLY = '1'; $set.VICTORY_KNOWN_WRITES = '1'
}
if ($TexTrim) {
    if (-not $Hooks -or $NoHooks) { throw '-TexTrim needs -Hooks (KLBF_TEX_TRIM refuses without VICTORY_GPU_ONLY=1).' }
    $set.KLBF_TEX_TRIM = '1'
}
# (low-end beta) The experimental switches, each set only when asked
if ($HeapSkip) { $set.KLBF_HEAP_SKIP = '1'; if ($HeapSkipVerify) { $set.KLBF_HEAP_SKIP_VERIFY = '1' } }
if ($RebarUpload) { $set.KLBF_REBAR_UPLOAD = '1' }
if ($RefreshCoalesce) { $set.KLBF_REFRESH_COALESCE = '1' }
if ($PagePool) { $set.VICTORY_PAGE_POOL = '1' }
if ($Safe8GB) { $set.KLBF_8GB_SAFE = '1' }
if ($EmergencyReclaim) { $set.KLBF_EMERGENCY_RECLAIM = '1' }
$memoryEnv = Get-KlbfMemoryEnv $Memory
foreach ($k in $memoryEnv.Keys) { $set[$k] = $memoryEnv[$k] }
# (v26.11.10, #246) KLBF_ALLOCATOR_TRIM only with 16 GB of RAM or less, or Memory Light / Very light: on a 32 GB PC
# it remade lists and allocators for nothing (+1 GB), kept the memory pressure on all run long, -15 % fps from .6.
$hw = try { Get-KlbfHardware } catch { $null }
if ($Memory -in 'light', 'verylight' -or -not $hw -or $hw.ramGB -le 16) { $set.KLBF_ALLOCATOR_TRIM = '1' }
$lowPerfEnv = Get-KlbfLowPerfEnv $LowPerf
foreach ($k in $lowPerfEnv.Keys) { $set[$k] = $lowPerfEnv[$k] }
# (29/11) 12 GB cards and up: textures picked by index made up to 72 % of the card's budget instead of 90
# (kroeeee e36fbfc, RX 7900 XT 20 GB: peak 18.9 -> 15.7 GB, same frame time, textures sharp). Not with the 8 GB safe
# mode (65); a launch option VICTORY_TEXTURE_ROOM_PERCENT set by hand still wins (applied below).
# ponytail: the largest card's memory, not the KLBF_ADAPTER pick; match the adapter if a PC mixes 8 and 12 GB cards.
if ($set.KLBF_8GB_SAFE -ne '1') {
    if ($hw -and $hw.vramGB -ge 12) { $set.VICTORY_TEXTURE_ROOM_PERCENT = '72' }
}
if ($Output) { $set.KLBF_X_OUTPUT = $Output }
if ($FsrX) {
    # (KLBF Lab, 27/11) The title's FidelityFX path in Series X, to the PC FSR DLL
    $fsrDll = Join-Path $FfxDir 'amd_fidelityfx_upscaler_dx12.dll'
    if (-not (Test-Path -LiteralPath $fsrDll)) { throw "AMD FSR not found: $fsrDll (use -FfxDir)" }
    # (v26.11.7) Native AA and Ultra Quality only in KLBF_UPSCALE_PRESET (below): the render scale stays quality's
    $set.VICTORY_FSR_DLL = $fsrDll; $set.KLBF_X_FSR = '1'; $set.KLBF_X_FSR_QUALITY = $(if ($FsrQuality -in 'native', 'ultraquality') { 'quality' } else { $FsrQuality })
    $set.KLBF_UPSCALE_PRESET = $FsrQuality
}
if ($FrameGen) {
    # (KLBF Lab, 27/11) AMD's frame generation, fed by the FSR upscale: its DLLs beside the upscaler's
    if (-not $FsrX -and -not $Fsr) { throw '-FrameGen needs -FsrX (Profile X) or -Fsr (Profile S): it is fed by the FSR upscale.' }
    foreach ($dll in 'amd_fidelityfx_loader_dx12.dll', 'amd_fidelityfx_framegeneration_dx12.dll') {
        if (-not (Test-Path -LiteralPath (Join-Path $FfxDir $dll))) { throw "AMD frame generation needs $dll in $FfxDir" }
    }
    $set.KLBF_FRAMEGEN = '1'
}
# (KLBF Lab) NVIDIA DLSS on the FSR path (victory.exe checks the card and turns off what cannot run)
if (($Dlss -or $DlssFrames) -and ($FsrX -or $Fsr)) {
    $set.KLBF_STREAMLINE_DIR = $slDir
    if ($Dlss) { $set.KLBF_DLSS = '1' }
    if ($DlssFrames) { $set.KLBF_DLSS_FG = [string]$DlssFrames }
}
if ($FpsCap) { $set.KLBF_FPS_CAP = [string]$FpsCap }
# (v26.11.11) The card maker's low latency (the launcher's box beside the frame generation)
if ($LowLatency) { $set.KLBF_LOW_LATENCY = '1' }
# (v26.11.7) The upscaler, its version, and the frame generation by name, for the engine (KLBF_FRAMEGEN,
# KLBF_DLSS and KLBF_DLSS_FG above stay as they were). DLSS or XeSS off (not fetched, no FSR path): AMD FSR.
# (v26.11.7) Profile S (-Fsr) too: DLSS or XeSS behind the title's own FSR call
$set.KLBF_UPSCALER = if (($FsrX -or $Fsr) -and $set.KLBF_DLSS) { 'dlss' } elseif (($FsrX -or $Fsr) -and $Xess) { 'xess' } elseif ($FsrX -or $Fsr) { 'fsr' } else { 'title' }
if ($set.KLBF_UPSCALER -eq 'fsr' -and $FsrVersion) { $set.KLBF_FSR_VERSION = $FsrVersion }
if ($set.KLBF_UPSCALER -eq 'dlss' -and $DlssModel) { $set.KLBF_DLSS_MODEL = $DlssModel }
if ($set.KLBF_DLSS_FG) { $set.KLBF_FG = "dlss$DlssFrames" }
elseif ($XessFrames -and ($FsrX -or $Fsr)) { $set.KLBF_FG = "xess$XessFrames" }
elseif ($FrameGen) { $set.KLBF_FG = 'fsr' }
if ($Adapter) { $set.KLBF_ADAPTER = $Adapter }
if (-not $NoProbeRays -and -not $RayTracing) { $set.VICTORY_PROBE_RAYS = '1' }
if ($RayTracing) { $set.VICTORY_BVH_BUILDER = '1' }
if ($AutoStart) {
    $set.VICTORY_AUTO_INPUT = $script:KlbfKeys.newGame
}
if ($startPlan.keys) {
    $set.VICTORY_AUTO_INPUT = $startPlan.keys
    # (28/11) Continue takes the save whose header is the newest, not its files' date: the game reads that one
    # dated the launch (an autosave written since otherwise came first). The save on disk is not changed.
    if ($startPlan.save) { $set.KLBF_NEWEST_SAVE = Split-Path -Leaf $startPlan.save.dir }
    # (29/11, #141) No movie skipping for play: VICTORY_SKIP_MOVIES lasts the whole session, so the story's
    # cutscenes jumped to their last frame too and the screen stayed still (the café, after the opening). The
    # bench keeps it (below); -SkipMovies still asks for it.
}
if ($SkipMovies) { $set.VICTORY_SKIP_MOVIES = $(if ($SkipMovies -eq 'all') { 'open' } else { $SkipMovies }) }
# -Bench (KLBF Lab Bench BM-v1, docs/klbf/BENCH-BM-V1.md): the bench on, the movies skipped, and the start
# screens and Continue pressed by themselves (the most recent save loads, any place); touch nothing.
if ($Bench) {
    $set.KLBF_BENCH = 'bm-v1'; $set.KLBF_BENCH_PLAYER = $BenchPlayer; $set.KLBF_BENCH_LENGTH = @{ '5' = 'short'; '15' = 'medium'; '30' = 'long'; '60' = 'marathon' }[$BenchLength]; if (-not $set.KLBF_BENCH_LENGTH) { $set.KLBF_BENCH_LENGTH = $BenchLength.ToLower() }
    if (-not $SkipMovies) { $set.VICTORY_SKIP_MOVIES = 'end' }
    $set.VICTORY_AUTO_INPUT = "$($script:KlbfKeys.continue),d>=1000"
    Write-Host 'KLBF Lab Bench BM-v1: Continue is pressed for you, then touch nothing until the card shows. Your card is saved in bench-results beside victory.exe;'
    Write-Host 'post it with the form: https://github.com/PastiiJay/klbf-lab/issues/new?template=bench-bm-v1.yml'
}
# (29/11) The release on the share line and in the JSON (v26.11.11; none in a source checkout)
if ($Bench -and (Get-KlbfVersion $PSScriptRoot)) { $set.KLBF_BENCH_VERSION = Get-KlbfVersion $PSScriptRoot }
if ($benchLabel) { $set.KLBF_BENCH_SAVE = $benchLabel }
if ($benchId) { $set.KLBF_BENCH_SAVE_ID = $benchId }
# (v26.11.4) The player's optional note of where the run takes place, on the card and in the JSON
if ($menuAction -eq 'bench' -and $picked.benchWhere) { $set.KLBF_BENCH_WHERE = ([string]$picked.benchWhere).Trim() }
# (27/11) F8's screenshots: the folder chosen in Settings, else Pictures\KLBF Lab
$saved = Read-KlbfSettings (Join-Path (Get-KlbfLauncherDir) 'settings.json')
$set.KLBF_SHOTS_DIR = Get-KlbfShotsDir $saved
# (27/11) Started by our launcher: the game says F8 / F10 / F11 in its caption (F10 and F11 come back here)
$set.KLBF_LAUNCHER = '1'
# (27/11) The game's crash log beside the run logs (Saved Games\KLBF Lab\logs), where "Report a bug" points
$set.KLBF_LOG_DIR = Get-KlbfLogDir
# (27/11) The Display chosen in Settings: the game window opens centred on that monitor (else the main one)
if ($saved -and $saved.display -ge 0) { $set.KLBF_WINDOW_MONITOR = [string]$saved.display }
if ($saved -and $saved.borderless) { $set.KLBF_BORDERLESS = '1' }
# (28/11) The launch options over every box (-More, from the command line, still has the last word)
foreach ($k in $launchOptions.Keys) { $set[$k] = $launchOptions[$k] }
$launchNote = if ($launchOptions.Count) { 'Launch options: ' + (($launchOptions.Keys | ForEach-Object { "$_=$($launchOptions[$_])" }) -join ' ') } else { '' }
if ($launchNote) { Write-Host $launchNote }
$lowPerfNote = if ($LowPerf) { 'Low performance: ' + (Get-KlbfLowPerfText -Long) } else { '' }
if ($lowPerfNote) { Write-Host $lowPerfNote }
foreach ($k in $More.Keys) { $set[$k] = [string]$More[$k] }
# (v26.11.7) Intel XeSS (KLBF_UPSCALER=xess, KLBF_FG=xessN): xess\ beside the exe, Intel's SDK 3.0.2 release fetched
# once from GitHub (77 MB, SHA-256 checked) the first time it is picked. Offline or a mismatch: AMD FSR, as before.
if ($set.KLBF_UPSCALER -eq 'xess' -or $set.KLBF_FG -like 'xess*' -or $LowLatency -eq 'xell') {
    if ((Confirm-KlbfComponents xess $buildDir).xess) { $set.KLBF_XESS_DIR = Join-Path $buildDir 'xess' }
    else { Write-Warning 'Intel XeSS could not be downloaded (offline, or the file did not match): AMD FSR is used.' }
}
# (v26.11.7) NVIDIA DLSS asked the new way (KLBF_UPSCALER=dlss, KLBF_FG=dlssN): Streamline as for -Dlss.
if (($set.KLBF_UPSCALER -eq 'dlss' -or $set.KLBF_FG -like 'dlss*' -or $LowLatency -eq 'reflex') -and (Confirm-KlbfComponents streamline $buildDir).streamline) { $set.KLBF_STREAMLINE_DIR = $slDir }
# Apply benchmark-only values (and the menu presses, 28/11) for the game below only: a later start from F10's
# Settings runs in this process. Preflight can fail or return to Settings.
$benchEnvironment = @{}
foreach ($k in $set.Keys) {
    if ($k -eq 'VICTORY_AUTO_INPUT' -or $k -eq 'KLBF_NEWEST_SAVE' -or $launchOptions.Contains($k) -or ($Bench -and $k -in 'KLBF_BENCH', 'KLBF_BENCH_PLAYER', 'KLBF_BENCH_LENGTH', 'KLBF_BENCH_SAVE', 'KLBF_BENCH_SAVE_ID', 'KLBF_BENCH_WHERE', 'KLBF_BENCH_VERSION', 'VICTORY_AUTO_INPUT')) {
        $benchEnvironment[$k] = $set[$k]
    } else {
        Set-Item -Path "Env:$k" -Value $set[$k]
    }
}
if ($PrintEnv) {
    $mode = if ($Fsr) { 'Profile S (run --console series-s), VICTORY_FSR_DLL=' + (Join-Path $FfxDir 'amd_fidelityfx_upscaler_dx12.dll') } else { 'Profile X' }
    Write-Output "mode: $mode"
    $on = @(@('Fsr', 'FsrX', 'Xess', 'FrameGen', 'Hooks', 'TexTrim', 'HeapSkip', 'HeapSkipVerify', 'RebarUpload', 'RefreshCoalesce', 'PagePool', 'Safe8GB', 'EmergencyReclaim', 'LowPerf') | Where-Object { (Get-Variable $_).Value })
    if ($FsrX) { $on += "FsrQuality=$FsrQuality" }
    if ($Output) { $on += "Output=$Output" }
    if ($Memory) { $on += "Memory=$Memory" }
    Write-Output ('switches: ' + ($on -join ' '))
    foreach ($k in $set.Keys | Sort-Object) { Write-Output "$k=$($set[$k])" }
    exit 0
}

# Shaders translated ahead, when needed: the mark holds what the translations depend on that this script knows of
# (the build and the settings that change the translation).
$rpf = Join-Path $Game 'shaders.rpf'
$mark = Join-Path $Cache 'scarlett-shaders-ahead.txt'
$stamp = Get-KlbfShaderStamp $Victory $Build $set['VICTORY_PROBE_RAYS'] $set['VICTORY_BVH_BUILDER'] $set['KLBF_BIG_VIEW_HEAP']
# (29/11) KLBF_BIG_VIEW_HEAP (a launch option) changes every translation: the shaders are prepared with it too
if ($set['KLBF_BIG_VIEW_HEAP'] -eq '1') { $env:KLBF_BIG_VIEW_HEAP = '1' }
$have = if (Test-Path -LiteralPath $mark) { Get-Content -LiteralPath $mark -TotalCount 1 } else { '' }
# (29/11) A finished preparation removes the translations of older translators (Remove-KlbfOldShaderCaches)
$prepStart = Get-Date
$purgeOld = {
    if ($env:KLBF_CACHE_PURGE -eq '0') { return }
    $ver = Get-KlbfVersion $PSScriptRoot
    $kind = if (-not $ver) { 'dev' } elseif ((Get-KlbfPrereleaseMark) -eq "$ver prerelease") { 'prerelease' } else { 'stable' }
    # An older build without a translator id: nothing (Remove-KlbfOldShaderCaches would act as the button)
    try { $id = Get-KlbfTranslatorId $Victory; if ($id) { $r = Remove-KlbfOldShaderCaches $Cache $id $prepStart $kind; if ($r.files) { Write-Host $r.text } } }
    catch { Write-Warning "Old shader caches not removed: $_" }
}
# From the setup window: "Prepare shaders", or Play / Run benchmark with shaders to prepare. (27/11, owner) No
# "Later": the preparation runs first, in its window, and only its end starts the game; Cancel (or a failure)
# goes back to KLBF Lab Settings, nothing started.
if ($menuAction -and -not $NoPrecompile -and ($menuAction -eq 'prepare' -or $have -ne $stamp) -and (Test-Path -LiteralPath $rpf -PathType Leaf)) {
    # Translation and the pipelines of earlier runs, in the one window
    # (29/11) A pre-release's first preparation, after its cache was cleared: said in the window
    $note = if (-not $have -and $env:KLBF_PRERELEASE_CLEAN -eq '1' -and (Get-KlbfPrereleaseMark) -eq "$(Get-KlbfVersion $PSScriptRoot) prerelease") { 'Pre-release: shaders prepared from scratch. Play starts when done.' } else { '' }
    $prepared = Show-KlbfPrepare $Victory $rpf (Join-Path $Cache 'pipelines\known-pipelines.bin') -Note $note
    if ($prepared) { Set-Content -LiteralPath $mark -Value $stamp -Encoding utf8; $have = $stamp; Set-KlbfWarmed $Cache; & $purgeOld }
    $warmed = $true
    if (-not $prepared) { & $PSCommandPath -Setup -Cancelled @passOn; exit $LASTEXITCODE }
    if ($menuAction -eq 'prepare') { & $PSCommandPath -Setup @passOn; exit $LASTEXITCODE }
}
if (-not $NoPrecompile -and $have -ne $stamp) {
    if (Test-Path -LiteralPath $rpf -PathType Leaf) {
        Write-Host 'Translating the game''s shaders ahead (needed once per build and setting; a few minutes)...'
        & $Victory shaders $rpf
        if ($LASTEXITCODE -eq 0) {
            Set-Content -LiteralPath $mark -Value $stamp -Encoding utf8
            & $purgeOld
        } else {
            Write-Warning 'Translating ahead failed; the shaders will be translated while playing instead.'
        }
    } else {
        Write-Warning "No shaders.rpf in ${Game}: the shaders will be translated while playing."
    }
}
# (27/11) Effects made on the loading side, never while playing: every pipeline the title created in earlier runs
# (written down by VICTORY_PIPELINE_BOOK) is made ahead by `victory warm` into the driver's cache, before the game
# starts. Only new ones are made; it goes on where it stopped. -NoPrecompile skips it.
$book = Join-Path $Cache 'pipelines\known-pipelines.bin'
# (27/11) Only when runs wrote down pipelines since the last pipelines step (Test-KlbfWarmNeeded)
$warmNeeded = -not $NoPrecompile -and -not $warmed -and (Test-KlbfWarmNeeded $book (Get-KlbfWarmMark $Cache))
if ($warmNeeded -and $menuAction) {
    # (27/11) From the settings window: the pipelines in a progress window, never a hidden wait; Cancel goes back
    if (-not (Show-KlbfPrepare $Victory $rpf $book -NoTranslate)) { & $PSCommandPath -Setup -Cancelled @passOn; exit $LASTEXITCODE }
    Set-KlbfWarmed $Cache
} elseif ($warmNeeded) {
    Write-Host 'Making the effects of earlier runs ahead, so they do not compile while playing (only new ones; resumes where it stopped)...'
    & $Victory warm
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Making effects ahead stopped early; the rest are made while playing.' } else { Set-KlbfWarmed $Cache }
}
if ($OnlyPrecompile) { exit 0 }
# (27/11, owner) Never a game on shaders not prepared for this build (-SkipShaderCheck, a developer switch the
# window never gives, starts it anyway).
$have = if (Test-Path -LiteralPath $mark) { Get-Content -LiteralPath $mark -TotalCount 1 } else { '' }
if ($have -ne $stamp -and -not $SkipShaderCheck) {
    throw "The game's shaders are not prepared for this build: the game was not started. Start KLBF Lab again and let the preparation finish$(if (-not (Test-Path -LiteralPath $rpf -PathType Leaf)) { " (no shaders.rpf in the game folder)" })."
}
# (27/11) The bench starts only on a ready cache: the shaders translated for this build, and the effects made by
# about ten minutes of play (otherwise they compile during the run and the figures are not comparable).
if ($Bench) {
    $have = if (Test-Path -LiteralPath $mark) { Get-Content -LiteralPath $mark -TotalCount 1 } else { '' }
    if ($have -ne $stamp) {
        throw 'KLBF Lab Bench: the game''s shaders are not translated for this build yet. Start once without -Bench (the launcher translates them, a few minutes), then run the bench.'
    }
    $early = Join-Path $Cache 'pipelines\early-pipelines.txt'
    $made = if (Test-Path -LiteralPath $early) { @(Get-Content -LiteralPath $early).Count } else { 0 }
    if ($made -lt 1000) {
        throw "KLBF Lab Bench: only $made effects are built so far. Play about 10 minutes first (same build, without -Bench) so they are made before the bench; it does not start until then."
    }
    Write-Host "KLBF Lab Bench: cache ready ($made effects built, shaders translated)."
}

# (27/11) Every save backed up before the game starts (KLBF-Lab\save-backups, the last 10 kept)
if (-not $benchLabel) { try {
    $savedZip = Backup-KlbfSaves (Get-KlbfSavesRoot $Data)
    if ($savedZip) { Write-Host "Saves backed up: $savedZip" }
} catch { Write-Warning "Saves not backed up: $_" } }
if ($startPlan.save) { Set-KlbfNewestSave $startPlan.save }
Write-Host ("KLBF Lab, Profile {0}, {1} build, ray tracing {2}, memory hooks {3}" -f $(if ($Fsr) { 'S' } else { 'X' }), $Build, $(if ($RayTracing) { 'on' } else { 'off' }), $(if ($Hooks -and -not $NoHooks) { 'on' } else { 'off' }))
if ($FsrX) { Write-Host "AMD FSR (Profile X): $FsrQuality, output $(if ($Output) { $Output } else { 'the title''s' })" }
if ($FrameGen) { Write-Host 'AMD frame generation: on (two frames shown per real one; more latency at a low base frame rate)' }
if ($set.KLBF_DLSS -or $set.KLBF_DLSS_FG) { Write-Host "NVIDIA DLSS: super resolution $(if ($set.KLBF_DLSS) { 'on' } else { 'off' }), frame generation $(if ($DlssFrames) { "x$DlssFrames" } else { 'off' })" }
Write-Host "Cache: $Cache"
Write-Host "Saves: $Data"
# -Fsr (KLBF Lab): Profile S, whose title upscales with FSR 4, the calls going to the PC's FSR DLL
# (VICTORY_FSR_DLL, in -FfxDir).
# (27/11) The game window takes the keyboard at once (F8, F10, F11, Alt+F4 without a click first)
$null = Grant-KlbfForeground
# (27/11) Everything the game says, also in Saved Games\KLBF Lab\logs\run-<date>.log (the last 10 kept): started
# from the shortcut, no console shows it.
$runArgs = @('run', $exe, '--execute')
if ($Fsr) {
    $fsrDll = Join-Path $FfxDir 'amd_fidelityfx_upscaler_dx12.dll'
    if (-not (Test-Path -LiteralPath $fsrDll)) { throw "AMD FSR not found: $fsrDll (use -FfxDir)" }
    $env:VICTORY_FSR_DLL = $fsrDll
    $runArgs += '--console', 'series-s'
}
# (#151) The run log says what the settings gave the game (the variables the card reads too)
$runNote = (@("Settings: memory hooks $(if ($env:VICTORY_GPU_ONLY -eq '1') { 'on' } else { 'off' }), texture trim $(if ($env:KLBF_TEX_TRIM -eq '1') { 'on' } else { 'off' }), display $(if ($env:KLBF_BORDERLESS -eq '1') { 'borderless fullscreen' } else { 'window' }), from $(if ($menuAction) { "the window ($menuAction)" } elseif ($explicit) { 'switches: ' + ($explicit -join ' ') } else { 'the saved settings' })") + @($launchNote, $lowPerfNote | Where-Object { $_ })) -join "`r`n"
$previous = @{}
try {
    foreach ($k in $benchEnvironment.Keys) {
        $previous[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
        Set-Item -Path "Env:$k" -Value $benchEnvironment[$k]
    }
    # (v26.11.7) The run log starts with the summary of this PC and these settings (Get-KlbfSummary)
    $summary = try { Get-KlbfSummary $choice (Get-KlbfSystemInfo $Victory) ($menuAction -eq 'bench' -or [bool]$Bench) $set } catch { "KLBF summary | error: $_" }
    $runLog = $null
    # (v10) The game's window gone, its process left: ended after 5 s (Start-KlbfCloseWatch; KLBF_CLOSE_WATCH=0: off)
    $watch = if ($env:KLBF_CLOSE_WATCH -ne '0') { try { Start-KlbfCloseWatch } catch { $null } }
    $ran = [Diagnostics.Stopwatch]::StartNew()
    $code = Invoke-KlbfLogged $Victory $runArgs (Get-KlbfLogDir) $runNote $summary -LogPath ([ref]$runLog)
    $ran.Stop()
    if (Stop-KlbfCloseWatch $watch) {
        Add-KlbfLauncherLog "The game window closed but victory.exe stayed (code $code): ended after 5 s"
        if ($runLog) { try { Add-Content -LiteralPath $runLog -Value 'KLBF Lab launcher: the window was gone 5 s, the process stayed; ended (counted as a normal close)' } catch {} }
        $code = 0
    }
} finally {
    foreach ($k in $previous.Keys) {
        if ($null -eq $previous[$k]) { Remove-Item -LiteralPath "Env:$k" -ErrorAction SilentlyContinue }
        else { Set-Item -Path "Env:$k" -Value $previous[$k] }
    }
}
# (27/11) In the game F10 (Settings) and F11 (Restart) end it with exit code 10 or 11: the settings window
# (its Play starts the game again), or the same start again; the saves are backed up again at that start.
# ponytail: a new play.ps1 per relaunch (nested), fine for a session's few dozen restarts.
$next = Get-KlbfNextStart $code ([bool]$Bench) ([bool]$ask)
# (v10) Back to the settings after an error: said on its status line; within the first 60 s, a message first,
# with Report a bug and Reset settings (done by the window that opens)
if ($next -eq 'settings' -and $code -notin 0, 10, 11) {
    $env:KLBF_LAST_EXIT = "The game exited with code $code (0x{0:X8}): Report a bug tab, or Options tab, Reset settings." -f [int]$code
    Add-KlbfLauncherLog ("The game exited with code $code after {0:0} s" -f $ran.Elapsed.TotalSeconds)
    if (Test-KlbfEarlyCrash $code $ran.Elapsed.TotalSeconds) { $env:KLBF_CRASH_ACTION = Show-KlbfCrashChoice (Get-KlbfCrashText $code $ran.Elapsed.TotalSeconds) }
}
switch ($next) {
    'quick' { $again = $passOn; & $PSCommandPath -Setup -Quick @again; exit $LASTEXITCODE }
    'settings' { $again = $passOn; & $PSCommandPath -Setup @again; exit $LASTEXITCODE }
    'restart' { $again = Get-KlbfRestartArgs $PSBoundParameters; & $PSCommandPath @again; exit $LASTEXITCODE }
}
if ($code -ne 0) {
    $msg = "The game exited with code $code (0x{0:X8})." -f [int]$code
    if ($runLog) { $msg += "`r`n`r`nRun log to attach to your report:`r`n$runLog" }
    Show-KlbfErrorMessage $msg -Dialog:($menuAction -eq 'play')
}
exit $code
