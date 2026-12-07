Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

BeforeAll {
    . (Join-Path $PSScriptRoot '../Helpers/ConsoleCapture.ps1')

    # Overlay handling logs warnings through [System.Console]::Out, which Pester does not capture; discard it
    # so expected warnings from these tests don't clutter the test output.
    $script:capture = Start-ConsoleCapture

    Remove-Module PrometheusForge -ErrorAction SilentlyContinue
    $modulePath = Join-Path $PSScriptRoot '..\..\build\PrometheusForge\PrometheusForge.psd1'
    Import-Module $modulePath -Force
}

AfterAll {
    [void] (Stop-ConsoleCapture $script:capture)
}

Describe 'Invoke-Forge' {
    BeforeEach {
        # Reset singleton instances before each test
        [Variables]::Reset()
        [Steps]::Reset()
    }

    It 'runs the items when FilePath is an absolute YAML path' {
        $yamlPath = Join-Path $TestDrive 'workflow-absolute.yaml'
        @'
name: Test workflow absolute
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: hello from absolute path
'@ | Set-Content -Path $yamlPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath
    }

    It 'runs the items when FilePath is a relative YAML path' {
        $yamlPath = Join-Path $TestDrive 'workflow-relative.yaml'
        @'
name: Test workflow relative
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: hello from relative path
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $relativePath = [System.IO.Path]::GetRelativePath((Get-Location).Path, $yamlPath)
        Invoke-Forge -FilePath $relativePath
    }

    It 'runs the items when FilePath is a relative YAML path from the invocation directory' {
        $workDir = Join-Path $TestDrive 'invocation-root'
        New-Item -ItemType Directory -Path $workDir -Force | Out-Null

        $yamlPath = Join-Path $workDir 'workflow-relative-from-cwd.yaml'
        @'
name: Test workflow relative from cwd
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: hello from invocation directory
'@ | Set-Content -Path $yamlPath -Encoding utf8

        Push-Location $workDir
        try {
            Invoke-Forge -FilePath 'workflow-relative-from-cwd.yaml'
        }
        finally {
            Pop-Location
        }
    }

    It 'runs the items from a readable YAML file' {
        $yamlPath = Join-Path $TestDrive 'workflow.yaml'
        @'
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: hello from lifecycle
'@ | Set-Content -Path $yamlPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath
    }

    It 'throws when the YAML file does not exist' {
        $missingPath = Join-Path $TestDrive 'missing.yaml'

        { Invoke-Forge -FilePath $missingPath } | Should -Throw -ExceptionType ([System.IO.FileNotFoundException])
    }

    It 'loads base variables and applies overlays in provided order' {
        $yamlPath = Join-Path $TestDrive 'workflow.yaml'
        @'
name: Test workflow
version: 1.0
variables:
  userName: base-user
  retries: 1
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: hello from lifecycle
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $overlayOnePath = Join-Path $TestDrive 'overlay-1.yaml'
        @'
name: overlay one
version: 1.0
variables:
  userName: overlay-one-user
  department: IT
'@ | Set-Content -Path $overlayOnePath -Encoding utf8

        $overlayTwoPath = Join-Path $TestDrive 'overlay-2.yaml'
        @'
name: overlay two
version: 1.0
variables:
  userName: overlay-two-user
  retries: 3
'@ | Set-Content -Path $overlayTwoPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath -Overlay $overlayOnePath, $overlayTwoPath

        $configuration = [Variables]::GetInstance()
        $configuration.Get('userName') | Should -Be 'overlay-two-user'
        $configuration.Get('department') | Should -Be 'IT'
        $configuration.Get('retries') | Should -Be 3
    }

    It 'throws when an overlay YAML file does not exist' {
        $yamlPath = Join-Path $TestDrive 'workflow.yaml'
        @'
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: hello from lifecycle
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $missingOverlayPath = Join-Path $TestDrive 'overlay-missing.yaml'

        {
            Invoke-Forge -FilePath $yamlPath -Overlay $missingOverlayPath
        } | Should -Throw -ExceptionType ([System.IO.FileNotFoundException])
    }

    It 'expands templated step parameters using base and overlay variables' {
        $yamlPath = Join-Path $TestDrive 'workflow.yaml'
        @'
name: Test workflow
version: 1.0
variables:
  userName: base-user
  department: base-department
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Templated output
        slug: templated-output
        plugin: TextOutput
        result: outputResult
        parameters:
          message: "User={{userName}} Department={{department}}"
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $overlayPath = Join-Path $TestDrive 'overlay.yaml'
        @'
name: overlay
version: 1.0
variables:
  userName: overlay-user
'@ | Set-Content -Path $overlayPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath -Overlay $overlayPath

        $configuration = [Variables]::GetInstance()
        $stepResult = $configuration.Get('outputResult')
        $stepResult.success | Should -BeTrue
        $stepResult.object.parameters.message | Should -Be 'User=overlay-user Department=base-department'
    }

    It 'expands templated step parameters when YAML parameters use the sample list syntax' {
        $yamlPath = Join-Path $TestDrive 'workflow.yaml'
        @'
name: Test workflow
version: 1.0
variables:
  fullName: Ada Lovelace
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Templated output
        slug: templated-output
        plugin: TextOutput
        result: outputResult
        parameters:
          message: "User={{fullName}}"
'@ | Set-Content -Path $yamlPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath

        $configuration = [Variables]::GetInstance()
        $stepResult = $configuration.Get('outputResult')
        $stepResult.success | Should -BeTrue
        $stepResult.object.parameters.message | Should -Be 'User=Ada Lovelace'
    }

    It 'applies a step overlay queued by an overlay file' {
        $yamlPath = Join-Path $TestDrive 'workflow-step-overlay.yaml'
        @'
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        result: outputResult
        parameters:
          message: base message
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $overlayPath = Join-Path $TestDrive 'overlay-step-overlay.yaml'
        @'
name: overlay
version: 1.0
root:
  - type: step
    name: Write output
    slug: write-output
    plugin: TextOutput
    result: outputResult
    parameters:
      message: overlaid message
'@ | Set-Content -Path $overlayPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath -Overlay $overlayPath

        $configuration = [Variables]::GetInstance()
        $configuration.Get('outputResult').object.parameters.message | Should -Be 'overlaid message'
    }

    It 'applies a step overlay queued by an overlay file whose root is a single config, not a list' {
        $yamlPath = Join-Path $TestDrive 'workflow-standalone-overlay.yaml'
        @'
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        result: outputResult
        parameters:
          message: base message
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $overlayPath = Join-Path $TestDrive 'overlay-standalone-overlay.yaml'
        @'
name: overlay
version: 1.0
root:
  type: step
  name: Write output
  slug: write-output
  plugin: TextOutput
  result: outputResult
  parameters:
    message: overlaid message
'@ | Set-Content -Path $overlayPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath -Overlay $overlayPath

        $configuration = [Variables]::GetInstance()
        $configuration.Get('outputResult').object.parameters.message | Should -Be 'overlaid message'
    }

    It 'applies a section overlay queued by an overlay file, replacing the target subtree' {
        $yamlPath = Join-Path $TestDrive 'workflow-section-overlay.yaml'
        @'
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: section
        name: Replaceable section
        slug: replaceable-section
        items:
          - type: step
            name: Original step
            slug: original-step
            plugin: TextOutput
            result: originalResult
            parameters:
              message: original
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $overlayPath = Join-Path $TestDrive 'overlay-section-overlay.yaml'
        @'
name: overlay
version: 1.0
root:
  - type: section
    name: Replacement section
    slug: replaceable-section
    items:
      - type: step
        name: Replacement step
        slug: replacement-step
        plugin: TextOutput
        result: replacementResult
        parameters:
          message: replaced
'@ | Set-Content -Path $overlayPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath -Overlay $overlayPath

        $configuration = [Variables]::GetInstance()
        $configuration.HasKey('originalResult') | Should -BeFalse
        $configuration.Get('replacementResult').object.parameters.message | Should -Be 'replaced'
    }

    It 'warns when an overlay targets a slug that is never processed' {
        $yamlPath = Join-Path $TestDrive 'workflow-unmatched-overlay.yaml'
        @'
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Write output
        slug: write-output
        plugin: TextOutput
        parameters:
          message: base message
'@ | Set-Content -Path $yamlPath -Encoding utf8

        $overlayPath = Join-Path $TestDrive 'overlay-unmatched-overlay.yaml'
        @'
name: overlay
version: 1.0
root:
  - type: step
    name: Never matched
    slug: does-not-exist
    plugin: TextOutput
    parameters:
      message: never applied
'@ | Set-Content -Path $overlayPath -Encoding utf8

        $entries = @(Invoke-Forge -FilePath $yamlPath -Overlay $overlayPath -OutputLogs)

        $messages = $entries | ForEach-Object { $_.GetMessage() }
        $messages | Should -Contain "An overlay was requested for slug 'does-not-exist' but was never applied; no step or section with that slug was processed during this run."
    }

    It 'imports another YAML file using the ImportConfig plugin' {
        $yamlPath = Join-Path $TestDrive 'workflow.yaml'
        $importedPath = Join-Path $TestDrive 'imported.yaml'
        @'
name: Imported workflow
version: 1.0
root:
  - type: section
    name: Imported section
    slug: imported-section
    items:
      - type: step
        name: Imported step
        slug: imported-step
        plugin: TextOutput
        result: importedResult
        parameters:
          message: imported
'@ | Set-Content -Path $importedPath -Encoding utf8

        $importUri = [System.Uri]::new($importedPath).AbsoluteUri
        @"
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Imported workflow
        slug: imported-workflow
        plugin: ImportConfig
        parameters:
          sourcePluginName: yamlSource
          uri: "$importUri"
      - type: step
        name: Tail step
        slug: tail-step
        plugin: TextOutput
        result: tailResult
        parameters:
          message: trailing
"@ | Set-Content -Path $yamlPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath

        $configuration = [Variables]::GetInstance()
        $configuration.Get('importedResult').success | Should -BeTrue
        $configuration.Get('tailResult').success | Should -BeTrue
    }

    It 'loads variables from an imported YAML file before creating later sibling steps' {
        $yamlPath = Join-Path $TestDrive 'workflow-with-imported-variables.yaml'
        $importedPath = Join-Path $TestDrive 'imported-with-variables.yaml'
        @'
name: Imported workflow
version: 1.0
variables:
  importedUser: Ada Lovelace
root:
  type: section
  name: Imported section
  slug: imported-section
'@ | Set-Content -Path $importedPath -Encoding utf8

        $importUri = [System.Uri]::new($importedPath).AbsoluteUri
        @"
name: Test workflow
version: 1.0
root:
  - type: section
    name: Root section
    slug: root-section
    items:
      - type: step
        name: Imported workflow
        slug: imported-workflow
        plugin: ImportConfig
        parameters:
          sourcePluginName: yamlSource
          uri: "$importUri"
      - type: step
        name: Tail step
        slug: tail-step
        plugin: TextOutput
        result: importedVariableResult
        parameters:
          message: "User={{importedUser}}"
        defer_binding: true
"@ | Set-Content -Path $yamlPath -Encoding utf8

        Invoke-Forge -FilePath $yamlPath

        $configuration = [Variables]::GetInstance()
        $configuration.Get('importedVariableResult').success | Should -BeTrue
        $configuration.Get('importedVariableResult').object.parameters.message | Should -Be 'User=Ada Lovelace'
    }
}


