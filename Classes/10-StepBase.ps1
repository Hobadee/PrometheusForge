class StepBase {
    <#
    .SYNOPSIS
    Shared base for everything registered in the [Steps] registry.

    .DESCRIPTION
    Holds the state and behaviour that steps and sections have in common: identity (name/slug),
    the raw config, the result (a [StepResult] subclass), tags, conditional checks, and skipping.

    Concrete types:
    - [StepItem]    - runs a task plugin
    - [StepSection] - runs nothing itself; records the combined result of its children

    The tree structure itself (children, ordering, inserts, overlays) lives in [StepsTree], which
    looks up its registered [StepBase] by slug.

    This class is abstract by convention: Process() must be overridden. Construct concrete types
    via [StepFactory]::Create().
    #>

    [string] $name = $null
    [string] $slug = $null
    [object] $config = $null
    [StepResult] $result = $null
    [tags] $tags = $null
    [StepCondition] $condition = $null


    StepBase([object]$config) {
        <#
        .SYNOPSIS
        Validates the shared parts of a step/section config and stores them.

        .PARAMETER config
        The raw step or section configuration.
        #>
        [StepBase]::ValidateSlug($config)

        if ($null -ne $config.name) {
            $this.name = $config.name
        }
        $this.slug = $config.slug
        $this.config = $config

        # $result stays $null here: each subclass sets its own result type in its constructor
        # ([StepItemResult]/[StepSectionResult]).  StepBase is abstract and is never run directly.

        $this.tags = [tags]::new()
        if ($null -ne $config.tags) {
            $this.tags.AddTags($config.tags)
        }

        # Build the `when:` condition now, so a non-string `when:` fails at load time rather than mid-run.
        # The condition itself is evaluated later, at run time, by checkConditionals().  (See [StepCondition])
        # Messages name the step by its name, falling back to the slug when it has none.
        $conditionOwner = if ([string]::IsNullOrEmpty($this.name)) { $this.slug } else { $this.name }
        $this.condition = [StepCondition]::new($config.when, $conditionOwner)
    }


    static [void] ValidateSlug([object]$config) {
        <#
        .SYNOPSIS
        Throws if config does not carry a valid slug.

        .NOTES
        Accepts [object] rather than [string] so a non-string slug (e.g. an int from YAML) is
        rejected rather than silently coerced.
        #>
        if (-not ($null -ne $config -and $config.slug -and $config.slug -is [string] -and $config.slug -match '^[a-zA-Z0-9_-]+$')) {
            [Log]::Debug("Rejected an invalid slug: $($config.slug)", "[StepBase]::ValidateSlug()")
            throw [System.ArgumentException]::new("Every item must contain a slug matching '^[a-zA-Z0-9_-]+`$'")
        }
    }


    [object] Process() {
        <#
        .SYNOPSIS
        Runs this item. Must be overridden.

        .OUTPUTS
        System.Object
        Really a boolean (or $null for items that are not counted as steps), but PowerShell
        binding quirks require it to be declared as System.Object.
        #>
        throw [System.NotImplementedException]::new('Process must be implemented by classes derived from StepBase')
    }


    [bool] IsProcessed() {
        <#
        .SYNOPSIS
        Checks if this item has been processed

        .OUTPUTS
        System.Boolean
        - $true  if the item has run (successfully or not) or was skipped
        - $false if the item is still pending, or has no result object yet
        #>
        return $null -ne $this.result -and $this.result.IsProcessed()
    }


    [StepResult] GetResult() {
        <#
        .SYNOPSIS
        Gets the result of this item

        .OUTPUTS
        [StepResult]
        - The result of the item, or $null if it hasn't been processed
        #>
        if ($this.IsProcessed()) {
            return $this.result
        }

        return $null
    }


    [void] Skip() {
        <#
        .SYNOPSIS
        Marks this item as skipped because a section above it was skipped.
        #>
        $this.Skip('parent skipped')
    }


    [void] Skip([string] $reason) {
        <#
        .SYNOPSIS
        Marks this item as skipped, without running it.

        .DESCRIPTION
        Records a Skipped result, so the item counts as processed, and registers it as a variable
        when config.result is set, just like a result from running.

        [StepsTree]::Skip() calls this for the node that failed its conditionals and, without a
        reason, for every node below it.

        .PARAMETER reason
        Why the item was skipped.  Stored in the result's SkipReason.
        #>
        [Log]::Trace("Skipping '$($this.slug)': $reason", "[StepBase]::Skip()")
        $this.result.RecordSkip($reason)
        $this.PublishResult()
    }


    hidden [void] PublishResult() {
        <#
        .SYNOPSIS
        Registers this item's [StepResult] as a variable when config.result is set.

        .NOTES
        Call this after recording a result.  The variable holds the [StepResult] object itself, so it
        reads the same as {{ step.<slug> }}.
        #>
        if ($this.config.result -and $this.config.result -is [string]) {
            [Variables]::GetInstance().Set($this.config.result, $this.result)
        }
    }


    [bool] checkConditionals() {
        <#
        .SYNOPSIS
        Checks if this item should be executed based on its conditionals.

        .DESCRIPTION
        Compares this item's tags against the run's configured IncludeTags/ExcludeTags:
        - Matches neither: run
        - Matches exclude only: skip
        - Matches include only: run
        - Matches both: fall back to the 'tagsPrecedence' variable ('include' runs, 'exclude' skips,
          unset/anything else defaults to running)

        If the tags allow the item to run, its `when:` condition ([StepCondition]) is then evaluated.
        Both must pass.  The condition is only evaluated when the tags pass, so a tag-skipped item's
        `when:` is never run.  An invalid `when:` throws (fatal) rather than skipping.

        .NOTES
        [StepsTree] calls this before processing a node, so a section that fails its conditionals
        (tags or `when:`) skips its whole subtree.

        .OUTPUTS
        [bool] True if all conditionals are met, false otherwise
        #>
        $variables = [Variables]::GetInstance()
        $includeTags = $variables.IncludeTags
        $excludeTags = $variables.ExcludeTags

        $matchesInclude = $includeTags.Count() -gt 0 -and $this.tags.HasTags($includeTags.GetTags())
        $matchesExclude = $excludeTags.Count() -gt 0 -and $this.tags.HasTags($excludeTags.GetTags())

        [Log]::Trace("$($this.name) matchesInclude=$matchesInclude matchesExclude=$matchesExclude", "[StepBase]::checkConditionals()")

        # Run by default if no conditionals trigger
        $rtn = $true

        if ($matchesExclude) {
            $rtn = $false
        }

        if ($matchesInclude -and $matchesExclude) {
            $precedence = $variables.Get('tagsPrecedence')
            $rtn = $precedence -ne 'exclude'
        }

        # If the tags allow the item to run, check its `when:` condition
        if ($rtn -and $null -ne $this.condition) {
            $rtn = $this.condition.ShouldRun()
        }

        return $rtn
    }

}
