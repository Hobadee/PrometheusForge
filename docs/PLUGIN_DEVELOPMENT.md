# Writing Plugins

Prometheus Forge has two kinds of plugin:

- **Task plugins** do the work of a step. A step picks one with `plugin:`.
- **Source plugins** load configuration documents, for `ImportConfig`, `OverlayConfig` and `Invoke-Forge` itself.

For the plugins that ship with the module, see [TASK_PLUGINS.md](TASK_PLUGINS.md) and
[SOURCE_PLUGINS.md](SOURCE_PLUGINS.md). Their source code, under `Classes/Plugins/`, is the best set of examples.

## Task plugins

A task plugin is a PowerShell class that extends `TaskPluginInterface` (defined in
`Classes/Plugins/00-taskPluginInterface.ps1`).

### The smallest plugin

```powershell
using module PrometheusForge

class HelloWorld : TaskPluginInterface {
    static [hashtable] PluginInfo() {
        return @{ Name = 'HelloWorld'; Version = '1.0.0' }
    }

    [void] ValidateParameters([object] $params) {}

    [object] Execute() {
        return "Hello, $($this.parameters.who)!"
    }
}

Register-ForgeTaskPlugin -Type ([HelloWorld])
```

A step can then use it:

```yaml
- type: step
  name: Greet
  slug: greet
  plugin: HelloWorld
  parameters:
    who: world
```

`using module PrometheusForge` is needed so the class can see `TaskPluginInterface`. Registrations last until the
module is re-imported; re-importing registers only the built-in plugins again, so register your own again afterwards.

### What to implement

| Member | Required | Purpose |
| --- | --- | --- |
| A constructor with no arguments | Yes | The registry creates a fresh instance for every step. |
| `static [hashtable] PluginInfo()` | Yes | Metadata. `Name` (unique across registered task plugins) and `Version` are required. `Description`, `Author`, `License` (ideally an SPDX identifier such as `MIT`) and `URL` are recommended; `Get-ForgeTaskPlugins` shows them. |
| `[void] ValidateParameters([object] $params)` | Yes | Check the step's parameters and throw a descriptive exception if they are wrong. |
| `[object] Execute()` | Yes | Do the work, reading `$this.parameters`. Return anything useful to later steps. Throw on failure. |
| `static [void] Reset()` | No | Clear static or shared state the plugin owns (caches, connections, credentials). Must be safe to call repeatedly. |

Do not override `RunTask()`. It wraps `Execute()`, records timing, and turns an exception into a failed attempt.

### Lifecycle

