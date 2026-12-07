# Conditional Steps (`when:`)

A step or section can carry a `when:` expression that decides, at run time, whether it runs. The expression is
expanded with the same `{{ variable }}` templating used everywhere else (see [TEMPLATING.md](TEMPLATING.md)), then
evaluated as PowerShell. It must output exactly one `[bool]`: `$true` runs the step and `$false` skips it.

```yaml
- type: step
  name: Buy phone
  slug: buy-phone
  when: '"{{ department }}" -eq "Sales" -and {{ headcount }} -gt 0'
  plugin: TextOutput
  parameters:
    message: Buying a phone for {{ fullName }}
```

See [Samples/Sample.Conditionals.yaml](../Samples/Sample.Conditionals.yaml) for a runnable example.

## How it behaves

- No `when:` (or an empty one) means the step runs.
- Tags are checked first. A step skipped by its tags never evaluates its `when:` (see
  [CONFIGURATION.md](CONFIGURATION.md#tags)).
- `when:` is evaluated when the step is reached, so it can use results from earlier steps, for example
  `when: '"{{ previousResult.success }}" -eq "True"'`. Unlike `parameters`, it does not need `defer_binding`.
- If the expression is not empty but expands to an empty string (for example `when: '{{ flag }}'` with `flag`
  unset), the step is skipped.
- Skipped steps are logged at `Debug`, marked `Skipped` (see [CONFIGURATION.md](CONFIGURATION.md#results)), and
  counted in their section's `skipped` count rather than as a success or failure. A skipped step's `success` is
  empty, so a later `when: '"{{ skippedResult.success }}" -eq "True"'` is false.
- These stop the whole run with an error, since they mean the YAML is wrong: a `when:` that isn't a string (caught
  when the file loads), a parse error, an error thrown while evaluating, or a result that isn't exactly one `[bool]`.
- `when:` works on sections too. A section whose `when:` is false is skipped along with everything inside it, and the
  `when:` of steps inside a skipped section is never evaluated.

## Writing expressions

- **Quote the whole value in YAML.** A value starting with `{` is a YAML mapping, so `when: {{ x }} -eq 1` is
  invalid. Single quotes on the outside are easiest: `when: '"{{ x }}" -eq "y"'`.
- **Quote string values inside the expression.** Templating is plain text substitution, so
  `"{{ dept }}" -eq "Sales"` needs the inner double quotes. Numbers can go bare: `'{{ count }} -gt 5'`.
- **Booleans render as `True`/`False`**, which PowerShell reads as a command. Use `'${{ flag }}'` (renders as
  `$True`) when the variable is always set. If it might be missing (an optional flag, or the result of a step that
  may have been skipped), use `'"{{ flag }}" -eq "True"'` instead: a missing `${{ flag }}` renders as a bare `$`,
  which stops the run with an error.
- **Missing variables render as an empty string**, so `'"{{ missing }}" -eq ""'` is `$true`.
- **Any PowerShell operator works**, for example
  `'{{ headcount }} -gt 1 -and "{{ department }}" -in @("Sales", "Support")'`.

## Security

The YAML is trusted. The expression is ordinary PowerShell and can run any code, just like a plugin. Only run
workflow files, overlays and imports from sources you trust.
