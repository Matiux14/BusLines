# Instala Bus Lines en todas las carpetas VISE detectadas (con respaldo).
#
# Detecta solo:
#   - el runner VODKA  (%LOCALAPPDATA%\vodka)
#   - la carpeta del juego con VISE dentro (junto a este proyecto, p. ej. ..\tequila)
# y cualquier carpeta que pases con -Runner.
#
# Uso:  powershell -ExecutionPolicy Bypass -File .\install.ps1
#       powershell -ExecutionPolicy Bypass -File .\install.ps1 -Runner "F:\gta6\VODKA"

param(
    [string[]]$Runner = @()
)

$ErrorActionPreference = "Stop"
$src = Split-Path -Parent $MyInvocation.MyCommand.Path

# Candidatos por defecto: el runner VODKA y las carpetas VISE hermanas del proyecto.
$candidates = @()
if ($Runner.Count -gt 0) {
    # Solo lo que pidió quien ejecuta.
    $candidates = $Runner
} else {
    $candidates += Join-Path $env:LOCALAPPDATA "vodka"
    $siblings = Get-ChildItem (Split-Path -Parent $src) -Directory -ErrorAction SilentlyContinue |
        Where-Object { (Test-Path (Join-Path $_.FullName "vise.ini")) -or
                       (Test-Path (Join-Path $_.FullName "vise_core.dll")) }
    foreach ($s in $siblings) { $candidates += $s.FullName }
}

# Una carpeta sirve si tiene la marca de una instalación VISE.
$roots = @()
foreach ($r in $candidates) {
    if (-not (Test-Path $r)) { continue }
    if ((Test-Path (Join-Path $r "vise.ini")) -or
        (Test-Path (Join-Path $r "vise_core.dll")) -or
        (Test-Path (Join-Path $r "vodka.exe"))) {
        $roots += (Resolve-Path $r).Path
    }
}
$roots = $roots | Select-Object -Unique

if ($roots.Count -eq 0) {
    Write-Host "No he encontrado ninguna carpeta VISE." -ForegroundColor Yellow
    $ask = Read-Host "¿Dónde la quieres instalar? (carpeta del runner, o vacío para salir)"
    if ($ask -ne "") { $roots = @($ask) } else { exit 1 }
}

$files = @(
    @{ From = Join-Path $src "scripts\bus_lines.luau";      To = "scripts\bus_lines.luau" },
    @{ From = Join-Path $src "scripts\lib\bus_routes.luau"; To = "scripts\lib\bus_routes.luau" }
)
foreach ($f in $files) {
    if (-not (Test-Path $f.From)) { Write-Host "Falta: $($f.From)" -ForegroundColor Red; exit 1 }
}

foreach ($root in $roots) {
    Write-Host ""
    Write-Host "Instalando en: $root" -ForegroundColor Cyan
    foreach ($pair in $files) {
        $to = Join-Path $root $pair.To
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
        if (Test-Path $to) {
            $bak = $to + ".bak"
            Copy-Item $to $bak -Force
            Write-Host "  Respaldo: $bak" -ForegroundColor DarkGray
        }
        Copy-Item $pair.From $to -Force
        Write-Host "  Instalado: $to" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Listo. Roba un autobús de la calle y pulsa Alt+B (Alt+N cambia de línea)." -ForegroundColor Cyan
Write-Host "Si el juego está abierto, VISE lo recarga solo (~250 ms)." -ForegroundColor Cyan
Write-Host "Para quitarlo: borra bus_lines.luau y lib\bus_routes.luau de <carpeta>\scripts" -ForegroundColor Cyan