1. **Creation.** When a step is bound, the registry creates a new instance of the plugin and injects the
   [ForgeApi](#the-forgeapi). Each step gets its own instance, so state does not leak between steps. A plugin that
   needs shared resources (a connection, a cache) should manage them in static members, not rely on the instance.
2. **Parameters.** The step's `parameters` are templated (see [TEMPLATING.md](TEMPLATING.md)) and passed to
   `SetParameters()`, which calls your `ValidateParameters()` and then stores them in `$this.parameters`. A step with
   no parameters gets an empty hashtable. This happens when the file loads, unless the step sets
   `defer_binding: true`, so validation errors surface early.
3. **Execution.** When the step is reached, `Execute()` runs. Its return value becomes the step result's `object`,
   readable as `{{ step.<slug>.object }}`. An exception marks the attempt as failed, and its error becomes the
   result's `error`.
4. **Retries.** A failed attempt is retried according to the step's `retry:` settings, calling `Execute()` again on
   the same instance (see [CONFIGURATION.md](CONFIGURATION.md#keys-for-steps-only)).

Parameter names are looked up case-insensitively when `parameters` is a hashtable, which is how YAML arrives.

### Logging from a plugin

Use the static `[Log]` methods: `[Log]::Info('message')`, `[Log]::Warning(...)`, `[Log]::Debug(...)` and so on, one
for each level in [LOGGING.md](LOGGING.md). Each also takes an optional second argument naming the source of the
entry. Don't use `Write-Host` or `Write-Output` for progress messages: log entries are recorded with the run and can
be searched afterwards.

## The ForgeApi

Every task plugin gets `$this.Api`, a `[ForgeApi]` with three areas. Using it is optional.

### `$this.Api.Variables`

| Method | Purpose |
| --- | --- |
| `Get(key)` | Read a variable. Returns `$null` if it doesn't exist. |
| `Set(key, value)` | Set a variable, overwriting any existing value. |
| `HasKey(key)` | Check whether a variable exists. |
| `SetMany(map)` | Set several at once. `tagsInclude` / `tagsExclude` add to the run's tags instead of overwriting them. |

### `$this.Api.Template`

| Method | Purpose |
| --- | --- |
| `ExpandString(text)` | Expand `{{ }}` tokens in one string, using the variables as they are now. |
| `ExpandTopLevelValues(object)` | Expand the top-level string values of a hashtable, list or object. |

Parameters are already templated before your plugin sees them, but only with the variables that existed at that
moment. Re-expanding at `Execute()` time picks up anything set since.

### `$this.Api.Configuration`

| Method | Purpose |
| --- | --- |
| `Insert(config)` | Queue a step or section config to be added as a child of the current step's node. Call it as often as needed; items are added in the order queued and run straight after the current step. Each needs its own unique slug. |
| `RequestOverlay(slug, config)` | Queue a step or section config to replace the node with that slug, anywhere in the tree, when it is next reached. The config's own `slug` must equal `slug`. |

A config is a hashtable in the same shape as the YAML, for example:

```powershell
$this.Api.Configuration.Insert(@{
    type       = 'step'
    name       = 'Follow-up'
    slug       = 'follow-up'
    plugin     = 'TextOutput'
    parameters = @{ message = 'Inserted by a plugin' }
})
```

See [OVERLAYS.md](OVERLAYS.md) for what inserts and overlays do once they are applied.

## Source plugins

A source plugin is a class that extends `sourcePluginInterface` (defined in
`Classes/Plugins/00-sourcePluginInterface.ps1`). The base class handles the load-and-validate workflow, so you
implement only the parts that depend on where the document comes from.

| Member | Required | Purpose |
| --- | --- | --- |
| A constructor taking one `[string]` URI, calling `: base($URI)` | Yes | The base constructor stores the URI and calls `ValidateURI()`. |
| `static [hashtable] PluginInfo()` | Yes | As for task plugins. `Name` is what `SourcePluginName` refers to. |
| `[bool] ValidateURI()` | Yes | Check `$this.URI`. Return `$true`, or throw a descriptive exception. You may replace `$this.URI` with a resolved form. |
| `[void] doLoad()` | Yes | Read and parse the document, then hand it over with `$this.setConfig($parsed)`. |
| `static [void] Reset()` | No | As for task plugins. |

After `doLoad()`, the base class checks the document against the rules every source must meet (a dictionary, with a
`version` of 1.0 or later, and a `variables` or `root` section). `Load()` only loads once; later calls return the
same object.

```powershell
using module PrometheusForge

class JsonSource : sourcePluginInterface {
    JsonSource([string] $URI) : base($URI) {}

    static [hashtable] PluginInfo() {
        return @{ Name = 'jsonSource'; Version = '1.0.0' }
    }

    [bool] ValidateURI() {
        return Test-Path -LiteralPath $this.URI.OriginalString -PathType Leaf
    }

    [void] doLoad() {
        $json = Get-Content -LiteralPath $this.URI.OriginalString -Raw
        $this.setConfig((ConvertFrom-Json $json -AsHashtable))
    }
}

Register-ForgeSourcePlugin -Type ([JsonSource])
```

## Managing registered plugins

| Command | Purpose |
| --- | --- |
| `Get-ForgeTaskPlugins`, `Get-ForgeSourcePlugins` | List registered plugins. `-Name` accepts wildcards. |
| `Register-ForgeTaskPlugin`, `Register-ForgeSourcePlugin` | Register a class. Registering one that is already registered does nothing. |
| `Unregister-ForgeTaskPlugin`, `Unregister-ForgeSourcePlugin` | Remove a plugin. The core task plugins and the built-in source plugins are protected and need `-Force`; they come back when the module is re-imported. |

## Adding a built-in plugin to the module

To ship a plugin with the module itself rather than registering it from a script:

1. Put the class under `Classes/Plugins/Task/<Category>/` (or `Classes/Plugins/Source/`). Use a numbered prefix if
   it depends on another class in the folder, as `00-AsanaTaskPluginBase.ps1` does.
2. Register it at the bottom of the file, after the class:
   `[taskPluginRegistry]::GetInstance().RegisterPlugin([MyPlugin])`. Core plugins pass `$true` as a second argument
   to mark themselves protected.
3. Document its parameters in [TASK_PLUGINS.md](TASK_PLUGINS.md) or [SOURCE_PLUGINS.md](SOURCE_PLUGINS.md).
4. Add tests under `Tests/Private/Classes/Plugins/...`, mirroring its location. See
   [CONTRIBUTING.md](../CONTRIBUTING.md).
