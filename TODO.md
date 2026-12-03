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
DESIGN AGREED - ready to implement.  This supersedes the open-ended operator list in #20: rather than
building our own expression language, `when:` is a PowerShell expression, so every PowerShell operator is available.  Adds a per-node `when:` key that decides at run time whether a
step or section runs.

### Agreed design
- Any node (step **or** section) may carry a `when:` string.
- The string is rendered with the existing templater (`[TemplateEngine]::ExpandString($when, [Variables]::GetInstance())`),
  so users write the same `{{ var }}` syntax they already use everywhere else.  No new template syntax.
- The rendered string is evaluated as PowerShell:
  ```powershell
  $sb = [scriptblock]::Create($rendered)
  $result = [bool](& $sb)
  ```
- Security is explicitly out of scope: the YAML is trusted (plugins can already run arbitrary code), so
  NO injection hardening, `CheckRestrictedLanguage`, or sandboxing.  Users can foot-gun themselves; that's accepted.
- No `when:` key = run (current behavior unchanged).

Example:
```yaml
- name: Buy phone
  slug: buy-phone
  when: '"{{ department }}" -eq "Sales" -and {{ headcount }} -gt 0'
  plugin: ...
```

### Where it hooks in
- Evaluate in `StepTree.checkConditionals()`, alongside tags (both must pass - logical AND; check tags first, it's cheap).
  Doing it in `StepTree` rather than `Step` means a `when:` on a section skips the whole subtree, same as tags today.
- `StepTree.Process()` already calls `ApplyPendingOverlay()` before `checkConditionals()`, so an overlay's `when:`
  is honored, and evaluation is naturally late-bound: results of earlier steps are visible.  (See "Template late-binding" above and #2.)
- `StepTree` currently only keeps `name`/`slug`/`tags`/`children` from its config.  It needs to store the raw `when`
  string too, and `ApplyPendingOverlay()` must carry it over for whole-subtree overlays.  For `type: step` (leaf-only)
  overlays, decide whether the new config's `when:` replaces the node's (probably yes - it's the step's config).
- Evaluate once per `Process()` call, NOT once per retry attempt.
- Remove the "NOT MVP - Check conditionals" line from `Step.Process()`'s doc comment once this lands.

### Gotchas to document for users
- **YAML quoting:** a plain YAML value that starts with `{` is parsed as a flow mapping, so
  `when: {{ var }} -eq "val"` is invalid YAML.  The whole value must be quoted; single quotes on the outside are
  easiest because PowerShell string literals inside can then use double quotes.  A block scalar (`when: >-`) also works.
- **PowerShell quoting:** the templater does plain text substitution, so string values must be quoted inside the
  expression: `'"{{ var }}" -eq "val"'`.  Numbers can go bare: `'{{ count }} -gt 5'`.  A value that contains a `"`
  will break the expression (accepted - same foot-gun rules apply).
- **Booleans:** `FormatResolvedValue` renders `$true` as `True`, which PowerShell reads as a command name and
  throws on.  Use `'${{ flag }}'` (renders `$True`) or `'"{{ flag }}" -eq "True"'`.
- **Unresolved variables** render as `""` (current templater behavior).  `"{{ missing }}" -eq ""` is true;
  a bare `{{ missing }} -gt 5` renders as ` -gt 5` and fails to parse.

### Open points to decide at implementation
1. **Result coercion.** `[bool](& $sb)` has sharp edges: the string `"False"` is truthy, an empty pipeline is
   `$false`, and multiple outputs become an array (truthy if >1 element).  Options: (a) accept plain `[bool]` cast
   as agreed; (b) be strict - require exactly one `[bool]` output and throw otherwise.  Leaning (a) for MVP plus a
   `[Log]::Warning` when the output wasn't a single `[bool]`.
2. **Errors.** If `[scriptblock]::Create()` (parse error) or the invocation throws, what happens?  Options:
   (a) treat as a fatal config error and abort the run; (b) route through the node's `onError`/retry policy like a
   failed step (sections don't have one today); (c) log a warning and treat as `$false` (skip).  Leaning (a) - a broken
   `when:` is a YAML bug, and silently skipping hides it.  Remember the known Abort bug (#18).
3. **Skip reporting.** Today a tag skip logs at `Debug` and returns `$true` with no record anywhere.  For `when:`, log
   at `Info` with the node name, raw `when`, rendered string, and result, so users can see why something didn't run.
   Recording a `skipped` status on the node ties into #5 (StepTree Metrics) and #22 / "Section data as Steps" below - decide if that
   lands now or later.  Skipped nodes should count as success (not failure) for parent tallies, matching tag skips.
4. **Empty values.** `when: ''` / `when: ~` -> treat as absent (run).  A `when:` that *renders* to empty/whitespace
   is probably a mistake (e.g. `'{{ flag }}'` with flag unset) - run, skip, or throw?  Leaning throw, per point 2.
5. **Non-string `when:`.** YAML `when: true` arrives as a `[bool]`, not a string.  Either accept bools as a literal
   shortcut or require a string.  Leaning accept.

6. **Truthiness of a bare string.** The #20 comment idea `when: "{{ tagName }}"` doesn't work as written: the
   rendered text `tagName` is *executed* as a command, not treated as a string.  It needs the inner quotes:
   `when: '"{{ tagName }}"'` (non-empty string is truthy, empty is falsy).  This also means option (b) in point 1
   (strict `[bool]` only) would break that idiom - another reason to lean (a).

### Follow-ups (not part of the first cut)
- Tag-aware templating from the #20 comments: let `{{ tagName }}` resolve to the tag name when it isn't a variable,
  and/or expose the run's include/exclude tags so `'"{{ tagName }}" -in {{ includeTags }}'`-style checks work.
  Rendering arrays into a PowerShell expression needs its own design (current templater stringifies values), so keep
  it separate.  Overlaps with #21 (Rethink include tags).

### Tests to add
- `Tests/Private/Classes/StepTree.Tests.ps1`: absent `when` runs; true/false expressions; templated string, number,
  and bool values; section `when: false` skips all children; `when` AND tags interplay; overlay replaces `when`;
  `when` referencing a previous step's result (late binding); parse error / runtime throw behavior per point 2.
- A sample in `Samples/` and a README section once behavior is settled.

## Advanced Templating system
The project has a working MVP for variable substitution, but the remaining work is the broader runtime surface area that still needs deliberate design and coverage.

Remaining scope:
- `when` expression templating/evaluation (design agreed - see "Step conditionals (`when:`)" above)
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
