class StepsTree : System.Collections.IEnumerable{
    
    <#
    .SYNOPSIS
    Represents the tree structure of a run: which steps and sections exist, and in what order.

    .DESCRIPTION
    Each StepsTree node holds only structure - its slug and its child nodes. Everything else about
    the node (name, config, tags, conditionals, result) lives on the [StepBase] registered under
    the same slug in the [Steps] registry: a [StepItem] for a step, a [StepSection] for a section.
    Use GetItem() to reach it.

    When a node is processed, it runs its registered item's Process() and then all child nodes in
    a depth-first manner. It implements IEnumerable, allowing for easy iteration over its
    children.

    There are no separate tree classes for leaf nodes and internal nodes. There is nothing
    preventing a step node from having children, but it is not recommended, and will be
    disallowed by convention and possibly by validation in the future.
    #>


    [string] $slug = $null
    [System.Collections.Generic.List[StepsTree]] $children = $null

    # For IEnumerable implementation, track the current index for iteration
    [int] $currentIndex = 0


    StepsTree([object]$config) {
        <#
        .SYNOPSIS
        Constructor for the StepsTree class

        .DESCRIPTION
        Builds this node's [StepItem]/[StepSection] via [StepFactory] (which validates the slug),
        registers it in [Steps] (which enforces slug uniqueness across the whole run), then
        builds child nodes from config.items.

        .PARAMETER config
        The node configuration
        #>

        $item = [StepFactory]::Create($config)
        [Steps]::GetInstance().Add($item)
        $this.slug = $item.slug

        # Initialize children list before handling imports or regular items
        $this.children = [System.Collections.Generic.List[StepsTree]]::new()

        if ($null -ne $config.items -and $config.items -is [System.Collections.IEnumerable]) {
            foreach ($stepConfig in $config.items) {
                $this.Add([StepsTree]::new($stepConfig))
            }
        }

    }


    [StepBase] GetItem() {
        <#
        .SYNOPSIS
        Returns the [StepItem]/[StepSection] registered for this node's slug.

        .NOTES
        Every node registers an item when it is built, so a missing item means the registry was
        reset or changed underneath the tree; that is treated as an error.
        #>
        $item = [Steps]::GetInstance().Get($this.slug)
        if ($null -eq $item) {
            throw [System.InvalidOperationException]::new("No step or section is registered for slug '$($this.slug)'.")
        }
        return $item
    }


    [void] Add([StepsTree] $child) {
        <#
        .SYNOPSIS
        Adds a child node to the tree.

        .DESCRIPTION
        Appends a StepsTree-derived object to the internal children collection.
        Null values are rejected to maintain collection integrity.

        .PARAMETER child
        Child node to add. Must not be null.

        .NOTES
        Insertion order determines execution and enumeration order.
        #>
        if ($null -eq $child) {
            throw [System.ArgumentNullException]::new("child", "Child cannot be null")
        }

        $this.children.Add($child)
    }


    [void] Remove() {
        <#
        .SYNOPSIS
        Recursively unregisters this subtree's steps and sections from the Steps registry.

        .DESCRIPTION
        Removes every descendant's registered item first (depth-first), then this node's own.
        Used by ApplyPendingOverlay() to discard a node's existing content before grafting in an
        overlay, so the overlay's own construction has clean slugs to register against and no
        orphaned entries are left behind in the registry once this subtree is no longer part of
        the tree.

        .NOTES
        Does not touch $this.children itself - the caller is responsible for
        detaching/replacing this node afterward.
        #>
        foreach ($child in $this.children) {
            $child.Remove()
        }

        [Steps]::GetInstance().RemoveIfExists($this.slug)

    }


