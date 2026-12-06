Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

class UnregisterSourceMock : sourcePluginInterface {
    UnregisterSourceMock([string] $URI) : base($URI) {}

    static [hashtable] PluginInfo() {
        return @{ Name = 'UnregisterSourceMock'; Version = '1.0.0' }
    }

    [bool] ValidateURI() { return $true }

    [void] doLoad() {
        $this.setConfig(@{ version = 1.0; variables = @{} })
    }
}


Describe 'Unregister-ForgeSourcePlugin' {

    BeforeEach {
        # Work on a fresh registry so these tests neither see nor change the module's real one.  It mirrors
        # module load: built-in source plugins are protected.
        $script:savedRegistry = [sourcePluginRegistry]::Instance
        [sourcePluginRegistry]::Reset()
        $registry = [sourcePluginRegistry]::GetInstance()
        $registry.RegisterPlugin([UnregisterSourceMock])
        $registry.RegisterPlugin([yamlSource], $true)
    }

    AfterEach {
        [sourcePluginRegistry]::Instance = $script:savedRegistry
    }

    It 'removes the named plugin and leaves the others' {
        Unregister-ForgeSourcePlugin -Name 'UnregisterSourceMock'

        (Get-ForgeSourcePlugins).Name | Should -Be 'yamlSource'
    }

    It 'refuses to remove a protected plugin without -Force' {
        Unregister-ForgeSourcePlugin -Name 'yamlSource' -ErrorVariable errs -ErrorAction SilentlyContinue

        $errs | Should -HaveCount 1
        $errs[0].FullyQualifiedErrorId | Should -BeLike 'SourcePluginProtected*'
        [sourcePluginRegistry]::GetInstance().IsRegistered('yamlSource') | Should -BeTrue
    }

    It 'removes a protected plugin with -Force' {
        Unregister-ForgeSourcePlugin -Name 'yamlSource' -Force

        [sourcePluginRegistry]::GetInstance().IsRegistered('yamlSource') | Should -BeFalse
        [sourcePluginRegistry]::GetInstance().IsProtected('yamlSource') | Should -BeFalse
    }

    It 'accepts the output of Get-ForgeSourcePlugins from the pipeline' {
        Get-ForgeSourcePlugins | Unregister-ForgeSourcePlugin -Force

        Get-ForgeSourcePlugins | Should -BeNullOrEmpty
    }

    It 'makes the plugin unavailable to the engine' {
        Unregister-ForgeSourcePlugin -Name 'UnregisterSourceMock'

        { [sourcePluginFactory]::GetPlugin('UnregisterSourceMock', 'mock://settings/main') } | Should -Throw
    }

    It 'can be registered again afterwards, unprotected' {
        Unregister-ForgeSourcePlugin -Name 'yamlSource' -Force
        Register-ForgeSourcePlugin -Type ([yamlSource])

        (Get-ForgeSourcePlugins -Name 'yamlSource').Protected | Should -BeFalse
    }

    It 'writes a non-terminating error for a name that is not registered' {
        Unregister-ForgeSourcePlugin -Name 'NoSuchPlugin', 'UnregisterSourceMock' -ErrorVariable errs -ErrorAction SilentlyContinue

        $errs | Should -HaveCount 1
        $errs[0].FullyQualifiedErrorId | Should -BeLike 'SourcePluginNotFound*'
        [sourcePluginRegistry]::GetInstance().IsRegistered('UnregisterSourceMock') | Should -BeFalse
    }

    It 'supports -WhatIf and -Confirm' {
        $command = Get-Command Unregister-ForgeSourcePlugin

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
        }

        It 'protects every built-in source plugin' {
            $script:loaded.Source.Name | Should -Contain 'yamlSource'
            $script:loaded.Source.Protected | Should -Not -Contain $false
        }
    }
}
