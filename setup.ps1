# ==============================================================================
# local-ai-starter - Guided Interactive Setup (Windows PowerShell 5.1 & 7+)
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
local-ai-starter - Cross-platform Local AI Setup (Ollama + Open WebUI)

Usage:
  .\setup.bat              Run guided setup (recommended on Windows)
  .\setup.bat -DryRun      Preview OS, GPU, ports & compatible models without changing anything
  .\setup.bat -Help        Show this help message
"@
    exit 0
}

Write-Banner -Title "local-ai-starter" -Subtitle "Private, Hardware-Tuned Local AI Stack (Ollama + Open WebUI)"

if ($DryRun) {
    Write-Warn "DRY-RUN MODE enabled - preview only; no files or containers will be modified."
}

$EnvFile = Join-Path $RepoRoot ".env"

# ------------------------------------------------------------------------------
# Step 1: Prerequisites & Disk Space
# ------------------------------------------------------------------------------
Write-Step -Current 1 -Total 6 -Title "Checking Prerequisites"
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
    Write-Ok "Docker Desktop and Docker Compose v2 are ready."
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
Write-Step -Current 2 -Total 6 -Title "Detecting Hardware"
Write-Kv -Label "System RAM" -Value "$($hw.SystemRamGb) GB"
Write-Kv -Label "GPU" -Value $hw.GpuName
if ($hw.VramGb -gt 0) {
    Write-Kv -Label "VRAM" -Value "$($hw.VramGb) GB ($($hw.GpuCount) GPU(s) detected)"
} else {
    Write-Kv -Label "VRAM" -Value "None (CPU inference mode)"
}
Write-Ok "Recommended preset: $($hw.RecommendedPreset)"

# ------------------------------------------------------------------------------
# Step 3: Runtime Mode & Port Conflict Detection
# ------------------------------------------------------------------------------
Write-Step -Current 3 -Total 6 -Title "Checking Ports & Existing Services"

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
    Write-Ok "Existing Ollama server detected at http://127.0.0.1:11434"
    if ($DryRun) {
        Write-Info "[Dry-Run] Would offer: (1) Reuse existing host Ollama or (2) Isolated Docker Ollama."
        $ollamaMode = "host"
        $composeFile = "compose/host-ollama-macos.yml"
        $ollamaBaseUrl = "http://host.docker.internal:11434"
    } else {
        Write-Host ""
        Write-Host "  How would you like to connect Ollama?" -ForegroundColor White
        Write-Host "    [1] Reuse existing Windows Ollama at 127.0.0.1:11434 (Recommended)" -ForegroundColor Cyan
        Write-Host "    [2] Run an isolated Docker Ollama container on a separate port"
        $choice = Read-Prompt "Choose [1/2] (default 1)"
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
    Write-Warn "Port 11434 is used by another process - Docker Ollama will use 127.0.0.1:$ollamaPort."
}

