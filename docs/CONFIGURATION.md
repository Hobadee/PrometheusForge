# Configuration Reference

This page describes the shape of a Prometheus Forge YAML file: the top-level keys, the keys a step or section can
carry, and the result every step and section records. Related pages:

- [TEMPLATING.md](TEMPLATING.md): `{{ variable }}` substitution and when it happens
- [CONDITIONALS.md](CONDITIONALS.md): `when:` expressions
- [OVERLAYS.md](OVERLAYS.md): composing workflows from several files (inserts and overlays)
- [TASK_PLUGINS.md](TASK_PLUGINS.md) and [SOURCE_PLUGINS.md](SOURCE_PLUGINS.md): the built-in plugins and their
  parameters

## A minimal file

```yaml
name: Hello
version: 1.0
description: The smallest useful workflow

variables:
  logTerminalLevel: Info
  fullName: Ada Lovelace

root:
  - type: section
    name: root
    slug: root
    items:
      - type: step
        name: Say hello
        slug: say-hello
        plugin: TextOutput
        parameters:
          message: Hello, {{ fullName }}
```

Run it with `Invoke-Forge -FilePath .\hello.yaml`.

## Top-level keys

| Key | Required | Description |
| --- | --- | --- |
| `version` | Yes | Config format version. Must parse as a version and be `1.0` or later. A bare `1` is read as `1.0`. |
| `root` | See below | The workflow tree. Required in the file passed to `Invoke-Forge -FilePath`. |
| `variables` | See below | A map of variables to set before the run starts. |
| `name`, `description`, `metadata` | No | Free-form information about the file. Not used by the engine. |

Every file must contain `variables`, `root`, or both. A file with neither is rejected when it loads. This applies to
the main file, overlay files, and files pulled in by `ImportConfig` or `OverlayConfig`.

In the main file, `root` is conventionally written as a one-item list holding a single top-level section, as in every
file under `Samples/`. In an overlay file, `root` may be a single step or section or a list of them; see
[OVERLAYS.md](OVERLAYS.md).

## Steps and sections

Every node in the tree is either a **step** (`type: step`, runs a task plugin) or a **section**
(`type: section`, groups child `items`). Every node must declare its `type`. A missing or unknown `type` is an
error, so a typo such as `type: stpe` is never quietly treated as a section.

### Keys for both steps and sections

| Key | Required | Description |
| --- | --- | --- |
| `type` | Yes | `step` or `section`. |
| `slug` | Yes | A unique identifier made of letters, digits, `-` and `_` (`^[a-zA-Z0-9_-]+$`). |
| `name` | No | A readable name, used in log messages. Falls back to the slug in some messages. |
| `tags` | No | A list of tags, matched against the run's include and exclude tags (see [Tags](#tags)). |
| `when` | No | A PowerShell expression, as a string, deciding at run time whether the node runs. See [CONDITIONALS.md](CONDITIONALS.md). |
| `result` | No | A variable name. The node's result object is stored in it once the node has run or been skipped. |
| `description` | No | Free-form text. Not used by the engine. |

### Keys for steps only

