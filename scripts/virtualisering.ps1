# Spørgsmål 12: starter de tre ArticleApi-kloner med samme image som Development og derefter som Production.
# Til sidst: image-ID, miljø og svar pr. miljø, så man kan se, at kun konfigurationen er skiftet.
param([string]$Tag = "11")

$files = @("-f", "compose.yaml", "-f", "compose.virtualisering.yaml")
$clones = "article-api-1", "article-api-2", "article-api-3"
$env:ARTICLE_TAG = $Tag

function Get-Status($url) {
    try { (Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 5).StatusCode }
    catch { if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { "fejl" } }
}

$rows = foreach ($appEnv in "Development", "Production") {
    $env:APP_ENV = $appEnv
    Write-Host "Starter klonerne som $appEnv ..." -ForegroundColor Cyan
    docker compose @files up -d --no-deps --force-recreate @clones 2>$null | Out-Null
    docker compose @files restart article-lb 2>$null | Out-Null

    # Vent til load balanceren kan nå en klon
    foreach ($i in 1..30) {
        if ((Get-Status "http://localhost:8080/api/v1/latest/articles?count=1") -eq 200) { break }
        Start-Sleep -Seconds 1
    }

    foreach ($clone in $clones) {
        $id = docker compose @files ps -a -q $clone
        [pscustomobject]@{
            Miljø   = $appEnv
            Klon    = $clone
            Image   = (docker inspect --format '{{.Image}}' $id).Substring(7, 12)
            Env     = docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' $id |
                      Select-String '^ASPNETCORE_ENVIRONMENT=' | ForEach-Object { $_.Line.Split('=')[1] }
        }
    }
    [pscustomobject]@{
        Miljø = $appEnv
        Klon  = "via article-lb"
        Image = "articles: $(Get-Status 'http://localhost:8080/api/v1/latest/articles?count=1')"
        Env   = "openapi: $(Get-Status 'http://localhost:8080/openapi/v1.json')"
    }
}

$rows | Format-Table -AutoSize
Remove-Item Env:APP_ENV, Env:ARTICLE_TAG
