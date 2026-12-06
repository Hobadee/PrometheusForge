Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

class UnregisterTaskMock : TaskPluginInterface {
    UnregisterTaskMock() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'UnregisterTaskMock'; version = '1.0.0' }
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() { return $null }
}


Describe 'Unregister-ForgeTaskPlugin' {

    BeforeEach {
        # Work on a fresh registry so these tests neither see nor change the module's real one.  It mirrors
        # module load: Core plugins are protected, other built-ins (Asana) are not.
        $script:savedRegistry = [taskPluginRegistry]::Instance
        [taskPluginRegistry]::Reset()
        $registry = [taskPluginRegistry]::GetInstance()
        $registry.RegisterPlugin([UnregisterTaskMock])
        $registry.RegisterPlugin([AsanaCreateTask])
        $registry.RegisterPlugin([TextOutput], $true)
        $registry.RegisterPlugin([CurrentTime], $true)
    }

    AfterEach {
        [taskPluginRegistry]::Instance = $script:savedRegistry
    }

    It 'removes the named plugin and leaves the others' {
        Unregister-ForgeTaskPlugin -Name 'UnregisterTaskMock'

        (Get-ForgeTaskPlugins).Name | Should -Be @('AsanaCreateTask', 'CurrentTime', 'TextOutput')
    }

    It 'removes a built-in plugin outside Core without -Force' {
        Unregister-ForgeTaskPlugin -Name 'AsanaCreateTask'

        [taskPluginRegistry]::GetInstance().PluginRegistry.ContainsKey('AsanaCreateTask') | Should -BeFalse
    }

    It 'refuses to remove a protected plugin without -Force' {
        Unregister-ForgeTaskPlugin -Name 'TextOutput' -ErrorVariable errs -ErrorAction SilentlyContinue

        $errs | Should -HaveCount 1
        $errs[0].FullyQualifiedErrorId | Should -BeLike 'TaskPluginProtected*'
        $errs[0].Exception.Message | Should -Match '-Force'
        [taskPluginRegistry]::GetInstance().PluginRegistry.ContainsKey('TextOutput') | Should -BeTrue
    }

    It 'removes a protected plugin with -Force' {
        Unregister-ForgeTaskPlugin -Name 'TextOutput' -Force

        [taskPluginRegistry]::GetInstance().PluginRegistry.ContainsKey('TextOutput') | Should -BeFalse
        [taskPluginRegistry]::GetInstance().IsProtected('TextOutput') | Should -BeFalse
    }

    It 'keeps going through the pipeline after refusing a protected plugin' {
        Get-ForgeTaskPlugins | Unregister-ForgeTaskPlugin -ErrorAction SilentlyContinue

        (Get-ForgeTaskPlugins).Name | Should -Be @('CurrentTime', 'TextOutput')
    }

    It 'accepts the output of Get-ForgeTaskPlugins from the pipeline' {
        Get-ForgeTaskPlugins -Name 'TextOutput', 'CurrentTime' | Unregister-ForgeTaskPlugin -Force

        (Get-ForgeTaskPlugins).Name | Should -Be @('AsanaCreateTask', 'UnregisterTaskMock')
    }

    It 'makes the plugin unavailable to workflows' {
        Unregister-ForgeTaskPlugin -Name 'UnregisterTaskMock'

        { [taskPluginRegistry]::GetPlugin('UnregisterTaskMock') } | Should -Throw
    }

    It 'can be registered again afterwards, unprotected' {
        Unregister-ForgeTaskPlugin -Name 'TextOutput' -Force
        Register-ForgeTaskPlugin -Type ([TextOutput])

        (Get-ForgeTaskPlugins -Name 'TextOutput').Protected | Should -BeFalse
    }

    It 'writes a non-terminating error for a name that is not registered' {
        Unregister-ForgeTaskPlugin -Name 'NoSuchPlugin', 'UnregisterTaskMock' -ErrorVariable errs -ErrorAction SilentlyContinue

        $errs | Should -HaveCount 1
        $errs[0].FullyQualifiedErrorId | Should -BeLike 'TaskPluginNotFound*'
        [taskPluginRegistry]::GetInstance().PluginRegistry.ContainsKey('UnregisterTaskMock') | Should -BeFalse
    }

    It 'matches names case-sensitively' {
        Unregister-ForgeTaskPlugin -Name 'unregistertaskmock' -ErrorVariable errs -ErrorAction SilentlyContinue

        $errs | Should -HaveCount 1
        [taskPluginRegistry]::GetInstance().PluginRegistry.ContainsKey('UnregisterTaskMock') | Should -BeTrue
    }

    It 'supports -WhatIf and -Confirm' {
        $command = Get-Command Unregister-ForgeTaskPlugin

        $command.Parameters.Keys | Should -Contain 'WhatIf'
        $command.Parameters.Keys | Should -Contain 'Confirm'
    }

    Context 'Plugins registered at module load' {
        BeforeAll {
            # Other test files replace the registry singletons, so read the registries of a freshly imported
            # module in a separate process.
            $manifest = Join-Path $PSScriptRoot '../../build/PrometheusForge/PrometheusForge.psd1'
            $json = pwsh -NoProfile -NonInteractive -Command "
                using module '$manifest'
                `$task = [taskPluginRegistry]::GetInstance()
                `$source = [sourcePluginRegistry]::GetInstance()
                [pscustomobject]@{
                    Task   = @(`$task.PluginRegistry.Keys | ForEach-Object { @{ Name = `$_; Protected = `$task.IsProtected(`$_) } })
                    Source = @(`$source.PluginRegistry.Keys | ForEach-Object { @{ Name = `$_; Protected = `$source.IsProtected(`$_) } })
                } | ConvertTo-Json -Depth 4
            "
            $script:loaded = ($json -join "`n") | ConvertFrom-Json
            $script:protectedByName = @{}
            $script:loaded.Task | ForEach-Object { $script:protectedByName[$_.Name] = $_.Protected }
        }

        It 'protects every Core plugin' -ForEach @(
            @{ Name = 'CurrentTime' }
            @{ Name = 'ImportConfig' }
            @{ Name = 'OverlayConfig' }
            @{ Name = 'PasswordGenerator' }
            @{ Name = 'RegisterVariable' }
            @{ Name = 'TextOutput' }
        ) {
            $script:protectedByName[$Name] | Should -BeTrue
        }

        It 'does not protect the Asana plugins' {
            $asana = @($script:loaded.Task | Where-Object { $_.Name -like 'Asana*' })

            $asana | Should -Not -BeNullOrEmpty
            $asana.Protected | Should -Not -Contain $true
        }
    }
}
