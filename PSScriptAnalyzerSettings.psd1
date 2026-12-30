@{
    Severity     = @('Error', 'Warning')
    # Scripts de console: o Write-Host mostra o andamento a quem está rodando, sem ir para o resultado.
    ExcludeRules = @('PSAvoidUsingWriteHost')
}
