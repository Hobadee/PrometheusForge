# TODO
This document serves as a list of things that we need or want to be completed at some point.  Eventually this will move to GitHub issues or similar
but during heavy dev it's helpful to have a scratchpad on the local machine.

## Lazy Loading
Switch everything to lazy loading.  Possibly split validation into 2 parts - light validation that is done at load-time, and deep validation done at runtime.

Perhaps some way of validating before variables are expanded, since that's the
main reason we can't validate at load right now?

## Variable Checking
Variable names MUST adhere to the same REGEX as slugs, otherwise we won't be able to resolve results.  Add appropriate checks and minimize code duplication.

(Create a static "slug" class that does the check?)


## Asana Task Plugin OAuth
Later Asana plugin functions *MAY* need OAuth.  Investigate and implement if needed


## StepTree Metrics
StepTree should store it's metrics, (pass/fail minimum - maybe timing and other?) then pass itself as an object back upstream so we can generate a report at the end.


## Logging Class
### Current state (MVP, terminal only)
- `LogLevel` enum uses syslog severities (`Emergency`=0 … `Debug`=7) plus `Trace`=8. `[Log]::Verbose()` is an alias that logs at `Info`.
- `Log` is a run-scoped singleton (reset via `Reset-ForgeState`) with static helpers per level (`[Log]::Info($msg[, $source])`, etc.) and `[Log]::Write($msg, $level[, $trace[, $source]])`. Every call captures the call stack as the entry's trace.
- Each call creates a `LogEntry` (via `LogEntryFactory`) holding message, level, source, sequence, timestamp and a hidden trace. Entries are stored in a `LogEntries` collection, which supports filtering (`WhereLevel`, `WhereLevelAtLeast`, `WhereSource`, `Since`/`Until`, sequence ranges, `Search`, `Filter`).
- Terminal output: `[Log]::Output()` writes entries at or above the `logTerminalLevel` variable (default `Warning`) as colored `[timestamp] [LEVEL] [source] message` lines. `logTerminalLevel` can be set in YAML, via `-Variables`, or with `Invoke-Forge -Verbose` (Info), `-Debug` (Debug) or both (Trace).
- `TextOutput` writes through the logger at its `level` parameter (default `Info`). Steps log a Warning for each retried attempt, Error on failure, Emergency on abort and Trace on success, with the step slug as source.
- Reading logs after a run: `Invoke-Forge -OutputLogs` returns them, `Get-ForgeLogs [-Print]` returns or prints the last run's entries, and `Search-ForgeLogs` filters piped entries. `Formats/LogEntry.format.ps1xml` provides the table view.

### Remaining work
- Move output out of `Log` (it currently does too much): terminal output should become an output handler/sink, and file and other sinks should be added. Possibly implement sinks as plugins, each with an `Output()` per entry and a `Flush()` at the end of the run.
- Configuring sinks: the terminal level is set through the `logTerminalLevel` variable, so run-wide settings can live in variables rather than in step config (avoiding repeated config or steps that run before the logger is configured). Decide whether sink settings such as a log file path should work the same way.


## Forge API permission settings
Plugins should declare which `ForgeApi` categories they actually use (e.g. via a new `Apis`/`RequiredApis` key in `PluginInfo()`). Calls to an API category a plugin did not declare should fail (e.g. `ForgeApi` only populates/exposes declared sub-APIs, or each sub-API checks a declared-capabilities set before executing). Not implemented yet — `ForgeApi`/`ForgeVariableApi`/`ForgeConfigurationApi` currently grant full access to every injected plugin.


## Step replacement overlays
DONE - see `README.md` ("Insert vs. Overlay") for usage. Implemented via the `PendingOverlays`
singleton + `StepTree.ApplyPendingOverlay()`, not the tree/action-registry split originally
sketched here; section replacement (originally scoped out) ended up in scope too.


## Step names
To ensure name uniqueness, we could auto-build names based on
hirearchy, so YAML authors don't need to worry about the entire project but
rather just their section.

