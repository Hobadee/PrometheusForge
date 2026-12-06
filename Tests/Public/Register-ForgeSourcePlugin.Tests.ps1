Using Module "../../build/PrometheusForge/PrometheusForge.psd1"

class RegisterSourceMock : sourcePluginInterface {
    RegisterSourceMock([string] $URI) : base($URI) {}

    static [hashtable] PluginInfo() {
        return @{ Name = 'RegisterSourceMock'; Version = '1.0.0' }
    }

    [bool] ValidateURI() { return $true }

    [void] doLoad() {
        $this.setConfig(@{ version = 1.0; variables = @{ loadedFrom = [string]$this.URI } })
    }
}

# Same name as RegisterSourceMock, different class.
class RegisterSourceMockConflict : sourcePluginInterface {
    RegisterSourceMockConflict([string] $URI) : base($URI) {}

    static [hashtable] PluginInfo() {
        return @{ Name = 'RegisterSourceMock'; Version = '9.9.9' }
    }

    [bool] ValidateURI() { return $true }

    [void] doLoad() {}
}

class RegisterSourceMockNoName : sourcePluginInterface {
    RegisterSourceMockNoName([string] $URI) : base($URI) {}

    static [hashtable] PluginInfo() {
        return @{ Name = ''; Version = '1.0.0' }
    }

    [bool] ValidateURI() { return $true }

    [void] doLoad() {}
}


Describe 'Register-ForgeSourcePlugin' {
    BeforeEach {
        # Work on a fresh registry so these tests neither see nor change the module's real one
        $script:savedRegistry = [sourcePluginRegistry]::Instance
        [sourcePluginRegistry]::Reset()
    }

    AfterEach {
        [sourcePluginRegistry]::Instance = $script:savedRegistry
    }

    It 'registers the plugin under the name from its PluginInfo()' {
        Register-ForgeSourcePlugin -Type ([RegisterSourceMock])

        [sourcePluginRegistry]::GetInstance().PluginRegistry['RegisterSourceMock'] | Should -Be ([RegisterSourceMock])
    }

    It 'returns nothing by default' {
        Register-ForgeSourcePlugin -Type ([RegisterSourceMock]) | Should -BeNullOrEmpty
    }

    It 'returns the registered plugin with -PassThru' {
        $plugin = Register-ForgeSourcePlugin -Type ([RegisterSourceMock]) -PassThru

        $plugin.PSObject.TypeNames[0] | Should -Be 'PrometheusForge.SourcePluginInfo'
        $plugin.Name | Should -Be 'RegisterSourceMock'
        $plugin.Protected | Should -BeFalse
        $plugin.Type | Should -Be ([RegisterSourceMock])
    }

    It 'accepts types from the pipeline' {
        [RegisterSourceMock], [yamlSource] | Register-ForgeSourcePlugin

        (Get-ForgeSourcePlugins).Name | Should -Be @('RegisterSourceMock', 'yamlSource')
    }

    It 'does nothing when the same class is registered again' {
        Register-ForgeSourcePlugin -Type ([RegisterSourceMock])

        { Register-ForgeSourcePlugin -Type ([RegisterSourceMock]) -ErrorAction Stop } | Should -Not -Throw
        [sourcePluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 1
    }

    # PowerShell also adds the registry's own exception, caught inside the function, to -ErrorVariable, so
    # these tests look for the function's error by its id rather than counting every error.
    It 'writes an error when a different class already uses the name' {
        Register-ForgeSourcePlugin -Type ([RegisterSourceMock])

        Register-ForgeSourcePlugin -Type ([RegisterSourceMockConflict]) -ErrorVariable errs -ErrorAction SilentlyContinue

        $failures = @($errs | Where-Object FullyQualifiedErrorId -like 'SourcePluginRegistrationFailed*')
        $failures | Should -HaveCount 1
        $failures[0].Exception | Should -BeOfType ([System.ArgumentException])
        [sourcePluginRegistry]::GetInstance().PluginRegistry['RegisterSourceMock'] | Should -Be ([RegisterSourceMock])
    }

    It 'writes an error for a plugin without a name' {
        Register-ForgeSourcePlugin -Type ([RegisterSourceMockNoName]) -ErrorVariable errs -ErrorAction SilentlyContinue

        $failures = @($errs | Where-Object FullyQualifiedErrorId -like 'SourcePluginRegistrationFailed*')
        $failures | Should -HaveCount 1
        [sourcePluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 0
    }

    It 'writes an error for a class that is not a source plugin' {
        Register-ForgeSourcePlugin -Type ([CurrentTime]) -ErrorVariable errs -ErrorAction SilentlyContinue

        $failures = @($errs | Where-Object FullyQualifiedErrorId -like 'SourcePluginRegistrationFailed*')
        $failures | Should -HaveCount 1
        $failures[0].Exception | Should -BeOfType ([System.ArgumentException])
        [sourcePluginRegistry]::GetInstance().PluginRegistry.Count | Should -Be 0
    }

    It 'lets the engine load configuration through the registered plugin' {
        Register-ForgeSourcePlugin -Type ([RegisterSourceMock])

        $config = [sourcePluginFactory]::GetPlugin('RegisterSourceMock', 'mock://settings/main').Load()

        $config.variables.loadedFrom | Should -Be 'mock://settings/main'
    }
}
