# ==============================================================================
# local-ai-starter — Guided Interactive Setup (Windows PowerShell 5.1 & 7+)
# ==============================================================================
# Usage:
#   .\setup.bat              Recommended (bypasses ExecutionPolicy automatically)
#   .\setup.ps1              Direct PowerShell invocation
#   .\setup.bat -DryRun      Preview hardware, ports & models without making changes
# ==============================================================================
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Help
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $RepoRoot "scripts\lib.ps1")

if ($Help) {
    Write-Host @"
local-ai-starter — Cross-platform Local AI Setup (Ollama + Open WebUI)

Usage:
  .\setup.bat              Run guided setup (recommended on Windows)
  .\setup.bat -DryRun      Preview OS, GPU, ports & compatible models without changing anything
  .\setup.bat -Help        Show this help message
"@
    exit 0
}

Write-Host "========================================================================" -ForegroundColor Cyan
Write-Host "   local-ai-starter — Private Local AI Setup (Ollama + Open WebUI)" -ForegroundColor Cyan
Write-Host "========================================================================" -ForegroundColor Cyan

if ($DryRun) {
    Write-Warn "DRY-RUN MODE enabled: no files, containers, or services will be modified."
}

$EnvFile = Join-Path $RepoRoot ".env"

# ------------------------------------------------------------------------------
# Step 1: Prerequisites & Disk Space
# ------------------------------------------------------------------------------
Write-Header "Step 1/6 — Checking Prerequisites"
$hw = Get-HardwareInfo
Write-Ok "Operating System: Windows"

$dockerOk = Test-DockerReady
if (-not $dockerOk) {
    if ($DryRun) {
        Write-Warn "Docker check failed above (continuing because -DryRun is active)."
    } else {
        exit 1
    }
} else {
    Write-Ok "Docker Desktop and Docker Compose v2 are running."
}

$freeGb = Get-FreeDiskGb -TargetPath $RepoRoot
if ($freeGb -gt 0 -and $freeGb -lt 10) {
    Write-Warn "Low free disk space (~$freeGb GB). Docker images + a 7B-9B model typically need 12-15 GB."
} elseif ($freeGb -gt 0) {
    Write-Ok "Available disk space: ~$freeGb GB"
}

# ------------------------------------------------------------------------------
# Step 2: Hardware Auto-Detection
# ------------------------------------------------------------------------------
Write-Header "Step 2/6 — Detecting Hardware"
Write-Info "System RAM : $($hw.SystemRamGb) GB"
Write-Info "GPU        : $($hw.GpuName)"
if ($hw.VramGb -gt 0) {
    Write-Info "VRAM       : $($hw.VramGb) GB ($($hw.GpuCount) GPU(s) detected)"
} else {
    Write-Info "VRAM       : None (CPU inference mode)"
}
Write-Ok "Recommended hardware preset: $($hw.RecommendedPreset)"

# ------------------------------------------------------------------------------
# Step 3: Runtime Mode & Port Conflict Detection
# ------------------------------------------------------------------------------
Write-Header "Step 3/6 — Checking Ports & Existing Services"

$ollamaMode = "docker"
$composeFile = "docker-compose.yml"
$ollamaPort = 11434
$ollamaBaseUrl = "http://ollama:11434"
$webuiPort = 3000
$webuiBindAddr = "127.0.0.1"
$ollamaBindAddr = "127.0.0.1"

$ownOllamaRunning = $false
$existingOllamaPort = $null
if (Test-Path -LiteralPath $EnvFile) {
    $existingOllamaPort = Read-EnvValue -EnvFile $EnvFile -Key "OLLAMA_PORT"
    if ($dockerOk) {
        Push-Location $RepoRoot
        try {
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            $runningSvcs = & docker compose ps --status running --services 2>$null
            $ErrorActionPreference = $prevEap
            if ($runningSvcs -contains "ollama") { $ownOllamaRunning = $true }
        } finally {
            Pop-Location
        }
    }
}

