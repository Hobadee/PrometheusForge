function Get-ForgeTaskPlugins {
    <#
    .SYNOPSIS
    Gets the registered task plugins.

    .DESCRIPTION
    Returns one object for each task plugin that workflows can use, sorted by name.  Each object has the
    plugin's name, version, author, license, URL and description as reported by its PluginInfo(), whether it is
    protected (Protected; see Unregister-ForgeTaskPlugin -Force), the plugin's class (Type), and the complete
    PluginInfo() hashtable (PluginInfo).  Objects that are neither captured nor piped are displayed as a table of
    name, version, author, URL, and description; use Format-List to see every property.

    Built-in plugins are registered when the module is imported.  Use Register-ForgeTaskPlugin to add your own
    and Unregister-ForgeTaskPlugin to remove one.

    .PARAMETER Name
    Returns only the plugins with these names.  Wildcards are allowed.  An error is raised for a name without
    wildcards that matches no registered plugin.

    .OUTPUTS
    PrometheusForge.TaskPluginInfo

    .EXAMPLE
    Get-ForgeTaskPlugins

    Lists every registered task plugin.

    .EXAMPLE
    Get-ForgeTaskPlugins -Name 'Asana*'

    Lists the registered Asana task plugins.
    #>
    [CmdletBinding()]
    [OutputType('PrometheusForge.TaskPluginInfo')]
    param (
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [SupportsWildcards()]
        [string[]] $Name
    )

    begin {
        $registryInstance = [taskPluginRegistry]::GetInstance()
        $registry = $registryInstance.PluginRegistry
    }

    process {
        $names = $registry.Keys | Sort-Object

        if (-not $Name) {
            foreach ($pluginName in $names) {
                ConvertTo-ForgePluginInfo -Type $registry[$pluginName] -Kind Task -Protected $registryInstance.IsProtected($pluginName)
            }
            return
        }

        foreach ($pattern in $Name) {
            $matched = @($names | Where-Object { $_ -like $pattern })

            if ($matched.Count -eq 0 -and -not [WildcardPattern]::ContainsWildcardCharacters($pattern)) {
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        [System.ArgumentException]::new("No task plugin named '$pattern' is registered."),
                        'TaskPluginNotFound',
                        [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                        $pattern
                    )
                )
                continue
            }

            foreach ($pluginName in $matched) {
                ConvertTo-ForgePluginInfo -Type $registry[$pluginName] -Kind Task -Protected $registryInstance.IsProtected($pluginName)
            }
        }
    }
}
