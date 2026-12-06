class ImportConfig : TaskPluginInterface {
    <#
    .SYNOPSIS
    Task plugin that loads a configuration file via a source plugin and inserts it into the workflow.

    .DESCRIPTION
    Uses [sourcePluginFactory] to load a config document from a URI (same source plugin family used
    by StepsTree's built-in "type: import" handling), applies any top-level 'variables' from the loaded
    document via $this.Api.Variables, then queues the loaded 'root' (or the whole document, if no
    'root' key) for insertion as a child of the current step via $this.Api.Configuration.Insert().
    A bare list is inserted item by item, so each entry becomes its own child.

    Unlike the built-in "type: import" StepsTree handling (which happens at tree-construction time),
    this plugin runs at execution time like any other task - so it can be conditional, retried, or
    templated the same way as any other step.

    .PARAMETER URI
    The resource path or location that the selected source plugin should load.

    .PARAMETER SourcePluginName
    The source plugin identifier, such as 'yamlSource', used to resolve the loader.
    #>

    ImportConfig() : base(){
        <#
        .SYNOPSIS
        Constructor for the ImportConfig plugin class
        #>
    }

    static [hashtable] PluginInfo() {
        <#
        .SYNOPSIS
        Gets information about the plugin
        #>
        return @{
            name = "ImportConfig"
            version = "1.0.0"
            description = "Loads a configuration file through a source plugin and inserts it into the workflow"
            author = "Eric Kincl"
            license = "AGPL-3.0-or-later"
            url = "https://github.com/Hobadee/PrometheusForge"
        }
    }

    [void] ValidateParameters([object]$params) {
        if ($null -eq $params) {
            throw [System.ArgumentException]::new("Parameters cannot be null")
        }

        if ([string]::IsNullOrWhiteSpace([string]$params.URI)) {
            throw [System.ArgumentException]::new("Parameters must include a 'URI' value.", 'URI')
        }

        if ([string]::IsNullOrWhiteSpace([string]$params.SourcePluginName)) {
            throw [System.ArgumentException]::new("Parameters must include a 'SourcePluginName' value.", 'SourcePluginName')
        }
    }

    [object] Execute() {
        <#
        .SYNOPSIS
        Loads the configured URI via the named source plugin and inserts it into the workflow.

        .OUTPUTS
        A hashtable describing what was loaded/inserted, for debugging/result inspection.
        #>
        if ($null -eq $this.Api) {
            throw [System.InvalidOperationException]::new("ImportConfig requires an Api to be set via SetApi() before Execute() is called.")
        }

        # No re-templating needed here: Step.InitializePlugin() already expands top-level string
        # parameters (including deferred/lazy-bound plugins) before SetParameters() is called.
        $sourcePluginName = [string]$this.parameters.SourcePluginName
        $uri = [string]$this.parameters.URI

        $sourcePlugin = [sourcePluginFactory]::GetPlugin($sourcePluginName, $uri)
        $loadedConfig = $sourcePlugin.Load()

        if ($null -ne $loadedConfig.variables) {
            $this.Api.Variables.SetMany($loadedConfig.variables)
        }

        $resolvedConfig = if ($null -ne $loadedConfig.root) { $loadedConfig.root } else { $loadedConfig }

        # A bare list of items is inserted one config per item; a single step or section is
        # inserted as-is. No synthetic wrapper section: every inserted config keeps its own slug.
        # `foreach` enumerates lists but treats dictionaries and strings as a single item.
        foreach ($configToInsert in $resolvedConfig) {
            $this.Api.Configuration.Insert($configToInsert)
        }

        return @{
            uri = $uri
            sourcePlugin = $sourcePluginName
            insertedSlugs = @($resolvedConfig | ForEach-Object { $_.slug })
        }
    }
}

# Register the ImportConfig plugin with the task plugin system
[taskPluginRegistry]::GetInstance().RegisterPlugin([ImportConfig], $true)
