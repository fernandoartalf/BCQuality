---
kind: action-skill
id: al-development-plan
version: 1
title: AL development plan guidance
description: Produces a read-only BCQuality knowledge bundle for an existing Business Central AL development plan.
inputs: [development-plan, repository]
outputs: [development-guidance-report]
bc-version: [all]
technologies: [al]
countries: [w1]
application-area: [all]
---

# AL development plan guidance

Selects the BCQuality knowledge that should constrain an existing AL development plan. It does not implement, edit, stage, commit, or publish anything in the target repository. Repository-specific orchestrators can consume this skill before their own test and implementation phases while retaining ownership of workflow, tooling, and delivery.

A non-empty `development-plan` is required. A readable `repository` is optional but recommended: use it to confirm affected symbols and applicability context when supplied. When it is absent, preserve repository-dependent facts as unknown and return `partial` only when that missing context materially prevents reliable selection. Return `not-applicable` without changing files when the plan is absent or does not identify the intended change.

The caller supplies its existing plan, not a request to generate one. Consumer-specific formats must be normalized by the consumer before invocation. This skill does not interpret issue records, continuation markers, batons, retries, or workflow state. A serialized document containing plan metadata and a markdown body is acceptable when it states the intended change, affected surfaces, proposed approach, test strategy, and acceptance criteria. Missing details remain unknown; do not invent them.

## Source

Retrieve knowledge with READ's **Bounded retrieval for review skills** workflow, as written, with this skill in the place of the review leaf. Entry prepares the knowledge index once; when it supplies an index path outside the BCQuality checkout, pass that path as `-IndexPath` to both helpers. Never rebuild the index here.

1. List the domains to search: the `knowledge/<domain>` folders of every enabled layer. Worklist step 3 decides which of them to page.
2. Page each chosen domain with `Search-Knowledge.ps1`, passing the enabled layers, `-Technologies @('al')`, and only the dimensions that are known: `-BCVersion` only when the Relevance range is a single version, `-Countries` and `-ApplicationAreas` only when stated. Do not pass `-ExcludeConditional`: version-bounded rows return as conditional with `unknownDimensions`, and Relevance applies the range to them. Consume every page until `complete` is `true`.

   Invoke both helpers in a PowerShell session with `&`, as READ shows. From another shell, wrap the same call in `pwsh -NoProfile -Command "& '<helper path>' …"`; never use `pwsh -File`, which passes `@('al')` to the helper as literal text and returns an empty, complete page. Check each page's echoed `context` and `enabledLayers` against what you passed: `technologies` must be exactly `al`. A mismatch means the arguments were not received as arrays, so discard the page and rerun; an empty result from such a page is not evidence of no knowledge. If every paged domain returns no rows, retrieval failed: return `failed`, not `no-knowledge`.
3. Read selected article bodies only with `Get-KnowledgeArticles.ps1`, in chunks of at most eight exact paths, following `remainingPaths` until each chunk is `complete`. Request a `.good.*` or `.bad.*` sample only with `-Samples` and its exact sibling path.

Catalog rows supply candidate paths, applicability, keywords, titles, and descriptions; they never substitute for an article body. An article counts as opened only when `Get-KnowledgeArticles.ps1` returned its complete body during this run. If PowerShell, a helper, or a valid prepared index is unavailable, use READ's path-discovery fallback with bounded native reads through EOF over the same domains; inability to read the corpus is `failed`, not `no-knowledge`.

When supplied, inspect the target repository read-only for `app.json`, affected files and symbols named by the plan, relevant tests, permission sets, dependencies, target/runtime versions, countries, application areas, and repository conventions. Do not create scratch or generated files inside the target repository.

## Relevance

Apply READ's matching semantics using:

- `bc-version` as the range of versions the change must run on, not a single version (see below).
- `technologies` from the affected files, beginning with `[al]`.
- `countries` from the plan, `app.json`, or workspace configuration.
- `application-area` from the plan and affected objects.

