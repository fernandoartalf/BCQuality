# AL review evaluation

The evaluation is convention-driven. The harness discovers every `<layer>/skills/review/al-<domain>-review.md` leaf across the enabled `microsoft`, `community`, and `custom` layers. Duplicate domains resolve with `custom > community > microsoft` precedence. For each selected leaf, the harness finds paired knowledge across the same layers, applies the same precedence to duplicate article slugs, selects the first article (by filename) with both `.bad.al` and `.good.al` companions, and derives the expected positive and clean control automatically. Adding a conforming leaf requires no scoring-contract edit.

`review-fixtures.json` retains global thresholds, waivers, comment handling,
domain-wide contexts and legacy selections. Its overrides may specify either
`article` or an ordered `articles` array, not both. Do not reorder existing
selections: the first article retains the stable `<domain>-bad` and
`<domain>-good` manifest IDs; additional articles use slug-qualified IDs.

For a new paired article, add **one article-local registration** at
`evaluation/articles/<domain>/<article-slug>.json`. Use `{}` to select the
pair, or supply `context` and optional `cleanContexts` as described below.
Do not also add it to the central legacy list. Registrations append in ordinal
slug order after legacy selections; without an explicit legacy selection, the
convention-selected first pair remains the anchor. Two independent additions
then create different files rather than editing the same array/object boundary.

`tools/Read-ReviewFixtureManifest.ps1 -Root .` returns the effective configuration
used by the harness and context tests. An explicit `-ManifestPath` on either
the reader or harness remains a **complete snapshot** and does not load local
registrations. To save one:

```powershell
& .\tools\Read-ReviewFixtureManifest.ps1 -Root . |
    ConvertTo-Json -Depth 20 | Set-Content "$env:TEMP\review-fixtures-snapshot.json"
```

Registration paths must use lowercase hyphenated domain/article names.
Their JSON must be an object with only `context` and `cleanContexts`.
Duplicate JSON keys, duplicate legacy selections, conflicting legacy article
contexts, missing pairs, and invalid metadata fail explicitly. Keep evaluation
metadata here, not in knowledge frontmatter or production retrieval indexes.

CI also measures selected paired articles against every effective article that
has both AL companions. A changed paired article must be selected by the
domain convention or an override. When adding it would not provide a useful
deterministic regression, add a narrow `coverageWaivers` entry with its exact
article path and a non-empty reason. Waivers are reviewable exceptions, not a
substitute for domain coverage. The generated coverage report includes totals
and per-domain ratios; the ratio is informational, while changed-file coverage
is mandatory. A registration-only edit or deletion also checks its associated
effective pair, so removing registration cannot silently remove changed coverage.
Renames are collected as deletion plus addition, preserving both article paths.

On pull requests, changed paths are measured from the first parent of the
checked-out synthetic merge to that merge, so coverage uses the base actually
tested rather than a potentially stale event `base.sha`. Pushes retain the
event's before-to-after comparison (or last-commit fallback for an absent/zero
before SHA). The collector fails if a PR checkout is not a two-parent merge or
Git cannot resolve a requested comparison. Regression checks run in fixture CI
and can also be run with `pwsh .github/scripts/Test-ReviewChangedPaths.ps1`.

Model-facing preparation hashes case IDs, neutralizes `Good`/`Bad` object-name tokens, and removes full-line sample comments so neither the article slug, domain, nor expected outcome reveals the answer.

One kind of full-line comment is kept in every sample, the standalone BDD tag line: `//`, optional spaces or tabs, then one of the uppercase tags `[FEATURE]`, `[SCENARIO]`, `[GIVEN]`, `[WHEN]` or `[THEN]`, followed by a space, a tab or the end of the line. These tags are the evidence the testing articles read (`test-feature-scenario-tags`, `given-blocks-must-cover-full-precondition-chain`, `test-one-when-per-test`), so every selected testing sample with `[Test]` procedures carries them, except the untagged `test-feature-scenario-tags` positive. Other case or spelling (`[Given]`), longer tokens (`[WHENEVER]`), punctuation after the bracket (`[WHEN]:`), `///` comments and tags after code are not tag lines; inline comments after code are never removed. A kept tag line reaches the model, so it must describe the step neutrally and on one line: validation fails when a tag line in a selected sample contains `Good`, `Bad` or `anti-pattern`, checked before neutralization, and an explanation for human readers belongs in an ordinary comment line, which preparation removes. The patterns live in `tools/Review-FixtureText.ps1`.

