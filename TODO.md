# TODO
This document serves as a list of things that we need or want to be completed at some point.
This has largely moved to GitHub issues, but some less well-defined items will live here for now.
Additionally, this will still serve as a scratchpad on the local machine during heavier development.


## Template late-binding
I can't think of any situation where templates would benefit from early binding.
We should convert calls to templatization to late-binding, as that will solve
the near universal binding errors when templates are early-bound.

This may have the follow-on effect of requiring all items to be late-binding
and not allowing any instances of early-binding.  Investigate.

(We do still want early-binding ideally as it allows for sytax checks
before processing begins)


## Step conditionals (`when:`) - GitHub #20
IMPLEMENTED for steps on branch `feature/20-Step-Conditionals`.  User-facing docs are in `README.md`
("Conditional steps (`when:`)") and `Samples/Sample.Conditionals.yaml`.

### MUST DO BEFORE MERGING INTO `develop`: sections (#22)
Resolve #22 (sections registered in `[Steps]`) and make `when:` work on sections, so a section's `when:` skips its
whole subtree.  Until then, a non-empty `when:` on a section is deliberately rejected at load time.  Code written to
fail on a section `when:`, to revert or rework once #22 lands:
- `Classes/12-StepTree.ps1`, constructor: the `else` branch after `if($config.type -eq "step")` throws
  `[System.NotSupportedException]` for a non-empty `when:` on any non-step node.  Remove it.
- `Classes/12-StepTree.ps1`, `checkConditionals()`: only looks up a `[Step]` in `[Steps]` for the node's slug, so
  sections never get a condition evaluated.  Should just work once sections have a `[Step]`; also drop the
  "Sections have no [Step]..." line in its `.NOTES`.
- `Classes/12-StepTree.ps1`, `ApplyPendingOverlay()`: the section (subtree) path copies `name`/`tags`/`children`
  from the overlay.  Make sure the section's condition is replaced too, wherever it ends up living.
- `Tests/Private/Classes/StepTree.tests.ps1`, `StepTree construction`: `'rejects a when condition on a section'`
  asserts the throw; replace it with tests that a section `when:` skips/runs its subtree.  `'allows an empty when on
  a section'` and `'rejects a non-string when on a section'` should still hold.
- `Tests/Public/Invoke-Forge.Tests.ps1`, `Invoke-Forge options` / `when conditions`: `'fails at load time when a
  section has a when'` asserts the throw; replace with an end-to-end section skip test.
- `README.md`, "Conditional steps (`when:`)": remove the "steps only for now" note.

### How it works
- `[StepCondition]` (`Classes/04-StepCondition.ps1`) holds the raw `when:` string; each `[Step]` gets one
  (`$step.condition`) at construction, so a non-string `when:` fails at load time.
- `StepTree.checkConditionals()` checks tags first, then `$step.condition.ShouldRun()`.  Both must pass.  A tag-skipped
  step's `when:` is never evaluated.  Evaluated at `Process()` time, after `ApplyPendingOverlay()`, so it's late-bound
  and a step overlay's `when:` is honored.
- `ShouldRun()` expands with `[TemplateEngine]::ExpandString()` and evaluates with `[scriptblock]::Create()`.  YAML is
  trusted, so there's no injection hardening.

### Decisions (resolved 2026-12-03)
1. **Strict result:** the expression must output exactly one `[bool]`; anything else throws.
2. **Errors are fatal:** parse errors, runtime errors (including `Write-Error`), and non-`[bool]` results throw
   `[System.InvalidOperationException]` and stop the run.
