function Unregister-ForgeTaskPlugin {
    <#
    .SYNOPSIS
    Removes a task plugin from the registry so workflows can no longer use it.

    .DESCRIPTION
    Removes the task plugin registered under the given name.  Steps that use it fail until it is registered
    again.  An error is raised if no task plugin with that name is registered.

    The built-in Core plugins (TextOutput, ImportConfig, and the rest) are protected: removing one raises an
    error unless -Force is used.  Get-ForgeTaskPlugins shows which plugins are protected.  A removed built-in
    plugin comes back, protected again, when the module is re-imported; registering it again with
    Register-ForgeTaskPlugin brings it back unprotected.

    .PARAMETER Name
    The name of the plugin to remove, as Get-ForgeTaskPlugins shows it.  Names are case-sensitive.  Accepts
    the output of Get-ForgeTaskPlugins from the pipeline.

    .PARAMETER Force
    Also removes protected built-in plugins.

    .EXAMPLE
    Unregister-ForgeTaskPlugin -Name 'HelloWorld'

    Removes the HelloWorld task plugin.

    .EXAMPLE
    Get-ForgeTaskPlugins -Name 'Asana*' | Unregister-ForgeTaskPlugin

    Removes every Asana task plugin.

    .EXAMPLE
    Unregister-ForgeTaskPlugin -Name 'PasswordGenerator' -Force

    Removes the built-in PasswordGenerator plugin, which is protected.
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
        $registry = [taskPluginRegistry]::GetInstance()

        foreach ($pluginName in $Name) {
            if (-not $registry.PluginRegistry.ContainsKey($pluginName)) {
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        [System.ArgumentException]::new("No task plugin named '$pluginName' is registered."),
                        'TaskPluginNotFound',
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
                            "'$pluginName' is a protected built-in task plugin.  Use -Force to unregister it."
                        ),
                        'TaskPluginProtected',
                        [System.Management.Automation.ErrorCategory]::PermissionDenied,
                        $pluginName
                    )
                )
                continue
            }

            if ($PSCmdlet.ShouldProcess($pluginName, 'Unregister task plugin')) {
                $registry.UnregisterPlugin($pluginName, $true)
            }
        }
    }
}
