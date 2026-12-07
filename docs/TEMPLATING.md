# Variables and Templating

Prometheus Forge keeps one set of variables for the run. Variables come from the YAML files and the command line,
and steps can add or change them as the run goes. Any templated string can read them with `{{ name }}`.

## Where variables come from, and which wins

Variables are applied in this order. A later source overwrites an earlier one when both set the same name:

1. `-Verbose` / `-Debug` on `Invoke-Forge`, which set `logTerminalLevel` (see [LOGGING.md](LOGGING.md))
2. The main file's `variables:`
3. Each `-Overlay` file's `variables:`, in the order given on the command line
4. `-Variables @{ ... }` on the command line
5. Anything set during the run, by whichever step runs last:
   - a step's `result:` (see [CONFIGURATION.md](CONFIGURATION.md#results))
   - the `RegisterVariable` plugin
   - the `variables:` of a file loaded by `ImportConfig` or `OverlayConfig`
   - a plugin calling `$this.Api.Variables.Set()`

So command-line variables beat overlays, which beat the main file, but a step can still overwrite any of them during
the run. Because the main file's `variables:` are applied after `-Verbose`/`-Debug`, a `logTerminalLevel` set in the
main file wins over those switches. Pass `-Variables @{ logTerminalLevel = 'Debug' }` to override it from the
command line.

The exceptions are `tagsInclude` and `tagsExclude`, which add to the existing tags instead of replacing them (see
[CONFIGURATION.md](CONFIGURATION.md#tags)).

A common layout for a real run:

```powershell
Invoke-Forge -FilePath onboard.yaml -Variables @{ logTerminalLevel = 'debug' } -Overlay .env.yaml, clientA.yaml, newUserDetails.yaml
```

- `onboard.yaml` holds the bulk of the workflow and pulls in sub-configurations.
- `.env.yaml` holds API keys and other secrets. Keep it out of source control with `.gitignore`.
- `clientA.yaml` holds the variables (and any overlays) for one client or department.
- `newUserDetails.yaml` holds the details for this particular run.

## Template syntax

`{{ name }}` is replaced with the variable's value. Whitespace inside the braces is optional, so `{{name}}` works
too.

- **Names** start with a letter, `_` or `-`, and may contain letters, digits, `_`, `-` and `.`.
- **Dots walk into values.** `{{ user.address.city }}` reads the `user` variable, then its `address` key or
  property, then `city`. Keys of hashtables and properties of objects both work.
- **`step.<slug>` reads a step's result** instead of a variable, for example `{{ step.create-user.object.id }}` or
  `{{ step.purchase-hardware.success }}`. A step that has not run yet (and was not skipped) reads as empty. See
  [CONFIGURATION.md](CONFIGURATION.md#results) for the fields.
- **Missing values render as an empty string.** An unknown variable, a missing key, or a `$null` all become `""`.
  No error is raised.
- **Booleans render as `True` or `False`**, and numbers in the usual way.
- **Hashtables render as their type name** (`System.Collections.Hashtable`) unless the `templateHashtableFormat`
  variable is set to `json`, in which case they render as compact JSON.
- **Templating is plain text substitution.** The result is always a string.

## What gets templated

- A step's `plugin:` name.
- A step's `parameters:`: every top-level string value, and every element of a top-level list. Maps inside a
  top-level list have their own string values expanded too.
- `when:` expressions (see [CONDITIONALS.md](CONDITIONALS.md)).

What does **not** get templated:

- Values nested more than one level deep in `parameters` (a map inside a map).
- The values in a `variables:` block. They are stored as written, and templating is not recursive, so a variable
  whose value is `"{{ other }}"` renders literally as `{{ other }}`. Recursive expansion is on the roadmap.
- Keys such as `name`, `slug`, `tags` and `result`.

## When templating happens

This is the part most likely to surprise you.

The whole tree in the main file is built when the file loads, before any step runs. By default, each step's plugin is
created and its **parameters are templated at that moment**, using only the variables that exist at load time.
Anything set during the run, such as an earlier step's result or a variable from `RegisterVariable`, is not there
yet and renders as empty.

To template a step's parameters when the step is reached instead, set `defer_binding: true` on it:

```yaml
- type: step
  name: Generate random password
  slug: generate-random-password
  plugin: PasswordGenerator
  result: password
  parameters:
    length: 16

- type: step
  name: Show password
  slug: show-password
  plugin: TextOutput
  defer_binding: true    # without this, the message is templated before the password exists
  parameters:
    message: Password is {{ password.object.generatedPassword }}
```

> **Planned change:** deferred binding is planned to become the default, which will deprecate `defer_binding`. A new
> option will take its place to force a step to bind eagerly, when the file loads, as it does today. Until then, set
> `defer_binding: true` wherever a step needs values from earlier in the run. (Tracked in
> [#2](https://github.com/Hobadee/PrometheusForge/issues/2).)

Other things that are already templated when they are reached:

- `when:` expressions are always evaluated when the node is reached, with no extra setting.
- Steps and sections inserted by `ImportConfig` are built when the import runs, so their parameters see every
  variable set up to that point, including the imported file's own `variables:`.
- Overlays are built when they are applied, which is when the targeted node is reached.

A plugin can also re-template values itself while it runs with `$this.Api.Template.ExpandString()` and
`$this.Api.Template.ExpandTopLevelValues()`. See [PLUGIN_DEVELOPMENT.md](PLUGIN_DEVELOPMENT.md#the-forgeapi).
