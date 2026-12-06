function Get-ForgeSourcePlugins {
    <#
    .SYNOPSIS
    Gets the registered source plugins.

    .DESCRIPTION
    Returns one object for each source plugin that workflows can load configuration from, sorted by name.  Each
    object has the plugin's name, version, author, license, URL and description as reported by its PluginInfo(),
    whether it is protected (Protected; see Unregister-ForgeSourcePlugin -Force), the plugin's class (Type), and
    the complete PluginInfo() hashtable (PluginInfo).  Objects that are neither captured nor piped are displayed
    as a table of name, version, author, URL, and description; use Format-List to see every property.

    Built-in plugins are registered when the module is imported.  Use Register-ForgeSourcePlugin to add your own
    and Unregister-ForgeSourcePlugin to remove one.

    .PARAMETER Name
    Returns only the plugins with these names.  Wildcards are allowed.  An error is raised for a name without
    wildcards that matches no registered plugin.

    .OUTPUTS
    PrometheusForge.SourcePluginInfo

    .EXAMPLE
    Get-ForgeSourcePlugins

    Lists every registered source plugin.

    .EXAMPLE
    Get-ForgeSourcePlugins -Name 'yaml*'

    Lists the registered source plugins whose names start with yaml.
    #>
    [CmdletBinding()]
    [OutputType('PrometheusForge.SourcePluginInfo')]
    param (
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [SupportsWildcards()]
        [string[]] $Name
    )

    begin {
        $registryInstance = [sourcePluginRegistry]::GetInstance()
        $registry = $registryInstance.PluginRegistry
    }

    process {
        $names = $registry.Keys | Sort-Object

        if (-not $Name) {
            foreach ($pluginName in $names) {
                ConvertTo-ForgePluginInfo -Type $registry[$pluginName] -Kind Source -Protected $registryInstance.IsProtected($pluginName)
            }
            return
        }

        foreach ($pattern in $Name) {
            $matched = @($names | Where-Object { $_ -like $pattern })

            if ($matched.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        [System.ArgumentException]::new("No source plugin named '$pattern' is registered."),
                        'SourcePluginNotFound',
                        [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                        $pattern
                    )
                )
                continue
            }

            foreach ($pluginName in $matched) {
                ConvertTo-ForgePluginInfo -Type $registry[$pluginName] -Kind Source -Protected $registryInstance.IsProtected($pluginName)
            }
        }
    }
}