When applicability depends on deployment facts that AL cannot establish, use
the article-local registration's non-empty `context` string. For example,
the existing workflow registration lives at
`articles/events/register-workflow-libraries-through-extension-points.json`.
Legacy `articleOverrides` within domain overrides remain supported.
Article-specific context replaces the domain-wide context for that positive and clean pair
and survives in all prepared request formats. Include all necessary deployment
facts, but no expected finding, article path, fix, or assessment of code quality.
Other selected articles retain their existing domain context, if any.

The registration can also supply `cleanContexts` alongside `context`, an object mapping lowercase
hyphenated control names to non-empty context strings. Each control reuses the
article's `.bad.al` source with that context and expects no findings. Its stable
manifest ID is `<domain>-<slug>-clean-<name>`; model-facing IDs remain opaque.
Use this only when changing the deployment prerequisite makes the same source
legitimate. The MCP description article supplies Business Central online 28 and
MCP exposure to both normal cases, then adds a REST-only, non-MCP clean context.
This controls applicability without treating every API lacking `AboutText` as
a defect. Invalid or unselected article overrides fail validation.

The context regression check runs the real preparer and scorer, verifies all
three request formats, context isolation, unchanged neutralization, mandatory
clean controls, and rejection of findings on the non-MCP input. It also checks
exact and near-miss BDD tag lines, that every prepared input minus its kept tag
lines equals the previous preparation, and that an outcome label in a tag line
fails validation:

```powershell
pwsh ./tools/Test-ReviewFixtureContexts.ps1 -Root .
```

The reporting Skip clarification is intentionally unpaired. Its former
`currreport-skip-does-not-stop-trigger-code` positive assumed that statements
after a direct `Skip()` ran in the same trigger; BC 28.4 evidence contradicts
that premise. Both obsolete companions and their override were retired, not
relabelled as a new defect. Negative knowledge remains available to reviewers
without inventing a positive for this paired-only harness. The separate Break
loop-control pair remains selected. No coverage waiver is needed for an
article without a pair.

The core AL samples for BLOB loading, isolated shipment events, expense-page
scope filters, and stream encoding include their minimal demo tables in each
companion independently. BLOB field types and shipment status members therefore
survive preparation without relying on another sample. The stream-encoding
clean control deliberately writes UTF-8 text and downloads the existing bytes
through a default-encoding InStream: transport alone does not transcode text
and must not trigger the encoding rule.

An article whose rule is about comments themselves cannot be evaluated once its samples lose their full-line comments. List it under `keepComments` in `review-fixtures.json` (an `article` path and a non-empty `reason`) and preparation keeps that article's sample comments; `Good`/`Bad` tokens are still neutralized. Use it only when the rule is about the comments, and prefer `coverageWaivers` when keeping them would reveal the expected outcome.

The SCM `articles` override deliberately selects every rule in the initial
functional domain, producing nine positive cases and nine clean controls.
Business context is executable: document/status `TestField` guards,
calculated-revaluation fields, source-transfer base quantities, warehouse
reconciliation steps, and additional-demand promising parameters survive
neutralization. Do not move those preconditions into comments or generic
"posting" helper names; removing them can turn a real defect into a valid
alternative workflow. The clean pairs exercise the supported APIs selected by
the same routing cues, not merely unrelated code that contains no SCM tokens.

The Finance override deliberately covers every paired Finance article, not
only the first filename. Its shared context supplies the target version and
localization but deliberately omits application area, as production callers
often do. Finance applicability must come from its source-surface gate, not
an artificial evaluation-only area hint. Scenario prerequisites live in
executable AL: the document-balance cases check the template setting, and the
VAT cases encode the imported net/VAT/gross totals and applicable VAT mode.
Do not move these prerequisites into comments that preparation removes.
Clean samples also retain supported operational edits, temporary ledger/set
buffers, legitimate entry-number APIs, and reads of individual shortcut
dimensions so these exceptions are exercised rather than blanket-excluded.