Resolve the `bc-version` range before matching. Its lower bound is the major version of `app.json` `application`: the lowest version the app supports, not the version it runs on. Never read `runtime` as a Business Central version; it uses a different numbering. Its upper bound is the target version stated by the plan or the supplied context; when none is stated, the range is open-ended. When `app.json` is unreadable, a stated target alone is both bounds. For an upgrade, the plan's target is the upper bound and the `app.json` before the upgrade supplies the source. Record the range in `context.bc-version` as `<floor>..<target>`, `<floor>..`, or a single version when both bounds are equal. The dimension is unknown only when neither the plan, the context, nor `app.json` states a version.

An article's `bc-version` matches when READ's rule matches at one or more versions in the range. When it matches only part of the range, because its lower bound is above the floor, retain it if it constrains the plan and add a constraint stating that the article applies from that version while the app supports earlier ones, so the plan must either raise `app.json` `application` to that version or not depend on the article's behavior on earlier versions. For an upgrade, an article whose lower bound is above the source and at or below the target describes behavior the upgrade makes available; say so in `used-for`.

When a dimension cannot be resolved, retain conditionally applicable candidates only when they can materially constrain the plan. Record the dimension in `context.unknown` and explain it in `unresolved`; do not silently treat it as a match.

## Worklist

1. Read the supplied plan for its request summary, development kind, assumptions, root cause or design intent, affected files and symbols, proposed changes, test strategy, and acceptance criteria. Preserve its intent; do not generate a replacement plan. If kind is not explicit, classify the stated intent: new or expanded behavior is `feature`, a defect correction is `bug`, behavior-preserving restructuring is `refactor`, migration is `upgrade`, and other bounded work is `maintenance`. Do not redesign the consumer's workflow. When the plan carries task identifiers (`N.M` checkbox lines) or acceptance-criteria identifiers (`AC-…`), capture them so the report can name them.
2. Build retrieval vocabulary from the plan and confirmed repository symbols. Give exact object types, properties, methods, analyzers, errors, and affected domains more weight than broad business nouns.
3. Search the catalog in passes. Each pass names the domains it pages:
   - data ownership, keys, setup, numbering, validation, transactions, and upgrade: `data-modeling`, `upgrade`, `performance`;
   - behavior, events, interfaces, errors, permissions, privacy, and telemetry: `events`, `interfaces`, `error-handling`, `security`, `privacy`, `telemetry`;
   - pages, reports, APIs, integrations, data exchange, localization, and accessibility: `ui`, `reporting`, `web-services`, `query`, `xmlport`;
   - tests, analyzers, packaging, and deployment constraints: `testing`, `appsource`, `breaking-changes`, `style`;
   - the Business Central modules the plan touches: `sales-purchase`, `finance`, `finance-extensions`, `inventory`, `warehouse`, `scm`, `manufacturing`, `projects`, `service`, `pricing`, `subscription-billing`, `e-documents`, `shopify`;
   - AI capabilities: `copilot` and `agents`.

   Always page the first four passes. Let the development kind add emphasis, never remove a pass: for `bug`, weight `testing` and the domain of the defective behavior, and look for the same defect pattern in sibling code paths the plan names; for `upgrade`, weight `upgrade`, `breaking-changes`, and `data-modeling`; for `refactor`, weight `breaking-changes` and `testing` to confirm behavior is preserved; for `maintenance`, page only the domains the plan's changes touch. Page a module domain when the plan's objects, documents, posting routines, or setup belong to that module or extend it; when the plan does not settle whether it does, page it. Page `copilot` and `agents` when the plan builds or changes a Copilot or agent capability. Also page every domain from Source step 1 that no pass names, so a domain added after this skill was written is never skipped.
4. Add an article when its keywords or indexed topic match a concrete planned change, affected symbol, acceptance criterion, or validation obligation. A planned step that does what the article's Anti Pattern describes, or the opposite of its Best Practice, is such a match. Applicability alone is not enough.
5. Open every selected article in full through Source step 3. Read any referenced `.good.*` and `.bad.*` sibling needed to make the constraint concrete. Never cite a catalog row whose article body was not returned complete.
6. Resolve contradictory normative guidance with READ's layer precedence and record losing candidates in `suppressed`.
7. Check the resulting worklist across the whole plan. A bug fix may require testing, data, performance, and upgrade guidance at once; a feature plan may require security and lifecycle constraints that are not named in its title.