if ($ownOllamaRunning) {
    $ollamaMode = "docker"
    if ($existingOllamaPort -match "^\d+$") { $ollamaPort = [int]$existingOllamaPort }
    $ollamaBaseUrl = "http://ollama:11434"
    Write-Ok "Keeping existing local-ai-starter Docker Ollama on port $ollamaPort."
} elseif (Test-OllamaResponding -BaseUrl "http://127.0.0.1:11434") {
    Write-Ok "Existing Ollama server detected on http://127.0.0.1:11434!"
    if ($DryRun) {
        Write-Info "[Dry-Run] Would offer: (1) Reuse existing host Ollama or (2) Isolated Docker Ollama on free port."
        $ollamaMode = "host"
        $composeFile = "compose/host-ollama-macos.yml"
        $ollamaBaseUrl = "http://host.docker.internal:11434"
    } else {
        Write-Host ""
        Write-Host "How would you like to connect Ollama?"
        Write-Host "  [1] Reuse your existing Windows Ollama at 127.0.0.1:11434 (Recommended)"
        Write-Host "  [2] Run a separate isolated Docker Ollama container on another port"
        $choice = Read-Host "Choose [1/2] (default 1)"
        if ([string]::IsNullOrWhiteSpace($choice)) { $choice = "1" }
        if ($choice -eq "2") {
            $ollamaMode = "docker"
            $ollamaPort = Get-NextFreePort -StartPort 11435
            $ollamaBaseUrl = "http://ollama:11434"
            Write-Info "Isolated Docker Ollama will bind to 127.0.0.1:$ollamaPort"
        } else {
            $ollamaMode = "host"
            $composeFile = "compose/host-ollama-macos.yml"
            $ollamaBaseUrl = "http://host.docker.internal:11434"
            Write-Ok "Reusing existing host Ollama via host.docker.internal:11434."
        }
    }
} elseif (Test-PortInUse -Port 11434) {
    $ollamaPort = Get-NextFreePort -StartPort 11435
    Write-Warn "Port 11434 is used by another process. Docker Ollama will use 127.0.0.1:$ollamaPort."
}

if ($ollamaMode -eq "docker" -and $hw.GpuVendor -eq "nvidia") {
    $composeFile = "docker-compose.yml:compose/nvidia.yml"
    Write-Ok "NVIDIA GPU detected — enabling compose/nvidia.yml (uses Docker Desktop WSL2 GPU passthrough)."
}

$existingWebUiPort = $null
$ownWebUiRunning = $false
if (Test-Path -LiteralPath $EnvFile) {
    $existingWebUiPort = Read-EnvValue -EnvFile $EnvFile -Key "WEBUI_PORT"
    if ($dockerOk) {
        Push-Location $RepoRoot
        try {
            $prevEap = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            $runningSvcs = & docker compose ps --status running --services 2>$null
            $ErrorActionPreference = $prevEap
            if ($runningSvcs -contains "open-webui") { $ownWebUiRunning = $true }
        } finally {
            Pop-Location
        }
    }
}

if ($ownWebUiRunning -and ($existingWebUiPort -match "^\d+$")) {
    $webuiPort = [int]$existingWebUiPort
    Write-Ok "Keeping existing local-ai-starter Open WebUI port: $webuiPort"
} elseif (Test-PortInUse -Port $webuiPort) {
    $suggestedPort = Get-NextFreePort -StartPort 3001
    if (Test-WebUiResponding -BaseUrl "http://127.0.0.1:$webuiPort") {
        Write-Warn "Port $webuiPort already has a running Open WebUI instance!"
    } else {
        Write-Warn "Port $webuiPort is already in use by another application."
    }
    Write-Info "Next available localhost port: $suggestedPort"
    if ($DryRun) {
        $webuiPort = $suggestedPort
    } else {
        while ($true) {
            $customPort = Read-Host "Enter Open WebUI port 1024-65535 (default $suggestedPort)"
            if ([string]::IsNullOrWhiteSpace($customPort)) { $customPort = "$suggestedPort" }
            if (-not (Test-ValidPort -Value $customPort)) {
                Write-Warn "Invalid port '$customPort'. Please enter a number between 1024 and 65535."
                continue
            }
            if (Test-PortInUse -Port ([int]$customPort)) {
                Write-Warn "Port $customPort is already in use. Please choose another port."
                continue
            }
            $webuiPort = [int]$customPort
            break
        }
    }
} else {
    Write-Ok "Port $webuiPort is free for Open WebUI."
}

# ------------------------------------------------------------------------------
# Step 4: Hardware Preset & Safe .env Generation (UTF-8 without BOM!)
# ------------------------------------------------------------------------------
Write-Header "Step 4/6 — Configuring Hardware Preset & .env"

