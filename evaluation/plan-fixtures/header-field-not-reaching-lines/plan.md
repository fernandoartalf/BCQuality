## Plan: fix the Freight Code missing on sales lines and posted documents

### Problem

Support ticket 4471: users set `Freight Code` (a field added by our app on the Sales Header through a table extension). When they change it on an existing order, the sales lines keep the old value. After posting, the posted sales shipment and posted sales invoice show an empty Freight Code.

### Root cause

The field exists only on the Sales Header and Sales Line. The Sales Line value is set by a subscriber to the line's `OnAfterInsertEvent`, so changing the header later does not reach existing lines. The posted shipment and invoice headers have no matching field.

### Fix

1. Update the existing lines when the header field changes: on validation of `Freight Code` on the Sales Header, update the matching field on the order's sales lines.
2. Add `Freight Code` with the same field number, type and length to the posted sales shipment header, posted sales invoice header and posted sales credit memo header, so the values copy at posting.

### Acceptance criteria

- Changing Freight Code on an open order changes it on all its lines.
- Posting an order stores Freight Code on the shipment and the invoice.

### Tests

- Test that changing the header updates two lines, and that posting copies the value to the shipment and invoice headers.
