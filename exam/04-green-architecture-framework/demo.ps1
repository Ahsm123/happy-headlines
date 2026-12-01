# GAF: samme latest-query uden og med index på PublishDate.
# Seeder 100.000 artikler i europe-db, viser EXPLAIN (ANALYZE, BUFFERS) og sletter dem igen.
# Køres fra repo-roden: .\exam\04-green-architecture-framework\demo.ps1

$sql = Join-Path $PSScriptRoot 'explain-publishdate.sql'
Push-Location (Join-Path $PSScriptRoot '..\..')

if (-not (docker compose ps -q europe-db)) {
    Write-Host "europe-db kører ikke. Start systemet først: docker compose up -d" -ForegroundColor Red
    Pop-Location
    return
}

try {
    Write-Host "`nSeeder 100.000 artikler og kører EXPLAIN ANALYZE (ca. 10-20 s) ..." -ForegroundColor Cyan

    Get-Content $sql |
        docker compose exec -T europe-db psql -U postgres -d articledb 2>&1 |
        ForEach-Object { "$_" } |
        Select-String '===|Limit|Gather|Sort|Scan|Buffers|Execution Time' |
        ForEach-Object {
            if ($_.Line -match '===') { Write-Host "`n$($_.Line)" -ForegroundColor Cyan }
            elseif ($_.Line -match 'Buffers|Execution Time|Scan') { Write-Host $_.Line -ForegroundColor Yellow }
            else { Write-Host $_.Line }
        }
}
finally {
    Write-Host "`nSeed-data er slettet, og index er som før." -ForegroundColor Yellow
    Pop-Location
}
