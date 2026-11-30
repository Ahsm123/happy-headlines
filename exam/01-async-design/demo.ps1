# Load-tester /demo/sync og /demo/async efter hinanden og viser kun de tal, der skal kigges på.
# Køres fra repo-roden: .\exam\01-async-design\demo.ps1

$script = Join-Path $PSScriptRoot 'loadtest.js'

foreach ($mode in 'sync', 'async') {
    Write-Host "`n=== $($mode.ToUpper()) ===" -ForegroundColor Cyan
    docker compose restart article-api-1 | Out-Null
    Start-Sleep -Seconds 5
    Get-Content $script |
        docker run --rm -i --network happy-headlines_default -e MODE=$mode grafana/k6 run --quiet --duration 30s - |
        Select-String 'http_reqs|http_req_duration|threads'
}
