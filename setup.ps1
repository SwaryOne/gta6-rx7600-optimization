# Setup de um clique: baixa o runtime KLBF Lab (sem o jogo) e deixa o launcher pronto.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $here

function Info($m) { Write-Host "[setup] $m" -ForegroundColor Cyan }
function Ok($m)   { Write-Host "[setup] $m" -ForegroundColor Green }
function Err($m)  { Write-Host "[setup] $m" -ForegroundColor Red }

$klbf = Join-Path $here 'KLBF-Lab-win64'
$play = Join-Path $klbf 'play.ps1'
$menu = Join-Path $klbf 'launcher-menu.ps1'
$want = 'v26.11.17'
$have = if (Test-Path -LiteralPath (Join-Path $klbf 'VERSION')) { (Get-Content -LiteralPath (Join-Path $klbf 'VERSION') -Raw).Trim() } else { '' }
$fontOk = (Test-Path -LiteralPath $menu) -and (Select-String -LiteralPath $menu -Pattern 'function New-KlbfFont' -Quiet)

if ($fontOk -and $have -eq $want) {
    Ok "KLBF Lab $have ja presente em $klbf"
} else {
    if (Test-Path -LiteralPath $klbf) {
        Info "Instalacao anterior ($have) desatualizada ou incompleta. Atualizando..."
        Remove-Item -LiteralPath $klbf -Recurse -Force
    }
    Info "Baixando KLBF Lab $want (runtime, sem jogo)..."
    $url = 'https://github.com/PastiiJay/klbf-lab/releases/download/v26.11.17/KLBF-Lab-win64.zip'
    $zip = Join-Path $here 'KLBF-Lab-win64.zip'
    try {
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
    } catch {
        Err "Falha no download: $($_.Exception.Message)"; exit 1
    }
    Info 'Extraindo...'
    $tmp = Join-Path $here '_klbf-extract'
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try {
        Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
        Remove-Item -LiteralPath $zip -Force
    } catch {
        Err "Falha ao extrair: $($_.Exception.Message)"; exit 1
    }
    # Alguns releases trazem uma pasta interna, outros soltam os arquivos na raiz.
    $inner = Get-ChildItem -LiteralPath $tmp -Directory | Where-Object {
        Test-Path -LiteralPath (Join-Path $_.FullName 'play.ps1')
    } | Select-Object -First 1
    $src = if ($inner) { $inner.FullName } elseif (Test-Path -LiteralPath (Join-Path $tmp 'play.ps1')) { $tmp } else { $null }
    if (-not $src) { Err 'Nao encontrei play.ps1 no zip.'; exit 1 }
    New-Item -ItemType Directory -Force -Path $klbf | Out-Null
    Copy-Item -Path (Join-Path $src '*') -Destination $klbf -Recurse -Force
    Remove-Item -LiteralPath $tmp -Recurse -Force
    if (-not (Test-Path -LiteralPath $play)) {
        Err 'Nao encontrei play.ps1 depois de extrair.'; exit 1
    }
    Ok 'KLBF Lab instalado.'
}

# Python: necessario para o backend.Instala via winget se faltar.
$py = Get-Command python -ErrorAction SilentlyContinue
if (-not $py) {
    Info 'Python nao encontrado. Instalando Python 3 via winget...'
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $winget) {
        Err 'Sem Python e sem winget. Instale Python 3.11+ em https://python.org/downloads'
        exit 1
    }
    winget install --id Python.Python.3.12 --source winget `
        --accept-source-agreements --accept-package-agreements --silent 2>&1 | Out-Null
    $env:PATH = "$env:LOCALAPPDATA\Programs\Python\Python312;$env:LOCALAPPDATA\Programs\Python\Python312\Scripts;$env:PATH"
    $py = Get-Command python -ErrorAction SilentlyContinue
}
if ($py) { Ok "Python: $($py.Source)" } else { Err 'Python ainda indisponivel. Abra um terminal novo e rode o setup de novo.'; exit 1 }

# Componentes oficiais (Agility, FSR, DLSS, XeSS) sao baixados e verificados pelo proprio play.ps1.
Info 'Componentes (Agility/FSR/DLSS/XeSS) serao baixados pelo KLBF Lab no primeiro start.'

# Procurar a build do jogo em locais comuns e escrever game-folder.txt
$game = $env:GTA6_DIR
if (-not $game) {
    $candidates = @(
        (Join-Path $env:USERPROFILE 'Downloads\GTA6.Xbox.v1.0.2.1-CYBERLEEK'),
        (Join-Path $env:USERPROFILE 'Downloads\GTA 6\GTA6.Xbox.v1.0.2.1-CYBERLEEK'),
        (Join-Path $here 'GTA6.Xbox.v1.0.2.1-CYBERLEEK')
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath (Join-Path $c 'game_scarlett_master.exe')) { $game = $c; break }
    }
}
if ($game) {
    Set-Content -LiteralPath (Join-Path $klbf 'game-folder.txt') -Value $game -Encoding utf8
    Ok "Pasta do jogo detectada: $game"
    Info 'Shaders serao preparados pelo KLBF Lab no primeiro start.'
} else {
    Info 'Nao encontrei a build do jogo. Ela NAO vem neste repo.'
    Info 'Coloque a pasta do jogo em Downloads ou defina GTA6_DIR antes de rodar o setup.'
}

Ok 'Pronto. Rode Iniciar Launcher.cmd'
