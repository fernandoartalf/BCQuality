## Plan: change the approval-reminder flow for expense reports

### Intent

The existing Power Automate cloud flow "Expense report reminder" sends a Teams message to approvers whose expense reports have been pending for three days. Finance wants the reminder after two days, with the amount shown in the message, and a second reminder to the approver's manager after five days.

### Changes

1. Open the flow in the Power Automate maker portal and change the delay condition from 3 days to 2 days.
2. Add the report amount to the adaptive card in the Teams "Post message" action using the existing dynamic content field.
3. Add a second delay of 3 days followed by a condition that the report is still pending, then post a Teams message to the approver's manager.
4. Update the flow description and the owner list.
5. Export the solution and check it into the solutions repository.

### Acceptance criteria

- Approvers receive the reminder after two days with the amount in the message.
- The manager receives a reminder after five days only when the report is still pending.

### Tests

- Run the flow with a test report and a shortened delay in the test environment and check both Teams messages.

No Business Central extension code is changed. The Business Central connector actions and triggers stay as they are.
