# watch.ps1 - vigilancia viva da pasta. Salva arquivo -> commit -> push automatico.
# uso:
#   .\watch.ps1                 -> debounce de 10s, envia para github
#   .\watch.ps1 -Debounce 5     -> muda a janela de agrupamento
#   .\watch.ps1 -NoPush         -> auto-commit local, sem enviar (envie com .\sync.ps1 push)
# Ctrl+C para parar.

param(
    [int]$Debounce = 10,
    [switch]$NoPush
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$ignoreRegex = '\\(\.git|node_modules|bin|obj|dist|build)\\'

function Get-Snapshot {
    $files = Get-ChildItem $root -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch $ignoreRegex }
    $map = @{}
    foreach ($f in $files) {
        $map[$f.FullName] = "$($f.LastWriteTimeUtc.Ticks):$($f.Length)"
    }
    return $map
}

function Compare-Snapshot($a, $b) {
    if ($a.Count -ne $b.Count) { return $true }
    foreach ($k in $a.Keys) {
        if (-not $b.ContainsKey($k)) { return $true }
        if ($a[$k] -ne $b[$k]) { return $true }
    }
    return $false
}

Write-Host "Vigiando $root (debounce ${Debounce}s). Ctrl+C para parar."

$last = Get-Snapshot
$lastChange = Get-Date

while ($true) {
    Start-Sleep -Seconds 1
    $now = Get-Snapshot
    if (Compare-Snapshot $last $now) {
        $last = $now
        $lastChange = Get-Date
        continue
    }
    if (((Get-Date) - $lastChange).TotalSeconds -lt $Debounce) { continue }

    & git add -A
    $staged = & git diff --cached --name-only
    if (-not $staged) { continue }

    & git commit -m ("auto: " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss"))
    if ($NoPush) {
        Write-Host "commit local $(Get-Date -Format 'HH:mm:ss')"
        continue
    }
    & git pull --rebase --autostash origin main 2>$null
    & git push -u origin HEAD:main 2>$null
    if ($LASTEXITCODE -eq 0) { Write-Host "enviado $(Get-Date -Format 'HH:mm:ss')" }
    else { Write-Host "push falhou, verifique conexao/credencial" }
    $lastChange = Get-Date
}
