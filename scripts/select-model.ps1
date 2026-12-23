# ==============================================================================
# local-ai-starter - Hardware-Aware Model Selector (Windows PowerShell)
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
if ($hw.VramGb -gt 0) {
    Write-Kv -Label "Hardware" -Value "$($hw.GpuName) ($($hw.VramGb) GB VRAM, $($hw.SystemRamGb) GB RAM)"
} else {
    Write-Kv -Label "Hardware" -Value "$($hw.GpuName) ($($hw.SystemRamGb) GB RAM)"
}

$ollamaPort = Read-EnvValue -EnvFile (Join-Path $RepoRoot ".env") -Key "OLLAMA_PORT"
if (-not $ollamaPort) { $ollamaPort = "11434" }
$ollamaReady = Test-OllamaResponding -BaseUrl "http://127.0.0.1:$ollamaPort"
if ($ollamaReady) {
    Write-Host ""
    Write-Host "  Currently installed models:" -ForegroundColor White
    Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("list") | Out-Null
}

$catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
$models = @($catalog.models)
$tableRule = $script:BoxH * 98

Write-Host ""
Write-Host "  Model Catalog (matched to your hardware):" -ForegroundColor White
Write-Host ("  {0,-4}  {1,-8}  {2,-20}  {3,-16}  {4,-8}  {5}" -f "#", "FIT", "MODEL TAG", "CATEGORY", "SIZE", "DESCRIPTION") -ForegroundColor DarkGray
Write-Host "  $tableRule" -ForegroundColor DarkGray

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
    $badge = "$($script:SymFit) FIT  "
    if ($fit -eq "TIGHT") { $color = "Yellow"; $badge = "$($script:SymTight) TIGHT" }
    elseif ($fit -eq "LARGE") { $color = "Red"; $badge = "$($script:SymLarge) LARGE" }

    Write-Host ("  [{0,2}]  " -f $idx) -ForegroundColor Cyan -NoNewline
    Write-Host ("{0,-8}  " -f $badge) -ForegroundColor $color -NoNewline
    Write-Host ("{0,-20}  " -f $m.tag) -ForegroundColor White -NoNewline
    Write-Host ("{0,-16}  {1,5} GB  " -f $m.category, $m.size_gb) -NoNewline
    Write-Host $m.description -ForegroundColor DarkGray
}

Write-Host "  $tableRule" -ForegroundColor DarkGray
Write-Host "  $($script:SymFit) FIT " -ForegroundColor Green -NoNewline
Write-Host "full GPU speed   " -NoNewline
Write-Host "$($script:SymTight) TIGHT " -ForegroundColor Yellow -NoNewline
Write-Host "may reduce speed/context   " -NoNewline
Write-Host "$($script:SymLarge) LARGE " -ForegroundColor Red -NoNewline
Write-Host "exceeds VRAM"

if ($List) { exit 0 }

if (-not $ollamaReady) {
    Write-Host ""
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
        $ans = Read-Prompt "Continue downloading $Tag anyway? [y/N]"
        if ($ans -notin @("y", "Y", "yes", "YES")) {
            Write-Info "Skipped $Tag."
            return
        }
    }

    $freeGb = Get-FreeDiskGb -TargetPath $RepoRoot
    $needGb = [int][Math]::Ceiling($SizeGb) + 3
    if ($freeGb -gt 0 -and $SizeGb -gt 0 -and $freeGb -lt $needGb) {
        Write-Warn "Low disk space: ~$freeGb GB free, recommended at least $needGb GB for $Tag."
        $ans = Read-Prompt "Proceed anyway? [y/N]"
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
Write-Host "  What would you like to do?" -ForegroundColor White
Write-Host "    1,5,16  Download model(s) by number (comma-separated)"
Write-Host "    [C]     Download any custom tag from https://ollama.com/library"
Write-Host "    [R]     Remove an installed model"
Write-Host "    [U]     Unload a loaded model from GPU VRAM (ollama stop)"
Write-Host "    [S]     Skip / Done"
$selection = Read-Prompt "Your choice [S]"

if ([string]::IsNullOrWhiteSpace($selection) -or $selection -in @("s", "S", "q", "Q")) {
    Write-Info "No model changes made."
    exit 0
}

if ($selection -in @("c", "C")) {
    $customTag = Read-Prompt "Enter exact Ollama model tag (e.g., mistral:7b or phi4:14b)"
    if (-not [string]::IsNullOrWhiteSpace($customTag)) {
        Pull-OneModel -Tag $customTag.Trim() -SizeGb 0 -Fit "CUSTOM"
    }
    exit 0
}

if ($selection -in @("r", "R")) {
    $rmTag = Read-Prompt "Enter exact installed model tag to remove"
    if (-not [string]::IsNullOrWhiteSpace($rmTag)) {
        $ok = Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("rm", $rmTag.Trim())
        if ($ok) { Write-Ok "Removed $($rmTag.Trim())." } else { Write-Err "Could not remove $($rmTag.Trim())." }
    }
    exit 0
}

if ($selection -in @("u", "U")) {
    Write-Host ""
    Write-Host "  Currently loaded models:" -ForegroundColor White
    Invoke-OllamaCmd -RepoRoot $RepoRoot -OllamaArgs @("ps") | Out-Null
    $stopTag = Read-Prompt "Enter exact model tag to unload from VRAM"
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
