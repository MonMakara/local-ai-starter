# ==============================================================================
# local-ai-starter — Shared PowerShell Library (Windows PowerShell 5.1 & 7+)
# ==============================================================================

function Write-Info   { param([string]$Msg) Write-Host "[INFO] $Msg" -ForegroundColor Cyan }
function Write-Ok     { param([string]$Msg) Write-Host "[ OK ] $Msg" -ForegroundColor Green }
function Write-Warn   { param([string]$Msg) Write-Host "[WARN] $Msg" -ForegroundColor Yellow }
function Write-Err    { param([string]$Msg) Write-Host "[FAIL] $Msg" -ForegroundColor Red }
function Write-Header {
    param([string]$Title)
    Write-Host ""
    Write-Host $Title -ForegroundColor Cyan
    Write-Host ("-" * 72)
}

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    # Normalize to LF so Docker Compose on Windows/WSL2 parses .env cleanly without BOM or CR issues
    $normalized = $Content -replace "`r`n", "`n"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $normalized, $utf8NoBom)
}

function Read-EnvValue {
    param(
        [string]$EnvFile,
        [string]$Key
    )
    if (-not (Test-Path -LiteralPath $EnvFile)) { return $null }
    $lines = Get-Content -LiteralPath $EnvFile -ErrorAction SilentlyContinue
    $match = $null
    foreach ($line in $lines) {
        if ($line -match "^\s*$([regex]::Escape($Key))=(.*)$") {
            $match = $Matches[1].Trim()
        }
    }
    if ($null -eq $match) { return $null }
    if (($match.StartsWith('"') -and $match.EndsWith('"')) -or ($match.StartsWith("'") -and $match.EndsWith("'"))) {
        $match = $match.Substring(1, $match.Length - 2)
    }
    return $match
}

function New-SecretKey {
    $bytes = New-Object byte[] 32
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $rng.GetBytes($bytes)
    } finally {
        $rng.Dispose()
    }
    return ([System.BitConverter]::ToString($bytes) -replace '-', '').ToLowerInvariant()
}

function Get-HardwareInfo {
    $ramGb = 8
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $ramGb = [int][Math]::Round($cs.TotalPhysicalMemory / 1GB)
    } catch {
        $ramGb = 8
    }
    if ($ramGb -lt 1) { $ramGb = 4 }

    $gpuVendor = "none"
    $gpuName = "CPU Only (No NVIDIA GPU detected)"
    $vramGb = 0
    $gpuCount = 0

    $nvidiaSmi = Get-Command "nvidia-smi" -ErrorAction SilentlyContinue
    if ($nvidiaSmi) {
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        try {
            $smiLines = & $nvidiaSmi.Source --query-gpu=name,memory.total --format=csv,noheader,nounits 2>$null
            $bestMb = 0
            $bestName = ""
            foreach ($line in $smiLines) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                $parts = $line -split ","
                if ($parts.Count -ge 2) {
                    $gpuCount++
                    $name = $parts[0].Trim()
                    $mbRaw = ($parts[1] -replace "[^0-9]", "")
                    if ($mbRaw -match "^\d+$") {
                        $mb = [int]$mbRaw
                        if ($mb -gt $bestMb) {
                            $bestMb = $mb
                            $bestName = $name
                        }
                    }
                }
            }
            if ($bestMb -gt 0) {
                $gpuVendor = "nvidia"
                $gpuName = $bestName
                $vramGb = [int][Math]::Floor(($bestMb + 512) / 1024)
            }
        } catch {
            # Ignore nvidia-smi errors and fall back cleanly
        } finally {
            $ErrorActionPreference = $prevEap
        }
    }

    $preset = "cpu-only"
    if ($gpuVendor -eq "none" -or $vramGb -lt 4) {
        $preset = "cpu-only"
    } elseif ($vramGb -le 6) {
        $preset = "vram-4-6gb"
    } elseif ($vramGb -le 10) {
        $preset = "vram-8gb"
    } elseif ($vramGb -le 20) {
        $preset = "vram-12-16gb"
    } else {
        $preset = "vram-24gb-plus"
    }

    return [PSCustomObject]@{
        OS                = "windows"
        SystemRamGb       = $ramGb
        GpuVendor         = $gpuVendor
        GpuName           = $gpuName
        VramGb            = $vramGb
        GpuCount          = $gpuCount
        RecommendedPreset = $preset
    }
}

