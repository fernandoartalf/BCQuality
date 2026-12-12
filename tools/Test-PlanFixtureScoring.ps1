<#
.SYNOPSIS
    Regression checks for the plan-guidance evaluation harness itself.

.DESCRIPTION
    Builds synthetic fixtures and results in a scratch directory and runs
    tools/Test-PlanFixtures.ps1 against them. It proves the validator rejects
    malformed fixtures, the scorer accepts and rejects the right result shapes,
    prepared requests are deterministic and never carry expected answers, and
    article registrations merge into fixture expectations. It needs no model.
#>
[CmdletBinding()]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..'))
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path -LiteralPath $Root).Path
$tool = Join-Path $PSScriptRoot 'Test-PlanFixtures.ps1'
$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ("bcquality-plan-selftest-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $scratch | Out-Null

$articleA = 'microsoft/knowledge/performance/job-queue-handlers-must-propagate-failures.md'
$articleB = 'microsoft/knowledge/performance/job-queue-external-effects-must-be-idempotent.md'
$articleC = 'microsoft/knowledge/performance/avoid-commit-inside-loops.md'
$articleD = 'microsoft/knowledge/performance/job-queue-category-code-serializes-conflicting-jobs.md'
$extras = @(
    'microsoft/knowledge/performance/job-queue-handlers-must-not-require-ui.md',
    'microsoft/knowledge/performance/job-queue-on-hold-does-not-stop-running-work.md',
    'microsoft/knowledge/events/register-workflow-libraries-through-extension-points.md',
    'microsoft/knowledge/events/external-business-events-require-commit-for-notification.md'
)

$failures = [System.Collections.Generic.List[string]]::new()

function Get-ModelId {
    param([string] $FixtureId)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("plan:$FixtureId"))
        return 'plan-' + ([System.BitConverter]::ToString($hash) -replace '-', '').Substring(0, 8).ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Write-Json {
    param([string] $Path, [object] $Value)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    ConvertTo-Json -InputObject $Value -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function New-Fixture {
    param([string] $Directory, [string] $Id, [hashtable] $Properties, [switch] $WithRepository)
    $fixture = @{
        kind = 'feature'; format = 'freeform'; plan = 'plan.md'
        expectedOutcome = 'completed'; mustInclude = @(); mustNotInclude = @(); maximumSelected = 4
    }
    foreach ($key in $Properties.Keys) { $fixture[$key] = $Properties[$key] }
    $folder = Join-Path $Directory $Id
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
    Set-Content -LiteralPath (Join-Path $folder 'plan.md') -Value "A synthetic plan with no identifiers." -Encoding UTF8
    if ($WithRepository) {
        New-Item -ItemType Directory -Force -Path (Join-Path $folder 'repo') | Out-Null
        Set-Content -LiteralPath (Join-Path $folder 'repo/app.json') -Value '{"application":"27.0.0.0"}' -Encoding UTF8
    }
    Write-Json -Path (Join-Path $folder 'fixture.json') -Value $fixture
}

function New-BaseFixtures {
    param([string] $Directory)
    New-Fixture -Directory $Directory -Id 'alpha' -Properties @{ mustInclude = @($articleA, $articleB); mustNotInclude = @($articleC) }
    New-Fixture -Directory $Directory -Id 'beta' -Properties @{ expectedOutcome = 'no-knowledge'; maximumSelected = 0 }
    New-Fixture -Directory $Directory -Id 'phase-x' -Properties @{ format = 'structured'; mustInclude = @($articleA); pair = @{ role = 'phase'; with = 'whole-x' } }
    New-Fixture -Directory $Directory -Id 'whole-x' -Properties @{ format = 'structured'; mustInclude = @($articleB); pair = @{ role = 'whole'; with = 'phase-x' } }
    New-Fixture -Directory $Directory -Id 'repo-y' -Properties @{
        format = 'structured'; repository = 'repo'; mustInclude = @($articleA)
        anchors = @{ $articleA = '2.3' }
    } -WithRepository
}

function Write-Result {
    param([string] $Directory, [string] $FixtureId, [int] $Run, [string] $Outcome, [object[]] $Selected, [object] $Context)
    $case = [ordered]@{ id = (Get-ModelId $FixtureId); outcome = $Outcome; selected = @($Selected) }
    if ($Context) { $case.context = $Context }
    Write-Json -Path (Join-Path $Directory "result-$(Get-ModelId $FixtureId).run$Run.json") -Value @{ cases = @($case) }
}

function New-PerfectResults {
    param([string] $Directory, [int] $Runs = 1)
    foreach ($run in 1..$Runs) {
        Write-Result $Directory 'alpha' $run 'completed' @(@{ path = $articleA; 'used-for' = 'a' }, @{ path = $articleB; 'used-for' = 'b' })
        Write-Result $Directory 'beta' $run 'no-knowledge' @()
        Write-Result $Directory 'phase-x' $run 'completed' @(@{ path = $articleA; 'used-for' = 'a' })
        Write-Result $Directory 'whole-x' $run 'completed' @(@{ path = $articleA; 'used-for' = 'a' }, @{ path = $articleB; 'used-for' = 'b' })
        Write-Result $Directory 'repo-y' $run 'completed' @(@{ path = $articleA; 'used-for' = 'Task 2.3 - handler' }) @{ 'bc-version' = '27'; unknown = @() }
    }
}

function Invoke-Tool {
    param([string[]] $Arguments)
    $output = & pwsh -NoProfile -File $tool -Root $Root @Arguments 2>&1 | Out-String
    return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = $output }
}

function Assert-Case {
    param([string] $Name, [object] $Result, [int] $ExpectedExit, [string] $ExpectedText)
    $ok = $Result.ExitCode -eq $ExpectedExit
    if ($ok -and $ExpectedText) { $ok = $Result.Output -match [regex]::Escape($ExpectedText) }
    if ($ok) {
        Write-Host "  ok   $Name" -ForegroundColor Green
    } else {
        Write-Host "  FAIL $Name (exit $($Result.ExitCode), expected $ExpectedExit; text '$ExpectedText')" -ForegroundColor Red
        Write-Host $Result.Output
        $failures.Add($Name) | Out-Null
    }
}

try {
    # Static validation
    $good = Join-Path $scratch 'fixtures-good'
    New-BaseFixtures -Directory $good
    Assert-Case 'valid synthetic corpus passes' (Invoke-Tool @('-FixtureDirectory', $good)) 0 'PASSED'

    $cases = [ordered]@{
        'missing article path fails' = @{ Id = 'bad'; Properties = @{ mustInclude = @('microsoft/knowledge/performance/does-not-exist.md') }; Text = 'does not exist' }
        'article on both sides fails' = @{ Id = 'bad'; Properties = @{ mustInclude = @($articleA); mustNotInclude = @($articleA) }; Text = 'both mustInclude and mustNotInclude' }
        'no-knowledge with mustInclude fails' = @{ Id = 'bad'; Properties = @{ expectedOutcome = 'no-knowledge'; mustInclude = @($articleA) }; Text = 'no-knowledge fixture must have an empty' }
        'completed without mustInclude fails' = @{ Id = 'bad'; Properties = @{}; Text = 'needs at least one mustInclude' }
        'maximumSelected below mustInclude fails' = @{ Id = 'bad'; Properties = @{ mustInclude = @($articleA, $articleB); maximumSelected = 1 }; Text = 'maximumSelected is smaller' }
        'unknown property fails' = @{ Id = 'bad'; Properties = @{ mustInclude = @($articleA); surprise = 1 }; Text = "unknown fixture property 'surprise'" }
        'unmirrored pair fails' = @{ Id = 'bad'; Properties = @{ mustInclude = @($articleA); pair = @{ role = 'phase'; with = 'alpha' } }; Text = 'not mirrored' }
        'anchor outside mustInclude fails' = @{ Id = 'bad'; Properties = @{ format = 'structured'; mustInclude = @($articleA); anchors = @{ $articleB = '1.1' } }; Text = 'is not in mustInclude' }
    }
    foreach ($name in $cases.Keys) {
        $directory = Join-Path $scratch ("fixtures-" + ($name -replace '[^a-z]', ''))
        New-Fixture -Directory $directory -Id 'alpha' -Properties @{ mustInclude = @($articleA) }
        New-Fixture -Directory $directory -Id $cases[$name].Id -Properties $cases[$name].Properties
        Assert-Case $name (Invoke-Tool @('-FixtureDirectory', $directory)) 1 $cases[$name].Text
    }

    $extraFile = Join-Path $scratch 'fixtures-extrafile'
    New-Fixture -Directory $extraFile -Id 'alpha' -Properties @{ mustInclude = @($articleA); repository = 'repo' } -WithRepository
    Set-Content -LiteralPath (Join-Path $extraFile 'alpha/repo/Extra.al') -Value 'codeunit 1 X {}' -Encoding UTF8
    Assert-Case 'repository with source file fails' (Invoke-Tool @('-FixtureDirectory', $extraFile)) 1 'must contain only app.json'

    $unknownRegistration = Join-Path $scratch 'registrations-unknown'
    Write-Json -Path (Join-Path $unknownRegistration 'performance/job-queue-category-code-serializes-conflicting-jobs.json') -Value @{ mustIncludeIn = @('nope') }
    Assert-Case 'registration naming unknown fixture fails' (Invoke-Tool @('-FixtureDirectory', $good, '-RegistrationDirectory', $unknownRegistration)) 1 "unknown fixture 'nope'"

    # Prepare: deterministic, neutral
    $prepareA = Join-Path $scratch 'prepare-a'
    $prepareB = Join-Path $scratch 'prepare-b'
    Assert-Case 'prepare succeeds' (Invoke-Tool @('-FixtureDirectory', $good, '-PrepareDirectory', $prepareA)) 0 'Prepared 5'
    Invoke-Tool @('-FixtureDirectory', $good, '-PrepareDirectory', $prepareB) | Out-Null
    $hashesA = Get-ChildItem $prepareA -Filter 'request-plan-*.json' | Sort-Object Name | ForEach-Object { "$($_.Name):$((Get-FileHash $_.FullName).Hash)" }
    $hashesB = Get-ChildItem $prepareB -Filter 'request-plan-*.json' | Sort-Object Name | ForEach-Object { "$($_.Name):$((Get-FileHash $_.FullName).Hash)" }
    if (($hashesA -join '|') -ceq ($hashesB -join '|') -and $hashesA.Count -eq 5) {
        Write-Host '  ok   prepared requests are deterministic' -ForegroundColor Green
    } else {
        Write-Host '  FAIL prepared requests are not deterministic' -ForegroundColor Red
        $failures.Add('prepared requests are deterministic') | Out-Null
    }
    $leaks = @(Get-ChildItem $prepareA -Filter 'request-plan-*.json' | Where-Object {
        $text = Get-Content -LiteralPath $_.FullName -Raw
        $text -match 'mustInclude|mustNotInclude|expectedOutcome|alpha|beta|whole-x|phase-x|repo-y'
    })
    if (-not $leaks.Count) {
        Write-Host '  ok   requests carry no expectations or fixture ids' -ForegroundColor Green
    } else {
        Write-Host "  FAIL requests leak expectations: $($leaks.Name -join ', ')" -ForegroundColor Red
        $failures.Add('requests carry no expectations') | Out-Null
    }
    $requestText = Get-Content -LiteralPath (Join-Path $prepareA "request-$(Get-ModelId 'repo-y').json") -Raw
    if ($requestText -match '27\.0\.0\.0' -and $requestText -match '## Worklist' -and $requestText -match '## Relevance' -and $requestText -match '## Action' -and $requestText -match 'name the matching identifier') {
        Write-Host '  ok   request carries app.json and the skill instructions' -ForegroundColor Green
    } else {
        Write-Host '  FAIL request lacks app.json or skill instructions' -ForegroundColor Red
        $failures.Add('request content') | Out-Null
    }

    # Scoring
    $perfect = Join-Path $scratch 'results-perfect'
    New-PerfectResults -Directory $perfect
    Assert-Case 'perfect results pass' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $perfect)) 0 'PASSED'

    $missed = Join-Path $scratch 'results-missed'
    New-PerfectResults -Directory $missed
    Write-Result $missed 'alpha' 1 'completed' @(@{ path = $articleA; 'used-for' = 'a' })
    $missedRun = Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $missed)
    Assert-Case 'missed mustInclude fails' $missedRun 1 'recall'
    Assert-Case 'report-only mode exits 0 on a failure' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $missed, '-ReportOnly')) 0 'Report-only'

    $invented = Join-Path $scratch 'results-invented'
    New-PerfectResults -Directory $invented
    Write-Result $invented 'alpha' 1 'completed' @(@{ path = $articleA; 'used-for' = 'a' }, @{ path = $articleB; 'used-for' = 'b' }, @{ path = 'microsoft/knowledge/performance/made-up.md'; 'used-for' = 'x' })
    Assert-Case 'hallucinated path fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $invented)) 1 'do not exist'

    $padded = Join-Path $scratch 'results-padded'
    New-PerfectResults -Directory $padded
    $paddedSelection = @(@{ path = $articleA; 'used-for' = 'a' }, @{ path = $articleB; 'used-for' = 'b' }, @{ path = $articleC; 'used-for' = 'c' }) + @($extras | ForEach-Object { @{ path = $_; 'used-for' = 'x' } })
    Write-Result $padded 'alpha' 1 'completed' $paddedSelection
    $paddedRun = Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $padded)
    Assert-Case 'padding and mustNotInclude hits only warn' $paddedRun 0 'above maximumSelected'
    Assert-Case 'mustNotInclude hit is reported' $paddedRun 0 'mustNotInclude article'

    $filler = Join-Path $scratch 'results-filler'
    New-PerfectResults -Directory $filler
    Write-Result $filler 'beta' 1 'completed' @(@{ path = $articleA; 'used-for' = 'filler' })
    Assert-Case 'filler on a no-knowledge fixture fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $filler)) 1 'no-knowledge'

    $pairBreak = Join-Path $scratch 'results-pair'
    New-PerfectResults -Directory $pairBreak
    Write-Result $pairBreak 'whole-x' 1 'completed' @(@{ path = $articleB; 'used-for' = 'b' })
    Assert-Case 'phase finding absent from whole-plan run fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $pairBreak)) 1 'whole-plan run'

    $anchorMiss = Join-Path $scratch 'results-anchor'
    New-PerfectResults -Directory $anchorMiss
    Write-Result $anchorMiss 'repo-y' 1 'completed' @(@{ path = $articleA; 'used-for' = 'handler' }) @{ 'bc-version' = '27'; unknown = @('bc-version') }
    $anchorRun = Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $anchorMiss)
    Assert-Case 'missing anchor and unknown version only warn by default' $anchorRun 0 'expected plan anchor'
    Assert-Case 'unknown version reported' $anchorRun 0 'bc-version reported unknown'
    Assert-Case '-GateAnchors makes the anchor check fail' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $anchorMiss, '-GateAnchors')) 1 'expected plan anchor'
    Assert-Case '-GateContext makes the context check fail' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $anchorMiss, '-GateContext')) 1 'bc-version reported unknown'

    $majority = Join-Path $scratch 'results-majority'
    New-PerfectResults -Directory $majority -Runs 3
    Write-Result $majority 'alpha' 3 'completed' @(@{ path = $articleA; 'used-for' = 'a' })
    $majorityReport = Join-Path $scratch 'majority-report.json'
    $majorityRun = Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $majority, '-Runs', '3', '-ReportPath', $majorityReport)
    Assert-Case 'two of three runs satisfy the majority rule' $majorityRun 0 'unstable retrieval'
    $report = Get-Content -LiteralPath $majorityReport -Raw | ConvertFrom-Json
    $alpha = @($report.fixtures | Where-Object id -eq 'alpha')[0]
    if ([math]::Abs([double]$alpha.stability.$articleB - 0.67) -lt 0.01) {
        Write-Host '  ok   stability reports the share of runs' -ForegroundColor Green
    } else {
        Write-Host "  FAIL stability for the unstable article is $($alpha.stability.$articleB), expected 0.67" -ForegroundColor Red
        $failures.Add('stability value') | Out-Null
    }

    $minority = Join-Path $scratch 'results-minority'
    New-PerfectResults -Directory $minority -Runs 3
    Write-Result $minority 'alpha' 2 'completed' @(@{ path = $articleA; 'used-for' = 'a' })
    Write-Result $minority 'alpha' 3 'completed' @(@{ path = $articleA; 'used-for' = 'a' })
    Assert-Case 'one of three runs does not satisfy the majority rule' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $minority, '-Runs', '3')) 1 'recall'

    Assert-Case 'wrong run count fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ResultsDirectory', $perfect, '-Runs', '3')) 1 'expected 3 run'

    # Registrations merge into expectations
    $registrations = Join-Path $scratch 'registrations-good'
    Write-Json -Path (Join-Path $registrations 'performance/job-queue-category-code-serializes-conflicting-jobs.json') -Value @{ mustIncludeIn = @('alpha') }
    Assert-Case 'registration adds an expectation that the perfect run misses' (Invoke-Tool @('-FixtureDirectory', $good, '-RegistrationDirectory', $registrations, '-ResultsDirectory', $perfect)) 1 'job-queue-category-code'
    $withRegistration = Join-Path $scratch 'results-registered'
    New-PerfectResults -Directory $withRegistration
    Write-Result $withRegistration 'alpha' 1 'completed' @(@{ path = $articleA; 'used-for' = 'a' }, @{ path = $articleB; 'used-for' = 'b' }, @{ path = $articleD; 'used-for' = 'd' })
    Assert-Case 'registration expectation is satisfied when selected' (Invoke-Tool @('-FixtureDirectory', $good, '-RegistrationDirectory', $registrations, '-ResultsDirectory', $withRegistration)) 0 'PASSED'

    # Full development-guidance-report files from an agentic run
    function New-Report {
        param([string] $Outcome, [string[]] $Paths, [string] $UsedFor = 'a plan decision', [string] $Reason = "BCQuality $pluginVersion (abc1234): test run")
        $knowledge = @($Paths | ForEach-Object { @{ path = $_; 'used-for' = $UsedFor; constraints = @('A constraint.'); 'sample-paths' = @() } })
        return @{
            skill = @{ id = 'al-development-plan'; version = 1 }
            outcome = $Outcome
            'outcome-reason' = $Reason
            'bcquality-version' = "$pluginVersion (abc1234)"
            summary = @{ request = 'r'; kind = 'feature'; candidates = 5; selected = @($Paths).Count }
            context = @{ 'bc-version' = '27'; technologies = @('al'); countries = @('w1'); 'application-area' = @('all'); unknown = @() }
            knowledge = $knowledge
            'validation-considerations' = @()
            suppressed = @()
            unresolved = @()
        }
    }
    function New-PerfectReports {
        param([string] $Directory)
        Write-Json -Path (Join-Path $Directory 'report-alpha.json') -Value (New-Report 'completed' @($articleA, $articleB))
        Write-Json -Path (Join-Path $Directory 'report-beta.json') -Value (New-Report 'no-knowledge' @())
        Write-Json -Path (Join-Path $Directory 'report-phase-x.json') -Value (New-Report 'completed' @($articleA))
        Write-Json -Path (Join-Path $Directory 'report-whole-x.json') -Value (New-Report 'completed' @($articleA, $articleB))
        Write-Json -Path (Join-Path $Directory 'report-repo-y.json') -Value (New-Report 'completed' @($articleA) 'Task 2.3 - handler')
    }

    $pluginVersion = [string]((Get-Content -LiteralPath (Join-Path $Root 'plugin.json') -Raw | ConvertFrom-Json).version)
    $reports = Join-Path $scratch 'reports-good'
    New-PerfectReports -Directory $reports
    Assert-Case 'schema-valid reports pass' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reports)) 0 'PASSED'

    $reportUnstamped = Join-Path $scratch 'reports-unstamped'
    New-PerfectReports -Directory $reportUnstamped
    Write-Json -Path (Join-Path $reportUnstamped 'report-alpha.json') -Value (New-Report 'completed' @($articleA, $articleB) 'a plan decision' 'no version stamp')
    Assert-Case 'a missing BCQuality version stamp warns' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reportUnstamped)) 0 "is not stamped with 'BCQuality $pluginVersion'"
    Assert-Case 'a missing BCQuality version stamp fails when context is gated' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reportUnstamped, '-GateContext')) 1 'is not stamped with'

    $reportMissed = Join-Path $scratch 'reports-missed'
    New-PerfectReports -Directory $reportMissed
    Write-Json -Path (Join-Path $reportMissed 'report-alpha.json') -Value (New-Report 'completed' @($articleA))
    Assert-Case 'a report that misses an article fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reportMissed)) 1 'recall'

    $reportInvalid = Join-Path $scratch 'reports-invalid'
    New-PerfectReports -Directory $reportInvalid
    $broken = New-Report 'completed' @($articleA, $articleB)
    $broken.Remove('summary')
    Write-Json -Path (Join-Path $reportInvalid 'report-alpha.json') -Value $broken
    Assert-Case 'a report that violates the schema fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reportInvalid)) 1 'not a valid development-guidance-report'

    $reportInconsistent = Join-Path $scratch 'reports-inconsistent'
    New-PerfectReports -Directory $reportInconsistent
    Write-Json -Path (Join-Path $reportInconsistent 'report-beta.json') -Value (New-Report 'no-knowledge' @($articleA))
    Assert-Case 'no-knowledge report with knowledge violates the schema' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reportInconsistent)) 1 'not a valid development-guidance-report'

    $reportUnknown = Join-Path $scratch 'reports-unknown'
    New-PerfectReports -Directory $reportUnknown
    Write-Json -Path (Join-Path $reportUnknown 'report-ghost.json') -Value (New-Report 'completed' @($articleA))
    Assert-Case 'a report for an unknown fixture fails' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reportUnknown)) 1 "no fixture named 'ghost'"

    Assert-Case 'results and reports directories are mutually exclusive' (Invoke-Tool @('-FixtureDirectory', $good, '-ReportsDirectory', $reports, '-ResultsDirectory', $perfect)) 1 'not both'
} finally {
    Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count) {
    Write-Host "Plan fixture harness checks FAILED: $($failures -join '; ')" -ForegroundColor Red
    exit 1
}
Write-Host 'Plan fixture harness checks PASSED.' -ForegroundColor Green
exit 0
