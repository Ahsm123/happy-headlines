# Skaleringskuben: samme rate mod 1 klon og mod 3 kloner bag nginx,
# og et CPU-billede af europe-db og asia-db undervejs.
# Køres fra repo-roden: .\exam\03-scale-cube\demo.ps1  (eller -Rate 600)

param([int]$Rate = 400)

$k6 = Join-Path $PSScriptRoot 'k6-scale.js'
Push-Location (Join-Path $PSScriptRoot '..\..')

function Show-K6($lines) {
    $lines | ForEach-Object { "$_" } |
        Select-String 'http_req_duration|p\(95\)<200|http_reqs|dropped_iterations|http_req_failed'
}

function Run-K6($base) {
    Get-Content $k6 |
        docker run --rm -i --network happy-headlines_default -e RATE=$Rate -e BASE=$base grafana/k6 run --quiet - 2>&1
}

try {
    # Sørg for at alle tre kloner kører, hvis en tidligere kørsel blev afbrudt.
    docker compose start article-api-1 article-api-2 article-api-3 2>$null | Out-Null

    Write-Host "`n=== 1 · ÉN KLON: article-api-1 direkte, $Rate req/s i 30 s ===" -ForegroundColor Cyan
    Show-K6 (Run-K6 'http://article-api-1:8080')

    Write-Host "`n=== 2 · TRE KLONER: gennem nginx, $Rate req/s i 30 s (X) ===" -ForegroundColor Cyan
    $job = Start-Job -ScriptBlock {
        param($k6, $rate)
        Get-Content $k6 |
            docker run --rm -i --network happy-headlines_default -e RATE=$rate -e BASE=http://article-lb grafana/k6 run --quiet - 2>&1
    } -ArgumentList $k6, $Rate

    Start-Sleep -Seconds 15
    Write-Host "`n=== 3 · CPU midt i testen: europe-db mod asia-db (Z) ===" -ForegroundColor Cyan
    $ids = docker compose ps -q article-api-1 article-api-2 article-api-3 europe-db asia-db
    docker stats --no-stream --format "table {{.Name}}`t{{.CPUPerc}}" $ids

    Write-Host "`n=== Resultat for tre kloner ===" -ForegroundColor Cyan
    Show-K6 (Receive-Job $job -Wait -AutoRemoveJob)
}
finally {
    docker compose start article-api-1 article-api-2 article-api-3 2>$null | Out-Null
    Write-Host "`nAlle tre kloner kører." -ForegroundColor Yellow
    Pop-Location
}
