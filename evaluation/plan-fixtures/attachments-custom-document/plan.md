## Plan: attachments on rental contracts

Rental coordinators need to keep signed PDFs and photos with a rental contract, and the files must stay with the contract after it is posted.

### Changes

1. The new table 50150 `Rental Contract` has a header and a table 50151 `Rental Contract Line`. Add the standard Document Attachment factbox to the Rental Contract card and list pages so users can attach and open files.
2. Make the Document Attachment table work for table 50150 so attached files are linked by contract number.
3. When a contract is posted to `Posted Rental Contract` (table 50160), carry its attachments over to the posted record.
4. When an open contract is deleted, delete its lines and its attachments so no orphaned rows remain.

### Acceptance criteria

- A user can attach, open and delete files from the contract card.
- Attachments of a posted contract are visible on the posted contract.
- Deleting a contract leaves no attachment rows behind.

### Tests

- Test that posting copies one attachment, and that deleting a contract removes its lines and attachments.
