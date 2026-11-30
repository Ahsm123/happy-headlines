# Viser for et commit: hvilke services koden rørte, og hvilke pipelines der faktisk kørte.
# Bruges til spørgsmål 11 (time to market). Kræver `gh` logget ind.
#   ./scripts/time-to-market.ps1 164a7bb   # kun ArticleApi
#   ./scripts/time-to-market.ps1 2e1521c   # nyt event i Contracts
param([Parameter(Mandatory)][string]$Sha)

$full    = git rev-parse $Sha
$subject = git log -1 --format='%ad  %s' --date=short $full
$files   = git diff-tree --no-commit-id --name-only -r $full

# Hvilke projekter under src/ blev ændret?
$touched = $files |
    Where-Object { $_ -like 'src/HappyHeadlines.*' } |
    ForEach-Object { ($_ -split '/')[1] -replace 'HappyHeadlines\.', '' } |
    Sort-Object -Unique

Write-Host "`nCommit  : $($full.Substring(0,7))  $subject"
Write-Host "Ændret  : $($touched -join ', ')`n"

$runs = gh run list --commit $full --json workflowName,conclusion,createdAt,updatedAt | ConvertFrom-Json
$shared = @('Contracts', 'ServiceDefaults')

$rows = @(foreach ($r in $runs) {
    # "Publish article image" -> "ArticleApi"
    $svc = (Get-Culture).TextInfo.ToTitleCase(($r.workflowName -split ' ')[1]) + 'Api'
    [pscustomobject]@{
        Pipeline   = $r.workflowName
        Tid        = '{0:N0} s' -f ([datetime]$r.updatedAt - [datetime]$r.createdAt).TotalSeconds
        Status     = $r.conclusion
        'Kode ændret?' = if ($touched -contains $svc) { 'ja' } else { 'NEJ - kun delt kode' }
    }
})
$rows | Sort-Object Pipeline | Format-Table -AutoSize

$wasted = @($rows | Where-Object { $_.'Kode ændret?' -ne 'ja' }).Count
Write-Host "Pipelines kørt              : $($rows.Count)"
Write-Host "Images uden egen ændring    : $wasted"
if ($touched | Where-Object { $shared -contains $_ }) {
    Write-Host "Årsag                       : delt projekt ($(($touched | Where-Object { $shared -contains $_ }) -join ', ')) er i paths: i alle workflows"
}
