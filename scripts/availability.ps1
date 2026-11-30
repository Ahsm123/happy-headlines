# Kører k6 med stigende trafik mod -Url, dræber article-api-1 efter 20 s og starter den igen efter 40 s.
# Til sidst: availability pr. 5 sekunder og i alt.
param(
    [string]$Url = "http://article-lb/api/v1/latest/articles?count=50",
    [int]$KillAt = 20,
    [int]$StartAt = 40
)

$victim = "happy-headlines-article-api-1-1"
$out = Join-Path $env:TEMP "availability"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out/result.csv" -ErrorAction SilentlyContinue

$k6 = Start-Job -ArgumentList $Url, $out, $PWD -ScriptBlock {
    param($Url, $out, $repo)
    Get-Content "$repo/scripts/availability.js" |
        docker run --rm -i --network happy-headlines_default -v "${out}:/out" -e URL=$Url `
            grafana/k6 run --quiet --log-output=none --out csv=/out/result.csv - 2>$null
}

# Start uret først, når k6 skriver sin første måling (docker run tager et par sekunder).
while (-not (Test-Path "$out/result.csv") -or (Get-Item "$out/result.csv").Length -lt 200) { Start-Sleep -Milliseconds 200 }
Start-Sleep -Seconds $KillAt
Write-Host "t=$KillAt s  docker kill article-api-1" -ForegroundColor Red
docker kill $victim | Out-Null

Start-Sleep -Seconds ($StartAt - $KillAt)
Write-Host "t=$StartAt s  docker start article-api-1" -ForegroundColor Green
docker start $victim | Out-Null

Receive-Job $k6 -Wait -AutoRemoveJob | Select-String 'http_req_failed|http_reqs|http_req_duration'

$rows = Import-Csv "$out/result.csv" | Where-Object metric_name -eq 'http_req_failed'
$t0 = ($rows | ForEach-Object { [long]$_.timestamp } | Measure-Object -Minimum).Minimum
''
'sekund   requests   fejl   availability'
$rows | Group-Object { [math]::Floor(([long]$_.timestamp - $t0) / 5) * 5 } |
    Sort-Object { [int]$_.Name } | ForEach-Object {
        $fail = @($_.Group | Where-Object { [double]$_.metric_value -eq 1 }).Count
        '{0,3}-{1,-3}  {2,8}  {3,5}   {4,10:P2}' -f [int]$_.Name, ([int]$_.Name + 5), $_.Count, $fail, (1 - $fail / $_.Count)
    }
$failTotal = @($rows | Where-Object { [double]$_.metric_value -eq 1 }).Count
''
'I alt: {0} requests, {1} fejl, availability {2:P3}' -f $rows.Count, $failTotal, (1 - $failTotal / $rows.Count)
