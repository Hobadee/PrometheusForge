Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

class RegisterTaskMock : TaskPluginInterface {
    RegisterTaskMock() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'RegisterTaskMock'; version = '1.0.0' }
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() {
        return @{ greeting = "hello from $($this.parameters.who)" }
    }
}

# Same name as RegisterTaskMock, different class.
class RegisterTaskMockConflict : TaskPluginInterface {
    RegisterTaskMockConflict() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'RegisterTaskMock'; version = '9.9.9' }
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() { return $null }
}

class RegisterTaskMockNoName : TaskPluginInterface {
    RegisterTaskMockNoName() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = ''; version = '1.0.0' }
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() { return $null }
}


BeforeAll {
    . (Join-Path $PSScriptRoot '../Helpers/ConsoleCapture.ps1')
}

Describe 'Register-ForgeTaskPlugin' {
    BeforeEach {
        # Work on a fresh registry so these tests neither see nor change the module's real one
        $script:savedRegistry = [taskPluginRegistry]::Instance
        [taskPluginRegistry]::Reset()
    }

    AfterEach {
        [taskPluginRegistry]::Instance = $script:savedRegistry
    }

    It 'registers the plugin under the name from its PluginInfo()' {
        Register-ForgeTaskPlugin -Type ([RegisterTaskMock])

        [taskPluginRegistry]::GetInstance().PluginRegistry['RegisterTaskMock'] | Should -Be ([RegisterTaskMock])
    }

    It 'returns nothing by default' {
        Register-ForgeTaskPlugin -Type ([RegisterTaskMock]) | Should -BeNullOrEmpty
    }

    It 'returns the registered plugin with -PassThru' {
        $plugin = Register-ForgeTaskPlugin -Type ([RegisterTaskMock]) -PassThru

        $plugin.PSObject.TypeNames[0] | Should -Be 'PrometheusForge.TaskPluginInfo'
        $plugin.Name | Should -Be 'RegisterTaskMock'
        $plugin.Protected | Should -BeFalse
        $plugin.Type | Should -Be ([RegisterTaskMock])
    }

    It 'accepts types from the pipeline' {
        [RegisterTaskMock], [CurrentTime] | Register-ForgeTaskPlugin

        (Get-ForgeTaskPlugins).Name | Should -Be @('CurrentTime', 'RegisterTaskMock')
    }

    It 'does nothing when the same class is registered again' {
        Register-ForgeTaskPlugin -Type ([RegisterTaskMock])

        { Register-ForgeTaskPlugin -Type ([RegisterTaskMock]) -ErrorAction Stop } | Should -Not -Throw
        [taskPluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 1
    }

    # PowerShell also adds the registry's own exception, caught inside the function, to -ErrorVariable, so
    # these tests look for the function's error by its id rather than counting every error.
    It 'writes an error when a different class already uses the name' {
        Register-ForgeTaskPlugin -Type ([RegisterTaskMock])

        Register-ForgeTaskPlugin -Type ([RegisterTaskMockConflict]) -ErrorVariable errs -ErrorAction SilentlyContinue

        $failures = @($errs | Where-Object FullyQualifiedErrorId -like 'TaskPluginRegistrationFailed*')
        $failures | Should -HaveCount 1
        $failures[0].Exception | Should -BeOfType ([System.ArgumentException])
        [taskPluginRegistry]::GetInstance().PluginRegistry['RegisterTaskMock'] | Should -Be ([RegisterTaskMock])
    }

    It 'writes an error for a plugin without a name' {
        Register-ForgeTaskPlugin -Type ([RegisterTaskMockNoName]) -ErrorVariable errs -ErrorAction SilentlyContinue

        $failures = @($errs | Where-Object FullyQualifiedErrorId -like 'TaskPluginRegistrationFailed*')
        $failures | Should -HaveCount 1
        [taskPluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 0
    }

    It 'writes an error for a class that is not a task plugin' {
        Register-ForgeTaskPlugin -Type ([System.Text.StringBuilder]) -ErrorVariable errs -ErrorAction SilentlyContinue

        $failures = @($errs | Where-Object FullyQualifiedErrorId -like 'TaskPluginRegistrationFailed*')
        $failures | Should -HaveCount 1
        $failures[0].Exception | Should -BeOfType ([System.ArgumentException])
        [taskPluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 0
    }

    It 'keeps registering the rest of the pipeline after a failure' {
        [RegisterTaskMockNoName], [RegisterTaskMock] | Register-ForgeTaskPlugin -ErrorAction SilentlyContinue

        (Get-ForgeTaskPlugins).Name | Should -Be 'RegisterTaskMock'
    }

    It 'lets a workflow step run the registered plugin' {
        # The plugin's class lives in this test file, not the module, so this only works if the registry
        # builds plugins from the registered type rather than looking the name up as a module class.
        Register-ForgeTaskPlugin -Type ([RegisterTaskMock])

        $workflow = Join-Path $TestDrive 'workflow.yaml'
        @'
name: Registered plugin workflow
version: 1.0
root:
  type: section
  name: Root section
  slug: root-section
  items:
    - type: step
      name: Use the registered plugin
      slug: use-registered
      plugin: RegisterTaskMock
      parameters:
        who: the test
'@ | Set-Content -Path $workflow -Encoding utf8

        $capture = Start-ConsoleCapture
        try {
            Invoke-Forge -FilePath $workflow | Out-Null
        }
        finally {
            [void] (Stop-ConsoleCapture $capture)
        }

        $result = Get-ForgeStepResults -Slug 'use-registered'
        $result.success | Should -BeTrue
        $result.object.greeting | Should -Be 'hello from the test'
    }
}
