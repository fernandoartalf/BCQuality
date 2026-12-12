<#
.SYNOPSIS
    Validates, prepares and scores the BCQuality plan-guidance evaluation corpus.

.DESCRIPTION
    Static validation (always runs, needs no model) proves the fixtures are
    well formed, every expected article exists and is retrievable from a fresh
    knowledge index, and the manifest is internally consistent.

    -PrepareDirectory writes one neutral request per fixture. A request carries
    the retrieval instructions quoted from the al-development-plan action skill,
    a compact projection of the knowledge index, and one opaque case (context,
    optional app.json, plan text). It never carries expected answers.

    -ResultsDirectory scores the model results. Result files are named
    result-<case-id>.json (one run) or result-<case-id>.run<k>.json (-Runs N).
    An article counts as selected when at least ceil(N/2) runs select it.

    -ReportsDirectory scores full development-guidance-report files from an
    agentic run (for example the plugin skill in Copilot CLI) instead. Files are
    named report-<fixture-id>.json or report-<fixture-id>.run<k>.json; each is
    validated against schemas/development-guidance-report.schema.json, then
    scored with the same rules. Use it to check the single-shot evaluation
    against real skill behavior.
#>
[CmdletBinding()]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..')),
    [string] $FixtureDirectory,
    [string] $RegistrationDirectory,
    [string] $PrepareDirectory,
    [string] $ResultsDirectory,
    [string] $ReportsDirectory,
    [ValidateRange(1, 15)]
    [int] $Runs = 1,
    [string] $ReportPath,
    [string] $SummaryPath,
    [switch] $ReportOnly,
    [switch] $GateContext,
    [switch] $GateAnchors
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path -LiteralPath $Root).Path
if ($ResultsDirectory -and $ReportsDirectory) {
    throw 'Specify either ResultsDirectory or ReportsDirectory, not both.'
}
$manifestArguments = @{ Root = $Root }
if ($FixtureDirectory) { $manifestArguments.FixtureDirectory = $FixtureDirectory }
if ($RegistrationDirectory) { $manifestArguments.RegistrationDirectory = $RegistrationDirectory }
$manifest = & (Join-Path $PSScriptRoot 'Read-PlanFixtureManifest.ps1') @manifestArguments
$fixtures = @($manifest.fixtures)
$problems = [System.Collections.Generic.List[string]]::new()
$warnings = [System.Collections.Generic.List[string]]::new()

$articlePathPattern = '^(microsoft|community|custom)/knowledge/[a-z0-9-]+/[a-z0-9-]+\.md$'
$idPattern = '^[a-z0-9]+(-[a-z0-9]+)*$'
$allowedFixtureProperties = @(
    'description', 'kind', 'format', 'plan', 'repository', 'context', 'expectedOutcome',
    'mustInclude', 'mustNotInclude', 'maximumSelected', 'minimumRecall', 'pair', 'anchors'
)
$allowedRegistrationProperties = @('mustIncludeIn', 'mustNotIncludeIn')
$allowedKinds = @('feature', 'bug', 'refactor', 'upgrade', 'maintenance')

function Test-Property {
    param([object] $Object, [string] $Name)
    return $Object.PSObject.Properties.Name -contains $Name
}

function Get-ModelCaseId {
    param([string] $FixtureId)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("plan:$FixtureId"))
        return 'plan-' + ([System.BitConverter]::ToString($hash) -replace '-', '').Substring(0, 8).ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-FreshIndex {
    param([string] $Path)

    & (Join-Path $Root 'tools/Build-KnowledgeIndex.ps1') -BCQualityRoot $Root -IndexPath $Path | Out-Null
    return (Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json)
}

