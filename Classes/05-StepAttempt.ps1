class StepAttempt {
    <#
    .SYNOPSIS
    The outcome of one attempt to run a step's task plugin.

    .DESCRIPTION
    [StepItem] creates a blank [StepAttempt] for every attempt (the first run and each retry) and
    passes it to the plugin's RunTask(), which fills it in:

    - Start()   - when the attempt begins
    - Succeed() - with the plugin's return value, when Execute() completes
    - Fail()    - with the error, when Execute() throws

    The attempt is then added to the step's [StepItemResult], which keeps every attempt in order.

    .NOTES
    Number is set by [StepItemResult]::AddAttempt(): 1 for the first attempt, 2 for the first retry,
    and so on.  It is 0 until the attempt has been added.
    #>

    [int] $Number = 0

    # $true/$false once the attempt has finished; $null until then
    [object] $Success = $null

    # The plugin's return value (when it succeeded) and the error (when it failed)
    # Today an attempt is all-or-nothing, but a partial success is plausible.
    # For example, an Asana plugin creates the task, but the follow-up call fails,
    # and you still want the task's GID. Two fields leaves room for that possibility.
    [object] $Object = $null
    [object] $Error = $null

    [object] $StartTime = $null
    [object] $EndTime = $null

    # Duration in seconds, once the attempt has finished
    [object] $ExecutionTime = $null


    StepAttempt() {
    }


    [void] Start() {
        <#
        .SYNOPSIS
        Records the time the attempt began.
        #>
        $this.StartTime = [datetime]::Now
    }


    [void] Succeed([object] $object) {
        <#
        .SYNOPSIS
        Records that the attempt succeeded.

        .PARAMETER object
        The plugin's return value.
        #>
        $this.Success = $true
        $this.Object = $object
        $this.Error = $null
        $this.Finish()
    }


    [void] Fail([object] $err) {
        <#
        .SYNOPSIS
        Records that the attempt failed.

        .PARAMETER err
        The error (usually the [ErrorRecord] caught from the plugin).
        #>
        $this.Success = $false
        $this.Object = $null
        $this.Error = $err
        $this.Finish()
    }


    [bool] IsFinished() {
        <#
        .SYNOPSIS
        Checks whether Succeed() or Fail() has been called.
        #>
        return $null -ne $this.Success
    }


    hidden [void] Finish() {
        <#
        .SYNOPSIS
        Records the end time and duration.  An attempt that was never started (e.g. one that failed
        before RunTask() could start it) is treated as starting and ending now.
        #>
        $this.EndTime = [datetime]::Now
        if ($null -eq $this.StartTime) {
            $this.StartTime = $this.EndTime
        }
        $this.ExecutionTime = ($this.EndTime - $this.StartTime).TotalSeconds
    }

}
