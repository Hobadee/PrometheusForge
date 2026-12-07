<#
.SYNOPSIS
The state of a step or section within a run.

.DESCRIPTION
Stored on each step's or section's [StepResult] object.

- Pending:   has not run yet (and was not skipped)
- Succeeded: ran, and succeeded (for a section: none of its children failed)
- Failed:    ran, and failed (for a section: at least one of its children failed)
- Skipped:   did not run, because it, or a section above it, did not meet its conditionals

Anything other than Pending counts as processed.  (See [StepResult]::IsProcessed())
#>

enum StepStatus {
    Pending   = 0
    Succeeded = 1
    Failed    = 2
    Skipped   = 3
}