3. **Skips log at `Debug`** with the step name and rendered string.  No `skipped` status is recorded yet (#5 / #22).
   A skipped step counts as success for its parent.
4. **Empty values:** empty/whitespace before expansion (or no key) runs; non-empty before but empty after expansion
   skips.
5. **Non-string `when:` throws** `[System.ArgumentException]` at load time.
6. **Truthiness of a bare string: still deferred.**  The strict rule means `when: '"{{ tagName }}"'` throws; today
   that idiom needs `'"{{ tagName }}" -ne ""'`.

### Follow-ups (not part of the first cut)
- Tag-aware templating from the #20 comments: let `{{ tagName }}` resolve to the tag name when it isn't a variable,
  and/or expose the run's include/exclude tags so `'"{{ tagName }}" -in {{ includeTags }}'`-style checks work.
  Rendering arrays into a PowerShell expression needs its own design (current templater stringifies values), so keep
  it separate.  Overlaps with #21 (Rethink include tags).
- Booleans render as `True`/`False`, which forces the `${{ flag }}` workaround, and `${{ flag }}` with `flag` unset
  renders as a bare `$`, which throws (fatal) rather than skipping.  Bites when checking the result of a step that was
  itself skipped.  Docs currently steer users to `'"{{ flag }}" -eq "True"'`.  Worth revisiting with templater work.

## Advanced Templating system
The project has a working MVP for variable substitution, but the remaining work is the broader runtime surface area that still needs deliberate design and coverage.

Remaining scope:
- ~~`when` expression templating/evaluation~~ (done for steps - see "Step conditionals (`when:`)" above)
- recursive expansion in nested parameter objects and arrays
- templating for tags, plugin selection, retry settings, and file-loading scenarios
- advanced template functions such as conditionals and loops

Notes:
- Current coverage is focused on direct variable resolution from `Variables`, including nested keys such as `{{ a.b.c }}`.
- The next phase should be driven by concrete runtime use cases rather than broad feature expansion without a clear contract.


## Step addon overlays
The basic YAML-import flow is working, but the remaining design questions are about insertion semantics and long-term behavior rather than the parser itself.

Polymorphic overlay replacement (Step->Step, Section->Section, Step->Section) is DONE.
Section->Step needs a workaround, not a direct path - see `README.md` ("Insert vs. Overlay") for
what's supported and why. Open decision: whether to relax the `type: step` guard so it can replace
a section directly instead of needing that workaround (see `PROJECT_STATUS.md` Open Questions) - low priority.

Remaining work:
- define how imported steps/sections are inserted into the current `StepTree` location
- decide how future non-YAML sources should behave in the same pipeline
- make a deliberate decision about relative import resolution before adding it, rather than inferring a hidden rule from current execution location
- implement optional lazy-loading so filename variables set via function return can resolve

Current state:
- YAML imports are supported through `SourceFactory`, source plugins, and `StepTree` construction.
- Plugin-requested child insertion is supported through `ForgeConfigurationApi.Insert()` and currently adds children beneath the executing tree node.
- The remaining issue is defining a broader insertion contract for future overlay and non-YAML scenarios.


## Issues with AI builds
AI appears to have issues building/loading the module. The remaining work is to investigate the failure mode, reproduce it reliably, and correct the build or module-loading path so automation can run consistently.

This is still a known gap and should be treated as a reliability issue rather than a completed task.

I asked it to fix itself, and it did a few changes to copilot-instructions, but
there may still be issues.  Low priority unless we see this happening more.


## Issues with AI `git`
AI can't find `git` in it's environment.  Figure out what's going on and fix.


## Template Variables
Passing a `Variables` object directly to the template engine feels wrong
somehow.  Leaving it for now so we can get to MVP, but this likely needs to be
refactored and some better, more stable, means of communication between the two
needs to be devised.  Read up on my GOF patterns and see what can be put in
place here.

This is a VERY LOW priority.


## Fix Conditional Tags
IncludeTags should run IF AND ONLY IF the tag is included - skip run if tag is NOT included!
If both include and exclude, still take priority variable


## Section data as Steps
As noted elsewhere, conditionals and tags should move into [Step] objects and be tracked via [Steps].  The logical following is that
each [StepTree] object should also contain a matching entry in [Steps].  We can then easily update conditionals/tags on inserts/overlays.

Additionally we can store return information in the StepTree's [Step] object.  Not sure how we would best access this later, but we could!
