# Sender 10 kommentarer, mens alt virker, og 10 igen, mens ProfanityApi hænger.
# Viser svartid, status og isFiltered pr. kald, tjekker at artikler stadig virker,
# og skriver til sidst et link til Seq med filteret sat ind.
# Køres fra repo-roden: .\exam\02-fault-isolation\demo.ps1

$k6 = Join-Path $PSScriptRoot 'k6-comments.js'
Push-Location (Join-Path $PSScriptRoot '..\..')

function Send-Comments($label) {
    Write-Host "`n=== $label ===" -ForegroundColor Cyan
    Get-Content $k6 |
        docker run --rm -i --network happy-headlines_default grafana/k6 run --quiet --log-format raw - 2>&1 |
        ForEach-Object { "$_" } |
        Select-String '^#\d+'
}

# Sørg for at ProfanityApi kører, hvis en tidligere kørsel blev afbrudt.
docker compose unpause profanity-api 2>$null | Out-Null

Send-Comments 'ALT VIRKER'

Write-Host "`nPauser profanity-api ..." -ForegroundColor Yellow
docker compose pause profanity-api | Out-Null

Send-Comments 'PROFANITY-API HÆNGER'

Write-Host "`n=== ARTIKLER ===" -ForegroundColor Cyan
try {
    $r = Invoke-WebRequest 'http://localhost:8080/api/v1/latest/articles?count=5' -UseBasicParsing
    Write-Host "GET /latest/articles -> $($r.StatusCode)" -ForegroundColor Green
} catch {
    Write-Host "GET /latest/articles fejlede: $($_.Exception.Message)" -ForegroundColor Red
}

docker compose unpause profanity-api | Out-Null
Write-Host "`nprofanity-api kører igen. Breakeren lukker efter 15 s." -ForegroundColor Yellow

Write-Host "`nSeq (Ctrl+klik):" -ForegroundColor Cyan
Write-Host "http://localhost:5342/#/events?filter=EventName%20%3D%20'OnCircuitOpened'"

Pop-Location