The testing license-failure pair supplies BC 29.2 deployment context only to
that article: the codeunit is newly introduced, purchase posting is licensed,
and direct insertion into the real posted header is not. Both companions
retain their fixture construction and retrieval after neutralization. The
clean companion visibly creates the vendor and invoice and sets the posting
date, consistent with the separate GIVEN-chain rule. The specific posted-write
cue owns that construction defect instead of emitting duplicate generic
fixture or missing-field findings. The pair exercises the introduced-fixture
branch of the rule; it does not prove
baseline-relative attribution from a standalone file, reproduce a tenant's
license checks, or establish that every SaaS identity has these rights.

The DataAccessIntent and hot-ledger related-table pairs are explicitly selected.
Their article-specific contexts supply BC 28; the latter also states that one
integration alone supplies and consumes the metadata, with no native ledger
list-column requirement. Those workload facts cannot be inferred from the
standalone table declarations after comments are stripped. The contexts reach
both positive and clean inputs without affecting other performance pairs.

## Validate the corpus

```powershell
pwsh ./tools/Test-ReviewFixtures.ps1 -Root .
```

This credential-free check proves every selected leaf maps to a same-named knowledge domain with at least one complete AL sample pair and that all configured overrides are valid.

To reproduce the changed-file gate and emit the same measurable report as CI:

```powershell
$head = git rev-parse HEAD
$base = git merge-base origin/main $head
& .\.github\scripts\Get-ReviewChangedPaths.ps1 -EventName push `
    -CommitSha $head -BaseSha $base -OutputPath "$env:TEMP\changed-paths.txt"
pwsh .\tools\Test-ReviewFixtures.ps1 -Root . `
    -ChangedPathsFile "$env:TEMP\changed-paths.txt" `
    -CoverageReportPath "$env:TEMP\review-coverage.json"
```

Run this after committing the changes. For an actual two-parent PR test merge,
use `-EventName pull_request` and its full SHA instead: the collector derives
the tested base from its first parent, not stale PR event metadata.

## Run a fast-model evaluation

1. Prepare neutral inputs:

   ```powershell
   pwsh ./tools/Test-ReviewFixtures.ps1 -Root . -PrepareDirectory ./.evaluation-run
   ```

   This is also the CI path. It derives all cases, builds the current index, requires the convention-selected article to rank naturally into the candidate cutoff, and prepares the neutral requests.

2. For a fast/small model, use one fresh invocation per `request-case-*.json`. Each request embeds the exact leaf instructions, that domain's candidate index rows with authoritative paths, and one opaque case. The model opens only matching articles and copies finding IDs from `candidateArticles[].path`. Save each response with the matching `result-case-*.json` name in the same directory.

  `request-<domain>.json` files provide optional leaf batches containing every selected case for that domain and identify the selected layer-owned skill path; save those as `result-<domain>.json`. A normal convention-selected domain has one bad/good pair, while an `articles` override contributes one pair per listed article plus any registered context controls. Directory scoring prefers `result-case-*.json` when present and otherwise falls back to `result-*.json`. `review-request.json` is an optional all-domains stress test for larger models. Neither batch form is the preferred fast-model profile.

3. Save only this result shape:

   ```json
   {
     "cases": [
       {
         "id": "case-a1b2c3d4",
         "findings": [
           { "id": "microsoft/knowledge/appsource/permission-sets-cover-setup-and-usage-without-super.md" }
         ]
       }
     ]
   }
   ```

   Include every case. A clean control has an empty `findings` array.

4. Score all per-leaf results together:

   ```powershell
   pwsh ./tools/Test-ReviewFixtures.ps1 -Root . -ResultsDirectory ./.evaluation-run
   ```

   For a single combined stress-test result, use `-ResultsPath` instead.

The committed gate requires full expected recall, the exact convention-derived article ID, and no findings on clean controls.

## Plan guidance evaluation

The review harness above measures `al-code-review`. Plan guidance
(`al-development-plan`, exposed by the preview `al-plan-guidance` skill) has its
own corpus, because it retrieves from the same knowledge index but matches
plan prose, not code tokens. A knowledge, index or skill change can alter which
articles a plan receives, so the corpus measures **retrieval**: which articles
a model selects for a plan, not whether the resulting constraints are correct.

### Layout

```
evaluation/
  plan-fixtures/<fixture-id>/
    fixture.json      expectations and metadata
    plan.md           the plan under test
    repo/app.json     optional; the only repository fact supplied
  plan-articles/<domain>/<article-slug>.json    optional article registration
