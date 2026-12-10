# sync.ps1 - ponte bidirecional entre esta pasta e github.com/glowpkj/VELORA
# uso:
#   .\sync.ps1 status        -> mostra estado e diferenca com o remoto (so leitura)
#   .\sync.ps1 pull          -> baixa mudancas do repositorio para a pasta (rebuild local)
#   .\sync.ps1 push          -> envia mudancas da pasta para o repositorio (commit + push)
#   .\sync.ps1 sync          -> igual a push, mas tambem puxa antes (evita conflito)
#   .\sync.ps1 push -Message "msg do commit"

param(
    [ValidateSet("status", "pull", "push", "sync")]
    [string]$Action = "sync",
    [string]$Message = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

function Invoke-Git([string[]]$argv) {
    & git.exe @argv
    if ($LASTEXITCODE -ne 0) { throw "git $($argv -join ' ') falhou (exit $LASTEXITCODE)" }
}

if ($Action -eq "status") {
    Invoke-Git @("fetch", "origin", "--prune")
    Write-Host "== branch =="
    & git status -sb
    Write-Host "`n== frente (local vs remoto) =="
    & git log --oneline --decorate -n 10 --all
    Write-Host "`n== alteracoes locais =="
    & git status --porcelain
    exit 0
}

if ($Action -eq "pull") {
    Invoke-Git @("fetch", "origin", "--prune")
    Invoke-Git @("pull", "--rebase", "--autostash", "origin", "main")
    Write-Host "OK: pasta atualizada a partir do remoto."
    exit 0
}

# push e sync
Invoke-Git @("add", "-A")
$staged = & git diff --cached --name-only
if ($staged) {
    if (-not $Message) { $Message = "sync: " + (Get-Date -Format "yyyy-MM-dd HH:mm:ss") }
    Invoke-Git @("commit", "-m", $Message)
} else {
    Write-Host "Sem alteracoes para commitar."
}

if ($Action -eq "sync") {
    Invoke-Git @("fetch", "origin", "--prune")
    & git pull --rebase --autostash origin main
    # primeira vez: repo remoto vazio nao tem branch main para puxar
    if ($LASTEXITCODE -ne 0) {
        & git rebase --abort 2>$null
        Write-Host "Aviso: pull falhou (provavelmente primeiro envio). Seguindo com push."
    }
}

Invoke-Git @("push", "-u", "origin", "HEAD:main")
Write-Host "OK: repositorio atualizado."