$presetKey = $hw.RecommendedPreset
if (-not $DryRun) {
    Write-Host "Available hardware presets:"
    Write-Host "  [1] cpu-only       — No GPU / < 4 GB VRAM (4K context)"
    Write-Host "  [2] vram-4-6gb     — 4-6 GB VRAM GPU (4K context, Q8 KV cache)"
    Write-Host "  [3] vram-8gb       — 8 GB VRAM GPU (8K context, Flash Attention, Q8 KV cache)"
    Write-Host "  [4] vram-12-16gb   — 12-16 GB VRAM GPU (16K context, Flash Attention, Q8 KV cache)"
    Write-Host "  [5] vram-24gb-plus — 24 GB+ VRAM GPU (32K context, 2 parallel slots)"
    $presetChoice = Read-Host "Press Enter to accept recommended [$presetKey], or pick 1-5"
    switch ($presetChoice) {
        "1" { $presetKey = "cpu-only" }
        "2" { $presetKey = "vram-4-6gb" }
        "3" { $presetKey = "vram-8gb" }
        "4" { $presetKey = "vram-12-16gb" }
        "5" { $presetKey = "vram-24gb-plus" }
        default { }
    }
}

$presetFile = Join-Path $RepoRoot "config\presets\$presetKey.env"
if (-not (Test-Path -LiteralPath $presetFile)) {
    Write-Err "Preset file missing: $presetFile"
    exit 1
}

$pNumParallel = (Read-EnvValue $presetFile "OLLAMA_NUM_PARALLEL"); if (-not $pNumParallel) { $pNumParallel = "1" }
$pMaxModels   = (Read-EnvValue $presetFile "OLLAMA_MAX_LOADED_MODELS"); if (-not $pMaxModels) { $pMaxModels = "1" }
$pContext     = (Read-EnvValue $presetFile "OLLAMA_CONTEXT_LENGTH"); if (-not $pContext) { $pContext = "8192" }
$pKeepAlive   = (Read-EnvValue $presetFile "OLLAMA_KEEP_ALIVE"); if (-not $pKeepAlive) { $pKeepAlive = "5m" }
$pNoCloud     = (Read-EnvValue $presetFile "OLLAMA_NO_CLOUD"); if (-not $pNoCloud) { $pNoCloud = "1" }
$pFlashAttn   = (Read-EnvValue $presetFile "OLLAMA_FLASH_ATTENTION"); if (-not $pFlashAttn) { $pFlashAttn = "1" }
$pKvCache     = (Read-EnvValue $presetFile "OLLAMA_KV_CACHE_TYPE"); if (-not $pKvCache) { $pKvCache = "q8_0" }

Write-Info "Selected preset  : $presetKey"
Write-Info "Compose stack    : $composeFile"
Write-Info "Ollama mode/URL  : $ollamaMode ($ollamaBaseUrl)"
Write-Info "Open WebUI URL   : http://${webuiBindAddr}:${webuiPort}"
Write-Info "Ollama tuning    : context=$pContext, flash_attn=$pFlashAttn, kv_cache=$pKvCache, keep_alive=$pKeepAlive"

if ($DryRun) {
    Write-Header "Step 5/6 — Service Launch (Skipped in Dry-Run)"
    Write-Info "[Dry-Run] Would write UTF-8 (no BOM) .env and run: docker compose up -d"

    Write-Header "Step 6/6 — Compatible Models Preview (from models/catalog.json)"
    & (Join-Path $RepoRoot "scripts\select-model.ps1") -List

    Write-Header "Dry-Run Complete"
    Write-Ok "No files or containers were modified. Run '.\setup.bat' when ready."
    exit 0
}

$secretKey = ""
if (Test-Path -LiteralPath $EnvFile) {
    $existingKey = Read-EnvValue -EnvFile $EnvFile -Key "WEBUI_SECRET_KEY"
    if (-not [string]::IsNullOrWhiteSpace($existingKey) -and $existingKey -ne "CHANGE_ME_RUN_SETUP_OR_OPENSSL_RAND_HEX_32") {
        $secretKey = $existingKey
        Write-Ok "Preserved existing WEBUI_SECRET_KEY from .env."
    }
    Copy-Item -LiteralPath $EnvFile -Destination "$EnvFile.bak" -Force
    Write-Info "Backed up previous .env to .env.bak"
}

if ([string]::IsNullOrWhiteSpace($secretKey)) {
    $secretKey = New-SecretKey
    Write-Ok "Generated a new random local WEBUI_SECRET_KEY."
}

$timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss 'UTC'")
$envContent = @"
# Generated by local-ai-starter setup.ps1 on $timestamp
# NEVER commit this file to Git.

COMPOSE_PATH_SEPARATOR=:
COMPOSE_PROJECT_NAME=local-ai-starter
COMPOSE_FILE=$composeFile

OLLAMA_MODE=$ollamaMode
HARDWARE_PRESET=$presetKey

WEBUI_BIND_ADDR=$webuiBindAddr
WEBUI_PORT=$webuiPort

OLLAMA_BIND_ADDR=$ollamaBindAddr
OLLAMA_PORT=$ollamaPort
OLLAMA_BASE_URL=$ollamaBaseUrl

