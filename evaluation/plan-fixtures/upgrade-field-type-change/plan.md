## Plan: migrate customer rating from Integer to a new Option-backed field in version 2.0

### Intent

Version 2.0.0.0 of the Customer Insight app replaces the Integer field `Rating` (50100) on table extension `Customer Insight Cust` with a new Enum field `Rating Class` (50110). Existing data must be migrated when tenants upgrade from 1.x. The app is upgraded from BC 26 to BC 27.

### Changes

1. Add `Rating Class` with the enum `Customer Rating Class` and mark `Rating` as obsolete pending removal, with the standard obsoletion reason and tag.
2. Create an upgrade codeunit 50180 with `OnUpgradePerCompany`. If the stored app version is below 2.0.0.0, loop over all customers with `FindSet`, map the old integer to the enum and call `Modify` for each customer.
3. Skip customers where the old rating is zero.
4. The app has about 2 million customers on the largest tenant, so the migration must not time out.

### Acceptance criteria

- After upgrading from 1.x, every customer with a non-zero rating has the matching `Rating Class`.
- The upgrade does not run again on later upgrades.

### Tests

- Upgrade test that seeds 1.x data, runs the upgrade codeunit and checks the mapped values.
