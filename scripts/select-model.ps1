# ==============================================================================
# local-ai-starter — Hardware-Aware Model Selector (Windows PowerShell)
# ==============================================================================
[CmdletBinding()]
param(
    [switch]$List,
    [switch]$Help
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
. (Join-Path $ScriptDir "lib.ps1")

if ($Help) {
    Write-Host "Usage: .\scripts\select-model.bat [-List]"
    exit 0
}

$catalogPath = Join-Path $RepoRoot "models\catalog.json"
if (-not (Test-Path -LiteralPath $catalogPath)) {
    Write-Err "Model catalog not found: $catalogPath"
    exit 1
}

$hw = Get-HardwareInfo
Write-Host ""
if ($hw.VramGb -gt 0) {
    Write-Host "Hardware profile: $($hw.GpuName) ($($hw.VramGb) GB VRAM, $($hw.SystemRamGb) GB RAM)" -ForegroundColor Cyan
} else {
    Write-Host "Hardware profile: $($hw.GpuName) ($($hw.SystemRamGb) GB RAM)" -ForegroundColor Cyan
}

$ollamaPort = Read-EnvValue -EnvFile (Join-Path $RepoRoot ".env") -Key "OLLAMA_PORT"
if (-not $ollamaPort) { $ollamaPort = "11434" }
$ollamaReady = Test-OllamaResponding -BaseUrl "http://127.0.0.1:$ollamaPort"
if ($ollamaReady) {
    Write-Host ""
    Write-Host "Currently installed models:" -ForegroundColor Cyan
    Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("list") | Out-Null
}

$catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
$models = @($catalog.models)

Write-Host ""
Write-Host "Available models from models/catalog.json:" -ForegroundColor Cyan
Write-Host ("  {0,-4} {1,-8} {2,-22} {3,-16} {4,-8} {5}" -f "#", "FIT", "MODEL TAG", "CATEGORY", "SIZE", "NOTES")
Write-Host ("  " + ("-" * 100))

$rows = @()
$idx = 0
foreach ($m in $models) {
    $idx++
    $fit = Get-FitLabel -Hardware $hw -MinVram ([int]$m.min_vram_gb) -RecVram ([int]$m.recommended_vram_gb) -MinRam ([int]$m.min_ram_gb)
    $rows += [PSCustomObject]@{
        Index  = $idx
        Tag    = $m.tag
        SizeGb = [double]$m.size_gb
        Fit    = $fit
    }

    $color = "Green"
    $badge = "[FIT]  "
    if ($fit -eq "TIGHT") { $color = "Yellow"; $badge = "[TIGHT]" }
    elseif ($fit -eq "LARGE") { $color = "Red"; $badge = "[LARGE]" }

    Write-Host ("  [{0,2}] " -f $idx) -NoNewline
    Write-Host $badge -ForegroundColor $color -NoNewline
    Write-Host (" {0,-22} {1,-16} {2,5} GB {3}" -f $m.tag, $m.category, $m.size_gb, $m.description)
}

Write-Host ""
Write-Host "  Legend: [FIT] = full GPU speed  |  [TIGHT] = may reduce speed/context  |  [LARGE] = exceeds detected VRAM"

if ($List) { exit 0 }

if (-not $ollamaReady) {
    Write-Warn "Ollama is not responding at http://127.0.0.1:$ollamaPort."
    Write-Info "Start your stack first ('docker compose up -d' or start native Ollama), then re-run .\scripts\select-model.bat."
    exit 1
}

function Pull-OneModel {
    param(
        [string]$Tag,
        [double]$SizeGb,
        [string]$Fit
    )
    if ($Fit -eq "LARGE") {
        Write-Warn "$Tag exceeds your detected hardware budget and may run slowly or fail to load."
        $ans = Read-Host "Continue downloading $Tag anyway? [y/N]"
        if ($ans -notin @("y", "Y", "yes", "YES")) {
            Write-Info "Skipped $Tag."
            return
        }
    }

    $freeGb = Get-FreeDiskGb -TargetPath $RepoRoot
    $needGb = [int][Math]::Ceiling($SizeGb) + 3
    if ($freeGb -gt 0 -and $SizeGb -gt 0 -and $freeGb -lt $needGb) {
        Write-Warn "Low disk space: ~$freeGb GB free, recommended at least $needGb GB for $Tag."
        $ans = Read-Host "Proceed anyway? [y/N]"
        if ($ans -notin @("y", "Y", "yes", "YES")) {
            Write-Info "Skipped $Tag."
            return
        }
    }

    Write-Info "Downloading $Tag from Ollama registry (resumes automatically if interrupted)..."
    $ok = Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("pull", $Tag)
    if ($ok) {
        Write-Ok "Successfully downloaded $Tag!"
    } else {
        Write-Err "Failed to pull '$Tag'. Verify the tag at https://ollama.com/library and check your internet connection."
    }
}

Write-Host ""
Write-Host "Options:"
Write-Host "  Enter model numbers separated by commas (example: 5,7,16)"
Write-Host "  [C] Download a custom model tag from https://ollama.com/library"
Write-Host "  [R] Remove an installed model"
Write-Host "  [U] Unload a loaded model from GPU VRAM (ollama stop)"
Write-Host "  [S] Skip / Done"
$selection = Read-Host "Your selection"

if ([string]::IsNullOrWhiteSpace($selection) -or $selection -in @("s", "S", "q", "Q")) {
    Write-Info "No model changes made."
    exit 0
}

if ($selection -in @("c", "C")) {
    $customTag = Read-Host "Enter exact Ollama model tag (e.g., mistral:7b or phi4:14b)"
    if (-not [string]::IsNullOrWhiteSpace($customTag)) {
        Pull-OneModel -Tag $customTag.Trim() -SizeGb 0 -Fit "CUSTOM"
    }
    exit 0
}

if ($selection -in @("r", "R")) {
    $rmTag = Read-Host "Enter exact installed model tag to remove"
    if (-not [string]::IsNullOrWhiteSpace($rmTag)) {
        $ok = Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("rm", $rmTag.Trim())
        if ($ok) { Write-Ok "Removed $($rmTag.Trim())." } else { Write-Err "Could not remove $($rmTag.Trim())." }
    }
    exit 0
}

if ($selection -in @("u", "U")) {
    Write-Host ""
    Write-Host "Currently loaded models:" -ForegroundColor Cyan
    Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("ps") | Out-Null
    $stopTag = Read-Host "Enter exact model tag to unload from VRAM"
    if (-not [string]::IsNullOrWhiteSpace($stopTag)) {
        $ok = Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("stop", $stopTag.Trim())
        if ($ok) { Write-Ok "Unloaded $($stopTag.Trim()) from VRAM." } else { Write-Err "Could not unload $($stopTag.Trim())." }
    }
    exit 0
}

foreach ($raw in ($selection -split ",")) {
    $clean = ($raw -replace "[^0-9]", "")
    if ($clean -match "^\d+$") {
        $num = [int]$clean
        $target = $rows | Where-Object { $_.Index -eq $num } | Select-Object -First 1
        if ($target) {
            Pull-OneModel -Tag $target.Tag -SizeGb $target.SizeGb -Fit $target.Fit
        } else {
            Write-Warn "Ignoring out-of-range selection: '$raw'"
        }
    } else {
        Write-Warn "Ignoring invalid selection: '$raw'"
    }
}