if ($ollamaMode -eq "docker" -and $hw.GpuVendor -eq "nvidia") {
    $composeFile = "docker-compose.yml:compose/nvidia.yml"
    Write-Ok "NVIDIA GPU detected - enabling compose/nvidia.yml (WSL2 GPU passthrough)."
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
        Write-Warn "Port $webuiPort already has a running Open WebUI instance."
    } else {
        Write-Warn "Port $webuiPort is already in use by another application."
    }
    Write-Info "Next available localhost port: $suggestedPort"
    if ($DryRun) {
        $webuiPort = $suggestedPort
    } else {
        while ($true) {
            $customPort = Read-Prompt "Enter Open WebUI port 1024-65535 (default $suggestedPort)"
            if ([string]::IsNullOrWhiteSpace($customPort)) { $customPort = "$suggestedPort" }
            if (-not (Test-ValidPort -Value $customPort)) {
                Write-Warn "Invalid port '$customPort'. Enter a number between 1024 and 65535."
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
# Step 4: Hardware Preset & Safe .env Generation
# ------------------------------------------------------------------------------
Write-Step -Current 4 -Total 6 -Title "Configuring Hardware Preset & .env"

$presetKey = $hw.RecommendedPreset
if (-not $DryRun) {
    Write-Host "  Choose a hardware tuning preset:" -ForegroundColor White
    Write-Host "    [1] cpu-only        No GPU / < 4 GB VRAM   (4K context)"
    Write-Host "    [2] vram-4-6gb      4-6 GB VRAM GPU        (4K context, Q8 KV cache)"
    Write-Host "    [3] vram-8gb        8 GB VRAM GPU          (8K context, Flash Attn, Q8 KV)"
    Write-Host "    [4] vram-12-16gb    12-16 GB VRAM GPU      (16K context, Flash Attn, Q8 KV)"
    Write-Host "    [5] vram-24gb-plus  24 GB+ VRAM GPU        (32K context, 2 parallel slots)"
    $presetChoice = Read-Prompt "Press Enter for recommended [$presetKey], or pick 1-5"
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

Write-Host ""
Write-Kv -Label "Preset" -Value $presetKey
Write-Kv -Label "Compose Stack" -Value $composeFile
Write-Kv -Label "Ollama Mode" -Value "$ollamaMode ($ollamaBaseUrl)"
Write-Kv -Label "Open WebUI URL" -Value "http://${webuiBindAddr}:${webuiPort}"
Write-Kv -Label "Ollama Tuning" -Value "context=$pContext, flash_attn=$pFlashAttn, kv_cache=$pKvCache, keep_alive=$pKeepAlive"

if ($DryRun) {
    Write-Step -Current 5 -Total 6 -Title "Service Launch (Skipped in Dry-Run)"
    Write-Info "[Dry-Run] Would write UTF-8 (no BOM) .env and run: docker compose up -d"

    Write-Step -Current 6 -Total 6 -Title "Compatible Models Preview (models/catalog.json)"
    & (Join-Path $RepoRoot "scripts\select-model.ps1") -List

    Write-Banner -Title "Dry-Run Complete" -Subtitle "No changes were made. Run .\setup.bat whenever you're ready!" -BorderColor Green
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
Write-Ok "Saved local configuration to .env (UTF-8 without BOM)."

# ------------------------------------------------------------------------------
# Step 5: Launch Services & Wait with Spinner
# ------------------------------------------------------------------------------
Write-Step -Current 5 -Total 6 -Title "Starting Local AI Stack"
Write-Info "Starting Docker services (first image pull may take a few minutes)..."
Write-Host ""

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
Write-Host ""

$ollamaCheckUrl = "http://127.0.0.1:$ollamaPort"
$ollamaRes = Wait-ForUrl -Url "$ollamaCheckUrl/api/version" -Label "Waiting for Ollama API ($ollamaCheckUrl)..." -MaxSeconds 60
if ($ollamaRes.Ready) {
    Write-Ok "Ollama API is ready!"
} else {
    Write-Warn "Ollama did not respond within 60s. Check logs: docker compose logs ollama"
}

$webuiCheckUrl = "http://127.0.0.1:$webuiPort"
Write-Info "First launch initializes the local DB & embedding model (~1-4 min once)."
$webuiRes = Wait-ForUrl -Url "$webuiCheckUrl/health" -Label "Initializing Open WebUI ($webuiCheckUrl)..." -MaxSeconds 300
if ($webuiRes.Ready) {
    if ($webuiRes.Elapsed -gt 0) {
        $dur = Format-Duration -Seconds $webuiRes.Elapsed
        Write-Ok "Open WebUI is healthy and ready! ($dur)"
    } else {
        Write-Ok "Open WebUI is healthy and ready!"
    }
} else {
    Write-Warn "Open WebUI is still starting after 5 min. Follow logs: docker compose logs -f open-webui"
}

# ------------------------------------------------------------------------------
# Step 6: Hardware-Matched Model Selection & Download
# ------------------------------------------------------------------------------
Write-Step -Current 6 -Total 6 -Title "Select AI Model(s) to Download"
& (Join-Path $RepoRoot "scripts\select-model.ps1")

# ------------------------------------------------------------------------------
# Polished Completion Card
# ------------------------------------------------------------------------------
Write-Banner -Title "Setup Complete - Your Local AI Is Ready!" -Subtitle "Everything is running locally on 127.0.0.1." -BorderColor Green

Write-Kv -Label "Open WebUI" -Value "http://${webuiBindAddr}:${webuiPort}" -ValueColor Green
Write-Kv -Label "Ollama API" -Value "$ollamaMode ($ollamaBaseUrl)"
Write-Kv -Label "Hardware Preset" -Value $presetKey

Write-Host ""
Write-Host "  $($script:SymInfo) First-time login note:" -ForegroundColor Yellow
Write-Host "    Create your Admin account at http://${webuiBindAddr}:${webuiPort}."
Write-Host "    It is stored 100% locally in your Docker volume - nothing goes to the cloud."
Write-Host ""
Write-Host "  Everyday Commands:" -ForegroundColor White
Write-Kv -Label "Manage models" -Value ".\scripts\select-model.bat"
Write-Kv -Label "Health & GPU" -Value ".\scripts\doctor.bat"
Write-Kv -Label "Update stack" -Value ".\scripts\update.bat"
Write-Kv -Label "Stop / Start" -Value "docker compose down  |  docker compose up -d"
Write-Kv -Label "Control guide" -Value "docs\USAGE.md"
Write-Host ""
