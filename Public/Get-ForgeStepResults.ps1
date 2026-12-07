function Get-ForgeStepResults {
    <#
    .SYNOPSIS
    Gets the full result of a step from the most recent Invoke-Forge run.

    .DESCRIPTION
    Returns the [StepResult] object recorded for the step or section with the given slug: its status
    (Succeeded, Failed or Skipped), success flag, and, for a step, every attempt to run its plugin
    (Attempts, each a [StepAttempt] with its own output, error and timing) plus the final attempt's output
    (object) and error, or, for a section, the counts of its direct children.

    An error is raised if no step with that slug exists.  If the step exists but has not run (and was not
    skipped), nothing is returned.

    The results are kept until the next Invoke-Forge run starts, which discards them.

    .PARAMETER Slug
    The slug of the step to get the result for.

    .OUTPUTS
    StepResult
    The step's complete result.  Nothing is returned if the step is still pending.

    .EXAMPLE
    $result = Get-ForgeStepResults -Slug 'create-user'
    $result.success

    Captures the full result of the step with the slug 'create-user'.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string] $Slug
    )

    process {
        $steps = [Steps]::GetInstance()

        if (-not $steps.Exists($Slug)) {
            $PSCmdlet.ThrowTerminatingError(
                [System.Management.Automation.ErrorRecord]::new(
                    [System.ArgumentException]::new("No step with the slug '$Slug' exists."),
                    'StepNotFound',
                    [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                    $Slug
                )
            )
        }

        # Wrap in a local so a hashtable result is emitted as one object, not unrolled.
        $result = $steps.GetResult($Slug)
        if ($null -ne $result) {
            , $result
        }
    }
}
