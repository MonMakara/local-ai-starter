# ==============================================================================
# local-ai-starter — Safe Uninstall (Windows PowerShell)
# ==============================================================================
$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
. (Join-Path $ScriptDir "lib.ps1")

Write-Header "local-ai-starter — Safe Uninstall"

if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot ".env"))) {
    Write-Warn "No .env found in $RepoRoot. Nothing to uninstall."
    exit 0
}

if (-not (Test-DockerReady)) { exit 1 }

Write-Host "This will stop and remove ONLY containers belonging to this project ($RepoRoot)."
Write-Host "Other Docker containers or native host Ollama installations will NOT be touched."
Write-Host ""
Write-Host "  [1] Stop & remove containers only (KEEPS chat history & downloaded models)"
Write-Host "  [2] Stop & remove containers AND local-ai-starter Docker volumes (DELETES data)"
Write-Host "  [3] Cancel"
$choice = Read-Host "Choose [1/2/3] (default 3)"

Push-Location $RepoRoot
try {
    if ($choice -eq "1") {
        & docker compose down
        Write-Ok "Stopped and removed local-ai-starter containers. Volumes and .env preserved."
    } elseif ($choice -eq "2") {
        $confirm = Read-Host "Type DELETE to confirm removing local-ai-starter Docker volumes"
        if ($confirm -eq "DELETE") {
            & docker compose down -v
            Write-Ok "Removed local-ai-starter containers and project volumes."
        } else {
            Write-Info "Cancelled."
        }
    } else {
        Write-Info "Cancelled."
    }
} finally {
    Pop-Location
}