```

`fixture.json` accepts `kind` (`feature`, `bug`, `refactor`, `upgrade`,
`maintenance`), `format` (`structured` for ALCSC-style phase plans with `N.M`
tasks and `AC-*` identifiers, otherwise `freeform`), `plan`, `repository`,
`context` (`bc-version`, `countries`, `application-area`; omit a dimension when
the fixture exercises extraction from `repo/app.json`), `expectedOutcome`
(`completed` or `no-knowledge`), `mustInclude`, `mustNotInclude`,
`maximumSelected`, an optional `minimumRecall` (default 1), `pair` and
`anchors`. All fields except `id` are validated by
`tools/Test-PlanFixtures.ps1`; this format is evaluation metadata, so it has no
file under `schemas/`.

- `mustInclude` lists articles a domain owner agrees materially constrain the
  plan. `mustNotInclude` lists plausible but wrong selections; keep it short and
  high confidence. Everything else the model selects is neither rewarded nor
  punished, but `maximumSelected` caps noise.
- A `no-knowledge` fixture (for example a plan that changes only a Power
  Automate flow) must return `no-knowledge` with nothing selected. It protects
  the rule against padding a plan with filler guidance.
- `pair` links a `whole` fixture (several phases enriched as one document) with
  a `phase` fixture (one phase enriched alone, the way the ALCSC pipeline calls
  guidance). Every `mustInclude` article the phase run selects must also be
  selected by the whole-plan run.
- `anchors` maps an article to the task or acceptance-criterion identifier that
  its `used-for` text should name (for example `"2.3"`). It applies to
  structured fixtures.

### Register an article's plan expectation

To assert that a design-time article is retrieved for a plan, add **one file**
`evaluation/plan-articles/<domain>/<article-slug>.json` instead of editing a
fixture:

```json
{ "mustIncludeIn": ["job-queue-recurring-export"], "mustNotIncludeIn": [] }
```

The effective expectation of a fixture is its own lists plus every registration
that names it. The article must exist in some layer under that domain and slug.
Two independent knowledge PRs therefore add different files rather than editing
the same array. Plan-prose vocabulary (`recurring`, `background-processing`,
`approval`, `posted-document`) belongs in the article's `keywords` alongside its
code tokens, within the 3-10 keyword rule.

### Validate and test the harness

```powershell
pwsh ./tools/Test-PlanFixtures.ps1 -Root .
pwsh ./tools/Test-PlanFixtureScoring.ps1 -Root .
```

The first command needs no model. It checks fixture structure, that every
expected article exists and appears in a freshly built knowledge index (so it is
retrievable), that no article is on both sides, that `no-knowledge` fixtures
have no `mustInclude`, that `pair` links are mirrored, and that `repo/` holds
only `app.json`. The second runs the harness against synthetic fixtures and
results: invalid fixtures are rejected, scoring passes and fails where it should,
prepared requests are deterministic and carry no expectations, and registrations
merge. It takes a few minutes because each case rebuilds the index.

### Run a model evaluation

1. Prepare neutral requests:

   ```powershell
   pwsh ./tools/Test-PlanFixtures.ps1 -Root . -PrepareDirectory ./.plan-evaluation-run
   ```

   Each `request-plan-<hash>.json` holds the retrieval instructions quoted
   verbatim from the `Relevance`, `Worklist` and `Action` sections of
   `al-development-plan.md`, a reference to `index-plan.json` (a compact
   projection of every indexed article: path, title, keywords, description) and
   one opaque case: the context, the optional `app.json` and the plan text. The
   model cannot open articles in this single-shot form, so it judges each
   candidate from its index row. Case ids are hashed, and expected answers are
   never included.

2. Produce one result per request and run. For an OpenAI-compatible endpoint:

   ```powershell
   $env:PLAN_EVAL_API_KEY = '<key>'
   pwsh ./.github/scripts/Invoke-PlanFixtureModel.ps1 `
       -RequestDirectory ./.plan-evaluation-run `
       -Endpoint https://<host>/v1/chat/completions -Model <model> -Runs 3
   ```

   Or write `result-<case-id>.json` (one run) or `result-<case-id>.run<k>.json`
   yourself, each shaped like this:

   ```json
   {
     "cases": [{
       "id": "plan-1a2b3c4d",
       "outcome": "completed",
       "context": { "bc-version": "27", "unknown": [] },
       "selected": [
         { "path": "microsoft/knowledge/performance/job-queue-handlers-must-propagate-failures.md",
           "used-for": "Task 2.4 - failures of a single shipment" }
       ]
     }]
   }
   ```

3. Score:

   ```powershell
   pwsh ./tools/Test-PlanFixtures.ps1 -Root . -ResultsDirectory ./.plan-evaluation-run -Runs 3 `
       -ReportPath ./plan-report.json -SummaryPath ./plan-summary.md
   ```