    [void] ApplyPendingOverlay() {
        <#
        .SYNOPSIS
        Applies a queued overlay targeting this node's own slug, if one is pending.

        .DESCRIPTION
        Checked at the start of every Process() call so an overlay requested by any
        previously-processed step in the run takes effect the next time a node with a matching
        slug is visited - not only for children of the requesting step.

        Building the replacement happens here, rather than eagerly when the overlay was
        requested: a structural overlay commonly reuses slugs still held by the subtree it's
        replacing (e.g. "keep this child, just change its parameters"), so the old subtree is
        unregistered via Remove() FIRST, and only then is the overlay config actually
        constructed - giving it clean slugs to register against.

        - type 'step' onto a step: leaf-only replacement. Only the registered [StepItem] is
          swapped (including its tags); this node's position and children are untouched.
        - type 'step' onto a section: the section and its whole subtree are discarded (via
          Remove()) and this node becomes a leaf running the new step.
        - type 'section' onto anything: this node's subtree is discarded (via Remove()) and
          replaced by the overlay's section and children.
        #>
        $pendingOverlays = [PendingOverlays]::GetInstance()
        if (-not $pendingOverlays.HasOverlay($this.slug)) {
            return
        }

        $config = $pendingOverlays.Drain($this.slug)
        $steps = [Steps]::GetInstance()

        if ($config.type -eq 'step') {
            if (-not $steps.Exists($this.slug)) {
                throw [System.ArgumentException]::new("No step or section with slug '$($this.slug)' exists to overlay.")
            }

            # Overlay a step onto a step: just replace the registered [StepItem] and leave this node's children intact.
            if ($steps.Get($this.slug) -is [StepItem]) {
                [Log]::Debug("Replacing API-requested step '$($this.slug)'.", "[StepsTree]::ApplyPendingOverlay()")
                $steps.Update([StepFactory]::Create($config))
                return
            }

            # Overlay a step onto a section: discard the section and its children, and replace it with the new step.
            [Log]::Debug("Replacing section '$($this.slug)' and its children with an API-requested step.", "[StepsTree]::ApplyPendingOverlay()")
            $this.Remove()
            $steps.Add([StepFactory]::Create($config))
            $this.children = [System.Collections.Generic.List[StepsTree]]::new()
            $this.currentIndex = 0
        }
        elseif ($config.type -eq 'section') {
            [Log]::Debug("Replacing subtree '$($this.slug)' with an API-requested overlay.", "[StepsTree]::ApplyPendingOverlay()")
            $this.Remove()
            $overlay = [StepsTree]::new($config)

            # The overlay's item is already registered under this slug by its constructor; only
            # the structure needs copying. If we add class properties later, copy them here too.
            $this.children = $overlay.children

            # Index *SHOULD* still be 0, but in case it isn't, reset the current index to start processing the new children from the beginning.
            $this.currentIndex = 0
        }
        else {
            throw [System.ArgumentException]::new("Unsupported overlay type '$($config.type)'.")
        }

    }


    hidden [void] AddPendingInserts([StepBase] $item) {
        <#
        .SYNOPSIS
        Adds any configs the item's plugin queued via Api.Configuration.Insert() as children.

        .DESCRIPTION
        Insert() may have been called multiple times (per Execute() or across retries); each
        queued config becomes its own child, added in the same order Insert() was called.
        Each config needs its own slug; [StepFactory] rejects one without.
        #>
        if (-not ($item -is [StepItem]) -or $null -eq $item.plugin.Api) {
            return
        }

        foreach ($insertedConfig in $item.plugin.Api.Configuration.GetPendingInserts()) {
            [Log]::Debug("Inserting API-requested child config '$($insertedConfig.name)' under '$($this.slug)'", "[StepsTree]::AddPendingInserts()")
            $this.Add([StepsTree]::new($insertedConfig))
        }
        $item.plugin.Api.Configuration.ClearPendingInserts()
    }


