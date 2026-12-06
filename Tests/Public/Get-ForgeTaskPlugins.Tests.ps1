Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

class GetTaskPluginsMock : TaskPluginInterface {
    GetTaskPluginsMock() : base() {}

    static [hashtable] PluginInfo() {
        return @{ name = 'GetTaskPluginsMock'; version = '2.1.0'; author = 'Tester'; license = 'MIT'; url = 'https://example.com/mock'; description = 'A mock task plugin' }
    }

    [void] ValidateParameters([object]$params) {}

    [object] Execute() { return $null }
}


Describe 'Get-ForgeTaskPlugins' {
    BeforeEach {
        # Work on a fresh registry so these tests neither see nor change the module's real one
        $script:savedRegistry = [taskPluginRegistry]::Instance
        [taskPluginRegistry]::Reset()
        $registry = [taskPluginRegistry]::GetInstance()
        $registry.RegisterPlugin([GetTaskPluginsMock])
        $registry.RegisterPlugin([TextOutput], $true)
        $registry.RegisterPlugin([CurrentTime])
    }

    AfterEach {
        [taskPluginRegistry]::Instance = $script:savedRegistry
    }

    It 'returns every registered task plugin, sorted by name' {
        $plugins = Get-ForgeTaskPlugins

        $plugins.Name | Should -Be @('CurrentTime', 'GetTaskPluginsMock', 'TextOutput')
    }

    It 'returns nothing when no task plugins are registered' {
        [taskPluginRegistry]::Reset()

        Get-ForgeTaskPlugins | Should -BeNullOrEmpty
    }

    It 'describes each plugin from its PluginInfo()' {
        $plugin = Get-ForgeTaskPlugins -Name 'GetTaskPluginsMock'

        $plugin.PSObject.TypeNames[0] | Should -Be 'PrometheusForge.TaskPluginInfo'
        $plugin.Name | Should -Be 'GetTaskPluginsMock'
        $plugin.Version | Should -Be '2.1.0'
        $plugin.Author | Should -Be 'Tester'
        $plugin.License | Should -Be 'MIT'
        $plugin.Url | Should -Be 'https://example.com/mock'
        $plugin.Description | Should -Be 'A mock task plugin'
        $plugin.Protected | Should -BeFalse
        $plugin.Type | Should -Be ([GetTaskPluginsMock])
        $plugin.PluginInfo['version'] | Should -Be '2.1.0'
    }

    It 'shows which plugins are protected' {
        (Get-ForgeTaskPlugins -Name 'TextOutput').Protected | Should -BeTrue
        (Get-ForgeTaskPlugins -Name 'CurrentTime').Protected | Should -BeFalse
    }

    It 'reports a version, author, license, URL, and description for every built-in task plugin' -ForEach @(
        @{ Type = [AsanaAddTasksToSection] }
        @{ Type = [AsanaCreateProject] }
        @{ Type = [AsanaCreateSection] }
        @{ Type = [AsanaCreateTask] }
        @{ Type = [AsanaCreateTaskDependency] }
        @{ Type = [CurrentTime] }
        @{ Type = [ImportConfig] }
        @{ Type = [OverlayConfig] }
        @{ Type = [PasswordGenerator] }
        @{ Type = [RegisterVariable] }
        @{ Type = [TextOutput] }
    ) {
        [taskPluginRegistry]::GetInstance().RegisterPlugin($Type)
        $plugin = Get-ForgeTaskPlugins -Name $Type::PluginInfo()['name']

        $plugin.Version | Should -Not -BeNullOrEmpty
        $plugin.Author | Should -Be 'Eric Kincl'
        $plugin.License | Should -Be 'AGPL-3.0-or-later'
        $plugin.Url | Should -Be 'https://github.com/Hobadee/PrometheusForge'
        $plugin.Description | Should -Not -BeNullOrEmpty
    }

    It 'filters by name with wildcards' {
        (Get-ForgeTaskPlugins -Name '*Time', 'Text*').Name | Should -Be @('CurrentTime', 'TextOutput')
    }

    It 'accepts names from the pipeline' {
        ('TextOutput', 'CurrentTime' | Get-ForgeTaskPlugins).Name | Should -Be @('TextOutput', 'CurrentTime')
    }

    It 'returns nothing, without an error, for a wildcard that matches nothing' {
        Get-ForgeTaskPlugins -Name 'NoSuch*' -ErrorVariable errs -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $errs | Should -BeNullOrEmpty
    }

    It 'writes a non-terminating error for a name that is not registered' {
        $plugins = Get-ForgeTaskPlugins -Name 'NoSuchPlugin', 'TextOutput' -ErrorVariable errs -ErrorAction SilentlyContinue

        $plugins.Name | Should -Be 'TextOutput'
        $errs | Should -HaveCount 1
        $errs[0].FullyQualifiedErrorId | Should -BeLike 'TaskPluginNotFound*'
    }

    It 'renders as a table of name, version, author, URL without its scheme, and description' {
        $text = Get-ForgeTaskPlugins -Name 'GetTaskPluginsMock' | Out-String -Width 200

        $text | Should -Match 'Name\s+Version\s+Author\s+URL\s+Description'
        $text | Should -Match 'GetTaskPluginsMock\s+2\.1\.0\s+Tester\s+example\.com/mock\s+A mock task plugin'
        $text | Should -Not -Match 'https://|Protected|License|MIT'
    }
}
