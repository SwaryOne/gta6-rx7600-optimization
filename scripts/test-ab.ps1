# A/B runner: repeats the launcher's own switches + launch options, with one variable changed.
# Usage: .\test-ab.ps1 -Label 'fg-off' -NoFrameGen
param(
    [Parameter(Mandatory=$true)][string]$Label,
    [switch]$NoFrameGen,
    [switch]$KeepViewsOff,
    [switch]$StaleOverlap,
    [switch]$SafeKeys,
    [switch]$Normal,
    [switch]$D3dDebug,
    [switch]$NoThin,
    [switch]$FastRecord,
    [hashtable]$Extra = @{},
    [int]$Minutes = 12
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$base = @{
    KLBF_SHRINK_KEPT='0'; KLBF_SNAPSHOT_POOL_MB='256'; VICTORY_STAGING_REST_MS='250'
    KLBF_BUFFER_POOL='1'; KLBF_DSTORAGE_CACHE_MB='0'; VICTORY_DSTORAGE_STAGING_MB='128'
    VICTORY_MEMORY_MAP='0'; KLBF_PRIORITY='1'; VICTORY_AFFINITY='free'
    VICTORY_DSTORAGE_WORKERS='physical'; KLBF_WC_HOST_SKIP='1'; KLBF_LAZY_COMPARE_MB='64'
    KLBF_LAZY_NARROW='1'; VICTORY_CLEAN_STAMP='1'; KLBF_REFRESH_COALESCE='1'
    VICTORY_AHEAD_SEARCH='1'; KLBF_APU_ASYNC='1'; KLBF_LOD_SCALE='0.3'
    KLBF_SMALL_CULL='3'; KLBF_VEHICLE_LOD_BIAS='1'; VICTORY_THIN='1'; VICTORY_THIN_THREADS='4'
}
if ($KeepViewsOff) { $base.VICTORY_KEEP_VIEWS = '0' }
if ($StaleOverlap)  { $base.VICTORY_STALE_TEXTURES = 'overlap' }
if ($SafeKeys) {
    $base.KLBF_DSTORAGE_RAM_ACCOUNTING='1'; $base.KLBF_EXACT_TRIM='1'
    $base.KLBF_LIBRARY_IDLE_MS='15000'; $base.KLBF_POOL_IDLE_BLOCKS='2'
    $base.KLBF_SCRATCH_SPARE_MB='32'; $base.KLBF_STAGING_SPARES='2'
    $base.KLBF_TILE_IDLE_RELEASE='1'; $base.KLBF_WINDOW_IDLE_MS='2500'
    $base.VICTORY_SKIP_MOVIES='end'
}
$fgSwitches = @{}
if (-not $NoFrameGen) { $fgSwitches.FrameGen = [switch]$true }

Write-Host "TEST=$Label FG=$(if($NoFrameGen){'off'}else{'on'}) KEEP_VIEWS=$(if($KeepViewsOff){'0'}else{'default'}) STALE=$(if($StaleOverlap){'overlap'}else{'default'}) SAFE=$(if($SafeKeys){'yes'}else{'no'}) MIN=$Minutes"
if ($D3dDebug) { $base.VICTORY_D3D12_DEBUG = '1' }
if ($NoThin) { $base.VICTORY_THIN = '0'; $base.Remove('VICTORY_THIN_THREADS') }
if ($FastRecord) { $base.KLBF_FAST_RECORD = '1' }
foreach ($k in $Extra.Keys) { $base[$k] = [string]$Extra[$k] }
if ($Normal) {
    # Jogo normal: mesmo caminho da run que crashou (bench: no), sem cartao de bench.
    $base.VICTORY_AUTO_INPUT = 'enter,d>=1000'
    Write-Host "TEST=$Label MODE=normal FG=$(if($NoFrameGen){'off'}else{'on'}) KEEP_VIEWS=$(if($KeepViewsOff){'0'}else{'default'}) STALE=$(if($StaleOverlap){'overlap'}else{'default'}) SAFE=$(if($SafeKeys){'yes'}else{'no'})"
    & .\play.ps1 -Fsr -FsrVersion '3.1' -Hooks -TexTrim -Memory 'light' @fgSwitches -AutoStart -NoPrecompile -More $base 2>&1 |
        Tee-Object -Variable out
} else {
    & .\play.ps1 -Fsr -FsrVersion '3.1' -Hooks -TexTrim -Memory 'light' @fgSwitches -Bench -BenchLength 'Medium' -BenchPlayer 'ab-test' -NoPrecompile -More $base 2>&1 |
        Tee-Object -Variable out
}
Write-Host "TEST=$Label FINISHED"
