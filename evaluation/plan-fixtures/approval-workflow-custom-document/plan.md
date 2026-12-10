---
id: PLAN-021-P1
title: Rental contracts — Phase 1 — Approval workflow
version: 1.0.0
spec: SPEC-021
user_story: US-021
phase: 1
status: not-started
estimated_hours: 12
branch: feature/spec-021-rental-contracts
depends_on: []
language: en
---

# Phase 1 — Approval workflow

## References
<!-- section-key: References -->

- **Spec**: SPEC-021 §6 (Approval), §8 Phase 1
- **Acceptance criteria satisfied by this phase**: AC-RNT-007, AC-RNT-008, AC-RNT-009.

## Goal
<!-- section-key: Goal -->

A Rental Contract above the configured amount can be sent for approval, approved or rejected by the approver, and only released once approved.

## Tasks
<!-- section-key: Tasks -->

- [ ] **1.1** Add the `Status` field (Open, Pending Approval, Released) to table 50150 `Rental Contract`. *(AC-RNT-007)*
- [ ] **1.2** Create codeunit 50152 `Rental Workflow Setup` that adds the events "Approval of a rental contract is requested" and "A rental contract is released" and the responses for set status and notify sender, using subscribers to the standard workflow library events. *(AC-RNT-008)*
- [ ] **1.3** Create the workflow template `RENTAL-APPR` with those events and responses in the same codeunit, and create it when the extension is installed. *(AC-RNT-008)*
- [ ] **1.4** Add the actions Send Approval Request and Cancel Approval Request to the Rental Contract card. *(AC-RNT-007)*
- [ ] **1.5** Block release of the contract unless its status is Released. *(AC-RNT-009)*

## Exit criteria
<!-- section-key: ExitCriteria -->

- All tasks 1.1 – 1.5 checked.
- AC-RNT-007, AC-RNT-008, AC-RNT-009 demonstrably met.
- Build green; tests green.

## Testing notes
<!-- section-key: TestingNotes -->

- Add test codeunit 50252 that runs the approval flow end to end with a test approver.

## Notes for the AL Developer
<!-- section-key: NotesForAlDeveloper -->

- Captions for the workflow events must be translatable labels.
