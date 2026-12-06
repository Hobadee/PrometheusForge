Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

class GetSourcePluginsMock : sourcePluginInterface {
    GetSourcePluginsMock([string] $URI) : base($URI) {}

    static [hashtable] PluginInfo() {
        return @{ Name = 'GetSourcePluginsMock'; Version = '0.3.0'; Author = 'Tester'; License = 'MIT'; URL = 'https://example.com/mock'; Description = 'A mock source plugin' }
    }

    [bool] ValidateURI() { return $true }

    [void] doLoad() {
        $this.setConfig(@{ version = 1.0; variables = @{} })
    }
}


Describe 'Get-ForgeSourcePlugins' {
    BeforeEach {
        # Work on a fresh registry so these tests neither see nor change the module's real one
        $script:savedRegistry = [sourcePluginRegistry]::Instance
        [sourcePluginRegistry]::Reset()
        $registry = [sourcePluginRegistry]::GetInstance()
        $registry.RegisterPlugin([yamlSource], $true)
        $registry.RegisterPlugin([GetSourcePluginsMock])
    }

    AfterEach {
        [sourcePluginRegistry]::Instance = $script:savedRegistry
    }

    It 'returns every registered source plugin, sorted by name' {
        (Get-ForgeSourcePlugins).Name | Should -Be @('GetSourcePluginsMock', 'yamlSource')
    }

    It 'returns nothing when no source plugins are registered' {
        [sourcePluginRegistry]::Reset()

        Get-ForgeSourcePlugins | Should -BeNullOrEmpty
    }

    It 'describes each plugin from its PluginInfo()' {
        $plugin = Get-ForgeSourcePlugins -Name 'GetSourcePluginsMock'

        $plugin.PSObject.TypeNames[0] | Should -Be 'PrometheusForge.SourcePluginInfo'
        $plugin.Name | Should -Be 'GetSourcePluginsMock'
        $plugin.Version | Should -Be '0.3.0'
        $plugin.Author | Should -Be 'Tester'
        $plugin.License | Should -Be 'MIT'
        $plugin.Url | Should -Be 'https://example.com/mock'
        $plugin.Description | Should -Be 'A mock source plugin'
        $plugin.Protected | Should -BeFalse
        $plugin.Type | Should -Be ([GetSourcePluginsMock])
        $plugin.PluginInfo['Version'] | Should -Be '0.3.0'
    }

    It 'shows which plugins are protected' {
        (Get-ForgeSourcePlugins -Name 'yamlSource').Protected | Should -BeTrue
    }

    It 'reports a version, author, license, URL, and description for the built-in yamlSource plugin' {
        $plugin = Get-ForgeSourcePlugins -Name 'yamlSource'

        $plugin.Version | Should -Not -BeNullOrEmpty
        $plugin.Author | Should -Be 'Eric Kincl'
        $plugin.License | Should -Be 'AGPL-3.0-or-later'
        $plugin.Url | Should -Be 'https://github.com/Hobadee/PrometheusForge'
        $plugin.Description | Should -Not -BeNullOrEmpty
    }

    It 'filters by name with wildcards' {
        (Get-ForgeSourcePlugins -Name 'yaml*').Name | Should -Be 'yamlSource'
    }

    It 'returns nothing, without an error, for a wildcard that matches nothing' {
        Get-ForgeSourcePlugins -Name 'NoSuch*' -ErrorVariable errs -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $errs | Should -BeNullOrEmpty
    }

    It 'writes a non-terminating error for a name that is not registered' {
        $plugins = Get-ForgeSourcePlugins -Name 'NoSuchPlugin', 'yamlSource' -ErrorVariable errs -ErrorAction SilentlyContinue

        $plugins.Name | Should -Be 'yamlSource'
        $errs | Should -HaveCount 1
        $errs[0].FullyQualifiedErrorId | Should -BeLike 'SourcePluginNotFound*'
    }

    It 'renders as a table of name, version, author, URL without its scheme, and description' {
        $text = Get-ForgeSourcePlugins -Name 'GetSourcePluginsMock' | Out-String -Width 200

        $text | Should -Match 'Name\s+Version\s+Author\s+URL\s+Description'
        $text | Should -Match 'GetSourcePluginsMock\s+0\.3\.0\s+Tester\s+example\.com/mock\s+A mock source plugin'
        $text | Should -Not -Match 'https://|Protected|License|MIT'
    }
}