function Test-Fixtures {
    param([object[]] $Fixtures, [object[]] $Registrations, [hashtable] $IndexPaths)

    $seen = @{}
    foreach ($fixture in $Fixtures) {
        $id = [string]$fixture.id
        if ($id -cnotmatch $idPattern) { $problems.Add("${id}: fixture id must be lowercase and hyphenated.") | Out-Null }
        if ($seen.ContainsKey($id)) { $problems.Add("${id}: duplicate fixture id.") | Out-Null }
        $seen[$id] = $true

        foreach ($name in $fixture.PSObject.Properties.Name) {
            if ($name -in @('id', 'directory', 'effectiveMustInclude', 'effectiveMustNotInclude')) { continue }
            if ($allowedFixtureProperties -notcontains $name) {
                $problems.Add("${id}: unknown fixture property '$name'.") | Out-Null
            }
        }
        foreach ($required in @('kind', 'format', 'plan', 'expectedOutcome', 'maximumSelected')) {
            if (-not (Test-Property $fixture $required)) { $problems.Add("${id}: missing '$required'.") | Out-Null }
        }
        if ((Test-Property $fixture 'kind') -and $allowedKinds -notcontains [string]$fixture.kind) {
            $problems.Add("${id}: kind must be one of $($allowedKinds -join ', ').") | Out-Null
        }
        if ((Test-Property $fixture 'format') -and @('structured', 'freeform') -notcontains [string]$fixture.format) {
            $problems.Add("${id}: format must be structured or freeform.") | Out-Null
        }
        if ((Test-Property $fixture 'expectedOutcome') -and @('completed', 'no-knowledge') -notcontains [string]$fixture.expectedOutcome) {
            $problems.Add("${id}: expectedOutcome must be completed or no-knowledge.") | Out-Null
        }

        if (Test-Property $fixture 'plan') {
            $planFile = Join-Path $fixture.directory ([string]$fixture.plan)
            if (-not (Test-Path -LiteralPath $planFile -PathType Leaf)) {
                $problems.Add("${id}: plan file '$($fixture.plan)' not found.") | Out-Null
            } elseif ([string]::IsNullOrWhiteSpace((Get-Content -LiteralPath $planFile -Raw))) {
                $problems.Add("${id}: plan file '$($fixture.plan)' is empty.") | Out-Null
            }
        }
        if (Test-Property $fixture 'repository') {
            $repositoryDirectory = Join-Path $fixture.directory ([string]$fixture.repository)
            if (-not (Test-Path -LiteralPath $repositoryDirectory -PathType Container)) {
                $problems.Add("${id}: repository directory '$($fixture.repository)' not found.") | Out-Null
            } else {
                $files = @(Get-ChildItem -LiteralPath $repositoryDirectory -File -Recurse)
                if ($files.Count -ne 1 -or $files[0].Name -cne 'app.json' -or $files[0].DirectoryName -ne (Resolve-Path -LiteralPath $repositoryDirectory).Path) {
                    $problems.Add("${id}: repository directory must contain only app.json.") | Out-Null
                }
            }
        }
        if (Test-Property $fixture 'context') {
            foreach ($name in $fixture.context.PSObject.Properties.Name) {
                if (@('bc-version', 'countries', 'application-area') -notcontains $name) {
                    $problems.Add("${id}: unknown context dimension '$name'.") | Out-Null
                }
            }
        }

        $include = @($fixture.effectiveMustInclude)
        $exclude = @($fixture.effectiveMustNotInclude)
        foreach ($path in @($include) + @($exclude)) {
            if ($path -cnotmatch $articlePathPattern) {
                $problems.Add("${id}: '$path' is not a knowledge article path.") | Out-Null
            } elseif (-not (Test-Path -LiteralPath (Join-Path $Root $path) -PathType Leaf)) {
                $problems.Add("${id}: '$path' does not exist.") | Out-Null
            } elseif (-not $IndexPaths.ContainsKey($path)) {
                $problems.Add("${id}: '$path' is not in the knowledge index, so plan retrieval cannot select it.") | Out-Null
            }
        }
        foreach ($path in $include | Where-Object { $exclude -contains $_ }) {
            $problems.Add("${id}: '$path' is in both mustInclude and mustNotInclude.") | Out-Null
        }
        if ((Test-Property $fixture 'expectedOutcome') -and [string]$fixture.expectedOutcome -ceq 'no-knowledge' -and $include.Count) {
            $problems.Add("${id}: a no-knowledge fixture must have an empty mustInclude.") | Out-Null
        }
        if ((Test-Property $fixture 'expectedOutcome') -and [string]$fixture.expectedOutcome -ceq 'completed' -and -not $include.Count) {
            $problems.Add("${id}: a completed fixture needs at least one mustInclude article.") | Out-Null
        }
        if ((Test-Property $fixture 'maximumSelected') -and [int]$fixture.maximumSelected -lt $include.Count) {
            $problems.Add("${id}: maximumSelected is smaller than mustInclude.") | Out-Null
        }
        if (Test-Property $fixture 'minimumRecall') {
            $recall = [double]$fixture.minimumRecall
            if ($recall -lt 0 -or $recall -gt 1) { $problems.Add("${id}: minimumRecall must be between 0 and 1.") | Out-Null }
        }
        if (Test-Property $fixture 'anchors') {
            if ((Test-Property $fixture 'format') -and [string]$fixture.format -cne 'structured') {
                $problems.Add("${id}: anchors only apply to structured fixtures.") | Out-Null
            }
            foreach ($path in $fixture.anchors.PSObject.Properties.Name) {
                if ($include -notcontains $path) { $problems.Add("${id}: anchor article '$path' is not in mustInclude.") | Out-Null }
            }
        }
    }

    foreach ($fixture in $Fixtures) {
        if (-not (Test-Property $fixture 'pair')) { continue }
        $id = [string]$fixture.id
        $pair = $fixture.pair
        if (@('whole', 'phase') -notcontains [string]$pair.role) {
            $problems.Add("${id}: pair.role must be whole or phase.") | Out-Null
            continue
        }
        $other = @($Fixtures | Where-Object id -ceq ([string]$pair.with))
        if (-not $other.Count) {
            $problems.Add("${id}: pair.with '$($pair.with)' does not name a fixture.") | Out-Null
            continue
        }
        $opposite = if ([string]$pair.role -ceq 'whole') { 'phase' } else { 'whole' }
        if (-not (Test-Property $other[0] 'pair') -or [string]$other[0].pair.role -cne $opposite -or [string]$other[0].pair.with -cne $id) {
            $problems.Add("${id}: pair is not mirrored by '$($pair.with)' with role $opposite.") | Out-Null
        }
    }

    foreach ($registration in $Registrations) {
        $name = [string]$registration.registrationPath
        if ($name -cnotmatch '^[a-z0-9-]+/[a-z0-9-]+\.json$') {
            $problems.Add("${name}: registration must be <domain>/<article-slug>.json in lowercase hyphenated form.") | Out-Null
        }
        foreach ($property in $registration.PSObject.Properties.Name) {
            if ($property -in @('registrationPath', 'domain', 'slug', 'article')) { continue }
            if ($allowedRegistrationProperties -notcontains $property) {
                $problems.Add("${name}: unknown registration property '$property'.") | Out-Null
            }
        }
        if (-not $registration.article) {
            $problems.Add("${name}: no knowledge article '$($registration.domain)/$($registration.slug).md' in any layer.") | Out-Null
        }
        foreach ($listName in $allowedRegistrationProperties) {
            if (-not (Test-Property $registration $listName)) { continue }
            foreach ($fixtureId in @($registration.$listName)) {
                if (-not $seen.ContainsKey([string]$fixtureId)) {
                    $problems.Add("${name}: $listName names unknown fixture '$fixtureId'.") | Out-Null
                }
            }
        }
    }
}

$indexRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("bcquality-plan-index-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $indexRoot | Out-Null
try {
    $index = Get-FreshIndex -Path (Join-Path $indexRoot 'knowledge-index.json')
    $indexPaths = @{}
    foreach ($article in @($index.articles)) { $indexPaths[[string]$article.path] = $true }

    Test-Fixtures -Fixtures $fixtures -Registrations @($manifest.registrations) -IndexPaths $indexPaths
    if ($problems.Count) {
        Write-Host "Plan fixture validation FAILED ($($problems.Count) problem(s)):" -ForegroundColor Red
        $problems | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
        exit 1
    }
    $selectedArticles = @($fixtures | ForEach-Object { $_.effectiveMustInclude } | Sort-Object -Unique)

    if ($PrepareDirectory) {
        $markerPath = Join-Path $PrepareDirectory '.bcquality-plan-evaluation'
        if (Test-Path -LiteralPath $PrepareDirectory -PathType Container) {
            if (-not (Test-Path -LiteralPath $markerPath -PathType Leaf) -and @(Get-ChildItem -LiteralPath $PrepareDirectory -Force).Count) {
                throw "Refusing to prepare in a non-empty directory not created by this tool: $PrepareDirectory"
            }
            Get-ChildItem -LiteralPath $PrepareDirectory -File |
                Where-Object { $_.Name -like 'request-plan-*.json' -or $_.Name -eq 'index-plan.json' -or $_.Name -like 'result-plan-*.json' } |
                Remove-Item -Force
        } else {
            New-Item -ItemType Directory -Force -Path $PrepareDirectory | Out-Null
        }
        Set-Content -LiteralPath $markerPath -Value 'BCQuality generated plan evaluation directory' -Encoding UTF8

        $skillPath = Join-Path $Root 'microsoft/skills/development/al-development-plan.md'
        $skillText = (Get-Content -LiteralPath $skillPath -Raw) -replace "`r`n", "`n"
        $sections = foreach ($heading in @('Relevance', 'Worklist', 'Action')) {
            $match = [regex]::Match($skillText, "(?ms)^## $heading\n.*?(?=^## |\z)")
            if (-not $match.Success) { throw "al-development-plan.md has no '## $heading' section." }
            $match.Value.TrimEnd()
        }
        $preamble = @(
            'You are applying the BCQuality al-development-plan skill in retrieval-only mode.',
            'You cannot open files. Judge each candidate from its row in the knowledge index: path, title, keywords and description.',
            'Where the instructions below say to page a domain or fetch an article with a helper, open an article, or read the repository, rely on the index rows and the supplied context instead.',
            'Select an article only when it matches a concrete planned change, affected symbol, acceptance criterion or validation obligation in the plan.',
            'Respect each article''s applicability: a bc-version range that excludes the plan''s version does not apply.',
            'Select only paths that appear in the index. Return outcome "no-knowledge" with an empty selection when nothing applies.',
            'Return only JSON in the shape of resultSchema, with no other text.'
        ) -join "`n"
        $instructions = $preamble + "`n`n" + ($sections -join "`n`n")

        $compactIndex = @(
            $index.articles | Sort-Object path | ForEach-Object {
                [pscustomobject]@{
                    path = [string]$_.path
                    title = [string]$_.title
                    keywords = (@($_.keywords) -join ', ')
                    description = [string]$_.description
                }
            }
        )
        ConvertTo-Json -InputObject $compactIndex -Depth 4 -Compress |
            Set-Content -LiteralPath (Join-Path $PrepareDirectory 'index-plan.json') -Encoding UTF8

        $resultSchema = [pscustomobject]@{
            cases = @([pscustomobject]@{
                id = 'plan-id'
                outcome = 'completed | no-knowledge | not-applicable'
                context = [pscustomobject]@{ 'bc-version' = 'resolved version'; unknown = @('bc-version | technologies | countries | application-area') }
                selected = @([pscustomobject]@{ path = 'repo-relative knowledge article path from the index'; 'used-for' = 'the concrete plan decision or surface' })
            })
        }
        foreach ($fixture in $fixtures) {
            $modelId = Get-ModelCaseId -FixtureId ([string]$fixture.id)
            $case = [ordered]@{ id = $modelId }
            if (Test-Property $fixture 'context') { $case.context = $fixture.context }
            if (Test-Property $fixture 'repository') {
                $appJson = Join-Path (Join-Path $fixture.directory ([string]$fixture.repository)) 'app.json'
                $case.appJson = Get-Content -LiteralPath $appJson -Raw
            }
            $case.plan = Get-Content -LiteralPath (Join-Path $fixture.directory ([string]$fixture.plan)) -Raw
            [pscustomobject]@{
                protocol = 'Select the BCQuality knowledge that should constrain the supplied AL development plan.'
                instructions = $instructions
                knowledgeIndex = 'index-plan.json'
                resultSchema = $resultSchema
                cases = @([pscustomobject]$case)
            } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $PrepareDirectory "request-$modelId.json") -Encoding UTF8
        }
        Write-Host "Prepared $($fixtures.Count) neutral plan request(s) in $PrepareDirectory." -ForegroundColor Green
    }

    if (-not $ResultsDirectory -and -not $ReportsDirectory) {
        Write-Host "Plan fixture validation PASSED: $($fixtures.Count) fixtures expect $($selectedArticles.Count) distinct articles; $(@($manifest.registrations).Count) article registration(s)." -ForegroundColor Green
        exit 0
    }

    $scoredDirectory = if ($ReportsDirectory) { $ReportsDirectory } else { $ResultsDirectory }
    if (-not (Test-Path -LiteralPath $scoredDirectory -PathType Container)) {
        throw "Results directory not found: $scoredDirectory"
    }
    $majority = [int][math]::Ceiling($Runs / 2.0)
    $fixtureByModelId = @{}
    foreach ($fixture in $fixtures) { $fixtureByModelId[(Get-ModelCaseId -FixtureId ([string]$fixture.id))] = $fixture }

    $runsById = @{}
    if ($ReportsDirectory) {
        $schemaPath = Join-Path $Root 'schemas/development-guidance-report.schema.json'
        $reportFiles = @(Get-ChildItem -LiteralPath $ReportsDirectory -File | Where-Object { $_.Name -match '^report-[a-z0-9-]+(\.run\d+)?\.json$' })
        if (-not $reportFiles.Count) { throw "No report-<fixture-id>[.run<k>].json files found in: $ReportsDirectory" }
        foreach ($file in $reportFiles) {
            $fixtureId = ([regex]::Match($file.Name, '^report-([a-z0-9-]+?)(?:\.run\d+)?\.json$')).Groups[1].Value
            $fixtureMatch = @($fixtures | Where-Object id -ceq $fixtureId)
            if (-not $fixtureMatch.Count) {
                $problems.Add("$($file.Name): no fixture named '$fixtureId'.") | Out-Null
                continue
            }
            $raw = Get-Content -LiteralPath $file.FullName -Raw
            $schemaErrors = $null
            $valid = $false
            try { $valid = [bool]($raw | Test-Json -SchemaFile $schemaPath -ErrorAction SilentlyContinue -ErrorVariable schemaErrors) } catch { $valid = $false }
            if (-not $valid) {
                $detail = if ($schemaErrors) { ": $($schemaErrors[0].Exception.Message)" } else { '' }
                $problems.Add("$($file.Name): not a valid development-guidance-report$detail") | Out-Null
                continue
            }
            $report = $raw | ConvertFrom-Json
            $converted = [pscustomobject]@{
                id = (Get-ModelCaseId -FixtureId $fixtureId)
                outcome = [string]$report.outcome
                'outcome-reason' = if (Test-Property $report 'outcome-reason') { [string]$report.'outcome-reason' } else { '' }
                'bcquality-version' = if (Test-Property $report 'bcquality-version') { [string]$report.'bcquality-version' } else { '' }
                context = $report.context
                selected = @($report.knowledge | ForEach-Object { [pscustomobject]@{ path = [string]$_.path; 'used-for' = [string]$_.'used-for' } })
            }
            if (-not $runsById.ContainsKey($converted.id)) { $runsById[$converted.id] = [System.Collections.Generic.List[object]]::new() }
            $runsById[$converted.id].Add($converted) | Out-Null
        }
    } else {
        $resultFiles = @(Get-ChildItem -LiteralPath $ResultsDirectory -File | Where-Object { $_.Name -match '^result-plan-[0-9a-f]{8}(\.run\d+)?\.json$' })
        if (-not $resultFiles.Count) { throw "No result-plan-*.json files found in: $ResultsDirectory" }
        foreach ($file in $resultFiles) {
            try {
                $document = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
            } catch {
                $problems.Add("$($file.Name): invalid JSON: $($_.Exception.Message)") | Out-Null
                continue
            }
            if (-not (Test-Property $document 'cases')) {
                $problems.Add("$($file.Name): result must contain a 'cases' array.") | Out-Null
                continue
            }
            foreach ($resultCase in @($document.cases)) {
                $rawId = [string]$resultCase.id
                if (-not $fixtureByModelId.ContainsKey($rawId)) {
                    $problems.Add("$($file.Name): unknown case id $rawId.") | Out-Null
                    continue
                }
                if (-not $runsById.ContainsKey($rawId)) { $runsById[$rawId] = [System.Collections.Generic.List[object]]::new() }
                $runsById[$rawId].Add($resultCase) | Out-Null
            }
        }
    }

    function Get-SelectedPaths {
        param([object] $Run)
        if (-not (Test-Property $Run 'selected')) { return @() }
        return @(
            @($Run.selected) | ForEach-Object { if ($_ -is [string]) { [string]$_ } else { [string]$_.path } } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
        )
    }

    $fixtureResults = @{}
    foreach ($fixture in $fixtures) {
        $id = [string]$fixture.id
        $modelId = Get-ModelCaseId -FixtureId $id
        if (-not $runsById.ContainsKey($modelId)) {
            $problems.Add("${id}: results missing.") | Out-Null
            continue
        }
        $runList = @($runsById[$modelId])
        if ($runList.Count -ne $Runs) {
            $problems.Add("${id}: expected $Runs run(s), found $($runList.Count).") | Out-Null
            continue
        }

        $selectedPerRun = @($runList | ForEach-Object { , @(Get-SelectedPaths -Run $_) })
        $counts = @{}
        foreach ($selection in $selectedPerRun) { foreach ($path in $selection) { $counts[$path] = 1 + [int]$counts[$path] } }
        $majoritySelected = @($counts.Keys | Where-Object { $counts[$_] -ge $majority } | Sort-Object)

        $include = @($fixture.effectiveMustInclude)
        $exclude = @($fixture.effectiveMustNotInclude)
        $missing = @($include | Where-Object { $majoritySelected -notcontains $_ })
        $recall = if ($include.Count) { ($include.Count - $missing.Count) / $include.Count } else { 1.0 }
        $minimumRecall = if (Test-Property $fixture 'minimumRecall') { [double]$fixture.minimumRecall } else { 1.0 }
        $stability = @{}
        foreach ($path in $include) { $stability[$path] = [math]::Round([int]$counts[$path] / $Runs, 2) }

        $result = [ordered]@{
            id = $id
            runs = $Runs
            expectedOutcome = [string]$fixture.expectedOutcome
            recall = [math]::Round($recall, 3)
            missing = $missing
            selected = $majoritySelected.Count
            maximumSelected = [int]$fixture.maximumSelected
            mustNotIncludeHits = @($exclude | Where-Object { $majoritySelected -contains $_ })
            stability = $stability
        }

        $outcomeRuns = @($runList | Where-Object { [string]$_.outcome -ceq [string]$fixture.expectedOutcome })
        if ($outcomeRuns.Count -lt $majority) {
            $problems.Add("${id}: expected outcome $($fixture.expectedOutcome) in a majority of runs.") | Out-Null
        }
        if ([string]$fixture.expectedOutcome -ceq 'no-knowledge' -and $majoritySelected.Count) {
            $problems.Add("${id}: no-knowledge fixture selected: $($majoritySelected -join ', ').") | Out-Null
        }
        if ($recall -lt $minimumRecall) {
            $problems.Add("${id}: recall $([math]::Round($recall, 3)) is below $minimumRecall; missing: $($missing -join ', ').") | Out-Null
        }
        $invented = @($counts.Keys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root $_) -PathType Leaf) } | Sort-Object)
        if ($invented.Count) {
            $problems.Add("${id}: selected path(s) that do not exist: $($invented -join ', ').") | Out-Null
        }
        if ($result.mustNotIncludeHits.Count) {
            $warnings.Add("${id}: selected mustNotInclude article(s): $($result.mustNotIncludeHits -join ', ').") | Out-Null
        }
        if ($majoritySelected.Count -gt [int]$fixture.maximumSelected) {
            $warnings.Add("${id}: selected $($majoritySelected.Count) articles, above maximumSelected $($fixture.maximumSelected).") | Out-Null
        }
        $unstable = @($include | Where-Object { $counts.ContainsKey($_) -and $counts[$_] -lt $Runs })
        if ($unstable.Count) {
            $warnings.Add("${id}: unstable retrieval (not in every run): $($unstable -join ', ').") | Out-Null
        }

        if ($ReportsDirectory) {
            $pluginVersion = [string]((Get-Content -LiteralPath (Join-Path $Root 'plugin.json') -Raw | ConvertFrom-Json).version)
            $stampPattern = '^BCQuality ' + [regex]::Escape($pluginVersion) + '( \([0-9a-f]{7,40}\))?(\s|\.|:|$)'
            $unstamped = @($runList | Where-Object { [string]$_.'outcome-reason' -notmatch $stampPattern -or [string]$_.'bcquality-version' -notmatch '^[0-9]' -or ([string]$_.'bcquality-version').Split(' ')[0] -cne $pluginVersion })
            $result.unstampedRuns = $unstamped.Count
            if ($unstamped.Count -gt 0) {
                $message = "${id}: report is not stamped with 'BCQuality $pluginVersion' (bcquality-version and outcome-reason) in $($unstamped.Count)/$Runs run(s)."
                if ($GateContext) { $problems.Add($message) | Out-Null } else { $warnings.Add($message) | Out-Null }
            }
        }
        if (Test-Property $fixture 'repository') {
            $unknownVersion = @($runList | Where-Object {
                (Test-Property $_ 'context') -and (Test-Property $_.context 'unknown') -and (@($_.context.unknown) -contains 'bc-version')
            })
            $result.contextBcVersionUnknownRuns = $unknownVersion.Count
            if ($unknownVersion.Count -gt 0) {
                $message = "${id}: bc-version reported unknown in $($unknownVersion.Count)/$Runs run(s) although app.json was supplied."
                if ($GateContext) { $problems.Add($message) | Out-Null } else { $warnings.Add($message) | Out-Null }
            }
        }
        if (Test-Property $fixture 'anchors') {
            $anchorMisses = [System.Collections.Generic.List[string]]::new()
            foreach ($path in $fixture.anchors.PSObject.Properties.Name) {
                $anchor = [string]$fixture.anchors.$path
                $hits = 0
                foreach ($run in $runList) {
                    $entry = @(@($run.selected) | Where-Object { $_ -isnot [string] -and [string]$_.path -ceq $path })
                    if ($entry.Count -and (Test-Property $entry[0] 'used-for') -and ([string]$entry[0].'used-for').Contains($anchor)) { $hits++ }
                }
                if ($hits -lt $majority) { $anchorMisses.Add("$path -> $anchor") | Out-Null }
            }
            $result.anchorMisses = @($anchorMisses)
            if ($anchorMisses.Count) {
                $message = "${id}: used-for does not name the expected plan anchor: $($anchorMisses -join '; ')."
                if ($GateAnchors) { $problems.Add($message) | Out-Null } else { $warnings.Add($message) | Out-Null }
            }
        }
        $fixtureResults[$id] = [pscustomobject]$result
    }

    $overlapReports = [System.Collections.Generic.List[object]]::new()
    foreach ($fixture in $fixtures) {
        if (-not (Test-Property $fixture 'pair') -or [string]$fixture.pair.role -cne 'phase') { continue }
        $phaseId = [string]$fixture.id
        $wholeId = [string]$fixture.pair.with
        if (-not $fixtureResults.ContainsKey($phaseId) -or -not $fixtureResults.ContainsKey($wholeId)) { continue }
        $phaseSelected = @($runsById[(Get-ModelCaseId -FixtureId $phaseId)] | ForEach-Object { , @(Get-SelectedPaths -Run $_) })
        $wholeSelected = @($runsById[(Get-ModelCaseId -FixtureId $wholeId)] | ForEach-Object { , @(Get-SelectedPaths -Run $_) })
        $phaseCounts = @{}; foreach ($s in $phaseSelected) { foreach ($p in $s) { $phaseCounts[$p] = 1 + [int]$phaseCounts[$p] } }
        $wholeCounts = @{}; foreach ($s in $wholeSelected) { foreach ($p in $s) { $wholeCounts[$p] = 1 + [int]$wholeCounts[$p] } }
        $phaseMajority = @($phaseCounts.Keys | Where-Object { $phaseCounts[$_] -ge $majority })
        $wholeMajority = @($wholeCounts.Keys | Where-Object { $wholeCounts[$_] -ge $majority })
        $required = @($fixture.effectiveMustInclude | Where-Object { $phaseMajority -contains $_ })
        $disagree = @($required | Where-Object { $wholeMajority -notcontains $_ })
        $union = @($phaseMajority + $wholeMajority | Sort-Object -Unique)
        $shared = @($phaseMajority | Where-Object { $wholeMajority -contains $_ })
        $jaccard = if ($union.Count) { [math]::Round($shared.Count / $union.Count, 3) } else { 1.0 }
        $overlapReports.Add([pscustomobject]@{ phase = $phaseId; whole = $wholeId; jaccard = $jaccard; disagreement = $disagree }) | Out-Null
        if ($disagree.Count) {
            $problems.Add("${phaseId}: phase-scoped run found article(s) the whole-plan run '$wholeId' did not: $($disagree -join ', ').") | Out-Null
        }
    }

    $totalExpected = 0; $totalFound = 0
    foreach ($fixture in $fixtures) {
        if (-not $fixtureResults.ContainsKey([string]$fixture.id)) { continue }
        $totalExpected += @($fixture.effectiveMustInclude).Count
        $totalFound += @($fixture.effectiveMustInclude).Count - @($fixtureResults[[string]$fixture.id].missing).Count
    }
    $overallRecall = if ($totalExpected) { [math]::Round($totalFound / $totalExpected, 3) } else { 1.0 }

    if ($ReportPath) {
        [pscustomobject]@{
            runs = $Runs
            majority = $majority
            overallRecall = $overallRecall
            fixtures = @($fixtureResults.Values | Sort-Object id)
            pairs = @($overlapReports)
            problems = @($problems)
            warnings = @($warnings)
        } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $ReportPath -Encoding utf8NoBOM
    }
    if ($SummaryPath) {
        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add('### Plan guidance evaluation') | Out-Null
        $lines.Add('') | Out-Null
        $lines.Add("Runs per fixture: $Runs (majority $majority). Overall recall: $overallRecall. Problems: $($problems.Count). Warnings: $($warnings.Count).") | Out-Null
        $lines.Add('') | Out-Null
        $lines.Add('| Fixture | Outcome | Recall | Selected | Missing |') | Out-Null
        $lines.Add('|---|---|---|---|---|') | Out-Null
        foreach ($entry in @($fixtureResults.Values | Sort-Object id)) {
            $missingText = if (@($entry.missing).Count) { (@($entry.missing) | ForEach-Object { '`' + $_ + '`' }) -join '<br>' } else { '-' }
            $lines.Add("| $($entry.id) | $($entry.expectedOutcome) | $($entry.recall) | $($entry.selected)/$($entry.maximumSelected) | $missingText |") | Out-Null
        }
        foreach ($pair in $overlapReports) { $lines.Add('') | Out-Null; $lines.Add("Phase pair ``$($pair.phase)`` vs ``$($pair.whole)``: Jaccard $($pair.jaccard).") | Out-Null }
        if ($problems.Count) { $lines.Add('') | Out-Null; $problems | ForEach-Object { $lines.Add("- :x: $_") | Out-Null } }
        if ($warnings.Count) { $lines.Add('') | Out-Null; $warnings | ForEach-Object { $lines.Add("- :warning: $_") | Out-Null } }
        Set-Content -LiteralPath $SummaryPath -Value ($lines -join "`n") -Encoding utf8NoBOM
    }

    $warnings | ForEach-Object { Write-Host "  warning: $_" -ForegroundColor Yellow }
    if ($problems.Count) {
        Write-Host "Plan evaluation FAILED ($($problems.Count) problem(s)):" -ForegroundColor Red
        $problems | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
        if ($ReportOnly) {
            Write-Host 'Report-only mode: exiting successfully.' -ForegroundColor Yellow
            exit 0
        }
        exit 1
    }
    Write-Host "Plan evaluation PASSED: overall recall=$overallRecall across $($fixtureResults.Count) fixture(s), $Runs run(s) each." -ForegroundColor Green
    exit 0
} finally {
    Remove-Item -LiteralPath $indexRoot -Recurse -Force -ErrorAction SilentlyContinue
}
