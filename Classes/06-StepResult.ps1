class StepResult {
    <#
    .SYNOPSIS
    The outcome of a step or section as a whole: the parts every kind of result shares.

    .DESCRIPTION
    Every [StepBase] owns one [StepResult] from the moment it is built.  It starts out Pending.

    This base class holds what steps and sections have in common: the status, whether it
    succeeded, and skipping.  The kind-specific parts live in subclasses, one per kind of
    [StepBase]:

    - [StepItemResult]    - for a [StepItem]: every attempt to run its plugin
    - [StepSectionResult] - for a [StepSection]: the counts of its direct children

    Each [StepBase] subclass creates its own result type in its constructor.  A result is completed
    either by its subclass's Record method (RecordTask() / RecordSection()) or, for any kind, by
    RecordSkip().

    The whole object is what templates see as {{ step.<slug> }}, what a step's `result:` variable
    holds, and what Get-ForgeStepResults returns.  Templates can only read properties, not call
    methods, so anything templates need is a property on the result itself.

    .NOTES
    Success is $null for a skipped item, so a `when:` that depends on it treats it as
    not-succeeded.
    #>

    [StepStatus] $Status = [StepStatus]::Pending

    # $true/$false once the item has run; $null while pending or when skipped
    [object] $Success = $null

    # Why the item was skipped; $null unless Status is Skipped
    [string] $SkipReason = $null


    StepResult() {
    }


    [bool] IsProcessed() {
        <#
        .SYNOPSIS
        Checks whether the item has been processed: run (successfully or not) or skipped.

        .OUTPUTS
        System.Boolean
        - $true  once the item has been completed in any way
        - $false while the item is still Pending
        #>
        return $this.Status -ne [StepStatus]::Pending
    }


    [void] RecordSkip([string] $reason) {
        <#
        .SYNOPSIS
        Records that the item was skipped.

        .PARAMETER reason
        Why the item was skipped.
        #>
        $this.Status = [StepStatus]::Skipped
        $this.Success = $null
        $this.SkipReason = $reason
    }


    hidden [void] SetOutcome([bool] $success) {
        <#
        .SYNOPSIS
        Records that the item ran, and whether it succeeded.  For subclasses' Record methods.
        #>
        $this.Success = $success
        $this.Status = if ($success) { [StepStatus]::Succeeded } else { [StepStatus]::Failed }
    }

}