This isn't a terrible idea, but would make result resolution extremely difficult
We would likely need to go back to the old model of explicitely registering results
which I want to avoid because a significant number of results need to be registered;
better to auto-register everything and you can grab whenever

This adds significant work for the YAML author to ensure no duplicates, but deal
with it for now.

Decision: Do not implement!


## Template late-binding
I can't think of any situation where templates would benefit from early binding.
We should convert calls to templatization to late-binding, as that will solve
the near universal binding errors when templates are early-bound.

This may have the follow-on effect of requiring all items to be late-binding
and not allowing any instances of early-binding.  Investigate.

(We do still want early-binding ideally as it allows for sytax checks
before processing begins)


## Advanced Templating system
The project has a working MVP for variable substitution, but the remaining work is the broader runtime surface area that still needs deliberate design and coverage.

Remaining scope:
- `when` expression templating/evaluation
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


## Template Variables
Passing a `Variables` object directly to the template engine feels wrong
somehow.  Leaving it for now so we can get to MVP, but this likely needs to be
refactored and some better, more stable, means of communication between the two
needs to be devised.  Read up on my GOF patterns and see what can be put in
place here.

This is a VERY LOW priority.


## Place Finding
Stretch goal - steps should be able to find where they are in the hirearchy,
drilling down and getting a list of all parents.  This can help for nesting
into their parent objects when doing something, for example, a child grabbing
it's parents return ID and using that to nest itself when it creates itself in
some external system.

This is a VERY LOW priority.


## User Plugin Registration
Add a way of registering non-compiled plugins for end-users, so it's a TRUE plugin system.

NOTE: Will need to test this!  I hope/suspect this will work, but it may not!


## Fix Conditional Tags
IncludeTags should run IF AND ONLY IF the tag is included - skip run if tag is NOT included!
If both include and exclude, still take priority variable


## Section data as Steps
As noted elsewhere, conditionals and tags should move into [Step] objects and be tracked via [Steps].  The logical following is that
each [StepTree] object should also contain a matching entry in [Steps].  We can then easily update conditionals/tags on inserts/overlays.

Additionally we can store return information in the StepTree's [Step] object.  Not sure how we would best access this later, but we could!


## Functions to get step return data
Just like we will be able to pull the logs singleton after a run, we should be able to pull the [Steps] singleton after a run to get result data.

Not sure the best interface for this.


## Rethink include tags
Current `tagsInclude`/`tagsExclude` behavior only excludes based on tags; it doesn't
restrict a run to *only* tagged steps.

Potentially: if any include tags are set, ONLY run a step if it includes that tag.

This could skip a TON of things on accident (or on purpose) though - needs careful
thought about the blast radius before changing default behavior.

I keep thinking this incorrect in my head... Doing this effectively would require
each item to have a include/exclude tag list, instead of a master include/exclude
list, then you would simply add/remove tags during the run (potentially just as
boolean variables) and each item would check against include/exclude.  Except this
wouldn't work like we want it to either.

Really we need dual-sided tags.  Both the run itself, and each item, should have
include/exclude tags, as well as an independant set of tags that dictates the
actions of the other.  This will require significant thought to properly design,
as well as a rather large refactor in both code and YAML design.


## Start-at-slug option
Add an option to skip ahead until a specific slug is reached, e.g. `start-at-slug: step5`,
so a run can resume partway through the tree instead of always starting from the top.

This could have fallout with variables, as necessary return values may not be set.
Likely leave this up to the user to resolve with CLI variables.


# Cleanup Items

## Test Coverage
Human-verify all test coverage.  It was AI generated; hopefully we aren't validating failures, but we don't know until a human verifies all the tests.

## Consistent throws/errors
Ensure everything errors out or throws consistently.  For example, we shouldn't
null return on invalid input in one place, but throw in another

## Appropriate error handling
Ensure everywhere that can throw, is either caught properly and handled
elsewhere, or SHOULD fall through to a fatal user-facing error.


# Known-Issues

## Retries
Bug in Abort/Retry/Fail code.  Abort doesn't actually abort the entire run.  (It should)
