class StepCondition {
    <#
    .SYNOPSIS
    Decides at run time whether a step should run, based on its `when:` expression.

    .DESCRIPTION
    Holds the raw (un-expanded) `when:` string for a single step.  When asked, it expands the string with the
    standard [TemplateEngine], evaluates the result as a PowerShell expression, and reports whether the step
    should run.

    Rules:
    - The raw `when:` value MUST be a string or $null.  Anything else throws at construction time.
    - Empty (null/whitespace) BEFORE expansion: the field is treated as unfilled and the step runs.
    - Not empty before expansion, but empty AFTER expansion: the step is skipped.
      (e.g. `when: '{{ flag }}'` with `flag` unset)
    - Otherwise the expanded string is evaluated as PowerShell.  It MUST output exactly one [bool]; any other
      output (none, several, or a non-[bool]) throws.
    - A parse error or a runtime error while evaluating throws.  These are fatal: a broken `when:` is a YAML bug,
      and silently skipping would hide it.

    .NOTES
    The YAML is trusted (plugins can already run arbitrary code), so no attempt is made to restrict what the
    expression can do.
    #>

    # Raw, un-expanded `when:` expression.  Empty string when no condition was given.
    [string] $Expression = ''

    # Name of the step that owns this condition.  Only used in log and error messages.
    # I HATE THIS, but I don't see a better way to do it right now.  Ideally we have a way to access the step name
    # from any object that is part of the step, without having to pass it down through every constructor.  But for now, this works.
    [string] $Owner = ''


    StepCondition([object] $when) {
        <#
        .SYNOPSIS
        Creates a condition from a raw `when:` value.

        .PARAMETER when
        The raw `when:` value from the step config.  Must be a [string] or $null.
        #>
        $this.Init($when, '')
    }


    StepCondition([object] $when, [string] $owner) {
        <#
        .SYNOPSIS
        Creates a condition from a raw `when:` value, recording the owning step's name for messages.

        .PARAMETER when
        The raw `when:` value from the step config.  Must be a [string] or $null.

        .PARAMETER owner
        The owning step's name (or slug), used in log and error messages.
        #>
        $this.Init($when, $owner)
    }


    hidden [void] Init([object] $when, [string] $owner) {
        # Takes [object] on purpose: a [string] parameter would coerce `when: true` to "True" and hide the type
        # error we want to report.  (See the coercion quirk in AGENTS.md.)

        # I'm not a fan of the overloaded constructors, but I don't see a better way to do this right now.
        # Ideally we have a way to access the step name from any object that is part of the step, without having
        # to pass it down through every constructor.  But for now, this works.

        $this.Owner = $owner

        if ($null -eq $when) {
            return
        }

        if ($when -isnot [string]) {
            throw [System.ArgumentException]::new(
                "$($this.Describe()) 'when' must be a string, but got [$($when.GetType().FullName)].  " +
                "Quote the whole value in YAML, e.g. when: '`"{{ var }}`" -eq `"value`"'.",
                'when'
            )
        }

        $this.Expression = $when
    }


    [bool] IsEmpty() {
        <#
        .SYNOPSIS
        True when no condition was given (null, empty, or whitespace before expansion).
        #>
        return [string]::IsNullOrWhiteSpace($this.Expression)
    }


    [string] Render([Variables] $variables) {
        <#
        .SYNOPSIS
        Expands the raw expression with the standard template engine.
        #>
        return [TemplateEngine]::ExpandString($this.Expression, $variables)
    }


    [bool] ShouldRun() {
        <#
        .SYNOPSIS
        Decides whether the owning step should run, using the run's [Variables] singleton.
        #>
        return $this.ShouldRun([Variables]::GetInstance())
    }


    [bool] ShouldRun([Variables] $variables) {
        <#
        .SYNOPSIS
        Decides whether the owning step should run.

        .PARAMETER variables
        The variables used to expand the expression.

        .OUTPUTS
        [bool] True if the step should run, false if it should be skipped.

        .NOTES
        Throws [System.InvalidOperationException] if the expression fails to parse, throws while evaluating, or
        does not output exactly one [bool].
        #>
        if ($this.IsEmpty()) {
            return $true
        }

        $rendered = $this.Render($variables)

        if ([string]::IsNullOrWhiteSpace($rendered)) {
            [Log]::Debug("$($this.Describe()) skipped: 'when' rendered to an empty string.", "[StepCondition]::ShouldRun()")
            return $false
        }

        $result = $this.Evaluate($rendered)

        if (-not $result) {
            [Log]::Debug("$($this.Describe()) skipped: 'when' rendered as: $rendered", "[StepCondition]::ShouldRun()")
        }

        return $result
    }


    [bool] Evaluate([string] $rendered) {
        <#
        .SYNOPSIS
        Evaluates an already-expanded expression as PowerShell.

        .PARAMETER rendered
        The expanded expression.

        .OUTPUTS
        [bool] The single [bool] the expression output.
        #>
        try {
            $sb = [scriptblock]::Create($rendered)
        }
        catch {
            throw [System.InvalidOperationException]::new(
                "$($this.Describe()) 'when' failed to parse: $($_.Exception.Message)  Rendered as: $rendered",
                $_.Exception
            )
        }

        # Make non-terminating errors (e.g. Write-Error) inside the expression terminating, so they are reported
        # as an evaluation error rather than surfacing later as a confusing "no output" error.
        # This is scoped to this method and the expression it invokes.
        $ErrorActionPreference = 'Stop'

        try {
            $output = @(& $sb)
        }
        catch {
            throw [System.InvalidOperationException]::new(
                "$($this.Describe()) 'when' threw while evaluating: $($_.Exception.Message)  Rendered as: $rendered",
                $_.Exception
            )
        }

        if ($output.Count -ne 1 -or $output[0] -isnot [bool]) {
            $got = if ($output.Count -eq 0) {
                'no output'
            }
            elseif ($output.Count -gt 1) {
                "$($output.Count) values"
            }
            elseif ($null -eq $output[0]) {
                '$null'
            }
            else {
                "[$($output[0].GetType().FullName)] '$($output[0])'"
            }

            throw [System.InvalidOperationException]::new(
                "$($this.Describe()) 'when' must output exactly one [bool], but got $got.  Rendered as: $rendered"
            )
        }

        return $output[0]
    }


    hidden [string] Describe() {
        # THIS IS UGLY AND I HATE IT!  AI came up with it - it's an okay solution for now, but it should be replaced with a better design.
        # Ideally we have a way to access the step name from any object that is part of the step, without having to pass it down through every constructor.  But for now, this works.

        # Prefix for messages, so they say which step the condition belongs to when known.
        if ([string]::IsNullOrEmpty($this.Owner)) {
            return 'Step'
        }
        return "Step '$($this.Owner)'"
    }
}
