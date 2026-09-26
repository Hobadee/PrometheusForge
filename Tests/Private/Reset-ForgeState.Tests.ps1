Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

# Mock plugins that count how often their Reset() hook runs. The child inherits the parent's hook,
# so registering both lets us check that a shared hook is only invoked once.
class ResetCountingPlugin : TaskPluginInterface {
    static [int] $ResetCalls = 0

    ResetCountingPlugin() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'ResetCountingPlugin'; version = '1.0.0' }
    }

    static [void] Reset() {
        [ResetCountingPlugin]::ResetCalls++
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() {
        return $null
    }
}

class ResetCountingChildPlugin : ResetCountingPlugin {
    ResetCountingChildPlugin() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'ResetCountingChildPlugin'; version = '1.0.0' }
    }
}

# No Reset() of its own; falls back to the interface's no-op hook.
class NoResetHookPlugin : TaskPluginInterface {
    NoResetHookPlugin() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'NoResetHookPlugin'; version = '1.0.0' }
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() {
        return $null
    }
}


BeforeAll {
    # Reset-ForgeState is private, so it has to be called from inside the module
    function Invoke-ResetForgeState {
        param([hashtable] $Splat = @{})
        InModuleScope PrometheusForge -Parameters @{ Splat = $Splat } {
            param($Splat)
            Reset-ForgeState @Splat
        }
    }

    $script:savedTaskRegistry = [taskPluginRegistry]::Instance
    $script:savedSourceRegistry = [sourcePluginRegistry]::Instance
}

AfterAll {
    [taskPluginRegistry]::Instance = $script:savedTaskRegistry
    [sourcePluginRegistry]::Instance = $script:savedSourceRegistry
    [AsanaApiClient]::Reset()
    [Variables]::Reset()
    [Log]::Reset()
}


Describe 'Reset-ForgeState' {
    AfterEach {
        # Undo anything a test did to the registries
        [taskPluginRegistry]::Instance = $script:savedTaskRegistry
        [sourcePluginRegistry]::Instance = $script:savedSourceRegistry
    }

    Context 'Default behavior' {
        It 'resets run-scoped singletons' {
            $variables = [Variables]::GetInstance()
            $steps = [Steps]::GetInstance()
            $overlays = [PendingOverlays]::GetInstance()

            Invoke-ResetForgeState

            [Variables]::Instance | Should -BeNullOrEmpty
            [Steps]::Instance | Should -BeNullOrEmpty
            [PendingOverlays]::Instance | Should -BeNullOrEmpty
            [object]::ReferenceEquals($variables, [Variables]::GetInstance()) | Should -BeFalse
            [object]::ReferenceEquals($steps, [Steps]::GetInstance()) | Should -BeFalse
            [object]::ReferenceEquals($overlays, [PendingOverlays]::GetInstance()) | Should -BeFalse
        }

        It 'does not reset plugin state' {
            $client = [AsanaApiClient]::GetInstance()

            Invoke-ResetForgeState

            [object]::ReferenceEquals($client, [AsanaApiClient]::Instance) | Should -BeTrue
        }

        It 'does not reset the plugin registries' {
            Invoke-ResetForgeState

            [object]::ReferenceEquals($script:savedTaskRegistry, [taskPluginRegistry]::Instance) | Should -BeTrue
            [object]::ReferenceEquals($script:savedSourceRegistry, [sourcePluginRegistry]::Instance) | Should -BeTrue
        }
    }

    Context '-Plugins' {
        It 'invokes the Asana plugin hook, clearing AsanaApiClient' {
            [taskPluginRegistry]::GetInstance().RegisterPlugin([AsanaCreateProject])
            $null = [AsanaApiClient]::GetInstance()

            Invoke-ResetForgeState @{ Plugins = $true }

            [AsanaApiClient]::Instance | Should -BeNullOrEmpty
        }

        It 'still resets run-scoped singletons' {
            $null = [Variables]::GetInstance()

            Invoke-ResetForgeState @{ Plugins = $true }

            [Variables]::Instance | Should -BeNullOrEmpty
        }

        It 'does not reset the plugin registries' {
            Invoke-ResetForgeState @{ Plugins = $true }

            [object]::ReferenceEquals($script:savedTaskRegistry, [taskPluginRegistry]::Instance) | Should -BeTrue
            [object]::ReferenceEquals($script:savedSourceRegistry, [sourcePluginRegistry]::Instance) | Should -BeTrue
        }

        Context 'with isolated registries' {
            BeforeEach {
                [taskPluginRegistry]::Instance = $null
                [sourcePluginRegistry]::Instance = $null
                [ResetCountingPlugin]::ResetCalls = 0
            }

            It 'calls a hook inherited by several plugins only once' {
                [taskPluginRegistry]::GetInstance().RegisterPlugin([ResetCountingPlugin])
                [taskPluginRegistry]::GetInstance().RegisterPlugin([ResetCountingChildPlugin])

                Invoke-ResetForgeState @{ Plugins = $true }

                [ResetCountingPlugin]::ResetCalls | Should -Be 1
            }

            It 'tolerates plugins that only have the default no-op hook' {
                [taskPluginRegistry]::GetInstance().RegisterPlugin([NoResetHookPlugin])
                [sourcePluginRegistry]::GetInstance().RegisterPlugin([yamlSource])

                { Invoke-ResetForgeState @{ Plugins = $true } } | Should -Not -Throw
            }

            It 'does nothing when no plugins are registered' {
                { Invoke-ResetForgeState @{ Plugins = $true } } | Should -Not -Throw
                [ResetCountingPlugin]::ResetCalls | Should -Be 0
            }
        }
    }

    Context '-PluginRegistries' {
        It 'clears both plugin registries' {
            Invoke-ResetForgeState @{ PluginRegistries = $true }

            [taskPluginRegistry]::Instance | Should -BeNullOrEmpty
            [sourcePluginRegistry]::Instance | Should -BeNullOrEmpty
            [taskPluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 0
        }

        It 'does not reset plugin state' {
            $client = [AsanaApiClient]::GetInstance()

            Invoke-ResetForgeState @{ PluginRegistries = $true }

            [object]::ReferenceEquals($client, [AsanaApiClient]::Instance) | Should -BeTrue
        }

        It 'runs plugin hooks before clearing the registries when combined with -Plugins' {
            [taskPluginRegistry]::GetInstance().RegisterPlugin([AsanaCreateProject])
            $null = [AsanaApiClient]::GetInstance()

            Invoke-ResetForgeState @{ Plugins = $true; PluginRegistries = $true }

            [AsanaApiClient]::Instance | Should -BeNullOrEmpty
            [taskPluginRegistry]::Instance | Should -BeNullOrEmpty
        }
    }
}