function Test-DockerReady {
    $dockerCmd = Get-Command "docker" -ErrorAction SilentlyContinue
    if (-not $dockerCmd) {
        Write-Err "Docker is not installed."
        Write-Info "Install Docker Desktop for Windows (with WSL2 enabled): https://docs.docker.com/desktop/setup/install/windows-install/"
        return $false
    }

    # Temporarily relax ErrorActionPreference so Windows PowerShell 5.1 does not
    # turn native command stderr into a terminating NativeCommandError.
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        & docker info 2>&1 | Out-Null
        $infoExit = $LASTEXITCODE
        if ($infoExit -ne 0) {
            Write-Err "Docker is installed, but Docker Desktop is not running."
            Write-Info "Start Docker Desktop from the Start Menu and wait until it shows 'Engine running'."
            return $false
        }

        & docker compose version 2>&1 | Out-Null
        $composeExit = $LASTEXITCODE
        if ($composeExit -ne 0) {
            Write-Err "Docker Compose v2 ('docker compose') is not available."
            Write-Info "Update Docker Desktop to the latest version."
            return $false
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }

    return $true
}

function Test-ValidPort {
    param([string]$Value)
    if ($Value -notmatch "^\d+$") { return $false }
    $num = [int]$Value
    return ($num -ge 1024 -and $num -le 65535)
}

function Test-PortInUse {
    param([int]$Port)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect("127.0.0.1", $Port, $null, $null)
        $connected = $iar.AsyncWaitHandle.WaitOne(300, $false)
        if ($connected -and $client.Connected) {
            $client.EndConnect($iar)
            return $true
        }
        return $false
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Get-NextFreePort {
    param([int]$StartPort)
    $port = $StartPort
    $attempts = 0
    while ((Test-PortInUse -Port $port) -and ($attempts -lt 50)) {
        $port++
        $attempts++
    }
    return $port
}

function Test-HttpOk {
    param([string]$Url)
    try {
        $resp = Invoke-WebRequest -Uri $Url -TimeoutSec 3 -UseBasicParsing -ErrorAction Stop
        return ($resp.StatusCode -ge 200 -and $resp.StatusCode -lt 300)
    } catch {
        return $false
    }
}

function Test-OllamaResponding {
    param([string]$BaseUrl = "http://127.0.0.1:11434")
    return (Test-HttpOk -Url "$BaseUrl/api/version")
}

function Test-WebUiResponding {
    param([string]$BaseUrl = "http://127.0.0.1:3000")
    return (Test-HttpOk -Url "$BaseUrl/health")
}

function Get-FreeDiskGb {
    param([string]$TargetPath)
    try {
        $root = [System.IO.Path]::GetPathRoot((Resolve-Path -LiteralPath $TargetPath).Path)
        $driveName = $root.TrimEnd('\').TrimEnd(':')
        $drive = Get-PSDrive -Name $driveName -ErrorAction Stop
        return [int][Math]::Floor($drive.Free / 1GB)
    } catch {
        return 0
    }
}

function Get-FitLabel {
    param(
        $Hardware,
        [int]$MinVram,
        [int]$RecVram,
        [int]$MinRam
    )
    if ($Hardware.GpuVendor -eq "none" -or $Hardware.VramGb -lt 2) {
        if ($Hardware.SystemRamGb -ge $MinRam -and $MinVram -le 4) { return "FIT" }
        if ($Hardware.SystemRamGb -ge $MinRam -and $MinVram -le 8) { return "TIGHT" }
        return "LARGE"
    }
    if ($Hardware.VramGb -ge $RecVram) { return "FIT" }
    if ($Hardware.VramGb -ge $MinVram) { return "TIGHT" }
    return "LARGE"
}

function Invoke-OllamaCmd {
    param(
        [string]$RepoRoot,
        [string[]]$OllamaArgs
    )
    $envFile = Join-Path $RepoRoot ".env"
    $mode = Read-EnvValue -EnvFile $envFile -Key "OLLAMA_MODE"
    if ([string]::IsNullOrWhiteSpace($mode)) {
        if ((Get-Command "ollama" -ErrorAction SilentlyContinue) -and (Test-OllamaResponding -BaseUrl "http://127.0.0.1:11434")) {
            $mode = "host"
        } else {
            $mode = "docker"
        }
    }

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        if ($mode -eq "host") {
            $ollamaCmd = Get-Command "ollama" -ErrorAction SilentlyContinue
            if (-not $ollamaCmd) {
                Write-Err "OLLAMA_MODE=host is configured, but 'ollama' CLI was not found on PATH."
                return $false
            }
            & $ollamaCmd.Source @OllamaArgs | Out-Host
            return ($LASTEXITCODE -eq 0)
        } else {
            Push-Location $RepoRoot
            try {
                & docker compose exec ollama ollama @OllamaArgs | Out-Host
                return ($LASTEXITCODE -eq 0)
            } finally {
                Pop-Location
            }
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }
}