WEBUI_SECRET_KEY=$secretKey

OLLAMA_IMAGE=ollama/ollama:latest
OPEN_WEBUI_IMAGE=ghcr.io/open-webui/open-webui:main

OLLAMA_NUM_PARALLEL=$pNumParallel
OLLAMA_MAX_LOADED_MODELS=$pMaxModels
OLLAMA_CONTEXT_LENGTH=$pContext
OLLAMA_KEEP_ALIVE=$pKeepAlive
OLLAMA_NO_CLOUD=$pNoCloud
OLLAMA_FLASH_ATTENTION=$pFlashAttn
OLLAMA_KV_CACHE_TYPE=$pKvCache

SCARF_NO_ANALYTICS=true
DO_NOT_TRACK=true
ANONYMIZED_TELEMETRY=false
"@

Write-Utf8NoBom -Path $EnvFile -Content $envContent
Write-Ok "Wrote $EnvFile (UTF-8 without BOM)."

# ------------------------------------------------------------------------------
# Step 5: Launch Services & Wait for Health
# ------------------------------------------------------------------------------
Write-Header "Step 5/6 — Starting Local AI Stack"
Write-Info "Pulling/starting Docker services (first run may take a few minutes)..."

Push-Location $RepoRoot
try {
    & docker compose up -d
    if ($LASTEXITCODE -ne 0) {
        Write-Err "docker compose up -d failed. If using NVIDIA GPU, verify WSL2 GPU drivers and Docker Desktop WSL2 backend."
        exit 1
    }
} finally {
    Pop-Location
}

$ollamaCheckUrl = "http://127.0.0.1:$ollamaPort"
Write-Info "Waiting for Ollama API at $ollamaCheckUrl ..."
$waited = 0
while (-not (Test-OllamaResponding -BaseUrl $ollamaCheckUrl)) {
    if ($waited -ge 60) {
        Write-Warn "Ollama did not respond within 60s. Check logs: docker compose logs ollama"
        break
    }
    Start-Sleep -Seconds 2
    $waited += 2
}
if (Test-OllamaResponding -BaseUrl $ollamaCheckUrl) {
    Write-Ok "Ollama API is ready!"
}

$webuiCheckUrl = "http://127.0.0.1:$webuiPort"
Write-Info "Waiting for Open WebUI at $webuiCheckUrl/health ..."
Write-Info "(First boot downloads Open WebUI's local embedding model & initializes DB — usually 1-4 minutes once.)"
$waited = 0
while (-not (Test-WebUiResponding -BaseUrl $webuiCheckUrl)) {
    if ($waited -ge 300) {
        Write-Warn "Open WebUI is still starting after 300s. Check logs: docker compose logs -f open-webui"
        break
    }
    Start-Sleep -Seconds 3
    $waited += 3
    if ($waited % 15 -eq 0) {
        Write-Info "Still initializing Open WebUI (${waited}s elapsed)..."
    }
}
if (Test-WebUiResponding -BaseUrl $webuiCheckUrl) {
    Write-Ok "Open WebUI is healthy and ready!"
}

# ------------------------------------------------------------------------------
# Step 6: Hardware-Matched Model Selection & Download
# ------------------------------------------------------------------------------
Write-Header "Step 6/6 — Select AI Model(s) to Download"
& (Join-Path $RepoRoot "scripts\select-model.ps1")

# ------------------------------------------------------------------------------
# Completion Summary
# ------------------------------------------------------------------------------
Write-Header "Setup Complete!"
Write-Host "  Open WebUI URL : http://${webuiBindAddr}:${webuiPort}" -ForegroundColor Green
Write-Host "  Ollama Mode    : $ollamaMode ($ollamaBaseUrl)"
Write-Host "  Hardware Preset: $presetKey"
Write-Host ""
Write-Host "First-time login note:" -ForegroundColor Yellow
Write-Host "  When you open http://${webuiBindAddr}:${webuiPort}, Open WebUI asks you to create an Admin account."
Write-Host "  This account is stored 100% locally in your Docker volume — nothing is sent to the cloud."
Write-Host ""
Write-Host "Useful day-2 commands:" -ForegroundColor Cyan
Write-Host "  Add or remove models : .\scripts\select-model.bat"
Write-Host "  Check health & GPU   : .\scripts\doctor.bat"
Write-Host "  Update containers    : .\scripts\update.bat"
Write-Host "  Stop / Start / Logs  : docker compose down  |  up -d  |  logs -f"
Write-Host "  Full control guide   : docs\USAGE.md"
