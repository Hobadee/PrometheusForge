#
# Module manifest for module 'PrometheusForge'
#

@{

# Script module or binary module file associated with this manifest.
RootModule = 'PrometheusForge.psm1'


# Minimum version of the PowerShell engine required by this module
PowerShellVersion = '7.4'
CompatiblePSEditions = @('Core', 'Desktop')


# Module information
ModuleVersion = '0.0.1' # Version
GUID = 'cac2bc38-949c-4152-9b80-860604a6fae8' # Create a GUID and store here!
Description = 'Prometheus Forge workflow engine' # Create a description


# Author information
Author = 'Eric Kincl'
CompanyName = ''
Copyright = '(c) 2025'


# Name of the PowerShell host required by this module
# PowerShellHostName = ''

# Minimum version of the PowerShell host required by this module
# PowerShellHostVersion = ''

# Minimum version of Microsoft .NET Framework required by this module. This prerequisite is valid for the PowerShell Desktop edition only.
# DotNetFrameworkVersion = ''

# Minimum version of the common language runtime (CLR) required by this module. This prerequisite is valid for the PowerShell Desktop edition only.
# CLRVersion = ''

# Processor architecture (None, X86, Amd64) required by this module
# ProcessorArchitecture = 'None'

# Modules that must be imported into the global environment prior to importing this module
RequiredModules = @(
    @{
        ModuleName="powershell-yaml"; # Name of required module
        ModuleVersion="0.4.12"; # Minimum required version
        #GUID="" # GUID of required module
    }
)


# Assemblies that must be loaded prior to importing this module
# RequiredAssemblies = @()

# Script files (.ps1) that are run in the caller's environment prior to importing this module.
# ScriptsToProcess = @('shared\global.ps1')

# Type files (.ps1xml) to be loaded when importing this module
# TypesToProcess = @()

# Format files (.ps1xml) to be loaded when importing this module
FormatsToProcess = @('Formats/LogEntry.format.ps1xml', 'Formats/PluginInfo.format.ps1xml')

# Modules to import as nested modules of the module specified in RootModule/ModuleToProcess
#NestedModules = @()

# Functions to export from this module, for best performance, do not use wildcards and do not delete the entry, use an empty array if there are no functions to export.
FunctionsToExport = @()

# Cmdlets to export from this module, for best performance, do not use wildcards and do not delete the entry, use an empty array if there are no cmdlets to export.
CmdletsToExport = @()

# Variables to export from this module
VariablesToExport = '*'

# Aliases to export from this module, for best performance, do not use wildcards and do not delete the entry, use an empty array if there are no aliases to export.
AliasesToExport = @()

# DSC resources to export from this module
# DscResourcesToExport = @()

# List of all modules packaged with this module
# ModuleList = @()

# List of all files packaged with this module
# FileList = @()

# Private data to pass to the module specified in RootModule/ModuleToProcess. This may also contain a PSData hashtable with additional module metadata used by PowerShell.
PrivateData = @{

    PSData = @{
    	
    	Prerelease = ''

        # Tags applied to this module. These help with module discovery in online galleries.
        Tags = @('Onboarding','Workflow','Checklists')

        # A URL to the license for this module.
        LicenseUri = 'https://github.com/Hobadee/PrometheusForge/blob/master/LICENSE.md'

        # A URL to the main website for this project.
        ProjectUri = 'https://github.com/Hobadee/PrometheusForge'

        # A URL to an icon representing this module.
        # IconUri = ''

        # ReleaseNotes of this module
        # ReleaseNotes = ''

    } # End of PSData hashtable

} # End of PrivateData hashtable

# HelpInfo URI of this module
# HelpInfoURI = ''

# Default prefix for commands exported from this module. Override the default prefix using Import-Module -Prefix.
# DefaultCommandPrefix = ''

}

