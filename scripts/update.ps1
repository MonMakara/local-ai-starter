# ==============================================================================
# local-ai-starter - Safe Stack Updater (Windows PowerShell)
# ==============================================================================
$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
. (Join-Path $ScriptDir "lib.ps1")

Write-Header "local-ai-starter - Safe Update"

if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot ".env"))) {
    Write-Err "No .env file found. Run .\setup.bat first."
    exit 1
}

if (-not (Test-DockerReady)) { exit 1 }

Push-Location $RepoRoot
try {
    Write-Info "Pulling latest Docker images for local-ai-starter..."
    & docker compose pull
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    Write-Info "Recreating containers (volumes and .env remain intact)..."
    & docker compose up -d
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

Write-Ok "Update complete! Run .\scripts\doctor.bat to verify health."
