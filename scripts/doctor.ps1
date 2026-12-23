# ==============================================================================
# local-ai-starter — System & Stack Doctor (Windows PowerShell)
# ==============================================================================
$ErrorActionPreference = "Continue"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
. (Join-Path $ScriptDir "lib.ps1")

$pass = 0; $warn = 0; $fail = 0
function Pass { param([string]$m) Write-Ok $m; $script:pass++ }
function Warn { param([string]$m) Write-Warn $m; $script:warn++ }
function Fail { param([string]$m) Write-Err $m; $script:fail++ }

Write-Header "local-ai-starter — System & Stack Doctor (Windows)"

$hw = Get-HardwareInfo
Pass "OS: Windows | RAM: $($hw.SystemRamGb) GB | GPU: $($hw.GpuName) ($($hw.VramGb) GB VRAM)"
Write-Info "Recommended hardware preset: $($hw.RecommendedPreset)"

$freeGb = Get-FreeDiskGb -TargetPath $RepoRoot
if ($freeGb -ge 10) { Pass "Free disk space: ~$freeGb GB" } else { Warn "Low free disk space: ~$freeGb GB" }

if (Test-DockerReady) {
    Pass "Docker Desktop and Compose v2 are operational."
} else {
    Fail "Docker check failed."
}

$envFile = Join-Path $RepoRoot ".env"
$ollamaPort = "11434"
$webuiPort = "3000"

if (Test-Path -LiteralPath $envFile) {
    Pass "Found local configuration: $envFile"
    $p = Read-EnvValue $envFile "OLLAMA_PORT"; if ($p) { $ollamaPort = $p }
    $w = Read-EnvValue $envFile "WEBUI_PORT"; if ($w) { $webuiPort = $w }
    $bind = Read-EnvValue $envFile "WEBUI_BIND_ADDR"
    $noCloud = Read-EnvValue $envFile "OLLAMA_NO_CLOUD"
    $secret = Read-EnvValue $envFile "WEBUI_SECRET_KEY"

    if ([string]::IsNullOrWhiteSpace($secret) -or $secret -eq "CHANGE_ME_RUN_SETUP_OR_OPENSSL_RAND_HEX_32") {
        Fail "WEBUI_SECRET_KEY is missing or still using placeholder! Re-run .\setup.bat."
    } else {
        Pass "WEBUI_SECRET_KEY is configured."
    }

    if ($bind -eq "127.0.0.1") {
        Pass "Open WebUI is bound strictly to localhost (127.0.0.1:$webuiPort)."
    } else {
        Warn "Open WebUI bind address is '$bind' (exposed beyond localhost)."
    }

    if ($noCloud -eq "1") {
        Pass "OLLAMA_NO_CLOUD=1 (100% local inference enforced)."
    } else {
        Warn "OLLAMA_NO_CLOUD is not set to 1."
    }
} else {
    Warn "No .env file found yet (run .\setup.bat first). Checking default ports 11434 & 3000..."
}

$ollamaUrl = "http://127.0.0.1:$ollamaPort"
if (Test-OllamaResponding -BaseUrl $ollamaUrl) {
    Pass "Ollama API responding at $ollamaUrl"
    Write-Info "Installed models:"
    Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("list") | Out-Null
    Write-Info "Loaded models (GPU/CPU offload check via 'ollama ps'):"
    Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("ps") | Out-Null
} else {
    Warn "Ollama API is not responding at $ollamaUrl."
}

$webuiUrl = "http://127.0.0.1:$webuiPort"
if (Test-WebUiResponding -BaseUrl $webuiUrl) {
    Pass "Open WebUI is healthy at $webuiUrl"
} else {
    Warn "Open WebUI is not responding at $webuiUrl/health."
}

if (Test-Path -LiteralPath $envFile) {
    Write-Info "local-ai-starter container status:"
    Push-Location $RepoRoot
    try { & docker compose ps } finally { Pop-Location }
}

Write-Header "Doctor Summary"
Write-Host "  Passed: $pass  |  Warnings: $warn  |  Failed: $fail"
if ($fail -gt 0) { exit 1 }
