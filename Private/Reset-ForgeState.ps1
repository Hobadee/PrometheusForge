function Reset-ForgeState {
    <#
    .SYNOPSIS
    Resets run-scoped singleton state so each Invoke-Forge (or Test-*) call starts clean.

    .DESCRIPTION
    Several classes (Variables, Steps, PendingOverlays) use a singleton pattern to share state across a single
    workflow run. Because singletons are static, they otherwise persist across multiple calls
    within the same PowerShell session. This function clears those singletons back to an
    uninitialized state; the next GetInstance() call will construct a fresh instance.

    Plugin state and plugin registries are NOT reset by default. Plugins are independent of the
    engine, and registration happens once at module load time and must persist across runs.
    Both can be opted into with the switches below, mainly for testing and debugging.

    .PARAMETER Plugins
    Also resets plugin-owned state by calling the static Reset() hook (see
    TaskPluginInterface.Reset() / sourcePluginInterface.Reset()) of every registered task and
    source plugin. A hook inherited by several plugins from a shared base class is called once.

    .PARAMETER PluginRegistries
    Also clears the task and source plugin registries. Built-in plugins register at module load,
    so they stay unregistered until they are registered again or the module is re-imported.
    When combined with -Plugins, plugin hooks run first, while the plugins are still registered.

    .EXAMPLE
    Reset-ForgeState -Plugins

    Resets run-scoped engine state and every registered plugin's shared state.

    .NOTES
    Add a call to the relevant class's static Reset() method here whenever a new run-scoped
    singleton is introduced. Plugin state belongs in the plugin's own Reset() hook instead.
    #>
    [CmdletBinding()]
    param (
        [switch] $Plugins,
        [switch] $PluginRegistries
    )

    [Log]::Reset()
    [Variables]::Reset()
    [Steps]::Reset()
    [PendingOverlays]::Reset()

    if ($Plugins) {
        $pluginTypes = @([taskPluginRegistry]::GetInstance().PluginRegistry.Values) +
            @([sourcePluginRegistry]::GetInstance().PluginRegistry.Values)

        # Several plugins can inherit the same hook (e.g. every Asana plugin gets AsanaTaskPluginBase.Reset()),
        # so track the class that declares each hook and call it only once.
        $calledHooks = [System.Collections.Generic.HashSet[Type]]::new()
        $flags = [System.Reflection.BindingFlags]'Public, Static, DeclaredOnly'

        foreach ($pluginType in $pluginTypes) {
            # Walk up the hierarchy to the nearest class that declares Reset()
            for ($type = $pluginType; $null -ne $type; $type = $type.BaseType) {
                $hook = $type.GetMethod('Reset', $flags, $null, [Type]::EmptyTypes, $null)
                if ($null -ne $hook) {
                    if ($calledHooks.Add($type)) {
                        $hook.Invoke($null, @()) | Out-Null
                    }
                    break
                }
            }
        }
    }

    if ($PluginRegistries) {
        [taskPluginRegistry]::Reset()
        [sourcePluginRegistry]::Reset()
    }
}
