class StepItemResult : StepResult {
    <#
    .SYNOPSIS
    The outcome of a [StepItem]: every attempt to run its task plugin.

    .DESCRIPTION
    [StepItem] adds each attempt (the first run and any retries) with AddAttempt() as it goes, then
    calls RecordTask() once, after the last attempt, to complete the result.  The final attempt
    decides Succeeded/Failed.

    Shared status and skip handling come from [StepResult].

    .NOTES
    Object and Error mirror the final attempt, so {{ step.<slug>.object... }} and
    {{ step.<slug>.error }} read the outcome without indexing into Attempts.  Templates can only
    read properties, not call methods, which is why these are copied rather than looked up.
    #>

    # Every attempt to run the step's plugin, in order
    [System.Collections.Generic.List[StepAttempt]] $Attempts = $null

    # The final attempt's plugin output and error
    [object] $Object = $null
    [object] $Error = $null


    StepItemResult() : base() {
        $this.Attempts = [System.Collections.Generic.List[StepAttempt]]::new()
    }


    [void] AddAttempt([StepAttempt] $attempt) {
        <#
        .SYNOPSIS
        Adds a finished attempt to run the step's plugin, and numbers it.

        .PARAMETER attempt
        The attempt, as filled in by the plugin's RunTask().
        #>
        if ($null -eq $attempt) {
            throw [System.ArgumentNullException]::new('attempt', 'attempt cannot be null')
        }

        $attempt.Number = $this.Attempts.Count + 1
        $this.Attempts.Add($attempt)
    }


    [int] AttemptCount() {
        <#
        .SYNOPSIS
        Returns how many attempts have been made to run the step's plugin.
        #>
        return $this.Attempts.Count
    }


    [int] GetTotalExecutionTime() {
        <#
        .SYNOPSIS
        Returns the total time spent executing the step's plugin, in seconds.

        .DESCRIPTION
        Sums the ExecutionTime of every attempt.  If no attempts have been made, returns 0.
        #>
        $total = 0
        foreach ($attempt in $this.Attempts) {
            $total += $attempt.ExecutionTime
        }
        return $total
    }


    [StepAttempt] GetLastAttempt() {
        <#
        .SYNOPSIS
        Returns the most recent attempt, or $null if there have been none.
        #>
        if ($this.Attempts.Count -eq 0) {
            return $null
        }
        return $this.Attempts[$this.Attempts.Count - 1]
    }


    [void] RecordTask() {
        <#
        .SYNOPSIS
        Completes the result from its attempts.

        .DESCRIPTION
        The final attempt decides the outcome: Succeeded if it succeeded, otherwise Failed.  A step
        with no attempts at all is Failed.  The final attempt's Object and Error are copied up so
        templates can read them directly.
        #>
        $last = $this.GetLastAttempt()

        $this.SetOutcome($null -ne $last -and $true -eq $last.Success)

        if ($null -ne $last) {
            $this.Object = $last.Object
            $this.Error = $last.Error
        }
    }

}
