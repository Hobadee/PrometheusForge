function Register-ForgeTaskPlugin {
    <#
    .SYNOPSIS
    Registers your own task plugin so workflows can use it.

    .DESCRIPTION
    Adds a task plugin class to the task plugin registry.  Once registered, a workflow step can run it by
    setting `plugin:` to the name the plugin reports from its PluginInfo().

    The class must:
    - extend TaskPluginInterface (load the module with `using module PrometheusForge` to define one),
    - have a constructor that takes no arguments,
    - implement a static PluginInfo() that returns a hashtable with a non-empty Name not already used by a
      different registered plugin.

    See docs/TASK_PLUGINS.md for how to write one.  Registering a class that is already registered does nothing.

    Registrations last until the module is re-imported.  Re-importing the module registers only its built-in
    plugins again, so your own plugins need to be registered again after it.

    .PARAMETER Type
    The task plugin class to register, such as [MyTaskPlugin].

    .PARAMETER PassThru
    Returns the registered plugin, as Get-ForgeTaskPlugins would.  By default nothing is returned.

    .OUTPUTS
    None, or PrometheusForge.TaskPluginInfo with -PassThru.

    .EXAMPLE
    using module PrometheusForge

    class HelloWorld : TaskPluginInterface {
        static [hashtable] PluginInfo() { return @{ Name = 'HelloWorld'; Version = '1.0.0' } }
        [void] ValidateParameters([object] $params) {}
        [object] Execute() { return 'Hello, world!' }
    }

    Register-ForgeTaskPlugin -Type ([HelloWorld])

    Defines a task plugin and registers it, so workflow steps can use `plugin: HelloWorld`.
    #>
    [CmdletBinding()]
    [OutputType('PrometheusForge.TaskPluginInfo')]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline)]
        [Type[]] $Type,

        [switch] $PassThru
    )

    process {
        foreach ($pluginType in $Type) {
            try {
                [taskPluginRegistry]::GetInstance().RegisterPlugin($pluginType)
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
                        'TaskPluginRegistrationFailed',
                        [System.Management.Automation.ErrorCategory]::InvalidArgument,
                        $pluginType
                    )
                )
                continue
            }

            if ($PassThru) {
                $name = $pluginType::PluginInfo()['name']
                ConvertTo-ForgePluginInfo -Type $pluginType -Kind Task -Protected ([taskPluginRegistry]::GetInstance().IsProtected($name))
            }
        }
    }
}