Describe 'Invoke-Forge options' {
    BeforeAll {
        # Other test files reset the plugin registry singleton; re-import so the built-in plugins are registered.
        Remove-Module PrometheusForge -ErrorAction SilentlyContinue
        Import-Module (Join-Path $PSScriptRoot '..\..\build\PrometheusForge\PrometheusForge.psd1') -Force

        function New-Workflow {
            param([string] $Name, [string] $Content)
            $path = Join-Path $TestDrive $Name
            $Content | Set-Content -Path $path -Encoding utf8
            return $path
        }

        $script:simpleWorkflow = New-Workflow 'simple.yaml' @'
name: Simple workflow
version: 1.0
root:
  type: section
  name: Root section
  slug: root-section
  items:
    - type: step
      name: Write output
      slug: write-output
      plugin: TextOutput
      parameters:
        message: hello
        level: Trace
'@
    }

    BeforeEach {
        [Variables]::Reset()
        [Steps]::Reset()

        # Keep terminal log output from leaking into the Pester output.
        $script:writer = Start-ConsoleCapture
    }

    AfterEach {
        [void] (Stop-ConsoleCapture $script:writer)
    }

    AfterAll {
        [Variables]::Reset()
        [Steps]::Reset()
        [Log]::Reset()
    }

    Context 'Logging switches' {
        It 'leaves the terminal log level unset by default' {
            Invoke-Forge -FilePath $script:simpleWorkflow

            [Variables]::GetInstance().HasKey('logTerminalLevel') | Should -BeFalse
        }

        It 'uses the Info level for -Verbose' {
            Invoke-Forge -FilePath $script:simpleWorkflow -Verbose 4>$null

            [Variables]::GetInstance().Get('logTerminalLevel') | Should -Be 'Info'
        }

        It 'uses the Debug level for -Debug' {
            Invoke-Forge -FilePath $script:simpleWorkflow -Debug 5>$null

            [Variables]::GetInstance().Get('logTerminalLevel') | Should -Be 'Debug'
        }

        It 'uses the Trace level for -Verbose together with -Debug' {
            Invoke-Forge -FilePath $script:simpleWorkflow -Verbose -Debug 4>$null 5>$null

            [Variables]::GetInstance().Get('logTerminalLevel') | Should -Be 'Trace'
        }

        It 'writes log entries at the selected level to the terminal' {
            Invoke-Forge -FilePath $script:simpleWorkflow -Verbose 4>$null

            $script:writer.ToString() | Should -Match '\[INFO\] Loading configuration from'
        }
    }

    Context 'OutputLogs' {
        It 'returns nothing by default' {
            Invoke-Forge -FilePath $script:simpleWorkflow | Should -BeNullOrEmpty
        }

        It 'returns the recorded log entries when -OutputLogs is set' {
            $entries = @(Invoke-Forge -FilePath $script:simpleWorkflow -OutputLogs)

            $entries.Count | Should -BeGreaterThan 0
            $messages = $entries | ForEach-Object { $_.GetMessage() }
            $messages | Should -Contain "Loading configuration from '$script:simpleWorkflow'."
        }
    }

    Context 'Configuration handling' {
        It 'throws when the workflow has no root section' {
            $path = New-Workflow 'no-root.yaml' @'
name: No root
version: 1.0
variables:
  onlyVariables: true
'@
            $exceptionType = [System.ArgumentException]

            { Invoke-Forge -FilePath $path } | Should -Throw -ExceptionType $exceptionType
        }

        It 'gives -Variables precedence over the workflow and overlay variables' {
            $path = New-Workflow 'precedence.yaml' @'
name: Precedence
version: 1.0
variables:
  level: from-workflow
  onlyInWorkflow: kept
root:
  type: section
  name: Root section
  slug: root-section
'@
            $overlay = New-Workflow 'precedence-overlay.yaml' @'
name: Overlay
version: 1.0
variables:
  level: from-overlay
'@

            Invoke-Forge -FilePath $path -Overlay $overlay -Variables @{ level = 'from-parameter' }

            [Variables]::GetInstance().Get('level') | Should -Be 'from-parameter'
            [Variables]::GetInstance().Get('onlyInWorkflow') | Should -Be 'kept'
        }

        It 'rejects a duplicated section slug at load, before any step runs' {
            $path = New-Workflow 'duplicate-section.yaml' @'
name: Duplicate section
version: 1.0
root:
  type: section
  name: Root section
  slug: root-section
  items:
    - type: step
      name: First step
      slug: first-step
      plugin: TextOutput
      result: firstResult
      parameters:
        message: first
        level: Trace
    - type: section
      name: Group
      slug: group
    - type: section
      name: Group again
      slug: group
'@
            $exceptionType = [System.ArgumentException]

            { Invoke-Forge -FilePath $path } | Should -Throw -ExceptionType $exceptionType
            [Variables]::GetInstance().HasKey('firstResult') | Should -BeFalse
        }

        It 'resets state left over from a previous run' {
            [Variables]::GetInstance().Set('leftover', 'from previous run')

            Invoke-Forge -FilePath $script:simpleWorkflow

            [Variables]::GetInstance().HasKey('leftover') | Should -BeFalse
        }

        It 'skips steps whose tags match tagsExclude' {
            $path = New-Workflow 'tags.yaml' @'
name: Tags
version: 1.0
root:
  type: section
  name: Root section
  slug: root-section
  items:
    - type: step
      name: Always runs
      slug: always-runs
      plugin: TextOutput
      result: alwaysResult
      parameters:
        message: always
        level: Trace
    - type: step
      name: Skipped
      slug: skipped
      plugin: TextOutput
      result: skippedResult
      tags: [skipme]
      parameters:
        message: skipped
        level: Trace
'@

            Invoke-Forge -FilePath $path -Variables @{ tagsExclude = @('skipme') }

            [Variables]::GetInstance().HasKey('alwaysResult') | Should -BeTrue
            [Variables]::GetInstance().Get('skippedResult').Status | Should -Be ([StepStatus]::Skipped)
        }
    }

    Context 'when conditions' {
        BeforeAll {
            function New-WhenWorkflow {
                # Two steps: 'conditional' carries the given when: line (YAML, verbatim), 'after' always runs.
                param([string] $Name, [string] $WhenLine, [string] $SectionWhenLine = '')
                return New-Workflow $Name @"
name: When
version: 1.0
root:
  type: section
  name: Root section
  slug: root-section
  $SectionWhenLine
  items:
    - type: step
      name: Conditional
      slug: conditional
      plugin: TextOutput
      result: conditionalResult
      $WhenLine
      parameters:
        message: conditional
        level: Trace
    - type: step
      name: After
      slug: after
      plugin: TextOutput
      result: afterResult
      parameters:
        message: after
        level: Trace
"@
            }
        }

        It 'runs a step whose when is true and skips one whose when is false: dept=<Dept>' -ForEach @(
            @{ Dept = 'Sales'; Runs = $true }
            @{ Dept = 'HR'; Runs = $false }
        ) {
            $path = New-WhenWorkflow "when-$Dept.yaml" "when: '`"{{ dept }}`" -eq `"Sales`"'"

            Invoke-Forge -FilePath $path -Variables @{ dept = $Dept }

            ([Variables]::GetInstance().Get('conditionalResult').Status -eq [StepStatus]::Succeeded) | Should -Be $Runs
            [Variables]::GetInstance().HasKey('afterResult') | Should -BeTrue
        }

        It 'skips a step whose when renders empty' {
            $path = New-WhenWorkflow 'when-empty.yaml' "when: '{{ flag }}'"

            Invoke-Forge -FilePath $path

            [Variables]::GetInstance().Get('conditionalResult').Status | Should -Be ([StepStatus]::Skipped)
            [Variables]::GetInstance().HasKey('afterResult') | Should -BeTrue
        }

        It 'stops the run with a fatal error when a when expression is invalid' {
            $path = New-WhenWorkflow 'when-invalid.yaml' "when: '`"not a bool`"'"
            $exceptionType = [System.InvalidOperationException]

            { Invoke-Forge -FilePath $path } |
                Should -Throw -ExceptionType $exceptionType -ExpectedMessage "*Step 'Conditional'*exactly one*"

            [Variables]::GetInstance().HasKey('afterResult') | Should -BeFalse
        }

        It 'fails at load time, before any step runs, when when is not a string' {
            # Unquoted YAML 'true' arrives as a [bool], not a string.
            $path = New-WhenWorkflow 'when-bool.yaml' 'when: true'
            $exceptionType = [System.ArgumentException]

            { Invoke-Forge -FilePath $path } | Should -Throw -ExceptionType $exceptionType -ExpectedMessage "*must be a string*"

            [Variables]::GetInstance().HasKey('conditionalResult') | Should -BeFalse
            [Variables]::GetInstance().HasKey('afterResult') | Should -BeFalse
        }

        It 'runs or skips a whole section from its when: dept=<Dept>' -ForEach @(
            @{ Dept = 'Sales'; Runs = $true }
            @{ Dept = 'HR'; Runs = $false }
        ) {
            $path = New-WhenWorkflow "when-section-$Dept.yaml" '' "when: '`"{{ dept }}`" -eq `"Sales`"'"

            Invoke-Forge -FilePath $path -Variables @{ dept = $Dept }

            ([Variables]::GetInstance().Get('conditionalResult').Status -eq [StepStatus]::Succeeded) | Should -Be $Runs
            ([Variables]::GetInstance().Get('afterResult').Status -eq [StepStatus]::Succeeded) | Should -Be $Runs
        }
    }

    Context 'onError: abort (GitHub #18)' {
        BeforeAll {
            # A step that always fails: ImportConfig pointed at a file that does not exist.
            $missing = Join-Path $TestDrive 'does-not-exist.yaml'

            $script:abortWorkflow = New-Workflow 'abort.yaml' @"
name: Abort workflow
version: 1.0
root:
  type: section
  name: Root section
  slug: root-section
  items:
    - type: section
      name: Inner section
      slug: inner-section
      items:
        - type: step
          name: Failing step
          slug: failing-step
          plugin: ImportConfig
          onError: abort
          retry:
            retries: 1
            delay: 0
          parameters:
            URI: '$missing'
            SourcePluginName: yamlSource
        - type: step
          name: After in same section
          slug: after-in-section
          plugin: TextOutput
          result: afterInSectionResult
          parameters:
            message: should not run
    - type: step
      name: After at root
      slug: after-at-root
      plugin: TextOutput
      result: afterAtRootResult
      parameters:
        message: should not run
"@
        }

        It 'throws out of Invoke-Forge when a step fails with onError: abort' {
            { Invoke-Forge -FilePath $script:abortWorkflow } |
                Should -Throw -ExpectedMessage '*Failing step aborting after 1 attempts*'
        }

        It 'runs no further steps, in the same section or later ones, after an abort' {
            { Invoke-Forge -FilePath $script:abortWorkflow } | Should -Throw

            [Variables]::GetInstance().HasKey('afterInSectionResult') | Should -BeFalse
            [Variables]::GetInstance().HasKey('afterAtRootResult') | Should -BeFalse
        }
    }
}