| Key | Required | Default | Description |
| --- | --- | --- | --- |
| `plugin` | Yes | | The task plugin to run, by the name it registers (for example `TextOutput`). May itself be templated. |
| `parameters` | Usually | | A map passed to the plugin. A step with no parameters is allowed but logged at `Debug`, since it is unusual. |
| `retry.retries` | No | `3` | The most attempts to make, counting the first. Must be an integer. |
| `retry.delay` | No | `1` | Seconds to wait between failed attempts. Must be an integer. |
| `onError` | No | `fail` | What to do when the last attempt fails. `fail` records the failure and carries on. `abort` stops the whole run with an error. |
| `defer_binding` | No | `false` | When `true`, the plugin is created and its parameters are templated when the step is reached, not when the file loads. See [TEMPLATING.md](TEMPLATING.md#when-templating-happens). Deferred binding is planned to become the default, deprecating this key in favor of a new option that forces eager binding. |

The retry handling is still marked unverified in the code, so treat the exact retry semantics as subject to change.

### Keys for sections only

| Key | Required | Description |
| --- | --- | --- |
| `items` | No | The section's children: a list of steps and sections, run in order. |

### Slug rules

Steps and sections are registered the same way, so:

- **Every slug must be unique across the whole run.** This covers steps and sections alike, including anything pulled
  in by an import. A duplicate in the main file fails the run when the file loads, before any step executes. A
  duplicate brought in by an import fails when that import runs.
- Give each imported file's sections their own slugs rather than reusing generic ones like `root`.
- An overlay may reuse slugs from the subtree it replaces, because that subtree is unregistered before the overlay is
  built.

## Tags

Each run has a set of include tags and a set of exclude tags, set through the special `tagsInclude` and `tagsExclude`
variables:

```yaml
variables:
  tagsInclude:
    - Purchase
    - Laptop
  tagsExclude:
    - Finance
```

Before a step or section runs, its own `tags` are compared with those sets:

| The node's tags match | Result |
| --- | --- |
| Neither set | Runs |
| The include set only | Runs |
| The exclude set only | Skipped |
| Both sets | Decided by the `tagsPrecedence` variable: `exclude` skips, anything else (or unset) runs |

A node matches a set when it has at least one tag in that set. A node with no tags runs unless something above it
was skipped. Skipping a section skips everything under it.

`tagsInclude` and `tagsExclude` **add to** the tags already set; a later file or `-Variables` cannot remove a tag an
earlier one added. Tags are compared case-sensitively.

Tags are checked before `when:`. A node skipped by its tags never evaluates its `when:`.

## Execution order

- The tree runs serially, depth first, in the order the items appear.
- A section does no work of its own. It runs its children, then records their combined result.
- When a step runs a plugin that queues inserts (such as `ImportConfig`), the inserted items are added as children of
  that step's node and run straight after it.
- With the default `onError: fail`, a failed step is recorded and the run carries on. Use `onError: abort` on steps
  whose failure should stop everything.

## Results

Every step and section has one result object. It is what `{{ step.<slug> }}` reads, what a `result:` variable holds,
and what `Get-ForgeStepResults` returns:

| Field | Steps | Sections | Notes |
| --- | --- | --- | --- |
| `status` | yes | yes | `Pending`, `Succeeded`, `Failed` or `Skipped` |
| `success` | yes | yes | `True`/`False` once run; empty while pending or when skipped |
| `skipReason` | yes | yes | Why it was skipped; empty unless skipped |
| `object` | yes | | The plugin's return value, from the final attempt |
| `error` | yes | | The error, if the final attempt failed |
| `attempts` | yes | | Every attempt to run the plugin, in order. Each has `number`, `success`, `object`, `error`, `startTime`, `endTime` and `executionTime` |
| `total`, `succeeded`, `failed`, `skipped` | | yes | Counts of direct children (`total` excludes skipped ones) |

A section's `success` is true when none of its direct children failed.

A step or section skipped by its tags or `when:` is marked `Skipped` with the reason `Didn't Meet Conditionals`. So is
everything inside a skipped section, with the reason `parent skipped`. Skipped items count as processed, and their
`result:` variable is still set.

## Special variables

These variables change how the engine behaves. Set them in `variables:`, an overlay, or `-Variables`.

| Variable | Effect |
| --- | --- |
| `logTerminalLevel` | The least severe log level shown on the terminal. Defaults to `Warning`. See [LOGGING.md](LOGGING.md). |
| `tagsInclude`, `tagsExclude` | Add tags to the run's include and exclude sets. See [Tags](#tags). |
| `tagsPrecedence` | `include` or `exclude`: which wins when a node matches both sets. Anything else means `include`. |
| `templateHashtableFormat` | Set to `json` to render hashtables as compact JSON in templates. See [TEMPLATING.md](TEMPLATING.md). |

Plugins may read their own variables too. For example, the Asana plugins read their connection settings from
variables; see [TASK_PLUGINS.md](TASK_PLUGINS.md#authentication-and-connection-settings).
