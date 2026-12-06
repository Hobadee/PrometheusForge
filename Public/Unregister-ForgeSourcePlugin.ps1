function Unregister-ForgeSourcePlugin {
    <#
    .SYNOPSIS
    Removes a source plugin from the registry so workflows can no longer use it.

    .DESCRIPTION
    Removes the source plugin registered under the given name.  Steps that load configuration through it fail
    until it is registered again.  An error is raised if no source plugin with that name is registered.

    Every built-in source plugin is protected: removing one raises an error unless -Force is used.
    Get-ForgeSourcePlugins shows which plugins are protected.  Invoke-Forge reads workflow files with the
    built-in yamlSource plugin, so removing it stops Invoke-Forge from running at all.  A removed built-in
    plugin comes back, protected again, when the module is re-imported; registering it again with
    Register-ForgeSourcePlugin brings it back unprotected.

    .PARAMETER Name
    The name of the plugin to remove, as Get-ForgeSourcePlugins shows it.  Names are case-sensitive.  Accepts
    the output of Get-ForgeSourcePlugins from the pipeline.

    .PARAMETER Force
    Also removes protected built-in plugins.

    .EXAMPLE
    Unregister-ForgeSourcePlugin -Name 'JsonSource'

    Removes the JsonSource source plugin.

    .EXAMPLE
    Get-ForgeSourcePlugins -Name 'Json*' | Unregister-ForgeSourcePlugin

    Removes every source plugin whose name starts with Json.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([void])]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [string[]] $Name,

        [switch] $Force
    )

    process {
        $registry = [sourcePluginRegistry]::GetInstance()

        foreach ($pluginName in $Name) {
            if (-not $registry.PluginRegistry.ContainsKey($pluginName)) {
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        [System.ArgumentException]::new("No source plugin named '$pluginName' is registered."),
                        'SourcePluginNotFound',
                        [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                        $pluginName
                    )
                )
                continue
            }

            if ($registry.IsProtected($pluginName) -and -not $Force) {
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        [System.InvalidOperationException]::new(
                            "'$pluginName' is a protected built-in source plugin.  Use -Force to unregister it."
                        ),
                        'SourcePluginProtected',
                        [System.Management.Automation.ErrorCategory]::PermissionDenied,
                        $pluginName
                    )
                )
                continue
            }

            if ($PSCmdlet.ShouldProcess($pluginName, 'Unregister source plugin')) {
                $registry.UnregisterPlugin($pluginName, $true)
            }
        }
    }
}
