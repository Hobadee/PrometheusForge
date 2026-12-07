function Register-ForgeSourcePlugin {
    <#
    .SYNOPSIS
    Registers your own source plugin so workflows can load configuration through it.

    .DESCRIPTION
    Adds a source plugin class to the source plugin registry.  Once registered, an ImportConfig or
    OverlayConfig step can load configuration through it by setting its `SourcePluginName` parameter to the
    name the plugin reports from its PluginInfo().

    The class must:
    - extend sourcePluginInterface (load the module with `using module PrometheusForge` to define one),
    - have a constructor that takes the source URI as a single [string],
    - implement a static PluginInfo() that returns a hashtable with a non-empty Name not already used by a
      different registered plugin.

    See docs/SOURCE_PLUGINS.md for how to write one.  Registering a class that is already registered does nothing.

    Registrations last until the module is re-imported.  Re-importing the module registers only its built-in
    plugins again, so your own plugins need to be registered again after it.

    .PARAMETER Type
    The source plugin class to register, such as [MySourcePlugin].

    .PARAMETER PassThru
    Returns the registered plugin, as Get-ForgeSourcePlugins would.  By default nothing is returned.

    .OUTPUTS
    None, or PrometheusForge.SourcePluginInfo with -PassThru.

    .EXAMPLE
    Register-ForgeSourcePlugin -Type ([JsonSource])

    Registers the JsonSource source plugin class, defined beforehand in a script that has
    `using module PrometheusForge`.
    #>
    [CmdletBinding()]
    [OutputType('PrometheusForge.SourcePluginInfo')]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [Type[]] $Type,

        [switch] $PassThru
    )

    process {
        foreach ($pluginType in $Type) {
            try {
                [sourcePluginRegistry]::GetInstance().RegisterPlugin($pluginType)
            }
            catch {
                # Report the registry's own exception rather than the method-call wrapper around it.
                $ex = $_.Exception
                while ($ex -is [System.Management.Automation.MethodInvocationException] -and $null -ne $ex.InnerException) {
                    $ex = $ex.InnerException
                }
                $PSCmdlet.WriteError(
                    [System.Management.Automation.ErrorRecord]::new(
                        $ex,
                        'SourcePluginRegistrationFailed',
                        [System.Management.Automation.ErrorCategory]::InvalidArgument,
                        $pluginType
                    )
                )
                continue
            }

            if ($PassThru) {
                $name = $pluginType::PluginInfo()['name']
                ConvertTo-ForgePluginInfo -Type $pluginType -Kind Source -Protected ([sourcePluginRegistry]::GetInstance().IsProtected($name))
            }
        }
    }
}
