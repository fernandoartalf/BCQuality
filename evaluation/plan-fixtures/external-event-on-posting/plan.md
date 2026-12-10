## Plan: notify the warehouse system when a sales order is released

Business Central should tell our warehouse management system (WMS) as soon as a sales order is released, so the WMS can start picking. The WMS is reached through a Power Automate flow that already exists and expects a "sales order released" notification.

### Changes

1. Add codeunit 50310 `Warehouse Notifications` in the `Warehouse Link` app.
2. In it, publish a procedure `SalesOrderReleased(SalesOrderNo: Code[20]; CustomerNo: Code[20]; ReleasedAt: DateTime)` decorated with `[ExternalBusinessEvent]` so Power Automate can use it as a trigger.
3. Subscribe to the release of a sales document in the same codeunit and call the procedure when `Document Type` is `Order`.
4. Give the event the category "Warehouse" and a description the flow author can read.
5. Add a permission set entry so the flow's service user can use the event.

### Acceptance criteria

- Releasing a sales order triggers the flow within a minute.
- Re-opening and re-releasing the order triggers the flow again.

### Tests

- Test codeunit that releases an order and asserts the event procedure ran once.
