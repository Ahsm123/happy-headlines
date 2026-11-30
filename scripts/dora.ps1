# DORA-tal for HappyHeadlines ud fra GitHub Actions-historikken.
# "Deploy" her = et image, som pipelinen har lagt i ghcr.
param([int]$Days = 60)

$since = (Get-Date).ToUniversalTime().AddDays(-$Days)
$runs = gh run list --branch main --event push -L 200 --json number,workflowName,conclusion,headSha,createdAt,updatedAt | ConvertFrom-Json

# Runs under 10 s blev aldrig startet (GitHub-kontoen var låst pga. billing 9.-10. nov).
$started = $runs | Where-Object {
    $created = ([datetime]$_.createdAt).ToUniversalTime()
    $seconds = (([datetime]$_.updatedAt) - ([datetime]$_.createdAt)).TotalSeconds
    $created -ge $since -and $seconds -ge 10
}
$ok = @($started | Where-Object conclusion -eq 'success')
$failed = @($started | Where-Object conclusion -eq 'failure')

$leadTimes = foreach ($run in $ok) {
    $commit = git show -s --format=%cI $run.headSha 2>$null
    if ($commit) { (([datetime]$run.updatedAt) - ([datetime]$commit)).TotalMinutes }
}
$pipeline = foreach ($run in $ok) { (([datetime]$run.updatedAt) - ([datetime]$run.createdAt)).TotalSeconds }

function Get-Median($values) {
    $sorted = @($values | Sort-Object)
    if ($sorted.Count -eq 0) { return 0 }
    $sorted[[int][math]::Floor(($sorted.Count - 1) / 2)]
}

$weeks = [math]::Max(1, $Days / 7)
"Periode: sidste $Days dage"
"Deployment frequency : {0} images i ghcr ({1:N1} pr. uge)" -f $ok.Count, ($ok.Count / $weeks)
"Lead time (median)   : {0:N1} min fra commit til image" -f (Get-Median $leadTimes)
"Pipeline (median)    : {0:N0} s fra push til image, 0 manuelle steps" -f (Get-Median $pipeline)
"Fejlede pipelines    : {0} af {1} ({2:P0}), proxy for change failure rate" -f $failed.Count, ($ok.Count + $failed.Count), ($failed.Count / [math]::Max(1, $ok.Count + $failed.Count))
"Time to restore      : kan ikke måles, vi har intet produktionsmiljø"