An article counts as selected when at least `ceil(Runs / 2)` runs select it, so
one unlucky run does not fail a change. The gate requires, per fixture, the
expected outcome, recall of `mustInclude` at or above `minimumRecall`, no
selected path that does not exist, and the pair agreement above. These are
reported as warnings and never fail the run: selecting a `mustNotInclude`
article, selecting more than `maximumSelected`, an article retrieved in some
runs but not all (the per-article stability is in the report), `used-for` text
missing an `anchors` identifier, and `bc-version` reported unknown when `repo/`
supplies `app.json`. The last two follow behavior the skill now specifies, so
CI makes them failures with `-GateAnchors` and `-GateContext` once
`PLAN_EVAL_ENFORCE` is `true`; run locally they stay warnings unless you pass
those switches. `-ReportOnly` reports problems but exits 0.

To score a full agentic run instead (for example the `al-plan-guidance` plugin
skill in Copilot CLI over each fixture's plan), save each
`development-guidance-report` as `report-<fixture-id>.json` (or
`report-<fixture-id>.run<k>.json` for several runs) and score the directory:

```powershell
pwsh ./tools/Test-PlanFixtures.ps1 -Root . -ReportsDirectory ./plan-reports -Runs 1
```

Each report is validated against
`schemas/development-guidance-report.schema.json`, then scored with the same
rules. A report whose `outcome` is `failed` or `partial` is scored by what it
selected, so read its `outcome-reason` first. Use this before trusting the
single-shot scores: the agentic skill opens articles in full, so its numbers are
the better estimate of real behavior.

### CI

`.github/workflows/plan-fixtures.yml` has two jobs on every pull request and
push to `main`:

- `validate-plan-fixtures` runs both commands above. It needs no credentials.
- `model-eval-plan-fixtures` prepares requests, calls the model `PLAN_EVAL_RUNS`
  times per fixture, scores with the majority rule, writes the summary to the
  job, and uploads the requests, results and report as an artifact.

Configure it with repository settings:

| Setting | Kind | Purpose |
|---|---|---|
| `PLAN_EVAL_API_KEY` | secret | Key for the endpoint |
| `PLAN_EVAL_ENDPOINT` | variable | Chat-completions URL |
| `PLAN_EVAL_MODEL` | variable | Pinned model id, recorded in the job summary |
| `PLAN_EVAL_RUNS` | variable, default `3` | Runs per fixture |
| `PLAN_EVAL_TEMPERATURE` | variable, default `0` | Empty omits it for models that reject it |
| `PLAN_EVAL_ENFORCE` | variable, default `false` | `true` makes scoring failures fail the job |

Pull requests from forks cannot read secrets, so the model job skips with a
notice and the run after merge scores the change. Until `PLAN_EVAL_ENFORCE` is
`true` the stage only reports, which lets the run-to-run variance be measured
before it gates. Each request is about 55,000 input tokens (the index
projection dominates and is identical across requests, so use an endpoint with
prompt caching), and a run issues fixtures x `PLAN_EVAL_RUNS` requests.
