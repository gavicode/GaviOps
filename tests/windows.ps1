# Testes dos scripts de windows/. Precisa de um PowerShell elevado (o CI roda numa máquina descartável).
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent

# Todos os scripts têm de ser PowerShell válido
Get-ChildItem (Join-Path $raiz 'windows') -Filter *.ps1 | ForEach-Object {
    $erros = $null
    [void][Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$erros)
    if ($erros) { throw "$($_.Name): $($erros[0].Message)" }
    Write-Output "ok   $($_.Name) é PowerShell válido"
}

# Invoke-OutOfTreeTask: roda como SYSTEM, em pasta fechada, e a tarefa se apaga
$alvo = Join-Path $env:TEMP 'tarefa-de-teste.ps1'
Set-Content -LiteralPath $alvo -Value 'Write-Output ("quem=" + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value)'
$tarefa = & (Join-Path $raiz 'windows/Invoke-OutOfTreeTask.ps1') -ScriptPath $alvo -DelaySeconds 10

$pasta = Split-Path $tarefa.Log -Parent
$permitidos = @('S-1-5-18', 'S-1-5-32-544')
$outros = @((Get-Acl -LiteralPath $pasta).Access | Where-Object {
        $_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value -notin $permitidos
    })
if ($outros.Count -gt 0) { throw "a pasta de trabalho está aberta para: $($outros.IdentityReference)" }
$dono = (Get-Acl -LiteralPath $pasta).GetOwner([Security.Principal.SecurityIdentifier]).Value
if ($dono -notin $permitidos) { throw "o dono da pasta de trabalho é $dono" }
Write-Output 'ok   só SYSTEM e Administradores têm acesso à pasta de trabalho'

$limite = (Get-Date).AddSeconds(120)
while ((Get-Date) -lt $limite -and (Get-ScheduledTask -TaskName $tarefa.TaskName -ErrorAction SilentlyContinue)) {
    Start-Sleep -Seconds 2
}
if (Get-ScheduledTask -TaskName $tarefa.TaskName -ErrorAction SilentlyContinue) { throw 'a tarefa não se apagou' }
if (-not (Select-String -LiteralPath $tarefa.Log -SimpleMatch 'quem=S-1-5-18' -Quiet)) { throw 'o script não rodou como SYSTEM' }
Write-Output 'ok   o script rodou como SYSTEM e a tarefa se apagou'

$recusou = $false
try { & (Join-Path $raiz 'windows/Invoke-OutOfTreeTask.ps1') -ScriptPath $alvo -TaskName "a'; b" | Out-Null } catch { $recusou = $true }
if (-not $recusou) { throw 'aceitou um nome de tarefa com aspas' }
Write-Output 'ok   nome de tarefa com aspas é recusado'

Remove-Item -LiteralPath $alvo -Force
Remove-Item -LiteralPath $pasta -Recurse -Force
Write-Output 'todos os testes passaram'
