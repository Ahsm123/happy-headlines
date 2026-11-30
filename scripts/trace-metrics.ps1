# Regner metrics ud fra de traces, der ligger i Zipkin. Ingen ny instrumentering, kun de spans vi allerede sender.
#   1. RED pr. service og endpoint: rate, fejl og varighed (p50/p95/p99)
#   2. Kald mellem services, også gennem RabbitMQ: antal og fejl pr. kant
#   3. Asynkron forsinkelse: fra POST /publications starter, til consumeren er færdig
#   4. Støj: hvor stor en del af alle spans er /metrics og /health
param(
    [int]$Minutes = 5,
    [string]$Zipkin = "http://localhost:9411"
)

$lookback = $Minutes * 60 * 1000
$traces = Invoke-RestMethod "$Zipkin/api/v2/traces?lookback=$lookback&limit=100000"
$spans = @($traces | ForEach-Object { $_ })
$byId = @{}
foreach ($s in $spans) { $byId[$s.id + $s.kind] = $s; if (-not $byId[$s.id]) { $byId[$s.id] = $s } }

function Svc($s) { $s.localEndpoint.serviceName -replace '^happyheadlines\.', '' }
function Status($s) { [int]($s.tags.'http.response.status_code') }
function IsError($s) { $s.tags.error -or $s.tags.'error.type' -or (Status $s) -ge 500 }
function Pct($values, $p) {
    $sorted = @($values | Sort-Object)
    if ($sorted.Count -eq 0) { return $null }
    [math]::Round($sorted[[math]::Ceiling($p / 100 * $sorted.Count) - 1] / 1000, 1)
}

$noise = @($spans | Where-Object { $_.tags.'url.path' -in '/metrics', '/health' })
$work = @($spans | Where-Object { $_.kind -in 'SERVER', 'CONSUMER' -and $_.tags.'url.path' -notin '/metrics', '/health' })

"`n1) RED pr. service og endpoint, sidste $Minutes min (fra $($traces.Count) traces)"
$work | Group-Object { Svc $_ }, name | ForEach-Object {
    $d = $_.Group.duration
    [pscustomobject]@{
        Service  = Svc $_.Group[0]
        Endpoint = $_.Group[0].name
        Antal    = $_.Count
        '4xx'    = @($_.Group | Where-Object { (Status $_) -ge 400 -and (Status $_) -lt 500 }).Count
        '5xx'    = @($_.Group | Where-Object { IsError $_ }).Count
        'p50 ms' = Pct $d 50
        'p95 ms' = Pct $d 95
        'p99 ms' = Pct $d 99
    }
} | Sort-Object Service, Endpoint | Format-Table -AutoSize

"2) Kald mellem services: HTTP set fra kalderens CLIENT-span, RabbitMQ fra consumerens parent"
$edges = foreach ($s in $spans) {
    if ($s.kind -eq 'CLIENT' -and $s.remoteEndpoint.serviceName) {
        [pscustomobject]@{ Fra = Svc $s; Til = $s.remoteEndpoint.serviceName; Via = 'HTTP'; Fejl = [int][bool](IsError $s) }
    }
    elseif ($s.kind -eq 'CONSUMER' -and $byId[$s.parentId]) {
        [pscustomobject]@{ Fra = Svc $byId[$s.parentId]; Til = Svc $s; Via = 'RabbitMQ'; Fejl = [int][bool](IsError $s) }
    }
}
$edges | Group-Object Fra, Til, Via | ForEach-Object {
    [pscustomobject]@{ Fra = $_.Group[0].Fra; Til = $_.Group[0].Til; Via = $_.Group[0].Via; Kald = $_.Count; Fejl = ($_.Group | Measure-Object Fejl -Sum).Sum }
} | Format-Table -AutoSize

"3) Asynkron forsinkelse: fra POST /publications starter, til consumeren er færdig"
$spans | Where-Object { $_.kind -eq 'CONSUMER' -and $byId[$_.parentId] } | ForEach-Object {
    $root = $byId[$_.parentId]
    [pscustomobject]@{ Consumer = Svc $_; EndToEnd = ($_.timestamp + $_.duration) - $root.timestamp; Http = $root.duration }
} | Group-Object Consumer | ForEach-Object {
    [pscustomobject]@{
        Consumer              = $_.Name
        Antal                 = $_.Count
        'HTTP 202 p95 ms'     = Pct $_.Group.Http 95
        'Til færdig p50 ms'   = Pct $_.Group.EndToEnd 50
        'Til færdig p95 ms'   = Pct $_.Group.EndToEnd 95
    }
} | Format-Table -AutoSize

"4) Støj: $($noise.Count) af $($spans.Count) spans ($([math]::Round(100 * $noise.Count / [math]::Max(1, $spans.Count)))%) er /metrics og /health"
