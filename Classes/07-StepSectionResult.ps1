class StepSectionResult : StepResult {
    <#
    .SYNOPSIS
    The outcome of a [StepSection]: the counts of its direct children.

    .DESCRIPTION
    [StepsTree] counts the section's direct children as they run, then [StepSection]::Complete()
    calls RecordSection() once to complete the result.

    Shared status and skip handling come from [StepResult].
    #>

    # Direct-child counts.  Total counts the children that ran; skipped children are counted
    # separately in Skipped.  All $null until RecordSection() is called.
    [object] $Total = $null
    [object] $Succeeded = $null
    [object] $Failed = $null
    [object] $Skipped = $null


    StepSectionResult() : base() {
    }


    [void] RecordSection([int] $succeeded, [int] $failed, [int] $skipped) {
        <#
        .SYNOPSIS
        Completes the result from the section's direct children.

        .PARAMETER succeeded
        Number of direct children that succeeded.

        .PARAMETER failed
        Number of direct children that failed.

        .PARAMETER skipped
        Number of direct children that were skipped.  These are not counted in Total.

        .NOTES
        Deliberately basic for now; richer metrics are a later, post-MVP change.
        #>
        $this.SetOutcome($failed -eq 0)
        $this.Total = $succeeded + $failed
        $this.Succeeded = $succeeded
        $this.Failed = $failed
        $this.Skipped = $skipped
    }

}
