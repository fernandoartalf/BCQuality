## Plan: guided setup for the Rental app

After installing the Rental app, a new customer must configure the default rental terms, a number series and the notification email. We want this to be a guided setup that appears in the Assisted Setup list.

### Changes

1. Create page 50170 `Rental Setup Wizard` (type NavigatePage) with three steps: rental terms, number series, notification email.
2. Register the guide in the Assisted Setup list with `GuidedExperience.InsertAssistedSetup` from an install codeunit, so it is available right after the first install.
3. Also add a second guide `Rental Import Wizard` (page 50171) for importing existing contracts, registered the same way and marked as the primary setup for the app.
4. Mark each guide completed when the user finishes the last step.

### Acceptance criteria

- After install, "Set up rental" appears in Assisted Setup with the correct icon and description.
- Finishing the wizard stores the values in `Rental Setup` and marks the guide as completed.

### Tests

- Test that the wizard stores the entered values and marks the guide completed.