    [object] Process(){
        <#
        .SYNOPSIS
        Processes the current step and its child steps recursively.

        .OUTPUTS
        System.Object
        - $true  if this node and everything below it that ran succeeded
        - $false if anything failed
        - $null  if this node was skipped by its conditionals, so the caller can count it as
                 skipped rather than as a success or failure
        #>

        # Apply any overlay queued for this node's own slug before doing anything else, so the
        # overlay's tags are honored by checkConditionals() below, and its plugin is what
        # actually runs.
        $this.ApplyPendingOverlay()

        $item = $this.GetItem()

        # Check if we even need to run this step, given our conditionals
        if (-not $item.checkConditionals()) {
            [Log]::Debug("$($item.name) conditionals not met. Skipping execution.", "[StepsTree]::Process()")

            # Mark this node and its whole subtree as skipped instead of running it, so every
            # item below it counts as processed too.
            $this.Skip("Didn't Meet Conditionals")
            return $null
        }

        $stepTotal = 0
        $stepSuccess = 0
        $stepFailure = 0
        $stepSkipped = 0


        # First run *THIS* node's item

        # Note: DO NOT wrap this in a try/catch as [StepItem]::Process() SHOULD
        # throw an unhandled exception if set to "abort" on error.
        $res = $item.Process()

        switch ($res) {
            $true {
                $stepSuccess++
                $stepTotal++
            }
            $false {
                $stepFailure++
                $stepTotal++
            }
            $null {
                # Sections return $null: they are not counted as a step themselves.
            }
        }

        # Drain any configs the plugin queued via Api.Configuration.Insert() during its own step,
        # so they run as additional children of this node in the same pass.
        $this.AddPendingInserts($item)


        # Now run all child nodes

        foreach ($child in $this.children) {
            $res = $child.Process()

            switch ($res) {
                $true {
                    $stepSuccess++
                    $stepTotal++
                }
                $false {
                    $stepFailure++
                    $stepTotal++
                }
                $null {
                    # The child was skipped by its conditionals
                    # NOTE: I think this will only count 1 level deep; nested skipped sections/steps
                    # won't be counted here.  I don't care right now - we'll save that problem
                    # for the metrics overhaul.
                    $stepSkipped++
                }
            }
        }

        if ($item -is [StepSection]) {
            $item.Complete($stepSuccess, $stepFailure, $stepSkipped)
        }

        [Log]::Trace("'$($item.name)' - Processed $stepTotal steps: $stepSuccess succeeded, $stepFailure failed, $stepSkipped skipped.", "[StepsTree]::Process()")

        if ($stepFailure -gt 0) {
            return $false
        }
        return $true
    }


    [void] Skip() {
        <#
        .SYNOPSIS
        Marks this node and its whole subtree as skipped because a section above it was skipped.
        #>
        $this.GetItem().Skip()

        foreach ($child in $this.children) {
            $child.Skip()
        }
    }


    [void] Skip([string] $reason) {
        <#
        .SYNOPSIS
        Marks this node and its whole subtree as skipped, without running any of it.

        .DESCRIPTION
        Called by Process() in place of the normal run when this node fails its conditionals.
        This node's item is skipped with the given reason; every node below it is skipped with
        the default reason ("parent skipped").

        Nothing below this node is otherwise visited: pending overlays aimed at it are not
        applied (they are reported by the end-of-run warning in Invoke-Forge), and no `when:` is
        evaluated.

        .PARAMETER reason
        Why this node was skipped.
        #>
        $this.GetItem().Skip($reason)

        foreach ($child in $this.children) {
            $child.Skip()
        }
    }


    <#############################
    # IEnumerable implementation #
    #############################>

    [System.Collections.IEnumerator] GetEnumerator() {
        return $this.children.GetEnumerator()
    }


    [void] SetCurrentIndex([int] $index) {
        if ($index -lt 0 -or $index -ge $this.children.Count) {
            throw [System.ArgumentOutOfRangeException]::new("index", "Index must be between 0 and $($this.children.Count - 1)")
        }
        $this.currentIndex = $index
    }


    [StepsTree] GetCurrentItem() {
        if ($this.children.Count -eq 0) {
            throw [System.InvalidOperationException]::new("No items are available")
        }

        return $this.children[$this.currentIndex]
    }


    [int] Count() {
        return $this.children.Count
    }

    <#############################
    #                            #
    #############################>


}
