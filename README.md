<p align="center">
  <img src="Assets/prometheus-forge-logo.svg" alt="Prometheus Forge logo" width="240">
</p>

<h1 align="center">Prometheus Forge</h1>

<p align="center">
  A PowerShell workflow engine for YAML-defined onboarding, offboarding, and operational automation.
</p>

Prometheus Forge lets teams define repeatable workflows as reusable YAML configurations. Base configurations can be
adapted for different clients, departments, or roles using variable overlays, imported sections, templating, and
extensible task plugins.

The original goal was to template Asana projects for onboarding and offboarding users across multiple clients. The
plugin system now allows Prometheus Forge to support a wider range of operational tasks and integrations.

The project is written in PowerShell 7.4+ and is designed to be cross-platform, easy to extend, and straightforward
to maintain.


## Features

- YAML-defined workflows with reusable step and section structure
- Variable overlays for client, department, or run-specific customization
- Imported configuration sections and templated file paths
- Extensible task plugin architecture
- Plugin-requested step insertion and same-name step replacement
- Conditional steps with `when:` expressions
- Serial workflow execution with configurable task behavior

## Requirements

- PowerShell 7.4 or later
- `powershell-yaml` 0.4.12 or later

Install the YAML dependency with:

```powershell
Install-Module -Name powershell-yaml -MinimumVersion 0.4.12 -Scope CurrentUser
```

## Quick Start

```powershell
Install-Module PrometheusForge
Invoke-Forge -FilePath .\Samples\Sample.Onboard.yaml
```

To view all options and examples for the public command:

```powershell
Get-Help Invoke-Forge -Full
```

### A workflow file

A workflow is a tree of **sections** (which group items) and **steps** (which run a plugin):

```yaml
name: Hello
version: 1.0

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

Steps run one at a time, in order. By default a failed step is recorded and the run carries on (`onError: fail`);
set `onError: abort` on a step whose failure should stop the whole run. See
[docs/CONFIGURATION.md](docs/CONFIGURATION.md) for every key.

More examples are in [Samples/](Samples/).

> **Note:** the current samples aren't great, and some may even be broken. Take them with a grain of salt for now;
> better ones are coming. The [docs](#documentation) describe how things actually work.

### Example
This is what a real command might look like:
- `onboard.yaml` would hold the bulk of an onboarding configuration and pull in several other sub-configurations
- Variables to change the run behavior can be passed directly on the command line.  Here we are enabling debug logging.
  Command-line variables take precedence over any overlays, but can still be overwritten during the actual run
- Multiple overlays can be passed, and will overwrite each other with the last taking the highest precedence
  - `.env.yaml` is a good place to store API keys - make sure you `.gitignore` it!
  - `clientA.yaml` can be various variables related to a specific client, department, or other modification you may need to make,
    and can also replace whole steps or sections (see [docs/OVERLAYS.md](docs/OVERLAYS.md))
  - `newUserDetails` would contain user-specific details in this onboarding situation

```powershell
Invoke-Forge -FilePath onboard.yaml -Variables @{ logTerminalLevel = 'debug'} -Overlay .env.yaml, clientA.yaml, newUserDetails.yaml
```

## Documentation

Using Prometheus Forge:

- [Configuration reference](docs/CONFIGURATION.md): the YAML file format, step and section keys, tags, and results
- [Variables and templating](docs/TEMPLATING.md): where variables come from, `{{ }}` syntax, and when templating happens
- [Conditional steps](docs/CONDITIONALS.md): `when:` expressions
- [Inserts and overlays](docs/OVERLAYS.md): composing a workflow from several files
- [Logging and results](docs/LOGGING.md): log levels, searching the log, and step results
- [Built-in task plugins](docs/TASK_PLUGINS.md) and [built-in source plugins](docs/SOURCE_PLUGINS.md)

Extending and developing it:

- [Writing plugins](docs/PLUGIN_DEVELOPMENT.md): task and source plugins, and the `ForgeApi`
- [Architecture](docs/ARCHITECTURE.md): how the code is organized and how a run flows through it
- [Contributing](CONTRIBUTING.md): building, testing, and project conventions

## Development and Testing

`Build-Module` is provided by PoshCode's [ModuleBuilder](https://github.com/PoshCode/ModuleBuilder) module. Build the
module and run the test suite from the repository root:

```powershell
Build-Module
Import-Module .\build\PrometheusForge\PrometheusForge.psd1 -Force
Invoke-Pester
```

Always rebuild before running the tests, and never edit the generated files in `build/`. A `makefile` is provided for
*NIX users. See [CONTRIBUTING.md](CONTRIBUTING.md) for the full setup, test conventions, and `make` targets.

## AI-Assisted Development

AI tools were used to assist with implementation, documentation, and testing. Prometheus Forge's architecture,
workflow model, design decisions, and code review remain human-led and thoughtfully designed.  Areas that were
completely AI generated without any human thought or review have generally be labelled as such, although this
isn't a 100% guarantee.

## Roadmap

- Expand test coverage across the full workflow surface
- Add advanced templating, including recursive nested expansion
- Improve step addon overlay insertion semantics and lazy loading
