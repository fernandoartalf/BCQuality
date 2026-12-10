---
id: PLAN-014-P2
title: Freight export — Phase 2 — Scheduled TMS export
version: 1.0.0
spec: SPEC-014
user_story: US-014
phase: 2
status: not-started
estimated_hours: 16
branch: feature/spec-014-freight-export
depends_on:
  - PLAN-014-P1
language: en
---

# Phase 2 — Scheduled TMS export

## References
<!-- section-key: References -->

- **Spec**: SPEC-014 §5.2 (Export runner), §8 Phase 2
- **Acceptance criteria satisfied by this phase**: AC-FRT-004, AC-FRT-005, AC-FRT-006.

## Goal
<!-- section-key: Goal -->

Posted sales shipments are sent to the external transport management system (TMS) every night without user interaction, and each shipment shows its export status.

## Tasks
<!-- section-key: Tasks -->

- [ ] **2.1** Create codeunit 50120 `Freight Export Runner` that exports every posted sales shipment with `Freight Export Status` = Pending. *(AC-FRT-004)*
- [ ] **2.2** For each shipment, POST the shipment JSON to the TMS endpoint stored in `Freight Setup` using `HttpClient`; the TMS creates a transport order for every call. *(AC-FRT-004)*
- [ ] **2.3** If `Freight Setup` has no endpoint, show a confirmation dialog offering to open the setup page before the run continues. *(AC-FRT-005)*
- [ ] **2.4** Wrap the HTTP call in a `[TryFunction]` procedure. On failure, write the error text to the shipment's `Export Error` field and continue with the next shipment. *(AC-FRT-005)*
- [ ] **2.5** Call `Commit()` after each shipment so a successful export is never repeated if the run stops later. *(AC-FRT-006)*
- [ ] **2.6** Create a Job Queue Entry for codeunit 50120 through the install codeunit, recurring every night at 02:00. *(AC-FRT-004)*

## Exit criteria
<!-- section-key: ExitCriteria -->

- All tasks 2.1 – 2.6 checked.
- AC-FRT-004, AC-FRT-005, AC-FRT-006 demonstrably met.
- Build green; tests green.

## Testing notes
<!-- section-key: TestingNotes -->

- Add test codeunit 50220 with the HTTP client mocked through an interface.
- Live TMS smoke test is deferred to Phase 3.

## Notes for the AL Developer
<!-- section-key: NotesForAlDeveloper -->

- The TMS sandbox accepts up to 50 shipments per minute.
