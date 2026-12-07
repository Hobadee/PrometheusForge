# Composing Workflows: Inserts and Overlays

Prometheus Forge has two distinct ways to build a workflow out of smaller pieces of YAML. The terminology isn't fully
locked down yet, so treat the names as descriptive rather than final.

| | Insert | Overlay |
| --- | --- | --- |
| What it does | Adds new items as children of the current step | Replaces an existing step or section, found by slug |
| Removes anything? | No | Yes, whatever had that slug |
| How to request it | The `ImportConfig` plugin, or `Api.Configuration.Insert()` | `-Overlay` on the command line, the `OverlayConfig` plugin, or `Api.Configuration.RequestOverlay()` |

Both load files through a source plugin, normally `yamlSource` (see [SOURCE_PLUGINS.md](SOURCE_PLUGINS.md)).
Relative paths are resolved against PowerShell's current directory, not against the YAML file that names them, so
run `Invoke-Forge` from a predictable location (the samples assume the repository root).

## Insert

An **insert** loads a separate YAML document and adds it as a new child at the current location in the tree,
alongside whatever is already there. Nothing existing is removed or replaced.

Inserts are useful for splitting a large workflow into smaller, reusable files and collecting them back together into
a single master configuration. For example, you might keep "create user", "enroll device" and "install software" as
their own files and compose them from a top-level `onboard.yaml`.

Inserts are handled by the `ImportConfig` task plugin, which loads a document through a source plugin and queues it
for insertion with `Api.Configuration.Insert()`:

```yaml
- type: step
  name: Enroll Device
  slug: enroll-device
  plugin: ImportConfig
  parameters:
    uri: "./sections/enroll-device.yaml"
    sourcePluginName: yamlSource
```

- The imported file's `variables:` are set first, so its own steps can use them.
- If the imported document's `root` is a single section or step, it is inserted as-is. If it is a list of items,
  each item is inserted on its own, in order.
- The inserted items become children of the `ImportConfig` step's node and run straight after it.
- Every imported step and section keeps its own slug, and those slugs have to be unique across the whole run, so give
  each imported file's sections their own slugs rather than reusing generic ones like `root`.
- Because the import is an ordinary step, it can be conditional (`when:`, tags) and its `uri` can be templated, for
  example `uri: "{{ clientSectionPath }}"`.

See `Samples/Sample.Import.root.yaml` for a runnable example.

## Overlay

An **overlay** replaces a step or section already in the tree, targeted by slug, with a different step or section.
Unlike an insert, it removes what's currently there instead of adding alongside it.

This is useful when a client or department needs a substantially different version of a step or section than the
base configuration provides, for example a client with its own custom user-onboarding step, without duplicating and
maintaining the rest of the workflow.

### Requesting an overlay

**From the command line**, with `-Overlay` on `Invoke-Forge`. An overlay file's top-level `root` has the same shape
as the main file's `root`, and queues one overlay per entry, each targeting its own `slug`. The same file can also
set `variables` and tag filters. An overlay file's `root` never runs as its own tree.

```powershell
Invoke-Forge -FilePath .\Samples\Sample.Onboard.yaml -Overlay .\Samples\Sample.Onboard.Overlay.yaml
```

Several overlay files are applied in the order given. When two files target the same slug, the later one wins.

**From within a workflow**, with the `OverlayConfig` task plugin. It loads a document through a source plugin,
applies any top-level `variables` the same way `ImportConfig` does, and queues each `root` entry as an overlay
instead of inserting it:

```yaml
- type: step
  name: Apply Client Overlay
  slug: apply-client-overlay
  plugin: OverlayConfig
  parameters:
    uri: "./overlays/clientA.yaml"
    sourcePluginName: yamlSource
```

This is useful when the set of overlays to apply should live in the workflow YAML itself, for example a conditional
step that only overlays certain slugs when a tag or variable matches, rather than requiring an `-Overlay` argument.

**From a plugin's own code**, with `$this.Api.Configuration.RequestOverlay(slug, config)`. See
[PLUGIN_DEVELOPMENT.md](PLUGIN_DEVELOPMENT.md#the-forgeapi).

### How an overlay is applied

However it was requested, the overlay is queued and applied the next time a node with that slug is reached during the
run. It can target any node in the whole tree, not only nodes below the step that requested it. A step cannot
overlay itself, because its own node has already started running by the time it requests the overlay.

The overlay keeps the node's position in the tree and replaces everything else about it with what the overlay config
says:

- **Step onto a step:** only the step itself is swapped. Its tags are the overlay's own, not the original step's, so
  restate any tags you want to keep. (An option to keep the original tags is tracked in
  [#29](https://github.com/Hobadee/PrometheusForge/issues/29).)
- **Step onto a section:** the section and all of its children are discarded, and the node becomes a single step.
- **Section onto anything:** the whole subtree is discarded and replaced by the overlay's section and its `items`.
  The overlay may reuse slugs from the subtree it replaces, since the old subtree is unregistered before the overlay
  is built.

The overlay is applied before the node's tags and `when:` are checked, so the overlay's own tags and `when:` decide
whether it runs.

### Overlays that never apply

If no node with the targeted slug is reached during the run (a typo in the slug, or a target inside a skipped
section), the overlay is never applied. This is not an error: a department overlay for application "Foo" should be
quietly ignored on a run that never touches "Foo". The run ends with a warning listing each overlay that was never
applied.

This kind of overlay is the "Robust Overlays" work described in `TODO.md`.

## Example overlay file

From `Samples/Sample.Onboard.Overlay.yaml`, trimmed:

```yaml
version: 1.0

variables:
  fullName: "John Doe"
  tagsInclude:
    - create-user
    - enroll-mdm

root:
  # Replace the 'purchase-zoom-license' step with a whole section
  - type: section
    name: Purchase Zoom license
    slug: purchase-zoom-license
    items:
      - type: step
        name: Purchase Zoom license
        slug: purchase-zoom-license-step
        plugin: TextOutput
        parameters:
          message: Purchasing Zoom license (Enterprise tier) for {{ fullName }}...

  # Replace the 'mobile-device-management' section with a single step
  - type: step
    slug: mobile-device-management
    tags:
      - enroll-mdm
    plugin: TextOutput
    parameters:
      message: Enrolling {{ fullName }}'s device in MDM...
```
