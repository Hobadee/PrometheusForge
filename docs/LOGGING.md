# Logging and Results

Every run records a log, and every step and section records a result. Both are kept after the run finishes, until the
next `Invoke-Forge` starts, so you can look at them afterwards, even when the run ended with an error.

## Log levels

Levels follow syslog severity, with an extra `Trace` level for very fine detail. From most to least severe:

| Level | Number |
| --- | --- |
| `Emergency` | 0 |
| `Alert` | 1 |
| `Critical` | 2 |
| `Error` | 3 |
| `Warning` | 4 |
| `Notice` | 5 |
| `Info` | 6 |
| `Debug` | 7 |
| `Trace` | 8 |

There is no `Verbose` level; use `Info` for that.

## What appears on the terminal

Every entry is recorded, but only entries at or above the **terminal level** are printed while the run goes. The
default is `Warning`, so a default run shows only warnings and worse.

Change it with the `logTerminalLevel` variable, from any of the usual places (see
[TEMPLATING.md](TEMPLATING.md#where-variables-come-from-and-which-wins)):

```powershell
Invoke-Forge -FilePath .\onboard.yaml -Variables @{ logTerminalLevel = 'Debug' }
```

```yaml
variables:
  logTerminalLevel: Info
```

Or use the common switches on `Invoke-Forge`:

| Switches | Terminal level |
| --- | --- |
| `-Verbose` | `Info` |
| `-Debug` | `Debug` |
| `-Verbose -Debug` | `Trace` |

A `logTerminalLevel` in the main YAML file or an overlay overrides these switches; `-Variables` overrides everything.

Each terminal line looks like `[2026-12-07 09:30:00.123] [WARNING] [source] message`, colored by level.

The `TextOutput` plugin logs at `Info` by default, so its messages are hidden in a default run. Set its `level`
parameter, or lower the terminal level. `Samples/Sample.LogLevels.yaml` logs one message at every level.

## Reading the log after a run

Each entry has these properties:

| Property | Description |
| --- | --- |
| `sequence` | The entry's number within the run, starting at 1. |
| `timestamp` | When it was logged. |
| `level` | Its `LogLevel`. |
| `source` | Where it came from, when known. Entries logged from within a step carry that step's slug. |
| `message` | The text. |

There are two ways to get the entries:

```powershell
# Return them from the run
$logs = Invoke-Forge -FilePath .\onboard.yaml -OutputLogs

# Or fetch them afterwards, which also works when the run threw an error
$logs = Get-ForgeLogs
```

`Get-ForgeLogs -Print` writes every entry to the terminal in the usual format, whatever the terminal level, instead
of returning them.

### Searching

`Search-ForgeLogs` filters entries passed to it. Every filter given must match:

| Parameter | Keeps entries |
| --- | --- |
| `-Level` | at exactly this level |
| `-MinimumLevel` | at this level or more severe |
| `-Source` | with this source (case-insensitive). `''` matches entries with no source. |
| `-Message` | whose message contains this text (case-insensitive) |
| `-Since`, `-Until` | logged at or after, or at or before, this time |
| `-Sequence` | with exactly this sequence number |
| `-SinceSequence`, `-UntilSequence` | in this range of sequence numbers |

```powershell
# Warnings and worse
$logs | Search-ForgeLogs -MinimumLevel Warning

# Entries from one step that mention a timeout
$logs | Search-ForgeLogs -Source create-user -Message 'timeout'

# Searches can be chained
$logs | Search-ForgeLogs -Level Error | Search-ForgeLogs -Since (Get-Date).AddMinutes(-5)

# After a failed run
try {
    Invoke-Forge -FilePath .\onboard.yaml
}
catch {
    Get-ForgeLogs | Search-ForgeLogs -Level Error
}
```

The results are ordinary objects, so `Where-Object`, `Select-Object`, `Format-Table` and `Export-Csv` work on them
too.

## Step results

`Get-ForgeStepResults` returns the full result of one step or section from the last run:

```powershell
$result = Get-ForgeStepResults -Slug 'create-user'
$result.status       # Succeeded, Failed, Skipped or Pending
$result.object       # what the plugin returned
$result.attempts     # every attempt, with its own output, error and timing
```

It raises an error if no step or section has that slug, and returns nothing if the step has not run (and was not
skipped). The full list of fields is in [CONFIGURATION.md](CONFIGURATION.md#results).

Inside a workflow, the same result is available as `{{ step.<slug> }}`, or through the variable named in the step's
`result:`.

## Logging from your own plugin

See [PLUGIN_DEVELOPMENT.md](PLUGIN_DEVELOPMENT.md#logging-from-a-plugin).
