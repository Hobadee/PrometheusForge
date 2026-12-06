function ConvertTo-ForgePluginInfo {
    <#
    .SYNOPSIS
    Builds the object Get-ForgeTaskPlugins and Get-ForgeSourcePlugins return for a registered plugin.

    .DESCRIPTION
    Reads the plugin's static PluginInfo() and returns its common fields as properties, along with whether the
    plugin is protected, the plugin's class, and the complete PluginInfo() hashtable.  The object's type name selects the table view in
    Formats/PluginInfo.format.ps1xml.

    .PARAMETER Type
    The registered plugin class.

    .PARAMETER Kind
    Whether the plugin is a Task or Source plugin; sets the type name of the returned object.

    .PARAMETER Protected
    Whether the plugin is protected, i.e. can only be unregistered with -Force.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param (
        [Parameter(Mandatory)]
        [Type] $Type,

        [Parameter(Mandatory)]
        [ValidateSet('Task', 'Source')]
        [string] $Kind,

        [bool] $Protected = $false
    )

    $info = $Type::PluginInfo()

    [pscustomobject]@{
        PSTypeName  = "PrometheusForge.${Kind}PluginInfo"
        Name        = $info['name']
        Version     = $info['version']
        Author      = $info['author']
        License     = $info['license']
        Url         = $info['url']
        Description = $info['description']
        Protected   = $Protected
        Type        = $Type
        PluginInfo  = $info
    }
}
