class sourcePluginRegistry {

    static [sourcePluginRegistry] $Instance = $null
    [System.Collections.Generic.Dictionary[string, [Type]]] $PluginRegistry
    # Names of protected plugins, which can only be unregistered with force (see UnregisterPlugin)
    [System.Collections.Generic.HashSet[string]] $ProtectedPlugins


    # Hidden constructor to enforce singleton pattern
    hidden sourcePluginRegistry() {
        $this.PluginRegistry = [System.Collections.Generic.Dictionary[string, [Type]]]::new()
        $this.ProtectedPlugins = [System.Collections.Generic.HashSet[string]]::new()
    }


    static [sourcePluginRegistry] GetInstance() {
        if ($null -eq [sourcePluginRegistry]::Instance) {
            [sourcePluginRegistry]::Instance = [sourcePluginRegistry]::new()
        }
        return [sourcePluginRegistry]::Instance
    }


    # Clears the singleton, discarding every registered plugin. Built-in plugins register at module load,
    # so they stay unregistered until registered again or the module is re-imported. Testing/debugging only;
    # see Reset-ForgeState -PluginRegistries.
    static [void] Reset() {
        [sourcePluginRegistry]::Instance = $null
    }


    [void] RegisterPlugin([Type] $pluginType) {
        $this.RegisterPlugin($pluginType, $false)
    }


    # Registers a plugin. A protected plugin can only be unregistered with force; built-in plugins register
    # themselves as protected. Registering an already registered plugin again never removes its protection.
    [void] RegisterPlugin([Type] $pluginType, [bool] $protected) {
        if ($null -eq $pluginType) {
            throw [System.ArgumentNullException]::new('pluginType', 'Plugin type cannot be null.')
        }

        if (-not $pluginType.IsSubclassOf([sourcePluginInterface])) {
            throw [System.ArgumentException]::new(
                "The provided type '$($pluginType.Name)' does not extend sourcePluginInterface.",
                'pluginType'
            )
        }

        $info = $pluginType::PluginInfo()

        if ([string]::IsNullOrEmpty($info.Name)) {
            throw [System.ArgumentException]::new('Plugin name returned by PluginInfo() cannot be null or empty.')
        }

        if ($this.PluginRegistry.ContainsKey($info.Name)) {
            
            # Fixes a module-load regression behind the public tests by making
            # plugin registry re-registration idempotent for the same plugin
            # type while still rejecting conflicting names
            $existingType = $this.PluginRegistry[$info.Name]
            if ($existingType -eq $pluginType) {
                if ($protected) {
                    [void] $this.ProtectedPlugins.Add($info.Name)
                }
                return
            }

            throw [System.ArgumentException]::new("A source plugin named '$($info.Name)' is already registered.")
        }

        $this.PluginRegistry[$info.Name] = $pluginType
        if ($protected) {
            [void] $this.ProtectedPlugins.Add($info.Name)
        }
    }


    [void] UnregisterPlugin([string] $name) {
        $this.UnregisterPlugin($name, $false)
    }


    # Removes a plugin from the registry by name. A protected plugin (every built-in source plugin) is only
    # removed when $force is set; it comes back when the module is re-imported. Its protection is removed with
    # it, so registering it again by hand leaves it unprotected.
    [void] UnregisterPlugin([string] $name, [bool] $force) {
        if ([string]::IsNullOrEmpty($name)) {
            throw [System.ArgumentNullException]::new('name', 'Plugin name cannot be null or empty.')
        }

        if (-not $this.PluginRegistry.ContainsKey($name)) {
            throw [System.ArgumentException]::new("Source plugin '$name' not found in registry.", 'name')
        }

        if ($this.ProtectedPlugins.Contains($name) -and -not $force) {
            throw [System.InvalidOperationException]::new(
                "Source plugin '$name' is a protected built-in plugin and can only be unregistered with force."
            )
        }

        [void] $this.PluginRegistry.Remove($name)
        [void] $this.ProtectedPlugins.Remove($name)
    }


    [bool] IsProtected([string] $name) {
        return $this.ProtectedPlugins.Contains($name)
    }


    [bool] IsRegistered([string] $name) {
        return $this.PluginRegistry.ContainsKey($name)
    }


}
