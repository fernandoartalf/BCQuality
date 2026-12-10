<#
.SYNOPSIS
    Runs prepared plan-guidance requests against an OpenAI-compatible chat endpoint.

.DESCRIPTION
    Reads request-plan-*.json and index-plan.json from -RequestDirectory (written by
    tools/Test-PlanFixtures.ps1 -PrepareDirectory) and writes
    result-<case-id>.run<k>.json for k = 1..-Runs, the shape that
    tools/Test-PlanFixtures.ps1 -ResultsDirectory scores.

    The static prefix (instructions plus the compact knowledge index) is the first
    system message and is identical for every request so provider-side prompt
    caching can reuse it. The key is read from the environment variable named by
    -ApiKeyVariable and is never written to disk or logged.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $RequestDirectory,
    [Parameter(Mandatory)] [string] $Endpoint,
    [Parameter(Mandatory)] [string] $Model,
    [string] $ApiKeyVariable = 'PLAN_EVAL_API_KEY',
    [ValidateRange(1, 15)] [int] $Runs = 3,
    [ValidateRange(1, 16)] [int] $ThrottleLimit = 4,
    [ValidateRange(1, 10)] [int] $MaxAttempts = 5,
    [string] $Temperature = '0',
    [string] $ResultDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $ResultDirectory) { $ResultDirectory = $RequestDirectory }
$apiKey = [Environment]::GetEnvironmentVariable($ApiKeyVariable)
if ([string]::IsNullOrWhiteSpace($apiKey)) {
    throw "Environment variable $ApiKeyVariable is not set."
}
$indexPath = Join-Path $RequestDirectory 'index-plan.json'
if (-not (Test-Path -LiteralPath $indexPath -PathType Leaf)) {
    throw "index-plan.json not found in $RequestDirectory. Run Test-PlanFixtures.ps1 -PrepareDirectory first."
}
$requestFiles = @(Get-ChildItem -LiteralPath $RequestDirectory -File -Filter 'request-plan-*.json' | Sort-Object Name)
if (-not $requestFiles.Count) { throw "No request-plan-*.json files in $RequestDirectory." }
New-Item -ItemType Directory -Force -Path $ResultDirectory | Out-Null

$indexText = Get-Content -LiteralPath $indexPath -Raw
$jobs = foreach ($file in $requestFiles) {
    foreach ($run in 1..$Runs) { [pscustomobject]@{ Request = $file.FullName; Run = $run } }
}

$results = $jobs | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
    $job = $_
    $request = Get-Content -LiteralPath $job.Request -Raw | ConvertFrom-Json
    $case = $request.cases[0]
    $system = $request.instructions + "`n`nresultSchema:`n" + ($request.resultSchema | ConvertTo-Json -Depth 8 -Compress) +
        "`n`nKnowledge index (JSON array of path, title, keywords, description):`n" + $using:indexText
    $caseDocument = [ordered]@{ context = if ($case.PSObject.Properties.Name -contains 'context') { $case.context } else { $null } }
    if ($case.PSObject.Properties.Name -contains 'appJson') { $caseDocument.appJson = $case.appJson }
    $user = "Case id: $($case.id)`nSupplied context: " + ($caseDocument.context | ConvertTo-Json -Depth 5 -Compress)
    if ($caseDocument.Contains('appJson')) { $user += "`napp.json:`n" + $caseDocument.appJson }
    $user += "`n`nPlan:`n" + $case.plan

    $body = [ordered]@{
        model = $using:Model
        messages = @(
            [ordered]@{ role = 'system'; content = $system },
            [ordered]@{ role = 'user'; content = $user }
        )
        response_format = [ordered]@{ type = 'json_object' }
    }
    if (-not [string]::IsNullOrWhiteSpace($using:Temperature)) { $body.temperature = [double]$using:Temperature }
    $json = $body | ConvertTo-Json -Depth 10
    $headers = @{ Authorization = "Bearer $($using:apiKey)"; 'api-key' = $using:apiKey }

    $outcome = [ordered]@{ id = $case.id; run = $job.Run; ok = $false; error = $null; content = $null }
    for ($attempt = 1; $attempt -le $using:MaxAttempts; $attempt++) {
        try {
            $response = Invoke-RestMethod -Method Post -Uri $using:Endpoint -Headers $headers -ContentType 'application/json' -Body $json -TimeoutSec 300
            $content = [string]$response.choices[0].message.content
            $parsed = $content | ConvertFrom-Json
            if ($parsed.PSObject.Properties.Name -notcontains 'cases') { throw 'Model response has no cases array.' }
            $outcome.ok = $true
            $outcome.content = $content
            break
        } catch {
            $outcome.error = $_.Exception.Message
            $status = $null
            if ($_.Exception.PSObject.Properties.Name -contains 'Response' -and $_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
            $retryable = ($null -eq $status) -or $status -eq 429 -or $status -ge 500
            if (-not $retryable -or $attempt -eq $using:MaxAttempts) { break }
            Start-Sleep -Seconds ([math]::Min(60, [math]::Pow(2, $attempt)))
        }
    }
    [pscustomobject]$outcome
}

$failed = [System.Collections.Generic.List[string]]::new()
foreach ($result in @($results)) {
    if ($result.ok) {
        $path = Join-Path $ResultDirectory "result-$($result.id).run$($result.run).json"
        Set-Content -LiteralPath $path -Value $result.content -Encoding UTF8
    } else {
        $failed.Add("$($result.id) run $($result.run): $($result.error)") | Out-Null
    }
}
if ($failed.Count) {
    Write-Host "Model invocation failed for $($failed.Count) of $(@($results).Count) request(s):" -ForegroundColor Red
    $failed | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host "Wrote $(@($results).Count) result file(s) to $ResultDirectory using model $Model." -ForegroundColor Green
exit 0
