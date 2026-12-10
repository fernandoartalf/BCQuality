## Plan: keep employee bank details private on the Employee Card

### Intent

HR asked that an employee's bank account number (IBAN) is stored in Business Central so payroll exports can use it, and that other users cannot see it. The Employee Card is used by every department to look up phone numbers and managers.

### Changes

1. Add the field `Bank IBAN` (Code[50]) to the `Employee` table through table extension 50210 `HR Employee Ext`.
2. Add `Bank IBAN` to the Employee Card through page extension 50211, in a new group "Payroll".
3. Set `MaskType = Concealed` on the field so its value is hidden from other users who open the Employee Card.
4. Include `Bank IBAN` in the existing payroll export codeunit 50215.

### Acceptance criteria

- HR can enter and read the IBAN on the Employee Card.
- Users outside HR who open the Employee Card cannot read the IBAN.
- The payroll export contains the IBAN.

### Tests

- Test that the payroll export writes the IBAN for an employee.
