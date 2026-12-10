<#
.SYNOPSIS
    Returns the effective plan-guidance evaluation manifest.

.DESCRIPTION
    Reads every evaluation/plan-fixtures/<id>/fixture.json and every article-local
    registration at evaluation/plan-articles/<domain>/<article-slug>.json, then
    merges each registration into the effective mustInclude / mustNotInclude lists
    of the fixtures it names. Structural validation lives in Test-PlanFixtures.ps1;
    this reader only fails on unreadable or malformed JSON.
#>
[CmdletBinding()]
param(
    [string] $Root = (Resolve-Path (Join-Path $PSScriptRoot '..')),
    [string] $FixtureDirectory,
    [string] $RegistrationDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path -LiteralPath $Root).Path
if (-not $FixtureDirectory) { $FixtureDirectory = Join-Path $Root 'evaluation/plan-fixtures' }
if (-not $RegistrationDirectory) { $RegistrationDirectory = Join-Path $Root 'evaluation/plan-articles' }

function Read-JsonObject {
    param([string] $Path)
    try {
        $document = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    } catch {
        throw "${Path}: invalid JSON: $($_.Exception.Message)"
    }
    if ($document -isnot [pscustomobject]) {
        throw "${Path}: JSON must be an object."
    }
    return $document
}

function Get-Layers {
    # Highest precedence first, matching READ's custom > community > microsoft.
    return @('custom', 'community', 'microsoft')
}

$fixtures = [System.Collections.Generic.List[object]]::new()
if (Test-Path -LiteralPath $FixtureDirectory -PathType Container) {
    foreach ($directory in @(Get-ChildItem -LiteralPath $FixtureDirectory -Directory | Sort-Object Name)) {
        $fixturePath = Join-Path $directory.FullName 'fixture.json'
        if (-not (Test-Path -LiteralPath $fixturePath -PathType Leaf)) {
            throw "$($directory.FullName): missing fixture.json."
        }
        $fixture = Read-JsonObject -Path $fixturePath
        $fixture | Add-Member -NotePropertyName id -NotePropertyValue $directory.Name -Force
        $fixture | Add-Member -NotePropertyName directory -NotePropertyValue $directory.FullName -Force
        $fixtures.Add($fixture) | Out-Null
    }
}

$registrations = [System.Collections.Generic.List[object]]::new()
if (Test-Path -LiteralPath $RegistrationDirectory -PathType Container) {
    foreach ($file in @(Get-ChildItem -LiteralPath $RegistrationDirectory -File -Recurse -Filter '*.json' | Sort-Object FullName)) {
        $relative = [System.IO.Path]::GetRelativePath($RegistrationDirectory, $file.FullName) -replace '\\', '/'
        $registration = Read-JsonObject -Path $file.FullName
        $parts = $relative -split '/'
        $domain = if ($parts.Count -eq 2) { $parts[0] } else { '' }
        $slug = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
        $article = $null
        if ($domain) {
            foreach ($layer in Get-Layers) {
                $candidate = "$layer/knowledge/$domain/$slug.md"
                if (Test-Path -LiteralPath (Join-Path $Root $candidate) -PathType Leaf) {
                    $article = $candidate
                    break
                }
            }
        }
        $registration | Add-Member -NotePropertyName registrationPath -NotePropertyValue $relative -Force
        $registration | Add-Member -NotePropertyName domain -NotePropertyValue $domain -Force
        $registration | Add-Member -NotePropertyName slug -NotePropertyValue $slug -Force
        $registration | Add-Member -NotePropertyName article -NotePropertyValue $article -Force
        $registrations.Add($registration) | Out-Null
    }
}

function Get-OptionalList {
    param([object] $Object, [string] $Name)
    if ($Object.PSObject.Properties.Name -contains $Name) {
        return @($Object.$Name | ForEach-Object { [string]$_ })
    }
    return @()
}

foreach ($fixture in $fixtures) {
    $include = [System.Collections.Generic.List[string]]::new()
    $exclude = [System.Collections.Generic.List[string]]::new()
    $include.AddRange([string[]]@(Get-OptionalList -Object $fixture -Name 'mustInclude'))
    $exclude.AddRange([string[]]@(Get-OptionalList -Object $fixture -Name 'mustNotInclude'))
    foreach ($registration in $registrations) {
        if (-not $registration.article) { continue }
        if ((Get-OptionalList -Object $registration -Name 'mustIncludeIn') -contains $fixture.id) {
            $include.Add($registration.article)
        }
        if ((Get-OptionalList -Object $registration -Name 'mustNotIncludeIn') -contains $fixture.id) {
            $exclude.Add($registration.article)
        }
    }
    $fixture | Add-Member -NotePropertyName effectiveMustInclude -NotePropertyValue @($include | Sort-Object -Unique) -Force
    $fixture | Add-Member -NotePropertyName effectiveMustNotInclude -NotePropertyValue @($exclude | Sort-Object -Unique) -Force
}

[pscustomobject]@{
    fixtures = @($fixtures)
    registrations = @($registrations)
}
