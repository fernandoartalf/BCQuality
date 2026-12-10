---
id: PLAN-040-P1
title: Inventory sync — Phase 1 — Sync batch data model
version: 1.0.0
spec: SPEC-040
user_story: US-040
phase: 1
status: not-started
estimated_hours: 10
branch: feature/spec-040-inventory-sync
depends_on: []
language: en
---

# Phase 1 — Sync batch data model

## References
<!-- section-key: References -->

- **Spec**: SPEC-040 §4 (Data model), §8 Phase 1
- **Acceptance criteria satisfied by this phase**: AC-SYN-001, AC-SYN-002, AC-SYN-003.

## Goal
<!-- section-key: Goal -->

Inventory changes are collected in sync batches that users can review, and a setup page holds the partner endpoint.

## Tasks
<!-- section-key: Tasks -->

- [ ] **1.1** Create table 50400 `Sync Batch` (header) and table 50401 `Sync Batch Line` (one line per item and location). *(AC-SYN-001)*
- [ ] **1.2** Create the pages Sync Batch Card, Sync Batch List and the lines subpage. *(AC-SYN-002)*
- [ ] **1.3** When a user deletes a `Sync Batch`, its lines are removed with it. *(AC-SYN-002)*
- [ ] **1.4** Create table 50402 `Sync Setup` and its page with the partner endpoint and the sync interval. *(AC-SYN-003)*

## Exit criteria
<!-- section-key: ExitCriteria -->

- All tasks 1.1 – 1.4 checked.
- AC-SYN-001, AC-SYN-002, AC-SYN-003 demonstrably met.
- Build green; tests green.

## Dependencies
<!-- section-key: Dependencies -->

### Prerequisites

- None — this is the first phase.

### Downstream consumers

- **PLAN-040-P2** — reads the `Sync Batch` tables and the setup to run the scheduled sync.

## Testing notes
<!-- section-key: TestingNotes -->

- Add test codeunit 50510 for the batch and line tables.

---

---
id: PLAN-040-P2
title: Inventory sync — Phase 2 — Scheduled sync run
version: 1.0.0
spec: SPEC-040
user_story: US-040
phase: 2
status: not-started
estimated_hours: 14
branch: feature/spec-040-inventory-sync
depends_on:
  - PLAN-040-P1
language: en
---

# Phase 2 — Scheduled sync run

## References
<!-- section-key: References -->

- **Spec**: SPEC-040 §5.3 (Sync runner), §8 Phase 2
- **Acceptance criteria satisfied by this phase**: AC-SYN-004, AC-SYN-005.

## Goal
<!-- section-key: Goal -->

Open sync batches are sent to the partner inventory service every hour without user interaction.

## Tasks
<!-- section-key: Tasks -->

- [ ] **2.1** Create codeunit 50420 `Inventory Sync Runner` that sends every `Sync Batch` with status Open to the partner service. *(AC-SYN-004)*
- [ ] **2.2** Send each batch with an HTTP POST to the partner endpoint; the partner books the stock movement for every call it receives. *(AC-SYN-004)*
- [ ] **2.3** Catch failures of a single batch with a `[TryFunction]`, write the error text to the batch and continue with the next batch. *(AC-SYN-005)*
- [ ] **2.4** Create a Job Queue Entry for codeunit 50420 in the install codeunit, running every hour. *(AC-SYN-004)*

## Exit criteria
<!-- section-key: ExitCriteria -->

- All tasks 2.1 – 2.4 checked.
- AC-SYN-004, AC-SYN-005 demonstrably met.
- Build green; tests green.

## Dependencies
<!-- section-key: Dependencies -->

### Prerequisites

- **PLAN-040-P1** — delivers the `Sync Batch` and `Sync Batch Line` tables and the setup page that this phase reads.

### Downstream consumers

- None — this is the final phase.

## Testing notes
<!-- section-key: TestingNotes -->

- Add test codeunit 50520 with the partner service mocked.