Keep the worklist focused. Do not include generic engineering advice, an entire domain, or an article that would not change implementation or validation. Apply a materiality test to every candidate: name the task, decision, or evidence item that would be different without the article; when you cannot, drop it. Budget about three articles per plan task, or per numbered change when the plan has no task identifiers, and no more than 15 in total. Exceed that only when every additional article meets Worklist step 4 on its own, and then explain why in `outcome-reason`. When two articles would give the same constraint for the same task, keep the more specific one and drop the other; this is a focus choice, not a `suppressed` entry.

This skill deliberately does not dispatch the review leaves. Review leaves inspect existing source and emit defects through domain-specific code signals; plan enrichment runs before that source exists and must collect constraints that cross several domains. Both paths consume the same indexed article metadata and full normative article bodies, so new knowledge is automatically eligible for plan retrieval. Review-leaf token maps remain code-detection precision rules, not a second registry that plan retrieval must duplicate.

## Action

For each worklist article:

1. Copy its exact path and optional commit SHA.
2. State `used-for` as the concrete plan decision or affected surface. When the plan carries task or acceptance-criteria identifiers, name the matching identifier in it, for example `Task 2.3 — propagate Freight Code to the posted shipment` or `AC-SPEC-012-004`.
3. Translate its normative Best Practice and Anti Pattern into short implementation constraints without adding facts or weakening conditions. A fact from a non-normative section such as Description may explain or bound how a normative rule applies, but never forms a constraint on its own.
4. When a planned step does what the article's Anti Pattern describes, or the opposite of its Best Practice, make the entry's first constraint name that step and state the conflict, followed by what to do instead, for example `Task 2.5 commits after each shipment, which is the per-row commit this article's Anti Pattern describes; use bounded checkpoints instead`. Name the step by its task or acceptance-criteria identifier when the plan has one, otherwise by a short quote. State a conflict only when the plan text shows it; do not infer one from an omission.
5. Include only opened, existing sibling samples in `sample-paths`.
6. Derive validation considerations only where the plan or selected knowledge requires observable evidence. Describe the evidence to obtain; do not claim it already exists or passed. When the consideration belongs to a plan task or acceptance criterion, name its identifier in `reason`.

Order `knowledge` by what the plan must do about each entry, so a reader acts on the first entries first:

1. **Conflicts:** entries whose first constraint names a planned step that contradicts the article (Action step 4).
2. **Decisions:** entries that constrain a choice the plan still makes or leaves open, such as which mechanism, structure, or wiring to use.
3. **Validation:** entries that only add evidence to obtain or a check to run.

Within each group, follow the order of the plan's tasks or changes; an entry that spans the whole plan comes after the task-specific entries of its group.

Do not change the target repository. Before emitting, verify every knowledge and sample path exists in the live BCQuality checkout and that its complete body was returned during this run, by `Get-KnowledgeArticles.ps1` or by the fallback's reads through EOF. If reference integrity cannot be established, return `failed` rather than fabricating guidance.

## Output

Always set `bcquality-version` and begin `outcome-reason` with the same value, as `BCQuality <value>`, followed by a separator and the reason when one is required. `<value>` is `version` in the `plugin.json` at the BCQuality root (the directory containing `skills/` and `microsoft/`); when that file is unreadable, use the highest `v<major>.<minor>` tag of the checkout written as `<major>.<minor>.0`, and when neither is available write `BCQuality unknown`. `<sha>` is the checkout's short commit (`git rev-parse --short HEAD`); include it only when the checkout is a git repository, so an unpinned installation from `main` is reproducible. Never guess a version.

Return one `development-guidance-report` conforming to DO. `completed` requires that every selected article was opened and faithfully converted into constraints, with no material unresolved applicability. `no-knowledge` means there are no additional applicable BCQuality constraints for this plan; emit empty `knowledge`. It does not mean the work is unsafe or unimplementable, and the consumer can proceed under its ordinary gates. Never add generic or filler guidance to avoid this outcome.

Return `partial` for incomplete evaluation or materially unresolved conditional guidance, naming every gap. Failed retrieval or reference-integrity checks are `failed`, never `no-knowledge`. Consumers own handling of partial, failed, and unresolved results, including clarification and re-enrichment; this read-only interface does not define a universal implementation gate.
