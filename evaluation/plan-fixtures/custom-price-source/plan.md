---
id: PLAN-030-P1
title: Rental pricing — Phase 1 — Rental contract price source
version: 1.0.0
spec: SPEC-030
user_story: US-030
phase: 1
status: not-started
estimated_hours: 14
branch: feature/spec-030-rental-pricing
depends_on: []
language: en
---

# Phase 1 — Rental contract price source

## References
<!-- section-key: References -->

- **Spec**: SPEC-030 §4 (Price source), §8 Phase 1
- **Acceptance criteria satisfied by this phase**: AC-PRC-001, AC-PRC-002, AC-PRC-003.

## Goal
<!-- section-key: Goal -->

Prices can be defined per rental contract in the standard price lists, and sales lines created for that contract pick them up.

## Tasks
<!-- section-key: Tasks -->

- [ ] **1.1** Extend the `Price Source Type` enum with the value `Rental Contract`. *(AC-PRC-001)*
- [ ] **1.2** Subscribe to the price source list event and register `Rental Contract` as a customer-side source with its table lookup. *(AC-PRC-001)*
- [ ] **1.3** Let users create a price list line for a rental contract from the Rental Contract card. *(AC-PRC-002)*
- [ ] **1.4** Show the contract price on sales lines that carry a rental contract number, using the standard price calculation. *(AC-PRC-003)*
- [ ] **1.5** Add a test that a price list line for a rental contract is found on a sales line for that contract. *(AC-PRC-003)*

## Exit criteria
<!-- section-key: ExitCriteria -->

- All tasks 1.1 – 1.5 checked.
- AC-PRC-001, AC-PRC-002, AC-PRC-003 demonstrably met.
- Build green; tests green.

## Testing notes
<!-- section-key: TestingNotes -->

- Add test codeunit 50330 with a price list and a rental contract fixture.

## Notes for the AL Developer
<!-- section-key: NotesForAlDeveloper -->

- The extension targets the new price calculation experience only.
