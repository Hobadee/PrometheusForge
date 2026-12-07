class StepSection : StepBase {
    <#
    .SYNOPSIS
    A registered section: a step that runs no plugin and instead groups child items.

    .DESCRIPTION
    Sections are registered in [Steps] just like [StepItem]s, so their slugs are checked for
    uniqueness, their results can be read back (e.g. {{ step.<slug>.success }}), and they share
    tags/conditionals with steps via [StepBase].

    The children themselves are held and run by the owning [StepsTree] node. Once they have run,
    [StepsTree] calls Complete() to record the section's combined result.

    TODO: I'm not a fan of the "Complete()" thing, but it will do for now.
    #>


    StepSection([object]$config) : base($config) {
        <#
        .SYNOPSIS
        Initializes a new instance of the StepSection class
        #>

        # A section records the counts of its direct children
        $this.result = [StepSectionResult]::new()
    }


    [object] Process() {
        <#
        .SYNOPSIS
        Sections do no work of their own.

        .OUTPUTS
        System.Object
        Always $null, so [StepsTree] does not count the section itself as a step. Its result is
        recorded by Complete() once its children have run.
        #>
        return $null
    }


    [void] Complete([int] $succeeded, [int] $failed) {
        <#
        .SYNOPSIS
        Records the combined result of this section's children, none of which were skipped.
        #>
        $this.Complete($succeeded, $failed, 0)
    }


    [void] Complete([int] $succeeded, [int] $failed, [int] $skipped) {
        <#
        .SYNOPSIS
        Records the combined result of this section's children.

        .PARAMETER succeeded
        Number of direct children that succeeded.

        .PARAMETER failed
        Number of direct children that failed.

        .PARAMETER skipped
        Number of direct children that were skipped.  Not counted in the result's total.

        .NOTES
        Deliberately basic for now; richer metrics are a later, post-MVP change.  (See [StepSectionResult])
        #>
        $this.result.RecordSection($succeeded, $failed, $skipped)
        $this.PublishResult()
    }

}
