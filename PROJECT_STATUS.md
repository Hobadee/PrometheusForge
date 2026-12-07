# Project Status

Last updated: 2026-12-05

# What we last did
Docs reorganized (uncommitted): user/dev docs split out of `README.md` into `docs/` (configuration, templating, conditionals, overlays, logging, plugin development, architecture) plus a root `CONTRIBUTING.md`; README is now an overview with links.
#22 merged into `develop` (`StepBase` -> `StepItem` / `StepSection`, `StepsTree` holds structure only). Follow-ups: #29 (keep-vs-replace tags on step overlays).
#28 - skipped nodes marked processed (branch `feature/28-Skipped-Nodes-Marked`): every `StepBase` has a `StepResult` (shared status via `StepStatus` enum, plus skip): `StepItemResult` holds one `StepAttempt` per run of its plugin, `StepSectionResult` holds child counts; `RunTask()` now fills in a blank `StepAttempt` instead of returning a hashtable. `Skip()` on `StepBase`/`StepsTree` marks a skipped node and its whole subtree; sections count skipped children separately. Awaiting review.
Plugin registry cmdlets (branch `feature/ResetPlugins`): `Get-`/`Register-`/`Unregister-ForgeTaskPlugin(s)` and `...SourcePlugin(s)` added with a format view. Core task plugins and all built-in source plugins are protected (need `-Force` to unregister). Awaiting review.
#20 - `when:` conditionals (branch `feature/20-Step-Conditionals`): `develop` merged in; `when:` now lives on `StepBase`, so it works on sections too (a false section `when:` skips its subtree). Awaiting review.


# Next Steps
These are items that we should work on next.
GitHub issues contain further information on a particular item (https://github.com/Hobadee/PrometheusForge/issues)

1. Advanced templating coverage beyond the current MVP
2. #20 - Review and merge `when:` conditionals into `develop`
3. #2 - Lazy-Load everything by default
4. #21 - Better tag handling


# Open Questions
Found while writing the coverage tests; still need a decision unless marked RESOLVED.
- `AsanaApiClient.InvokeApi` - when Asana returns a non-JSON error body, the inner `catch` shadows `$_`, so `$_.ErrorDetails.Message` is `$null` and the raw response text is dropped; the error falls back to the generic exception message. Looks unintended.
- `AsanaTaskPluginBase.ValidateRichText([string]$html)` - `$null` is coerced to `''` before the method runs, so its `$null -eq $html` early return can never fire (a `$null` fails with "must be wrapped in <body>"). Callers currently guard against `$null` themselves. (AGENTS.md coercion quirk; not auto-corrected.)
- `SourceFactory.Create` - `$resolvedConfig = if (...) { $loadedConfig.root } else { ... }` unrolls a one-element `root:` list into that single element, so a one-item list is not wrapped in the "Imported section"; the item's own name/slug are used instead. (No longer matters for `ImportConfig`, which no longer wraps anything.)
- `SourceFactory` is not referenced by any production code any more; `ImportConfig` replaced it. Marked with a TODO for removal (#22).
- RESOLVED: `taskPluginRegistry.GetPlugin()` now builds plugins from the `Type` stored in `PluginRegistry` instead of resolving the plugin name as a module class name, so plugins registered with `Register-ForgeTaskPlugin` from outside the module can run.
- RESOLVED: an overlay whose target slug is never visited by the tree during a run silently never applies, surfaced only via the end-of-run warning (see Recent Changes) - not a fail-fast case. Decided intentional: e.g. a company/department overlay for setting up application "Foo" should just be skipped, with no error, if a given user's run doesn't touch "Foo" at all. The end-of-run warning is sufficient; no throw needed.
- RESOLVED (#22): a `type: step` overlay can now replace a section directly; the section's children are removed.

# Testing Notes
- Test files run in a different order than alphabetical paths (files in a folder before its subfolders), and static state is shared across files. Tests that need a plugin should register it in `BeforeAll` (`RegisterPlugin` is idempotent) rather than assume it exists; tests that replace a registry singleton must restore it in `AfterAll`.
- Every `[StepsTree]` node (sections included) registers its slug in `[Steps]`, so tests that build trees need `[Steps]::Reset()` in `BeforeEach` or unique slugs.
- Do not pipe a `[StepsTree]` into `Should` (Pester reads `.Count`, which resolves to the `Count()` method); assert with `($tree -is [StepsTree]) | Should -BeTrue` instead.
- String-to-type conversion of module class names (`[type]'CurrentTime'`) fails in test scope; put real type literals (`[CurrentTime]`) in `-ForEach` data.
- `[LogLevel]99` is rejected by PowerShell; use `[System.Enum]::ToObject([LogLevel], 99)` to build an undefined level.
